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

#include "res://art/d/view/chroma.gdshaderinc"
void fragment() {
    vec2 uv=SCREEN_UV;
    vec2 size=SCREEN_PIXEL_SIZE;
    vec3 original=paint(uv,0.);
    // The camera is normally looking over the shoulders. Keep smaller
    // marks and the narrowest ink lines in the lower part of the frame.
    float distance_band = 1.-smoothstep(.29,.92,uv.y);
    float pixels = (1.74+1.9*distance_band)*brush_size/(size.y*720.);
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
    float hard=smoothstep(.047,.354,edge);
    float brushstroke=smoothstep(.92,1.18,brush_size);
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
    // Broken value bands and complementary underpainting. Flat patches
    // have no dry-brush highlights, and no paper image is added to sky.
    float pressure=(.049*flow+.032*dry+.022*fiber)*wet;
    float tone=lift+pressure;
    float steps=mix(7.,5.5,brushstroke);
    float stair=tone*steps;
    float band=(floor(stair)+smoothstep(.38,.62,fract(stair)))/steps;
    float shift=mix(tone,band,.64)-lift;
    c+=mix(vec3(.58,.82,.96),vec3(1.05,.95,.70),smoothstep(.18,.62,tone))*shift;
    float rim=smoothstep(.044,.27,value(surround-center));
    c=mix(c,vec3(.057,.113,.153),rim*(.117+.055*flow));
    c=mix(vec3(value(c)),c,1.012);
    c+=vec3(.019,.011,.002)*smoothstep(.43,.88,tone);
    c+=vec3(-.007,.003,.008)*(1.-smoothstep(.23,.58,tone));
    float detail=length(original-pigment);
    float reserve=.045+.245*hard+.094*(1.-distance_band)+.19*smoothstep(.15,.43,detail);
    c+=vec3(.008,.002,-.001)*smoothstep(.37,.86,value(c));
    vec3 soft=mix(original,clamp(c,0.,1.),strength*(1.-reserve));
    vec3 glint=max(vec3(.0),original-surround);
    soft+=.083*glint*strength;
    // Preserve the pigments in mid-tones. Compress the boost in already
    // saturated reds and whites, keeping matte shadow shapes intact.
    float sat=max(soft.r,max(soft.g,soft.b))-min(soft.r,min(soft.g,soft.b));
    float chroma=(1.-smoothstep(.28,.65,sat))*smoothstep(.064,.18,sat);
    soft=mix(vec3(value(soft)),soft,1.+.21*chroma*strength);
    // Press and lift. A stroke picks up a little warm opaque white on the bright
    // side and pools at the dark edge. Pigment is coloured rather than black.
    float amount=mix(.75,1.,brushstroke)*strength;
    vec3 detailLight=paint(uv+along*.49+across*.84,0.);
    vec3 detailDark=paint(uv-along*.46-across*.88,0.);
    float vcenter=value(original);
    float light_neighbour=max(value(detailLight),value(detailDark));
    float dark_neighbour=min(value(detailLight),value(detailDark));
    vec3 baseInk=mix(vec3(.021,.055,.113),vec3(.253,.05,.099),smoothstep(.09,.36,soft.r-soft.b));
    vec3 earthInk=mix(baseInk,vec3(.045,.157,.171),smoothstep(.093,.276,soft.g-soft.r));
    vec3 ink=mix(earthInk,soft*.74,.39);
    float dryedge=clamp(.65+.37*dry+.41*flow+.21*fiber,.25,1.);
    float line=smoothstep(.105,.175,light_neighbour-vcenter+.034*flow);
    float strong=smoothstep(.21,.41,light_neighbour-vcenter);
    float shape=smoothstep(.052,.185,edge);
    float pool=(line*.65+strong*.35)*(.44+.56*shape)*dryedge;
    float rimlight=smoothstep(.11,.295,vcenter-dark_neighbour)*smoothstep(.42,.75,vcenter);
    soft=mix(soft,ink,pool*amount*(.63+.27*brushstroke));
    soft+=vec3(.108,.077,.033)*rimlight*amount*(.64+.27*flow);
    // Keep medium green in the summer meadow. A red wash should stay vermilion.
    float grass=smoothstep(.013,.29,soft.g-soft.r)*smoothstep(.04,.31,soft.g-soft.b);
    soft.b+=grass*amount*.036;
    soft.g-=grass*.024*amount;
    float cool=smoothstep(.018,.28,soft.b-soft.r);
    soft=mix(soft,soft*vec3(.97,.991,1.)+vec3(.003,.018,.018),cool*amount);
    float fold=smoothstep(.48,.90,soft.r)*smoothstep(.07,.51,soft.r-soft.b);
    soft.g+=.012*fold*amount;
    // In the higher-pressure study, pull small loose marks together into blocks.
    soft=mix(soft,pigment,.19*brushstroke*(1.-shape)*wet*strength);
    soft+=vec3(.007,.005,.0)*amount;
    if(muk)soft=chaesaek(soft,dry,flow,fiber,hard,pool*shape,amount);
    COLOR=vec4(clamp(soft,0.,1.),1.);
}
