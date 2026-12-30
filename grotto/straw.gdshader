shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/shared/season/sansu.gdshaderinc"
varying vec3 world_p;
varying vec3 direct;

void vertex(){
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}

void fragment(){
    vec2 side=min(UV,1.-UV)*vec2(1.02,1.24);
    float d=length(VERTEX);
    float rim=min(side.x,side.y);
    float aa=max(.002,.58*fwidth(rim));
    float straw=ss_stroke(UV.yx,dFdx(UV.yx),dFdy(UV.yx),d,.55);
    float warp=sin(UV.y*6.283185*49.)*(1.-smoothstep(.004,.012,fwidth(UV.y)));
    vec3 dyed=vec3(.55,.206,.11);
    vec3 fibre=vec3(.88,.658,.344);
    float band=1.-smoothstep(.056-aa,.056+aa,rim);
    float seam=1.-smoothstep(.004-aa,.004+aa,abs(rim-.036));
    vec3 colour=mix(fibre,dyed,band);
    colour=mix(colour,SS_PAPER,seam*.72);
    colour*=.97+.16*straw+.044*warp;
    colour=ss_hold(colour,1.-smoothstep(.009-aa,.009+aa,rim));
    vec3 shade=ss_shade(colour,0.);
    vec4 veil=ss_veil(world_p,d);
    colour=mix(colour,veil.rgb,veil.a);
    shade=mix(shade,veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(colour,shade);
}
void light(){
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.31,.77,ATTENUATION);
}
