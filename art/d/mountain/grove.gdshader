shader_type spatial;
// SS_BACK: ink.gd가 거는 먹 사본. 뜻은 looks/light/leaves.gdshader와 같다.
#ifdef SS_BACK
render_mode cull_disabled, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
varying flat vec4 rooted; // 밑동의 자리와 심은 크기. 한 그루의 몸을 여기서 세운다
#else
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#endif
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform int family = 0;
uniform bool spring = false;
uniform bool summer = false;
uniform bool autumn = false;
uniform bool winter = false;
uniform float wind = 1.;
const int look_crown = 2;
#include "res://art/shared/season/crown.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/sansu_crown.gdshaderinc"
#include "res://art/d/forest/silhouette.gdshaderinc"
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    if(family==2)VERTEX.y+=.90*(1.-smoothstep(0.,2.4,VERTEX.y));
    local_p=VERTEX;
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    sc_volume=sc_envelope(VERTEX,MODEL_NORMAL_MATRIX,MODEL_MATRIX[3].xz,false);
    float rise=COLOR.b*(.021+.006*VERTEX.y);
    if(family==2 && COLOR.a<.5)rise=COLOR.b*COLOR.b*.194;
    VERTEX.xz+=(winter?.36:1.)*wind*rise*sw_turn(MODEL_MATRIX,sw_bough(world_p.xz,MODEL_MATRIX[3].xz,VERTEX.y,TIME));
#ifdef SS_BACK
    vec3 seen=(VIEW_MATRIX*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    rooted=vec4(MODEL_MATRIX[3].xyz,length(MODEL_MATRIX[1].xyz));
    POSITION=ss_swell(PROJECTION_MATRIX*vec4(seen,1.),mat3(VIEW_MATRIX)*sc_volume.xyz,ss_brush(length(seen)),PROJECTION_MATRIX,VIEWPORT_SIZE);
    if(PROJECTION_MATRIX[3][3]!=0.||distance(MODEL_MATRIX[3].xyz,INV_VIEW_MATRIX[3].xyz)>240.)POSITION=vec4(2.,2.,2.,1.);
#endif
}

#include "res://art/d/view/clear.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    // Willow keeps its hanging strokes, winter its bare forks. Zelkova and
    // hornbeam take the round and the rice dot of the shared vocabulary.
    bool tassel=family==2 && COLOR.a<.5;
    bool primary=tassel? COLOR.a>.29 : COLOR.a>.84;
    if(winter && !primary)discard;
    float dist=length(VERTEX);
#ifdef SS_BACK
    float size=rooted.w;
    float width=.85*ss_brush(dist)*ss_touch(world_p,dist)*min(1.,1.4*size);
    float ink=ss_meok_tree(SCREEN_UV,VIEWPORT_SIZE,-VERTEX.z,INV_VIEW_MATRIX[3].xyz,world_p,rooted,width,
        .3*size+.01*dist,4.*size,ss_span(.8*size,dist,PROJECTION_MATRIX),PROJECTION_MATRIX)*(1.-smoothstep(170.,235.,dist));
    if(ink<.04)discard;
    ALBEDO=ss_sumi(dist);
    ALPHA=ink*ss_load(dist)*ss_near_gain(SS_TREE_INK,dist);
