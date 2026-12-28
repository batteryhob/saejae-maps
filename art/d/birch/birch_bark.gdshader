shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool autumn=false;
uniform bool winter=false;
uniform bool spring=false;
varying vec3 p;
varying vec3 n;
varying vec3 direct;
float grain(vec2 a){return (texture(paper,a).r-.57)*4.1;}
#include "res://art/d/forest/silhouette.gdshaderinc"
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    // Lose the finest winter twigs gradually before the next tile ring.
    // Red encodes stem radius. Preserve all main forks and their axes.
    if(winter){
        float fine=(1.-smoothstep(.034,.083,COLOR.r))*max(0.,COLOR.r-.002)*.202;
        VERTEX-=NORMAL*fine*smoothstep(5.,17.,distance(p,MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
    }
    n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
#include "res://art/d/view/clear.gdshaderinc"
const int look_bark = 2;
#include "res://art/shared/season/bark.gdshaderinc"
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    float d=length(VERTEX);
    float key=dot(n,vec3(-.386,.734,.559));
    float trunk=smoothstep(.042,.32,COLOR.r);
    float scuff=grain(UV*vec2(.57,.284)+p.x*.016);
    float curl=grain(UV*vec2(1.04,1.56)+vec2(.02*scuff,.027*scuff));
    float chips=grain(UV*vec2(1.083,3.98)+vec2(.03*curl,.035*scuff));
    float ink=.185*scuff+.108*curl+.066*chips;
    float tone=.53+.43*key+ink;
    vec3 cool=vec3(.211,.209,.242);
    vec3 brown=vec3(.441,.36,.311);
    vec3 light_bark=vec3(.689,.624,.502);
    vec3 bark=mix(mix(cool,brown,smoothstep(.36,.436,tone)),light_bark,smoothstep(.666,.733,tone));
    float patch=trunk*smoothstep(.14,.29,curl+.31*scuff);
    bark=mix(bark,vec3(.74,.702,.608),patch*.48);
    bark-=vec3(.139,.102,.069)*smoothstep(.66,.734,-chips+curl*.45)*trunk;
    bark+=vec3(.24,.23,.21)*smoothstep(.7,.82,chips+.076*scuff)*trunk;
    bark=mix(vec3(.249,.203,.189)+.032*scuff,bark,.16+.84*trunk);
    if(winter){
        float snow=smoothstep(.43,.58,n.y+ink+.054*chips);
        bark=mix(bark,mix(vec3(.48,.65,.83),vec3(.969,.972,1.),smoothstep(.07,.67,key)),snow);
    }
    if(autumn)bark+=vec3(.041,.011,.0)*trunk;
    if(spring)bark+=vec3(.008,.028,.022)*trunk;
    if(look_bark>0)bark=bark_marks(bark,UV,MODEL_MATRIX[3].xyz,key,scuff,length(VERTEX));
    vec3 shade=bark*vec3(.67,.756,.902)+vec3(.023,.026,.055);
    float haze=.16*smoothstep(10.,46.,d)+.30*smoothstep(51.,151.,d)+.39*smoothstep(135.,360.,d);
    ALBEDO=vec3(1.);
    EMISSION=mix(shade,vec3(.318,.596,.823),haze);
    direct=max(vec3(0.),bark-shade)*(1.-haze);
    EMISSION=air_wash(EMISSION,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
void light(){
    DIFFUSE_LIGHT+=direct*.176*smoothstep(.28,.76,ATTENUATION);
}
