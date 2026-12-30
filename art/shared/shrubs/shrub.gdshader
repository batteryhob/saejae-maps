shader_type spatial;
// 관목 한 포기를 한 장의 그물로 칠한다. 줄기, 잎, 꽃, 열매, 눈은 COLOR.a의 부위로 갈린다.
// 그물의 약속은 tools/woodland/shrubs/forms.gd, 색과 몫은 looks.json에 있다.
// 거리마다 다른 그물(tier)을 미리 다 세워 두고, 설 것만 여기서 고른다. 걸어도 CPU가 다시 짓는 것이 없다.
// SS_BACK: ink.gd가 거는 먹 사본. 같은 낱장을 조금 크게, 한 뼘 뒤에 찍는다. 덩이의 뒤가 빈 가장자리에만 선이 남는다.
#ifdef SS_BACK
render_mode cull_disabled, unshaded, shadows_disabled, fog_disabled;
#else
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#endif
#include "res://art/shared/shaders/paint.gdshaderinc"
#include "res://art/shared/season/crown.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/d/view/clear.gdshaderinc"

const int WOOD = 0;
const int LEAF = 1;
const int BLOOM = 2;
const int FRUIT = 3;
const int SNOW = 4;
const int DRY = 5;
const int BODY = 6; // 잎 무리의 몸. 그물에는 LEAF로 적혀 있고 CUSTOM0.w가 -2나 -3이다
// 거리마다 남는 낱장의 몫과 남은 낱장이 자라는 배수. forms.gd의 KEEP, GROW와 같다.
const vec3 KEEP = vec3(1.,.42,.13);
const vec3 GROW = vec3(1.,1.5,2.6);

uniform vec3 dye[24];                 // 부위마다 그늘, 바탕, 볕, 끝의 네 단
uniform vec4 share = vec4(1.);        // 잎, 꽃, 열매, 눈이 남는 몫
uniform float withered = 1.;          // 말라붙은 잎의 몫
uniform float leaf_size = 1.;         // 갓 돋은 잎은 1보다 작다
uniform float uneven = 0.;            // 1이면 잎이 많은 포기와 거의 없는 포기가 섞인다
uniform float wind = 1.;
uniform vec3 reach = vec3(16.,38.,132.); // 가까이, 중경, 원경이 끝나는 거리(m)

varying flat int part;
varying float own;                    // 낱장마다의 제 색
varying float open_;                  // 1 겉, 0 속과 밑

vec3 four(vec3 a_,vec3 b_,vec3 c_,vec3 d_,float v_,float soft_){
    vec3 m_=mix(a_,b_,smoothstep(.29-soft_,.34+soft_,v_));
    m_=mix(m_,c_,smoothstep(.55-soft_,.60+soft_,v_));
    return mix(m_,d_,smoothstep(.79-soft_,.85+soft_,v_));
}

// 잎 뭉치의 속에 보이는 그늘진 잎. 다섯 cm 칸마다 한 장씩 제멋대로 눕는다. 0은 잎과 잎 사이다.
float inner_leaf(vec2 p_){
    p_/=.052;
    p_.x+=.5*mod(floor(p_.y),2.);
    vec2 cell_=floor(p_);
    float seed_=fract(sin(dot(cell_,vec2(127.1,311.7)))*43758.5453);
    float a_=6.2831853*seed_;
    vec2 f_=mat2(vec2(cos(a_),sin(a_)),vec2(-sin(a_),cos(a_)))*(p_-cell_-.5);
    return (1.-smoothstep(.40,.46,length(f_*vec2(1.,1.75))))*mix(.35,1.,fract(seed_*7.7));
}

