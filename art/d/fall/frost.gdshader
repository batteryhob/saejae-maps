shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D paper:filter_linear_mipmap,repeat_enable;
uniform int kind=0;
uniform bool winter=true;
#include "res://art/d/fall/sight.gdshaderinc"
varying vec3 world;
void vertex(){world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
    vec3 n=normalize(cross(dFdx(world),dFdy(world)));
    float light=dot(n,normalize(vec3(-.72,.80,.62)));
    vec2 st=vec2(dot(world.xz,vec2(.94174191,-.336336397)),world.y);
    float brush=clamp(4.1*(texture(paper,st*vec2(.68,.21)).r-.57),-1.,1.);
    float dry=clamp(4.1*(texture(paper,st*1.05).r-.57),-1.,1.);
    if(yeoul_visible(CAMERA_POSITION_WORLD,world)<.4+.22*dry)discard;
    vec3 shade=vec3(.113,.292,.53);
    vec3 blue=vec3(.228,.546,.789);
    vec3 ice=vec3(.551,.841,.982);
    vec3 snow=vec3(.958,.986,1.);
    float key=light+.14*brush+.079*dry+.152;
    float level=UV.y;
    bool ledge=UV2.y<0.;
    vec3 col=mix(shade,blue,smoothstep(-.31,-.207,key));
    col=mix(col,ice,smoothstep(.096,.153,key));
    col=mix(col,snow,smoothstep(.574,.626,key));
    if(ledge){
        float cap=1.-smoothstep(.623,.706,level+.105*brush+.022*dry);
        col=mix(col,mix(vec3(.661,.813,.989),snow,smoothstep(-.19,.22,key)),cap);
    }else{
        float split=abs(fract(UV.x*3.+.183*UV2.x)-.56);
        float edge=(1.-smoothstep(.03,.122,split))*(.8+.2*brush);
        col=mix(col,snow,edge*smoothstep(-.64,-.28,key));
        col=mix(col,ice,.76*smoothstep(.33,.86,level+.19*brush));
        col=mix(col,snow,.52*smoothstep(.73,.88,level+.14*dry));
        col=mix(col,snow,1.-smoothstep(.03,.078,level+.034*dry));
    }
    col+=.034*brush+.02*dry;
    float haze=.231*smoothstep(29.,101.,length(VERTEX))+.33*smoothstep(98.,185.,length(VERTEX));
    ALBEDO=mix(col,vec3(.534,.777,.932),haze);
}
