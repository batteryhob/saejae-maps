// 4스테이지의 공중에 떠도는 것. J는 단풍잎, K는 잎과 재가 섞이고, L은 재와 식어 가는 불티 몇 점이다.
// 조각마다 자리가 세상에 붙어 있다. 눈을 두른 상자를 벗어난 조각만 반대편에서 다시 들어오므로, 카메라를 돌리거나
// 걸어도 화면에 붙어 따라오지 않는다. 시야를 가리지 않게 눈앞에서는 접고 상자의 끝에서는 줄인다.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, shadows_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/shared/season/dusk/light.gdshaderinc"
varying flat vec3 pigment;
varying float glow;
const vec3 ROOM=vec3(30.,11.,30.);

void vertex(){
    float kind=floor(INSTANCE_CUSTOM.a);  // 0 잎, 1 재, 2 불티
    float own=fract(INSTANCE_CUSTOM.a);
    vec3 seed=INSTANCE_CUSTOM.rgb;
    vec3 lens=MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
    float sink=kind<.5?-.62-.50*own:(kind<1.5?-.16-.16*own:.30+.45*own);
    vec3 at=seed*ROOM+TIME*vec3(.95+.55*own,sink,.42+.30*own);
    at+=vec3(sin(TIME*(.63+.5*own)+40.*seed.x),.40*sin(TIME*(.97+.6*own)+37.*seed.y),cos(TIME*(.54+.6*own)+29.*seed.z))*.62;
    at=mod(at-lens,ROOM)-.5*ROOM;
    float d=length(at);
    vec3 off=abs(at)/(.5*ROOM);
    float shown=smoothstep(1.4,3.4,d)*(1.-smoothstep(.78,1.,max(off.x,max(off.y,off.z))));
    float size=kind<.5?.052+.030*own:(kind<1.5?.020+.036*own*own:.013+.011*own);
    float a=TIME*(.9+1.7*own)+TAU*seed.x;
    float b=TIME*(.6+1.1*seed.y)+TAU*seed.z;
    vec3 v=VERTEX;
    if(kind>.5 && dot(v,v)>.001){ // 재는 모서리가 둥글게 닳은 조각이다. 조각마다 꼴이 다르다
        float way=atan(v.z,v.x);
        v=vec3(cos(way)*(.80+.30*sin(way*2.+40.*seed.x)),.14*sin(way*3.+17.*seed.y),sin(way)*(.52+.22*sin(way*3.+23.*seed.z)));
    }
    v*=size*shown;
    v.yz=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*v.yz;
    v.xz=mat2(vec2(cos(b),sin(b)),vec2(-sin(b),cos(b)))*v.xz;
    at+=lens;
    VERTEX=at+v;
    glow=0.;
    if(kind<.5){
        pigment=seed.x<.42?vec3(.880,.300,.150):(seed.x<.74?vec3(.960,.560,.180):vec3(.985,.815,.330));
    }else if(kind<1.5){
        pigment=mix(vec3(.300,.265,.270),vec3(.760,.715,.690),step(.38,seed.y)*(.55+.45*seed.z));
    }else{
        pigment=vec3(1.,.520,.170);
        glow=.55+.45*sin(TIME*(3.1+4.*own)+50.*seed.z);
    }
    // 산 그늘에 들어간 조각은 식고, 볕에 든 조각은 금빛을 받는다.
    pigment=mix(mix(dusk_cool(pigment,.4),dusk_gild(pigment,dusk_toward(at-lens)),dusk_lee(at)),pigment*(.80+.35*glow),step(1.5,kind));
}
void fragment(){
    ALBEDO=pigment;
}
