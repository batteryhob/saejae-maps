shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled, fog_disabled;
uniform bool winter = false;
uniform bool autumn = false;
uniform float wind : hint_range(0.,2.)=1.;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
varying vec3 world_p;
varying vec3 world_n;
varying vec3 direct;
varying float height;
#include "res://art/shared/season/near_fade.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
void vertex() {
    // All points on a stem and its leaf bases share the same displacement.
    vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_p=p;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    height=max(0.,VERTEX.y);
    float phase=TIME*1.52+.78*p.x+.41*p.z;
    float breeze=sin(phase+.54*sin(1.84*TIME+.55*p.z))+.39*sin(phase*1.9-p.y*1.8);
    VERTEX.xz+=wind*.068*height*height*vec2(breeze,.36*sin(phase+.33));
    if(COLOR.b>.8 && (!autumn || winter))VERTEX=vec3(0.);
    VERTEX=brush_aside(VERTEX,MODEL_MATRIX,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
    VERTEX*=near_scale(MODEL_MATRIX[3].xz,INSTANCE_CUSTOM.rg);
}
vec3 lay3(vec3 a,vec3 b,vec3 c,float value){
    return mix(mix(a,b,smoothstep(.28,.41,value)),c,smoothstep(.66,.79,value));
}
void fragment(){
    vec3 p=world_p;
    float value=COLOR.r;
    float wash=texture(paper,vec2(p.x+.43*p.z+.15*p.y,p.y*.41+p.z*.12)*.77).r-.57;
    float key=dot(world_n,SS_SUN);
    float l=.11+.29*height+.35*value+.14*key+.38*wash+.09*COLOR.g;
    vec3 pigment=lay3(vec3(.050,.370,.290),vec3(.230,.630,.310),vec3(.640,.860,.310),l);
    if(autumn)pigment=lay3(vec3(.320,.390,.150),vec3(.660,.610,.190),vec3(.960,.800,.280),l);
    if(winter){
        pigment=lay3(vec3(.400,.345,.340),vec3(.760,.640,.460),vec3(.985,.900,.700),l);
        pigment=mix(pigment,SS_SNOW,smoothstep(.48,.65,world_n.y+.38*wash)*.83);
    }
    if(COLOR.b<.23){
        float ring=1.-smoothstep(.044,.075+min(.19,fwidth(UV.y)),abs(fract(UV.y+.5)-.5));
        pigment=mix(pigment,vec3(.900,.885,.420),.18+.34*ring);
    }else if(COLOR.b<.76){
        float stripe=1.-smoothstep(.036,.073+min(.2,fwidth(UV.x)),abs(UV.x-.48));
        pigment*=1.-.14*stripe;
        pigment*=.90+.13*smoothstep(.02,.71,UV.y);
        // 기준서 1. The same line as the grass and the stones on the bank.
        float lit_side;
        float line=ss_ribbon(p,UV.x,3.9*wash,lit_side);
        pigment=ss_hold(pigment,.55*line*ss_carry(length(VERTEX)));
    }else{
        pigment=lay3(vec3(.350,.150,.235),vec3(.645,.300,.300),vec3(.935,.605,.370),.27*COLOR.r+.63*UV.y+.17*key+.22*wash);
    }
    pigment*=.78+.22*smoothstep(.0,.47,height);
    vec4 veil=ss_veil(p,length(VERTEX));
    vec3 lit=mix(pigment,veil.rgb,veil.a);
    vec3 shade=mix(ss_shade(pigment,winter?.5:0.),veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
}
void light(){
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.33,.79,ATTENUATION);
}