void vertex(){
    vec3 root=MODEL_MATRIX[3].xyz;
    float size=length(MODEL_MATRIX[1].xyz);
    // 그림자 장에서도 화면의 눈으로 잰다. 몸과 그림자가 같은 그물을 쓴다.
    float away=distance(root,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
    int rung=int(INSTANCE_CUSTOM.b); // tier. 이 낱말에 등호를 붙이면 monsoon/wet.gd가 먼 산으로 알고 칠한다
    float laid=share.w*fract(INSTANCE_CUSTOM.b)/.9; // 이 그루의 자리에 쌓인 눈
    bool here=away<reach[rung]&&(rung==0||away>=reach[rung-1]);

    part=int(COLOR.a*8.+.5);
    own=COLOR.g;
    open_=COLOR.r;
    float id=CUSTOM0.w;
    vec3 limb=VERTEX-CUSTOM0.xyz;
    float k=1.;
    // 다음 거리의 그물로 넘어가기 전에 솎일 낱장은 오므라들고 남을 낱장은 그만큼 자란다.
    bool body=id<-1.5; // 잎 무리의 몸. 가까이서는 없고 중경으로 넘어가며 부푼다
    if(body){
        part=BODY;
        k=id<-2.5?1.:(rung==0?smoothstep(.55,.98,away/reach.x):1.)*smoothstep(.45,1.,share.x)*leaf_size;
    }else if(rung<2&&id>=0.){
        float turn=smoothstep(.58*reach[rung],.97*reach[rung],away);
        k=id<KEEP[rung+1]?(part==WOOD?1.:mix(1.,GROW[rung+1]/GROW[rung],turn)):1.-turn;
    }
    if(rung==2)k*=1.-smoothstep(.86,.99,away/reach.z);
    if(part==WOOD){
        // 가는 가지도 붓 한 올보다 가늘어지지 않는다.
        float half_px=565.*length(limb)*size/max(away,.5);
        limb*=max(1.,(rung==0?.54:.52)/max(half_px,.001));
    }else{
        float leafy=share.x*mix(1.,1.9*smoothstep(.35,.95,fract(INSTANCE_CUSTOM.a*7.13)),uneven);
        float some=part==LEAF||part==BODY?leafy:(part==BLOOM?share.y:(part==FRUIT?share.z:(part==SNOW?laid:withered)));
        k*=own<=some*1.004?1.:0.;
        if(part==LEAF)k*=leaf_size;
        if(part==SNOW)k*=mix(.62,1.,some);
    }
    vec3 at=mat3(MODEL_MATRIX)*(CUSTOM0.xyz+limb*k);
    // 포기는 비탈을 따라 앉는다. 밑동과 늘어진 가지는 땅을 따르고 높은 가지는 곧게 선다.
    at.y+=dot(INSTANCE_CUSTOM.rg,at.xz)*mix(1.,.30,smoothstep(.10,1.30,VERTEX.y));
    vec3 there=root+at;
    float phase=TIME*1.52+there.x*.78+there.z*.41;
    float wave=sin(phase+.54*sin(TIME*1.84+there.z*.55))+.46*sin(phase*1.9-there.y*1.8);
    at.xz+=wind*.052*size*COLOR.b*vec2(wave,.35*sin(phase+.33));
    // 걷는 이가 헤치고 지나면 가지가 옆으로 비킨다.
    vec2 gap=there.xz-actor_base.xz;
    float beside=length(gap);
    if(actor_base.y<9000.&&beside<1.1){
        float press=(1.-smoothstep(.12,1.05,beside))*(1.-smoothstep(1.2,2.0,abs(there.y-actor_base.y-.8)));
        at.xz+=gap/max(beside,.05)*(.44*press*smoothstep(.02,.50,at.y));
        at.y-=.16*press*smoothstep(.2,.9,at.y);
    }
    if(!here||k<.004&&part!=WOOD)at=mat3(MODEL_MATRIX)*CUSTOM0.xyz*(here?1.:0.);
    local_p=CUSTOM0.xyz;
    world_p=root+at;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    sc_volume=vec4(world_n,INSTANCE_CUSTOM.a);
    VERTEX=at*mat3(MODEL_MATRIX)/(size*size);
#ifdef SS_BACK
    vec3 seen=(VIEW_MATRIX*vec4(world_p,1.)).xyz;
    float metres=length(seen);
    // 볕 드는 쪽은 붓을 들고 그늘진 쪽은 누른다. 가는 가지는 제 굵기를 넘지 않는다.
    float line=mix(.86,.62,smoothstep(5.,14.,metres))*ss_brush(metres)*ss_touch(world_p,metres)*mix(1.12,.30,smoothstep(-.10,.62,dot(world_n,SS_SUN)));
    if(part==WOOD)line=min(.8*line,max(0.,.42*ss_span(length(limb)*size,metres,PROJECTION_MATRIX)-.18));
    if(part==BLOOM||part==FRUIT||part==DRY)line*=.45;
    line*=1.-smoothstep(22.,37.,metres); // 원경의 그물에는 먹이 없다. 그 앞에서 다 거둔다
    // 멀수록 더 뒤에 찍어 덩이 안쪽의 틈에는 먹이 들지 않고 포기의 둘레에만 남는다.
    float back=mix(.13,.62,smoothstep(6.,20.,metres));
    vec3 behind=seen+seen/max(metres,.01)*(part==WOOD?mix(.05,.40,smoothstep(6.,20.,metres)):back);
    POSITION=ss_swell(PROJECTION_MATRIX*vec4(behind,1.),mat3(VIEW_MATRIX)*(mat3(MODEL_MATRIX)*limb),line,PROJECTION_MATRIX,VIEWPORT_SIZE);
    if(PROJECTION_MATRIX[3][3]!=0.||!here||away>reach.y||part==BODY)POSITION=vec4(2.,2.,2.,1.); // 몸에는 선을 두르지 않는다
#endif
}

void fragment(){
    if(PROJECTION_MATRIX[3][3]==0.&&-VERTEX.z<7.72&&body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    float d=length(VERTEX);
    int tint=(part==BODY?LEAF:part)*4;
    vec3 low=dye[tint];
#ifdef SS_BACK
    // 제 색을 갈아 넣은 먹이다. 눈에는 푸른 먹이 옅게 선다.
    ALBEDO=part==SNOW?vec3(.46,.61,.76):mix(low*.62,ss_sumi(d),.55);
#else
    vec3 n=normalize(sc_volume.xyz+vec3(.0001));
    float key=dot(n,SS_SUN);
    float wash=dab(vec2(local_p.x-.41*local_p.z,local_p.y+.23*local_p.x)*vec2(.23,.31)+.37*sc_volume.w);
    float close=1.-smoothstep(7.,24.,d);
    // 낱장이 접힌 면. 가까이서만 읽힌다.
    vec3 facet=normalize(cross(dFdx(world_p),dFdy(world_p))+vec3(.000001));
    facet*=dot(facet,INV_VIEW_MATRIX[3].xyz-world_p)<0.?-1.:1.;
    float fold=dot(facet,SS_SUN);
    // 멀어지면 낱잎의 제 색을 거두고 덩이의 볕과 그늘만 남긴다.
    float mass=smoothstep(8.,24.,d);
    float soft=.025+.06*smoothstep(10.,45.,d);
    float v=.50+.29*key+mix(.35,.27,mass)*(open_-.5)+mix(.14,.05,mass)*(own-.5)+.07*wash+.03*mass;
    float snow=0.;
    float petal=0.;
    if(part==WOOD)v=.44+.34*key+.24*(open_-.5)+.13*wash;
    else if(part==LEAF||part==DRY)v+=close*.10*fold;
    else if(part==BODY){
        // 몸의 겉은 매끈한 알이 아니라 잎을 찍은 붓점이다. 밝은 점과 어두운 점을 엇갈려 얹는다.
        vec2 page=ss_side(world_p,step(abs(n.z),abs(n.x)));
        v-=.07;
        v+=.19*max(ss_dots(page,d,.17),ss_dots(page+vec2(.41,.77),d,.21))-.20*ss_dots(page*vec2(-1.,1.)+vec2(3.7,1.3),d,.20);
        float near=1.-smoothstep(5.5,10.,d);
        if(near>0.){
            float leaf=inner_leaf(page);
            // 둥근 둘레는 잎 모양으로 떼어 낸다
            if(leaf<.05&&abs(dot(n,normalize(INV_VIEW_MATRIX[3].xyz-world_p)))<.62*near)discard;
            v+=near*(.27*leaf-.08);
        }
    }
    else if(part==BLOOM){v=.60+.18*key+.20*(open_-.5)+.16*(own-.5)+close*.08*fold;petal=.8;}
    else if(part==FRUIT)v=.50+.38*key+.10*(own-.5);
    else {v=.50+.46*key+.05*wash;snow=1.;}
    vec3 col=four(low,dye[tint+1],dye[tint+2],dye[tint+3],v,soft);
    // 포기마다 조금씩 다른 물감
    col*=mix(vec3(1.),vec3(1.05,.975,.93),.7*(sc_volume.w-.5)*(1.-snow));

    // 낱장의 둘레와 맥. 화면에서 붓이 들어갈 만큼 클 때만 긋는다.
    float edge_px=max(fwidth(UV.x),.00001);
    float room=smoothstep(2.6,6.5,1./edge_px)*step(UV.x,.999)*close;
    if(part==LEAF||part==DRY){
        float rim=ss_nibline(UV.x/edge_px,.9,ss_press(.5*wash+.9*(own-.5),key));
        col=ss_hold(col,.50*rim*room);
        float rib=1.-smoothstep(.4,1.2,abs(UV.y)/max(fwidth(UV.y),.00001));
        col=mix(col,four(low,dye[tint+1],dye[tint+2],dye[tint+3],v-.24,soft),.55*rib*smoothstep(4.,9.,1./edge_px)*close);
    }else if(part==BLOOM){
        // 우묵한 가운데와 갈래 사이
        float heart=smoothstep(.60,.86,UV.x)*close;
        col=mix(col,dye[BLOOM*4]*vec3(1.,.96,.80),.75*heart);
        col=ss_hold(col,.40*ss_nibline(UV.x/edge_px,.8,ss_press(wash,key))*room);
    }else if(part==FRUIT){
        float shine=smoothstep(.93,.97,dot(n,normalize(SS_SUN+normalize(INV_VIEW_MATRIX[3].xyz-world_p))));
        col=mix(col,vec3(1.,.985,.94),.75*shine*close);
    }

    vec4 veil=ss_veil(world_p,d);
    vec3 dusk=mix(ss_shade(col,snow),col*vec3(.800,.665,.860)+vec3(.012,.012,.030),petal);
    vec3 lit=mix(col,veil.rgb,veil.a);
    vec3 shade=mix(dusk,veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
#endif
}
#ifndef SS_BACK
void light(){
    DIFFUSE_LIGHT+=direct*.195*band(ATTENUATION,.48,.27);
}
#endif
