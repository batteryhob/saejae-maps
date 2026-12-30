shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Display-referred colour, GL Compatibility. Draw after the 3D viewport
// and before HUD. Paper is sampled as brush pressure, never composited.
uniform sampler2D capture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform float strength : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float brush_size : hint_range(0.5, 2.0, 0.05) = 1.0;

float value(vec3 c) { return dot(c,vec3(.267,.61,.123)); }
vec3 paint(vec2 p,float lod) { return textureLod(capture,p,lod).rgb; }
float bristle(vec2 p) { return clamp((texture(paper,p).r-.57)*3.9,-1.,1.); }

// Pick a contiguous patch of pigment. A soft variance test avoids a hard
// jump across the screen when two opposite sides have similar colours.
vec4 patch(vec3 base, vec3 a, vec3 b, vec3 c, vec3 d) {
    vec3 mean = (base+a+b+c+d)*.20;
    vec3 spread = max(vec3(0.),(base*base+a*a+b*b+c*c+d*d)*.20-mean*mean);
    float agreement = 1./(1.+330.*value(spread));
    return vec4(mean,1.)*agreement*agreement;
}

void fragment() {
    vec2 uv=SCREEN_UV;
    vec2 size=SCREEN_PIXEL_SIZE;
    vec3 original=paint(uv,0.);
    // The camera is normally looking over the shoulders. Keep smaller
    // marks and the narrowest ink lines in the lower part of the frame.
    float distance_band = 1.-smoothstep(.29,.92,uv.y);
    float pixels = (1.76+2.35*distance_band)*brush_size/(size.y*720.);
    float mip = max(0.,log2(pixels)-1.85);
    vec2 unit_step=size*pixels;
    vec2 page=uv*vec2(size.y/size.x,1.)/brush_size;
    vec3 e=paint(uv+vec2(unit_step.x,0.),mip);
    vec3 w=paint(uv-vec2(unit_step.x,0.),mip);
    vec3 n=paint(uv-vec2(0.,unit_step.y),mip);
    vec3 s=paint(uv+vec2(0.,unit_step.y),mip);
    vec3 surround=(e+w+n+s)*.25;
    // Use colour derivatives as well as value so a red-green boundary
    // can still orient the brush even in equal light.
    vec3 dx=e-w, dy=s-n;
    vec2 anisotropy=vec2(dot(dx,dx)-dot(dy,dy),2.*dot(dx,dy));
    float edge=length(anisotropy);
    vec2 tilt=mat2(vec2(.754,.657),vec2(-.657,.754))*page;
    float field=bristle(page*.72+vec2(.11,.07));
    float dry=bristle(tilt*vec2(3.47,2.1)+field*.007);
    float flow=bristle(page*vec2(3.8,5.6)+.012*dry);
    float fiber=bristle(page*vec2(8.7,11.3));
    float seed_angle=-.49+field*.56+dry*.30;
    // A stroke is an axis: theta and theta+PI are the same mark. Doubling the angle maps
    // both to one vector, so axes can be added. -anisotropy lies along the edge and is as
    // long as the squared gradient. seed_axis is the lean of the paper itself. It is always
    // added: at length .024 it leads in flat colour and gives way to a strong edge.
    vec2 seed_axis=vec2(cos(2.*seed_angle),sin(2.*seed_angle));
    vec2 tensor=seed_axis*.024-anisotropy;
    float angle=.5*atan(tensor.y,tensor.x+.00001)+flow*.11;
    vec2 direction=vec2(cos(angle),sin(angle));
    vec2 along=direction*unit_step*(1.12+.33*dry);
    vec2 across=vec2(-direction.y,direction.x)*unit_step*(.54+.15*flow);
    float hard=smoothstep(.04,.31,edge);
    // Vary pigment pickup with local image contrast. Strokes break up
    // texture while a strong silhouette retains its original contour.
    vec2 pos=uv+(along*(.70*flow+.21*dry)+across*(.74*dry+.44*fiber))*(1.-.69*hard);
    vec3 center=paint(pos,mip*.61);
    vec3 west=paint(pos-along,mip);
    vec3 east=paint(pos+along,mip);
    vec3 north=paint(pos-across,mip);
    vec3 south=paint(pos+across,mip);
    vec3 far_w=paint(pos-1.72*along,mip);
    vec3 far_e=paint(pos+1.72*along,mip);
    vec4 lay=patch(center,west,north,paint(pos-along-across,mip),far_w)
        +patch(center,west,south,paint(pos-along+across,mip),far_w)
        +patch(center,east,north,paint(pos+along-across,mip),far_e)
        +patch(center,east,south,paint(pos+along+across,mip),far_e);
    vec3 pigment=lay.rgb/max(lay.a,.000001);
    float activity=length(original-surround)+.4*length(e-w)+.4*length(n-s);
    float wet=smoothstep(.007,.19,activity);
    vec3 c=mix(pigment,center,.32+.24*hard);
    float lift=value(c);
    // Vary the ink load across the length of the stroke. Cinnabar,
    // gold and plum pigment are protected as the washes lose chroma.
    vec3 sheet=vec3(.977,.951,.883);
    vec3 ink=vec3(.041,.062,.071);
    float warm=c.r-c.b;
    float vermilion=smoothstep(.156,.34,c.r-c.g)*smoothstep(.18,.37,warm);
    float ochre=smoothstep(.11,.265,warm);
    float alive=max(vermilion,.47*ochre);
    float stain=.042*field+.032*dry+.039*flow+.019*fiber;
    float v=clamp(lift+(wet*.81+.19)*stain,0.,1.);
    float pressure=v*7.;
    float diluted=(floor(pressure)+smoothstep(.24,.76,fract(pressure)))/7.;
    float pool=mix(v,diluted,.47*wet);
    vec3 shade=mix(ink,vec3(.368,.452,.467),smoothstep(.104,.524,pool));
    shade=mix(shade,sheet,smoothstep(.334,.916,pool));
    // Preserve the mineral blue of distant ridges and the last autumn reds.
    float blue=smoothstep(.042,.19,c.b-c.r);
    c=mix(shade,c+vec3(stain*.53),clamp(.346+.569*alive+.219*blue,0.,1.));
    c=mix(c,vec3(.698,.172,.078),vermilion*.077);

    // Pool ink on the dark side of a contour only. A light ridge against
    // pale paper receives a broken hairline, a pine gets a full-width cut.
    float opposite=max(max(value(e),value(w)),max(value(n),value(s)));
    float cut=max(0.,opposite-value(center));
    float contrast=max(0.,value(surround-center));
    float interior=smoothstep(.025,.183,contrast+.038*dry+.024*flow);
    float edgewash=smoothstep(.091,.358,cut+.037*flow)*smoothstep(.011,.093,contrast);
    float wick=clamp(.79*interior+.48*edgewash,0.,.97);
    wick*=mix(.45,1.,smoothstep(-.66,.14,flow+.59*dry+.37*fiber));
    wick*=(1.-.56*vermilion)*(1.-.62*smoothstep(.55,.875,lift));
    c=mix(c,ink,wick);
    float skip=smoothstep(.66,.93,fiber+.35*dry+.21*flow)*wet;
    c=mix(c,sheet,.132*skip);
    c+=vec3(.013*field+.019*fiber+.007*flow);
    COLOR=vec4(clamp(mix(original,c,strength),0.,1.),1.);
}
