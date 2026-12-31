// 4스테이지의 탄 나무. 산 나무의 줄기(looks/light/wood.gdshader, d/mountain/weathered.gdshader)와 같은 그물, 같은 뿌리
// 맞춤, 같은 먹 사본, 같은 비침을 쓰고 물감만 숯이다. 새까만 덩어리로 두지 않는다. 껍질의 결은 짙고 옅은 숯으로 남기고,
// 껍질이 터진 자리로는 붉은 속살이, 위를 향한 면에는 흰 재가 앉아 해 질 녘 볕을 받는다.
shader_type spatial;
#ifdef SS_BACK
render_mode cull_disabled, depth_draw_never, specular_disabled, ambient_light_disabled, fog_disabled;
varying float load;
varying flat vec4 rooted; // 밑동의 자리와 심은 크기. 한 그루의 몸을 여기서 세운다
#else
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#endif
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform float waist=.78;      // 뿌리 맞춤을 받지 않는 굵은 몸통. 나무의 갈래마다 다르다
uniform bool snapped=false;   // 부러진 줄기와 통나무. COLOR.a가 1인 데가 속살이다
#include "res://art/d/forest/silhouette.gdshaderinc"
#include "res://art/shared/season/dusk/light.gdshaderinc"
#include "res://art/shared/season/dusk/coals.gdshaderinc"
#include "res://art/shared/season/sansu_bark.gdshaderinc"
varying float press;
void vertex(){
    if(!snapped)tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    if(INSTANCE_CUSTOM.b>.5 && VERTEX.y<.43 && COLOR.g<waist){
        VERTEX.xz*=1.-INSTANCE_CUSTOM.r*(1.-smoothstep(.15,.43,VERTEX.y));
        VERTEX.y-=INSTANCE_CUSTOM.g*(1.-smoothstep(-.19,.175,VERTEX.y));
    }
    local_p=VERTEX;
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
#ifdef SS_BACK
    vec3 seen=(VIEW_MATRIX*vec4(world_p,1.)).xyz;
    float metres=length(seen);
    rooted=vec4(MODEL_MATRIX[3].xyz,length(MODEL_MATRIX[1].xyz));
    load=ss_limb(metres,ss_span(.30*COLOR.g*rooted.w,metres,PROJECTION_MATRIX));
    POSITION=ss_swell(PROJECTION_MATRIX*vec4(seen,1.),mat3(VIEW_MATRIX)*world_n,1.6*load+1.,PROJECTION_MATRIX,VIEWPORT_SIZE);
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
        float ink=ss_meok_tree(SCREEN_UV,VIEWPORT_SIZE,-VERTEX.z,INV_VIEW_MATRIX[3].xyz,world_p,rooted,
            load*ss_touch(world_p,metres),.3+.01*metres,1.6,0.,PROJECTION_MATRIX);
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
    vec3 n=normalize(world_n);
    float d=length(VERTEX);
    float grain=dab(world_p.xy*vec2(.15,.117)+world_p.z*.085);
    float vein=dab(UV*vec2(2.,.204)+.014*grain);
    float lobe=(COLOR.b-.52)*3.2;
    float age=smoothstep(.12,.76,COLOR.g);
    float key=dot(n,SS_SUN);
    vec3 bark=ss_bark(UV,age,lobe,key,local_p.y,d,.7*grain+.4*vein,2);
    float tone=dot(bark,DUSK_LUM);
    vec3 wood=dusk_coal(tone+.06*vein);
    // 껍질이 터져 드러난 속살. 굵은 줄기에서만, 결을 따라 길게 갈라진다.
    float split=smoothstep(.20,.62,vein+.45*grain-.10*lobe)*smoothstep(.22,.62,age);
    split=mix(split,1.,snapped?smoothstep(.35,.65,COLOR.a):0.);
    vec3 flesh=mix(vec3(.330,.150,.105),vec3(.720,.430,.235),smoothstep(.20,.74,tone+.16*grain));
    wood=mix(wood,flesh,.62*split);
    // 재. 위를 향한 면과 뿌리목에 앉는다.
    float ash=band(n.y+.24*grain+.13*vein,.46,.15);
    ash=max(ash,.55*(1.-smoothstep(.02,.55,local_p.y+.16*grain))*smoothstep(-.35,.45,vein));
    wood=mix(wood,mix(vec3(.500,.455,.450),vec3(.780,.735,.690),smoothstep(-.3,.6,key+.3*grain)),.58*ash);
    vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-world_p);
    press=vein;

    vec3 lens=INV_VIEW_MATRIX[3].xyz;
    float face=dot(n,DUSK_SUN);
    float edge=1.-smoothstep(.08,.48,abs(dot(n,eye)));
    vec3 shade=ss_shade(wood,0.);
#ifdef SS_BACK
    if(dot(n,eye)<0.)discard;
    ALPHA=1.-.82*lift;
#endif
    ALBEDO=vec3(1.);
    EMISSION=dusk_base(shade,0.,face,edge,world_p,lens);
    direct=dusk_ray(wood,shade,0.,face,edge,world_p,lens);
    // 밑동의 껍질이 갈라진 틈에만 불이 남았다. 줄기를 타고 오르지 않는다(coals.gd).
    float live=local_p.y<2.2?dusk_hearth(world_p):0.;
    if(live>.01){
        float knot=clamp((textureLod(paper,UV*vec2(.31,.17)+vec2(.021,.017)*world_p.xz,3.).r-.57)*7.,-1.,1.);
        float bit=.62*vein+.62*dab(UV*vec2(3.,1.1)+vec2(.61,.07));
        float hot=dusk_live(live*(1.-smoothstep(.10,1.30,local_p.y-.45*knot)),knot,bit,dusk_breath(world_p,knot,TIME));
        vec4 air=dusk_veil(world_p,d,lens);
        float take=smoothstep(.08,.26,hot);
        EMISSION=mix(EMISSION,mix(dusk_fire(hot),air.rgb,air.a),take);
        direct*=1.-take;
    }
#ifdef SS_BACK
    }
#endif
}
void light(){
    float open=ATTENUATION+.2*press*(1.-abs(2.*ATTENUATION-1.));
    DIFFUSE_LIGHT+=direct*.195*band(open,.50,.23);
}
