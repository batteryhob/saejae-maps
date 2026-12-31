shader_type spatial;
// SS_BACK: ink.gd가 거는 먹 사본. 뜻은 looks/light/wood.gdshader와 같다.
#ifdef SS_BACK
render_mode cull_disabled, depth_draw_never, specular_disabled, ambient_light_disabled, fog_disabled;
varying float load;
varying flat vec4 rooted; // 밑동의 자리와 심은 크기. 한 그루의 몸을 여기서 세운다
#else
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#endif
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool autumn=false;
uniform bool winter=false;
uniform bool spring=false;
varying vec3 p;
varying vec3 n;
varying vec3 direct;
varying float press;
float grain(vec2 a){return (texture(paper,a).r-.57)*4.1;}
#include "res://art/d/forest/silhouette.gdshaderinc"
#include "res://art/shared/shaders/rooting.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/sansu_bark.gdshaderinc"
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    root_rise=root_follow(VERTEX,NORMAL,COLOR.r,.216,MODEL_MATRIX);
    p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    // Lose the finest winter twigs gradually before the next tile ring.
    // Red encodes stem radius. Preserve all main forks and their axes.
    if(winter){
        float fine=(1.-smoothstep(.034,.083,COLOR.r))*max(0.,COLOR.r-.002)*.202;
        VERTEX-=NORMAL*fine*smoothstep(5.,17.,distance(p,MAIN_CAM_INV_VIEW_MATRIX[3].xyz));
    }
    n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
#ifdef SS_BACK
    // Red is the radius here, 1 for about 22 cm.
    vec3 seen=(VIEW_MATRIX*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    float metres=length(seen);
    rooted=vec4(MODEL_MATRIX[3].xyz,length(MODEL_MATRIX[1].xyz));
    load=ss_limb(metres,ss_span(.216*COLOR.r*rooted.w,metres,PROJECTION_MATRIX));
    POSITION=ss_swell(PROJECTION_MATRIX*vec4(seen,1.),mat3(VIEW_MATRIX)*n,1.6*load+1.,PROJECTION_MATRIX,VIEWPORT_SIZE);
    if(PROJECTION_MATRIX[3][3]!=0.)POSITION=vec4(2.,2.,2.,1.);
#endif
}
#include "res://art/d/view/clear.gdshaderinc"
void fragment(){
    float lift=0.;
    if(PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72)lift=body_cover(VERTEX,VIEW_MATRIX,true);
#ifdef SS_BACK
    if(lift<=.001){
        float metres=length(VERTEX);
        float ink=ss_meok_tree(SCREEN_UV,VIEWPORT_SIZE,-VERTEX.z,INV_VIEW_MATRIX[3].xyz,p,rooted,
            load*ss_touch(p,metres),.3+.01*metres,1.6,0.,PROJECTION_MATRIX);
        if(ink<.03)discard;
        ALBEDO=vec3(0.);
        EMISSION=ss_sumi(metres);
        direct=vec3(0.);
        press=0.;
        ALPHA=ink*ss_load(metres)*ss_near_gain(SS_TREE_INK,metres);
    }else{
#else
    if(lift>.001)discard;
#endif
    float d=length(VERTEX);
    vec3 nn=normalize(n);
    float key=dot(nn,SS_SUN);
    float trunk=smoothstep(.042,.32,COLOR.r);
    float scuff=clamp(grain(UV*vec2(1.,.284)+p.x*.016),-1.,1.);
    // Twigs are drawn in plum brown. Only a stem wide enough to show bark is white.
    vec3 stem=mix(vec3(.330,.245,.290)+.05*key,ss_bark(UV,trunk,.4*scuff,key,p.y,d,.5*scuff,3),.12+.88*trunk);
    stem=root_shade(stem,root_rise,.06*scuff);
    float cover=0.;
    if(winter){
        cover=smoothstep(.42,.60,nn.y+.17*scuff)*(.35+.65*trunk);
        stem=mix(stem,mix(vec3(.640,.820,.980),SS_SNOW,smoothstep(-.10,.55,key)),cover);
    }
    vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-p);
    press=clamp(scuff,-1.,1.);

    vec4 veil=ss_veil(p,d);
    vec3 lit=mix(stem,veil.rgb,veil.a);
    vec3 shade=mix(ss_shade(stem,max(cover,.45*trunk)),veil.rgb,veil.a);
#ifdef SS_BACK
    // Back faces are normally hidden by the trunk's depth. Blending
    // them on top would reveal bright patches from the far side.
    if(dot(nn,eye)<0.)discard;
    ALPHA=1.-.82*lift;
#endif
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
#ifdef SS_BACK
    }
#endif
}
void light(){
    float open=ATTENUATION+.2*press*(1.-abs(2.*ATTENUATION-1.));
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.28,.76,open);
}
