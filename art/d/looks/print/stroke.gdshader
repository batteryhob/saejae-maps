shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Display-referred colour, GL Compatibility. Draw after the 3D viewport
// and before HUD. Paper is sampled as brush pressure, never composited.
uniform sampler2D capture : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform float strength : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float brush_size : hint_range(0.5, 2.0, 0.05) = 1.0;
// Key plate. Only draw the dark side of a broad contour. Ink lines avoid
// tracing each stem: a second, coarser scale must agree with the first.
vec3 get_ink(vec2 uv,float lod){ return textureLod(capture,uv,lod).rgb; }
float luma(vec3 x){ return dot(x,vec3(.267,.624,.109)); }
void fragment(){
    vec2 uv=SCREEN_UV;
    vec2 px=SCREEN_PIXEL_SIZE;
    float width=clamp(brush_size/(720.*px.y),.77,2.4);
    vec2 h=px*vec2(width,0.);
    vec2 v=px*vec2(0.,width);
    float mip=max(.0,log2(width)+.44);
    vec3 src=get_ink(uv,0.);
    vec3 midst=get_ink(uv,mip);
    vec3 r=get_ink(uv+h*1.16,mip);
    vec3 l=get_ink(uv-h*1.16,mip);
    vec3 a=get_ink(uv+v*1.16,mip);
    vec3 b=get_ink(uv-v*1.16,mip);
    vec3 around=(r+l+a+b)*.25;
    vec3 across=get_ink(uv+2.35*h,mip+1.12)-get_ink(uv-2.35*h,mip+1.12);
    vec3 along=get_ink(uv+2.35*v,mip+1.12)-get_ink(uv-2.35*v,mip+1.12);
    float edge=length(r-l)+length(a-b);
    float broad=length(across)+length(along);
    float stable=smoothstep(.15,.55,broad);
    float outer=smoothstep(.164,.55,edge)*stable;
    float inside=smoothstep(-.046,.072,luma(around-src));
    float dense=length(src-midst)+length(midst-around);
    float key=outer*(.12+.85*inside);
    vec3 field=mix(src,midst,.72-.56*smoothstep(.106,.38,dense));
    float tone=luma(field);
    float shelf=tone*8.;
    float value=(floor(shelf)+smoothstep(.285,.715,fract(shelf)))*.125;
    vec3 col=field+(value-tone)*.54;
    float contrast=max(max(col.r,col.g),col.b)-min(min(col.r,col.g),col.b);
    // Keep grey gameplay figures legible with a blue-black to paper ramp.
    float neutral=1.-smoothstep(.018,.083,contrast);
    col=mix(col,mix(vec3(.066,.121,.192),vec3(.99,.901,.701),value),neutral*.67);
    vec3 soot=vec3(.051,.105,.156);
    vec3 cream=vec3(.999,.911,.713);
    float reserve=outer*(1.-inside)*smoothstep(.51,.81,tone);
    col=mix(col,cream,reserve*.49);
    col=mix(col,soot,clamp(key*.925,0.,.97));
    vec2 page=uv*vec2(px.y/px.x,1.);
    float pressure=texture(paper,page*1.44).r-.57;
    col+=.016*pressure;
    COLOR=vec4(clamp(mix(src,col,strength),0.,1.),1.);
}
