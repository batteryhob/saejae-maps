// 1스테이지(A–C)의 시각과 하늘빛. 하늘(sky.gdshader)과 땅의 공기(light.gdshaderinc)가 같은 색을 쓰도록 한곳에 둔다.
#ifndef SS_FIRSTLIGHT_HOUR
#define SS_FIRSTLIGHT_HOUR
uniform float fl_hour = 0.;                  // 0 달밤, .5 미명, 1 해가 든 새벽. 그 사이는 이어진다
uniform vec3 fl_key = vec3(-.386,.734,.559); // 빛이 오는 쪽. A는 달, B는 밝아 오는 하늘, C는 해

float fl_one(float night_,float first_,float dawn_){
    return mix(mix(night_,first_,clamp(2.*fl_hour,0.,1.)),dawn_,clamp(2.*fl_hour-1.,0.,1.));
}
vec3 fl_three(vec3 night_,vec3 first_,vec3 dawn_){
    return mix(mix(night_,first_,clamp(2.*fl_hour,0.,1.)),dawn_,clamp(2.*fl_hour-1.,0.,1.));
}
// 0 등진 쪽, 1 빛이 오는 쪽. 고도는 보지 않는다.
float fl_toward(vec3 way_){
    float t_=.5+.5*dot(normalize(way_.xz+vec2(.0001)),normalize(fl_key.xz));
    return t_*t_*t_;
}
// 산마루에 닿은 하늘. 먼 산은 이 색으로 풀린다.
vec3 fl_low(float toward_){
    return fl_three(mix(vec3(.205,.305,.545),vec3(.320,.425,.670),toward_),
        mix(vec3(.535,.565,.775),vec3(.990,.785,.680),toward_),
        mix(vec3(.900,.830,.850),vec3(1.,.865,.650),toward_));
}
#endif
