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
    VERTEX*=near_scale(MODEL_MATRIX[3].xz,INSTANCE_CUSTOM.rg);
}
vec3 lay(vec3 a,vec3 b,vec3 c,float value){
    return mix(mix(a,b,smoothstep(.30,.39,value)),c,smoothstep(.697,.756,value))/255.;
}
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    vec3 p=world_p;
    float value=COLOR.r;
    float wash=texture(paper,vec2(p.x+.43*p.z+.15*p.y,p.y*.41+p.z*.12)*.77).r-.57;
    float key=dot(world_n, vec3(-.386,.734,.559));
    float l=.11+.29*height+.35*value+.14*key+.38*wash+.09*COLOR.g;
    vec3 pigment=lay(vec3(16,87,82),vec3(43,156,88),vec3(151,213,65),l);
    if(autumn){
        pigment=lay(vec3(75,97,62),vec3(146,158,63),vec3(226,199,83),l);
    }
    if(winter){
        pigment=lay(vec3(78,93,126),vec3(156,152,138),vec3(239,221,179),l);
        pigment=mix(pigment,vec3(.82,.92,1.),smoothstep(.48,.65,world_n.y+.38*wash)*.83);
    }
    if(COLOR.b<.23){
        float ring=1.-smoothstep(.044,.075+min(.19,fwidth(UV.y)),abs(fract(UV.y+.5)-.5));
        pigment=mix(pigment,vec3(.93,.88,.46),.22+.41*ring);
    }else if(COLOR.b<.76){
        float stripe=1.-smoothstep(.036,.073+min(.2,fwidth(UV.x)),abs(UV.x-.48));
        pigment+=vec3(.152,.128,.047)*stripe;
        pigment*=.90+.13*smoothstep(.02,.71,UV.y);
    }else{
        // Muted purple-brown panicles, distinct from pale Miscanthus plumes.
        pigment=lay(vec3(81,43,75),vec3(141,72,89),vec3(211,134,86),.27*COLOR.r+.63*UV.y+.17*key+.22*wash);
    }
    pigment*=.71+.29*smoothstep(.0,.47,height);
    vec3 shade=pigment*vec3(.65,.76,.87)+vec3(.01,.025,.077);
    float haze=.15*smoothstep(12.,60.,length(VERTEX));
    EMISSION=mix(shade, vec3(.29,.55,.83), haze);
    ALBEDO=vec3(1.);
    direct=max(vec3(.0),pigment-shade)*(1.-haze);
}
void light(){
    DIFFUSE_LIGHT+=direct*.181*smoothstep(.33,.79,ATTENUATION);
}
