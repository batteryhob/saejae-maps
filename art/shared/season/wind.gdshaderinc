// 골을 한쪽에서 건너가는 바람. 열다섯 맵의 풀, 억새, 가지, 떨기, 꽃잎, 잎, 물낯, 비, 구름 그늘이 모두 이 식 하나를 읽는다.
// 자리와 시각만 받으므로 같은 바람머리가 풀밭을 눕히고, 반 박자 늦게 가지를 밀고, 그 위의 꽃잎을 실어 간다.
// 세기는 재질의 `wind`다. 맵의 값은 wind.gd에, 비와 눈보라의 값은 monsoon.gd와 flurry.gd에 있다.
//
// One travelling front, a function of world place and time alone. Nothing here follows the camera or the walker.
#ifndef SS_WIND
#define SS_WIND
const vec2 SW_WAY = vec2(.904,.427);   // 바람이 가는 쪽(동남동). wind.gd의 WAY와 같다
const vec2 SW_SIDE = vec2(-.427,.904); // 그 왼쪽
const float SW_PACE = 7.;              // 바람머리가 나아가는 빠르기(m/s)
const float SW_LONG = .098;            // 긴 바람의 결. 64 m, 한 자리에서 9초에 한 번
const float SW_SHORT = .2327;          // 그 사이의 짧은 바람. 27 m, 4초에 한 번

// 바람을 따라 앞으로 흐르는 좌표. 머리는 곧은 줄이 아니라 두어 번 굽이친다.
vec2 sw_front(vec2 at_,float t_){
    float across_=dot(at_,SW_SIDE);
    return vec2(dot(at_,SW_WAY)-SW_PACE*t_+9.*sin(.047*across_+.11*t_),across_);
}
// 그 자리에 실린 바람. 0 잠잠하다, 1 머리가 지나간다. 갑자기 닥치고 천천히 풀린다.
float sw_gust(vec2 at_,float t_){
    vec2 w_=sw_front(at_,t_);
    float a_=SW_LONG*w_.x;
    float v_=.5+.34*sin(a_-.5*sin(a_))+.16*sin(SW_SHORT*w_.x+.06*w_.y);
    return v_*v_*(3.-2.*v_);
}
// 떠 있는 것이 바람머리에 실려 앞서거니 뒤서거니 하는 거리(m). 위의 빠르기를 시간으로 쌓은 꼴이라 곁의 풀이 누울 때 함께 달린다.
float sw_carry(vec2 at_,float t_){
    vec2 w_=sw_front(at_,t_);
    return 1.45*cos(SW_LONG*w_.x)+.36*cos(SW_SHORT*w_.x+.06*w_.y);
}
// 바람머리가 지날 때 풀밭에 이는 결. 눕는 잎이 등을 보여 한 겹 밝아지고 그 사이는 조금 가라앉는다. 땅과 풀잎이 같은 값을 읽어
// 밝은 띠가 골을 건너간다.
vec3 sw_sheen(vec2 at_,float t_){
    return mix(vec3(.955,.970,.985),vec3(1.085,1.065,.985),sw_gust(at_,t_));
}
// 가지 끝이 움직이는 쪽과 크기. 바람에 밀려 눕고, 지나가면 제 박자로 두어 번 되돌아오며, 잎 뭉치는 잘게 떤다.
// at_ 그 잎의 자리, root_ 나무가 선 자리, high_ 높이(m).
vec2 sw_bough(vec2 at_,vec2 root_,float high_,float t_){
    float g_=sw_gust(at_,t_-.45);
    float own_=2.35*t_+dot(root_,vec2(1.7,2.9));
    float leaf_=sin(dot(at_,vec2(1.31,.71))-4.7*t_-1.5*high_);
    float loose_=.35+.65*g_;
    return SW_WAY*(1.45*g_-.42+loose_*(.26*sin(own_+.35*high_)+.30*leaf_))
        +SW_SIDE*loose_*(.24*cos(own_+.7)+.20*sin(dot(at_,vec2(-.83,1.27))-3.9*t_));
}
// 세상의 방향을 제 몸의 방향으로. 저마다 돌아앉은 포기도 한쪽으로 눕는다.
vec2 sw_turn(mat4 body_,vec2 way_){
    return vec2(dot(body_[0].xz,way_),dot(body_[2].xz,way_))/max(.001,length(body_[0].xyz));
}
// 풀잎과 이삭이 눕는 꼴. 밀린 만큼 낮아져 뿌리에서 잰 길이가 그대로다. 센 바람에도 잎이 늘어나지 않는다.
// at_ 제 몸 안의 자리(뿌리가 0), way_ 세상의 방향으로 민 거리.
vec3 sw_lay(vec3 at_,mat4 body_,vec2 way_){
    float high_=max(at_.y,.02);
    float keep_=inversesqrt(1.+dot(way_,way_)/(high_*high_));
    at_.xz+=keep_*sw_turn(body_,way_);
    at_.y*=keep_;
    return at_;
}
#endif
