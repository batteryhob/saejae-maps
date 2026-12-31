shader_type spatial;
// SS_BACK: ink.gd가 거는 먹 사본. 뜻은 looks/light/wood.gdshader와 같다.
#ifdef SS_BACK
render_mode cull_disabled, depth_draw_never, specular_disabled, ambient_light_disabled, fog_disabled;
varying float load;
varying flat vec4 rooted; // 밑동의 자리와 심은 크기. 한 그루의 몸을 여기서 세운다
#else
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#endif
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform bool spring=false;
uniform bool autumn=false;
uniform bool winter=false;
#include "res://art/d/forest/silhouette.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/sansu_bark.gdshaderinc"
varying float press;
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    // Only surveyed tree instances pack a terrain fit. Green stores
    // radius. Ignore the thick trunk, then taper the bend into the foot.
    if(INSTANCE_CUSTOM.b>.5 && VERTEX.y<.43 && COLOR.g<.86){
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
    float lobe=(COLOR.b-.50)*2.12;
    float age=smoothstep(.094,.66,COLOR.g);
    float key=dot(n,SS_SUN);
    // Zelkova, hornbeam and willow share the long dry furrows.
    vec3 wood=ss_bark(UV,age,lobe,key,local_p.y,d,.7*grain+.4*vein,2);
    if(COLOR.r>.31)wood*=vec3(1.04,.97,.90);
    float moss=(1.-smoothstep(.0,1.35,local_p.y+.19*grain+.24*vein))*band(.6*n.z+.5*n.x+.54*vein,-.17,.09);
    vec3 green=mix(vec3(.070,.300,.205),vec3(.440,.690,.220),band(key,.08,.10));
    float laid=.64;
    float rime=0.;
    if(winter){
        // 한겨울(M–O)의 이끼는 서리가 덮어 청회색이고 밑의 수피가 덜 비친다. 눈이 녹는 A–C는 vale의 B가 1을 넘지 않아 그대로다.
        rime=clamp(textureLod(vale,(world_p.xz-vale_bounds.xy)/vale_bounds.zw,0.).b-1.,0.,1.);
        green=mix(green,mix(vec3(.270,.400,.570),vec3(.520,.650,.800),band(key,.08,.10)),rime);
        laid=mix(laid,.90,rime);
    }
    wood=mix(wood,green,moss*laid);
    float cover=0.;
    if(winter){
        // 서리는 이끼와 수피의 누른 빛을 함께 거둔다. 누른 수피가 남으면 둘레의 푸른 먹과 섞여 초록으로 기운다. 농담은 그대로다.
        wood=mix(wood,dot(wood,vec3(.30,.55,.15))*vec3(.900,.985,1.115),.85*rime);
        cover=max(band(n.y+.18*grain+.10*vein+.069*lobe,.40,.09),1.-smoothstep(.06,.274,local_p.y+.092*grain));
        wood=mix(wood,mix(vec3(.640,.820,.980),SS_SNOW,smoothstep(-.15,.45,key+.12*grain)),cover);
    }
    vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-world_p);
    press=vein;

    vec4 veil=ss_veil(world_p,d);
    vec3 lit=mix(wood,veil.rgb,veil.a);
    vec3 shade=mix(ss_shade(wood,cover),veil.rgb,veil.a);
#ifdef SS_BACK
    // Back faces are normally hidden by the trunk's depth. Blending
    // them on top would reveal bright patches from the far side.
    if(dot(n,eye)<0.)discard;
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
    DIFFUSE_LIGHT+=direct*.195*band(open,.50,.25);
}
