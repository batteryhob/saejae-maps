// 아직 꺼지지 않은 잔불. coals.gd가 칠한 한 장을 땅(hills)과 탄 나무(snag)가 함께 읽는다. light.gdshaderinc 다음에 부른다.
// 제가 내는 빛이므로 볕과 그늘에서 같은 값이다. 용암처럼 한 장으로 흐르지 않게, 검은 숯 사이에서 군데군데만 단다.
uniform sampler2D coals : hint_default_black,filter_linear,repeat_disable; // 불이 남은 정도. 불탄 맵이 아니면 검다

float dusk_hearth(vec3 at_){
    return blaze.w<-8.?0.:textureLod(coals,(at_.xz-land_frame.xy)/land_frame.zw,0.).r;
}
// 은근한 맥동, -1..1. 자리마다 제 숨이 있고, 그 위로 고갯바람이 훑고 지나가면 함께 단다.
float dusk_breath(vec3 at_,float own_,float time_){
    float gust_=sin(1.05*time_-dot(at_.xz,vec2(.36,.16)))+.5*sin(.43*time_-dot(at_.xz,vec2(.13,.06))+1.7);
    return .42*gust_+.37*sin((1.1+.7*own_)*time_+5.*own_);
}
// 숯이 단 정도. 0 식은 숯, .5 붉은 숯, 1 가장 단 속. 흰빛까지는 가지 않는다
vec3 dusk_fire(float hot_){
    vec3 m_=mix(vec3(.150,.055,.055),vec3(.560,.095,.050),smoothstep(.04,.34,hot_));
    m_=mix(m_,vec3(.930,.265,.070),smoothstep(.30,.62,hot_));
    return mix(m_,vec3(1.,.610,.200),smoothstep(.62,1.,hot_));
}
// 불씨가 단 정도 0..1. here_ 불이 남은 정도, knot_ 한두 뼘 크기의 덩이, bit_ 종이의 결. 결이 도드라진 데서만 달고
// 그 사이는 검은 숯으로 남는다. 땅과 껍질이 같은 식을 쓴다.
float dusk_live(float here_,float knot_,float bit_,float breath_){
    return smoothstep(.02,.24,here_)*smoothstep(-.05,1.05,.78*here_+.40*knot_+.98*bit_-.50+.13*breath_);
}
