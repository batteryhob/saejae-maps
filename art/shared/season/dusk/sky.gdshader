// 4스테이지의 해질녘 하늘. 서쪽은 산 너머까지 금빛으로 밝고, 해에서 돌아설수록 일찍 남빛으로 식는다.
// 플레이 카메라에는 지평선 위 24도까지만 들어오므로 그 안에서 색이 다 바뀐다. 구름은 한낮의 하늘과
// 같이 방위와 높이에 묶여 있어 카메라를 따라 미끄러지지 않는다.
shader_type sky;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float smoke = 0.; // 산불의 연기가 섞인 정도. J의 금빛 노을이 K를 지나 L에서 주홍으로 짙어진다
// 먼 산마루에 반쯤 걸린 해. 방위 254도, 고도 10.5도. 땅에 드는 볕(light.gdshaderinc의 DUSK_SUN)과 방위가 같다.
const vec3 SETTING = vec3(-.9452,.1822,.2710);

#include "res://art/shared/season/cloud_brush.gdshaderinc"

void sky(){
    vec3 d = EYEDIR;
    float bearing=atan(d.x,-d.z);
    vec3 hand=cloud_fibre(d,bearing);
    float bloom=hand.x;
    float drag=hand.y;
    float fibre=hand.z;
    vec2 sweep=cloud_scroll(vec2(bearing,d.y+.063),hand);

    float near = .5+.5*dot(normalize(d.xz+vec2(.0001)),normalize(SETTING.xz)); // 해 쪽 1, 반대쪽 0
    vec3 gold = mix(vec3(.880,.770,.770),vec3(1.,.885,.600),near);
    vec3 peach = mix(vec3(.740,.660,.765),vec3(1.,.745,.490),near);
    vec3 rose = mix(vec3(.545,.540,.735),vec3(.945,.600,.530),near);
    vec3 plum = mix(vec3(.370,.420,.680),vec3(.600,.460,.640),near);
    vec3 night = vec3(.215,.285,.565);
    gold = mix(gold,mix(vec3(.820,.650,.620),vec3(1.,.800,.460),near),.75*smoke);
    peach = mix(peach,mix(vec3(.720,.540,.600),vec3(1.,.610,.330),near),.80*smoke);
    rose = mix(rose,mix(vec3(.560,.440,.580),vec3(.925,.430,.350),near),.80*smoke);
    plum = mix(plum,mix(vec3(.400,.350,.560),vec3(.640,.340,.450),near),.75*smoke);
    float t = d.y-.055*near*near+.011*bloom+.006*drag;
    vec3 col = mix(gold,peach,smoothstep(.03,.17,t));
    col = mix(col,rose,smoothstep(.11,.23,t));
    col = mix(col,plum,smoothstep(.20,.33,t));
    col = mix(col,night,smoothstep(.31,.66,t));

    // 산 너머에서 번지는 금빛과, 산마루에 걸린 해. 테두리를 긋지 않고 가장 밝은 자리로만 둔다.
    float disc = acos(clamp(dot(d,normalize(SETTING)),-1.,1.));
    col = mix(col,vec3(1.,.880,.580),.80*exp(-9.*disc*disc));
    col = mix(col,vec3(1.,.970,.800),1.-smoothstep(.026,.054,disc+.003*fibre));

    // 노을은 아래에서 받는다. 해 둘레는 금빛 종이를 남긴다.
    col+=vec3(.034,.033,.026)*(.82*bloom+.52*drag+.18*fibre)*smoothstep(.025,.25,d.y);
    float high=smoothstep(.18,.50,d.y);
    vec3 lit=mix(vec3(.914,.744,.810),mix(vec3(1.,.904,.649),vec3(1.,.642,.439),high),near);
    vec3 back=mix(vec3(.443,.445,.661),mix(vec3(.948,.564,.488),vec3(.541,.388,.545),high),near);
    float edge=smoothstep(.025,.63,sweep.y+.22*bloom);
    col=mix(col,mix(lit,back,edge),sweep.x*smoothstep(.05,.22,disc));

    COLOR = col+vec3(.005*fibre+.004*drag);
}
