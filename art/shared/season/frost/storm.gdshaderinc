// 눈구름. frost.gd가 한낮의 하늘과 먼 산이 색을 내보내기 바로 앞에 한 줄씩 끼운다.
// 세기는 걷는 이의 적설 단계를 따른다. M은 높은 데 옅은 구름, N은 갈라진 눈구름, O는 온통 밝은 눈구름이다.
uniform float storm : hint_range(0.,1.) = 0.;
const vec3 STORM_FOOT = vec3(.905,.928,.948); // 눈발에 묻힌 지평

float storm_mark(vec2 at_,float blur_){
    return clamp((textureLod(paper,at_,blur_).r-.57)*5.,-1.,1.);
}
// d_: 보는 방향, y_: 지평선에서 잰 높이. 구름은 옆으로 누운 넓은 붓이고 해가 있는 자리는 얇게 밝다.
vec3 still_sky(vec3 c_,vec3 d_,float y_){
    float up_=max(d_.y,0.);
    // 방위를 따라 한 바퀴 감은 종이다. 되풀이하는 수가 정수라 이어지는 자리가 없고, 결은 가로 섬유를 따라 눕는다.
    // 천정에서는 펼친 장으로 넘어가 한 점으로 모이지 않는다.
    float turn_=atan(d_.z,d_.x)/6.283185;
    float lean_=d_.y+.22*d_.z+.11*d_.x;
    float top_=smoothstep(.55,.90,d_.y);
    float roll_=mix(storm_mark(vec2(turn_,.74*lean_)+.13,4.),storm_mark(.31*d_.xz+.41,4.),top_);
    float torn_=mix(storm_mark(vec2(3.*turn_,2.30*lean_)+.57,2.5),storm_mark(.80*d_.xz+.23,2.5),top_);
    // 눈구름 아래쪽에는 밝은 획을 두고 능선과 맞닿는 색은 남긴다.
    vec2 pull_=vec2(3.*turn_+.92*lean_,-2.*turn_+1.6*lean_);
    float dry_=mix(storm_mark(pull_,1.9),storm_mark(.83*d_.xz-.17,2.),top_);
    float lid_=smoothstep(-.30,.36,storm*2.30-1.20+.58*roll_+.34*torn_+.17*dry_);
    float sun_=max(dot(d_,normalize(vec3(-.386,.734,.559))),0.);
    float glow_=pow(sun_,14.);
    float body_=smoothstep(-.75,.85,roll_+.45*torn_+.48*dry_+.55*glow_);
    vec3 cloud_=mix(mix(vec3(.735,.795,.855),vec3(.660,.735,.812),storm*smoothstep(.1,.7,up_)),vec3(.945,.958,.968),body_);
    // 눈보라가 거세지면 바람을 등진 쪽은 푸른 먹으로 눌러 두고, 그 위를 흰 붓으로 길게 쓸어 낸다.
    float gust_=smoothstep(.59,.93,storm);
    if(gust_>0.){
        float slant_=lean_-.23*d_.x-.07*d_.z+.010*roll_;
        float drag_=mix(storm_mark(vec2(turn_+.67*slant_,-turn_+1.64*slant_)+.31,1.7),
            storm_mark(.51*d_.xz+.33,2.4),top_);
        float tip_=mix(storm_mark(vec2(3.*turn_+2.25*slant_,-2.*turn_+4.25*slant_)+.62,2.0),
            storm_mark(1.35*d_.xz+.11,2.2),top_);
        float sweep_=.63*roll_+.41*torn_+.36*dry_+.80*drag_+.41*tip_;
        float pressure_=smoothstep(-.88,.65,sweep_);
        vec3 gust_color_=mix(vec3(.442,.557,.682),vec3(.974,.984,1.),pressure_);
        float tail_=smoothstep(.07,.55,drag_+.52*tip_+.16*torn_);
        gust_color_=mix(gust_color_,vec3(1.,.998,.963),.72*tail_);
        cloud_=mix(cloud_,gust_color_,.80*gust_*smoothstep(.06,.32,y_));
    }
    cloud_=mix(cloud_,vec3(1.,.988,.950),.55*glow_);
    cloud_=mix(STORM_FOOT,cloud_,smoothstep(-.02,.30,y_));
    c_=mix(c_,cloud_,lid_*smoothstep(-.10,.16,y_+.4*storm));
    // 지평선 가까이는 어느 하늘이든 눈발이 먼저 가린다.
    return mix(c_,STORM_FOOT,.90*storm*storm*(1.-smoothstep(-.02,.24,y_)));
}
// 먼 산. 가까운 줄기부터 눈발 너머로 옅어진다. metres_: 눈에서 잰 거리
vec3 still_ranges(vec3 c_,float metres_){
    return mix(c_,STORM_FOOT,.80*storm*smoothstep(150.,900.,metres_));
}
