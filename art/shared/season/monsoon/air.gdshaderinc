// 장마의 하늘빛. 하늘, 먼 산, 골의 공기, 젖은 자리에 비치는 빛이 모두 여기서 색을 받는다.
// 그래서 먼 산은 하늘에 녹고, 길에 고인 물은 그때의 구름을 비춘다. 색은 모두 화면에 보이는 값이다.
#ifndef SS_MONSOON_AIR
#define SS_MONSOON_AIR
uniform vec4 weather = vec4(0.); // x 구름, y 비, z 젖은 정도, w 어둠(0 흐린 날, 1 폭우). monsoon.gd가 걷는 높이에서 정한다

float mon_hash(vec2 p_){
    vec3 a_=fract(p_.xyx*vec3(.1031,.1030,.0973));
    a_+=dot(a_,a_.yzx+33.33);
    return fract((a_.x+a_.y)*a_.z);
}
float mon_noise(vec2 p_){
    vec2 i_=floor(p_);
    vec2 f_=p_-i_;
    f_=f_*f_*(3.-2.*f_);
    return mix(mix(mon_hash(i_),mon_hash(i_+vec2(1.,0.)),f_.x),
        mix(mon_hash(i_+vec2(0.,1.)),mon_hash(i_+vec2(1.,1.)),f_.x),f_.y);
}
// 하늘과 공기는 청회색이고 비가 굵을수록 가라앉는다. 셋의 차례는 늘 같다. 산마루의 하늘, 골의 안개, 산 사이의 공기 순으로
// 어두워져서 능선은 하늘에 기대어, 앞산은 뒷산에 기대어 읽힌다. 폭포의 흰빛은 언제나 이 셋보다 밝다.
// 산마루에 닿는 하늘. 물안개골에서 해가 비쳐도 이 띠와 먼 산은 같은 빛을 쓴다.
vec3 mon_low(){
    return mix(vec3(.905,.955,.984),mix(vec3(.698,.756,.790),vec3(.505,.572,.620),weather.w),weather.x);
}
// 산과 산 사이의 공기. 갠 날의 쪽빛이 구름 밑에서 푸른 잿빛으로 가라앉는다.
vec3 mon_haze(){
    return mix(vec3(.505,.755,.950),mix(vec3(.466,.560,.630),vec3(.364,.446,.514),weather.w),weather.x);
}
// 골 바닥에 누운 물안개
vec3 mon_mist(){
    return mix(vec3(.855,.940,.965),mix(vec3(.632,.700,.734),vec3(.466,.534,.580),weather.w),weather.x);
}
#endif
