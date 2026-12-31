// 4스테이지의 공중에 떠도는 것. J는 단풍잎, K는 잎과 재가 섞이고, L은 재다. 불티는 띄우지 않는다. 비탈의 먹획에 붙은 주홍이다(cinnabar.gdshaderinc).
// 조각마다 자리가 세상에 붙어 있다. 눈을 두른 상자를 벗어난 조각만 반대편에서 다시 들어오므로, 카메라를 돌리거나
// 걸어도 화면에 붙어 따라오지 않는다. 시야를 가리지 않게 눈앞에서는 접고 상자의 끝에서는 줄인다.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, shadows_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/shared/season/dusk/light.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"
varying flat vec3 pigment;
varying flat float inked; // 잎에 먹선이 설 자리. 재는 0보다 작다
varying vec3 quill;       // 잎의 x 가장자리, y 잎맥, z 물감의 번짐
const vec3 ROOM=vec3(30.,11.,30.);
const vec3 BESIDE=vec3(22.,9.,22.);  // 단풍잎의 상자. 꼴과 뒤집힘이 읽히는 거리까지만 난다
uniform vec4 roofs[4];               // 기도굴의 가운데와 반지름. 잎은 굴 안으로 들지 않는다

void vertex(){
    float kind=floor(INSTANCE_CUSTOM.a);  // 0 잎, 1 재
    float own=fract(INSTANCE_CUSTOM.a);
    vec3 seed=INSTANCE_CUSTOM.rgb;
    vec3 lens=MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
    vec3 v=VERTEX;
    if(kind<.5){
        vec4 dice=fract(own*vec4(7.31,13.77,23.13,41.17)+seed.y); // 곁의 잎끼리 빛깔과 몸짓이 같아지지 않게 자리와 따로 뽑는다
        float page=abs(PROJECTION_MATRIX[1][1]); // Compatibility에서는 위아래가 뒤집혀 음수다
        // 고른 골바람이 늘 실어 간다. 잎마다 실리는 정도만 다르다.
        vec3 at=seed*BESIDE;
        at.xz+=SW_WAY*2.1*TIME*mix(.82,1.18,dice.x);
        at.y-=mix(.36,.62,dice.y)*TIME;
        float swing=(2.+1.4*dice.z)*TIME+TAU*dice.y;
        at.xz+=.26*sin(swing)*vec2(cos(TAU*dice.x),sin(TAU*dice.x));
        at.y+=.08*cos(2.*swing);
        vec3 off=mod(at-lens,BESIDE)-.5*BESIDE;
        vec3 rim=abs(off)/(.5*BESIDE);
        // 억새를 눕히며 건너오는 바람머리에 잎도 실린다. 앞으로 달리며 1 m쯤 확 들렸다가 천천히 내려앉는다.
        // 자리는 세상의 것이라, 상자의 건너편으로 돌아온 잎도 그 자리의 바람을 이어 탄다.
        vec2 spot=lens.xz+off.xz;
        float gust=sw_gust(spot,TIME);
        off.xz+=SW_WAY*.85*sw_carry(spot,TIME);
        off.y+=1.30*gust-.55;
        float d=length(off);
        // 바람머리에 무리 지어 몰려가고 그 사이는 빈다. 불이 지나간 비탈로 올라갈수록 드물어진다(K).
        float share=.30+.62*gust;
        share*=mix(1.,.40,smoothstep(5.,11.,d)); // 곁을 지나는 잎이 주인공이고 먼 데는 몇 점만 남긴다
        share*=1.-smoothstep(-.65,.75,mix(blaze.z,blaze.w,smoothstep(blaze.x,blaze.y,lens.y+off.y)));
        float shown=smoothstep(1.4,3.4,d)*(1.-smoothstep(.78,1.,max(rim.x,max(rim.y,rim.z))))*smoothstep(0.,.10,share-dice.w);
        for(int i=0;i<4;i++)if(roofs[i].w>0.)shown*=smoothstep(roofs[i].w-.8,roofs[i].w+.4,distance(lens+off,roofs[i].xyz));
        // 수관에 그린 잎 한 장(8~12 cm)과 비슷한 10~15 cm다. 멀어도 티끌로 부서지지 않게 화면 높이의 1%는 지킨다.
        float size=max(.070+.040*own,.0155*d/page);
        // 흔들릴 때마다 기울고 바람에 구르듯 뒤집힌다. 면이 보이는 동안 머물다 모로 설 때 휙 넘어간다.
        float a=(1.3+2.1*own)*TIME+TAU*dice.z+.8*sin(swing);
        a+=.38*sin(2.*a);
        float b=(.35+.8*dice.x)*TIME+TAU*(dice.y+seed.z);
        float reach=length(v);
        quill=vec3(step(.05,reach),step(reach,.05)+step(.6,reach),.88+.18*reach+.6*(textureLod(paper,.21*v.xz+seed.xy,1.).r-.57));
        inked=smoothstep(8.,16.,size*shown/max(d,.1)*.5*page*VIEWPORT_SIZE.y);
        v*=size*shown;
        v.yz=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*v.yz;
        v.xz=mat2(vec2(cos(b),sin(b)),vec2(-sin(b),cos(b)))*v.xz;
        VERTEX=lens+off+v;
        // 다홍, 주홍, 노랑. 뒷면은 마른 살구빛이라 뒤집힐 때마다 빛깔이 바뀐다.
        vec3 plane=vec3(-sin(b)*sin(a),cos(a),cos(b)*sin(a));
        float seen=dot(plane,off)<0.?1.:-1.;
        pigment=dice.x<.42?vec3(.850,.180,.150):(dice.x<.76?vec3(.950,.450,.130):vec3(.990,.780,.240));
        pigment=mix(pigment,vec3(.985,.800,.560),seen<0.?.26:0.);
        // 볕은 앉은 면이 밝고, 해를 마주 보면 얇은 잎이 볕을 통과시킨다.
        float toward=dusk_toward(off);
        float lit=max(smoothstep(-.30,.45,seen*dot(plane,DUSK_SUN)),toward);
        // 그늘에서도 제 빛깔을 지킨다. crown.gdshader의 단풍과 황엽처럼 식힌다. dusk_cool은 붉은 것을 흙길로 보고 잿빛으로 가라앉힌다.
        vec3 cool=pigment*mix(vec3(.820,.640,.820),vec3(.860,.770,.700),smoothstep(.50,.72,pigment.g))+vec3(.020,.020,.060);
        cool=mix(cool,pigment*vec3(1.02,.880,.760),.50*toward)*(.96+.10*seen*plane.y);
        pigment=mix(cool,dusk_gild(pigment*mix(.88,1.08,lit),toward),dusk_lee(lens+off));
    }else{
        vec3 at=seed*ROOM+TIME*vec3(.95+.55*own,-.16-.16*own,.42+.30*own);
        at+=vec3(sin(TIME*(.63+.5*own)+40.*seed.x),.40*sin(TIME*(.97+.6*own)+37.*seed.y),cos(TIME*(.54+.6*own)+29.*seed.z))*.62;
        at=mod(at-lens,ROOM)-.5*ROOM;
        vec3 off=abs(at)/(.5*ROOM);
        vec2 spot=lens.xz+at.xz;
        at.xz+=SW_WAY*.70*sw_carry(spot,TIME);
        at.y+=.70*sw_gust(spot,TIME)-.35;
        float d=length(at);
        float shown=smoothstep(1.4,3.4,d)*(1.-smoothstep(.78,1.,max(off.x,max(off.y,off.z))));
        float size=.020+.036*own*own;
        float a=TIME*(.9+1.7*own)+TAU*seed.x;
        float b=TIME*(.6+1.1*seed.y)+TAU*seed.z;
        if(dot(v,v)>.001){ // 재는 모서리가 둥글게 닳은 조각이다. 조각마다 꼴이 다르다
            float way=atan(v.z,v.x);
            v=vec3(cos(way)*(.80+.30*sin(way*2.+40.*seed.x)),.14*sin(way*3.+17.*seed.y),sin(way)*(.52+.22*sin(way*3.+23.*seed.z)));
        }
        v*=size*shown;
        v.yz=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*v.yz;
        v.xz=mat2(vec2(cos(b),sin(b)),vec2(-sin(b),cos(b)))*v.xz;
        at+=lens;
        VERTEX=at+v;
        inked=-1.;
        quill=vec3(0.);
        pigment=mix(vec3(.300,.265,.270),vec3(.760,.715,.690),step(.38,seed.y)*(.55+.45*seed.z));
        // 산 그늘에 들어간 조각은 식고, 볕에 든 조각은 금빛을 받는다.
        pigment=mix(dusk_cool(pigment,.4),dusk_gild(pigment,dusk_toward(at-lens)),dusk_lee(at));
    }
}
void fragment(){
    ALBEDO=pigment;
    if(inked>=0.){
        // 물감은 잎자루에서 짙고 갈래 끝으로 번진다. 가까운 잎만 가장자리와 잎맥에 먹이 앉는다.
        vec2 thin=fwidth(quill.xy);
        vec2 line=smoothstep(1.-1.4*thin,1.-.3*thin,quill.xy);
        ALBEDO*=quill.z*mix(vec3(1.),vec3(.560,.400,.460),inked*max(line.x,.5*line.y));
    }
}