#else
    bool dotted=!winter && family<2;
    vec2 uv_px=fwidth(UV);
    float t=UV.y;
    float blade=-1.;
    float twig=-1.;
    float tone=0.;
    float aa=.004;
    if(dotted){
        float pix=max(uv_px.x*2.,uv_px.y*2.);
        float heart;
        ss_dabs(vec2((UV.x-.5)*2.,t*2.),pix,family==0?3.1:3.5,COLOR.g,family==0?3:4,blade,tone,heart,twig);
        tone*=1.-.65*smoothstep(.03,.12,pix);
        aa=pix;
    }else{
        // A row of alternating strokes follows a crooked central stem.
        float grain=COLOR.g-.5;
        float turn=COLOR.g*6.283;
        float signed_side=(UV.x-.5)*2.-t*.047*sin(t*8.+turn);
        float side=sign(signed_side);
        float x=abs(signed_side);
        float rows=family==0?5.:(family==1?4.:(tassel?11.:6.));
        float spacing=.666/rows;
        float lift=(family==0?.146:(family==1?.126:(tassel?.126:.221)));
        float start=.063+.17*side*spacing;
        float u=t-start-lift*x;
        float row=clamp(floor(u/spacing+.5),0.,rows-1.);
        float centre=row*spacing;
        float seed=sin(row*3.81+turn+side*.819);
        float width=(.904+.079*seed)*(1.-.326*centre-.136*centre*centre);
        float reach=x/width;
        float local_y=u-centre-(.32*seed+.24*side)*reach*(1.-reach)*spacing;
        float fold=local_y/spacing;
        float broad=clamp(4.*reach*(1.-reach),0.,1.);
        float thickness=family==0?.465:(family==1?.512:(tassel?.330:.36));
        float edge=thickness*mix(broad,sqrt(broad),.41);
        blade=min(min(reach,1.-reach),edge-abs(fold))*spacing;
        float top=(t-.624)/.364;
        float tip=min(min(top,1.-top),.716*(4.*top*(1.-top))-x*(family==2?4.3:2.33))*.136;
        blade=max(blade,tip);
        float bark=(winter?.029:.021)*(1.-.713*t)-x;
        twig=bark*.46;
        if(winter){
            // The small winter fork stays attached to the parent bough.
            float y=t-.375;
            float fork=min(min(y,.48-y),.016-abs(signed_side-y*1.135));
            float off=min(min(y-.15,.37-y),.014-abs(signed_side+(y-.15)*1.83));
            twig=max(twig,max(fork,off)*.39);
            bool dried=family!=2 && grain>.446 && row<1.6;
            if(!dried)blade=-.2;
        }else{
            float tiny=smoothstep(.22,.74,uv_px.y/spacing);
            float bundle=spacing*(.72-abs(fold))*smoothstep(.029,.36,broad);
            float taper=min(min(t-.089,.75-t),(.79-.21*t-x)*.12);
            blade=mix(blade,max(blade,min(bundle,taper)),tiny*(tassel?.87:.65));
        }
        tone=.10*seed;
        aa=clamp(fwidth(max(blade,twig))*.7,.0002,.017);
    }
    float mask=max(blade,twig);
    ALPHA=smoothstep(-aa,aa,mask);
    ALPHA_SCISSOR_THRESHOLD=mix(.487,.30,smoothstep(9.,52.,dist));

    vec2 g=vec2(local_p.x-.41*local_p.z,local_p.y+.13*local_p.x+.116*local_p.z);
    float wash=dab(g*vec2(.073,.159));
    float v=ss_crown_light(normalize(sc_volume.xyz+vec3(.0001)),COLOR,wash)+.06*sc_volume.w+tone;
    // Three greens on the young side of the pine: leaf, jade leaf, yellow willow.
    vec3 deep=vec3(.070,.375,.285);
    vec3 body=vec3(.285,.670,.290);
    vec3 lightc=vec3(.640,.855,.280);
    vec3 shoot=vec3(.920,.960,.430);
    if(family==1){
        deep=vec3(.040,.340,.290);
        body=vec3(.190,.600,.315);
        lightc=vec3(.505,.800,.300);
        shoot=vec3(.840,.925,.410);
    }
    if(family==2){
        deep=vec3(.150,.460,.250);
        body=vec3(.450,.760,.250);
        lightc=vec3(.760,.900,.290);
        shoot=vec3(.960,.970,.470);
        v+=tassel?.12*t-.02:.05;
    }
    if(summer){
        // Zelkova in leaf, hornbeam in the cooler gullies, willow tips still yellow-green.
        deep*=vec3(.57,.76,1.);
        body*=vec3(.60,.84,1.02);
        lightc*=family==2?vec3(.88,.97,1.):vec3(.71,.91,1.);
        shoot*=vec3(.93,.98,1.);
    }
    if(autumn){
        deep=family==0?vec3(.560,.140,.090):vec3(.480,.270,.080);
        body=family==0?vec3(.880,.300,.120):vec3(.850,.530,.110);
        lightc=family==0?vec3(.985,.540,.200):vec3(.985,.740,.210);
        shoot=vec3(1.,.860,.420);
    }
    vec3 col=ss_ramp(deep,body,lightc,shoot,v,.03+.05*smoothstep(12.,60.,dist));
    if(twig>blade){
        col=mix(vec3(.190,.140,.180),vec3(.550,.400,.275),smoothstep(.35,.62,v));
        if(winter)col=mix(vec3(.190,.200,.290),vec3(.540,.510,.510),smoothstep(.42,.80,v));
    }else if(winter){
        col=mix(vec3(.560,.290,.140),vec3(.910,.580,.270),smoothstep(.35,.62,v));
    }

    vec4 veil=ss_veil(world_p,dist);
    vec3 lit=mix(col,veil.rgb,veil.a);
    vec3 shade=mix(ss_shade(col,0.),veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
#endif
}
#ifndef SS_BACK
void light(){
    DIFFUSE_LIGHT+=direct*.195*band(ATTENUATION,.48,.28);
}
#endif
