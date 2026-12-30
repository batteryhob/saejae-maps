// 쌓인 눈의 깊이. 땅, 땅의 먹선, 나무, 돌이 같은 값을 읽어 한 눈밭에 선다.
// 적설 단계는 frost.gd가 골 지도(vale)의 B에 2를 얹어 적는다. M의 들머리가 가장 얕고 O의 마루가 1이다.
// 부르는 쪽이 paper, vale, vale_bounds를 먼저 선언한다.
#ifndef STILL_HEAP
#define STILL_HEAP
const vec2 STILL_WIND = vec2(.904,.427); // 풀이 눕는 쪽과 같다(meadow.gdshaderinc)

float still_level(vec3 at_){
    return clamp(textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.).b-2.,0.,1.);
}
// 바람이 부는 쪽과 그 옆
vec2 still_lee(vec2 p_){
    return vec2(dot(p_,STILL_WIND),dot(p_,vec2(-STILL_WIND.y,STILL_WIND.x)));
}
#ifdef STILL_GROUND
uniform sampler2D drift : hint_default_black,filter_linear,repeat_disable; // R 눈이 솟아도 되는 몫. 길, 공터, 지물, 벽 앞은 0이다
// 눈이 걷는 땅 위로 솟은 높이(m). 그림일 뿐이고 발은 늘 원래 땅을 딛는다.
float still_heap(vec2 p_,vec4 frame_){
    vec2 uv_=(p_-frame_.xy)/frame_.zw;
    float open_=textureLod(drift,uv_,0.).r;
    if(open_<.004)return 0.;
    float level_=still_level(vec3(p_.x,0.,p_.y));
    float wave_=clamp((textureLod(paper,still_lee(p_)*vec2(.0125,.029)+vec2(.21,.63),5.).r-.57)*6.,-1.,1.);
    return open_*mix(.05,.40,level_)*(1.+.36*wave_);
}
// 걷는 이의 발밑과 카메라 앞에서는 눈이 내려앉는다. 발은 늘 딛는 자리에 보이고 렌즈는 눈에 묻히지 않는다.
// 땅과 땅의 먹선이 같은 값으로 내려앉는다. walker는 부르는 쪽이 먼저 선언한다.
float still_part(vec3 at_,vec3 lens_){
    return smoothstep(.95,2.7,distance(at_.xz,walker.xz))*smoothstep(1.7,4.6,distance(at_,lens_));
}
#endif
#endif
