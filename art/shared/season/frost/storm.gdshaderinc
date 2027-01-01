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
    cloud_=mix(cloud_,vec3(1.,.988,.950),.55*glow_);
    // 설경의 유백은 능선에 남긴다. 흰 눈보다 어두운 은회색 바림으로 하늘을 닫고 마른 붓을 비스듬히 눕힌다.
    float gust_=smoothstep(.59,.93,storm);
    if(gust_>0.){
        vec2 plane_=d_.xz/(up_+.33);
        vec2 wind_=vec2(.20*plane_.x-.98*plane_.y,.98*plane_.x+.20*plane_.y);
        float wash_=storm_mark(wind_*vec2(.082,.124)+.52,3.8);
        float chalk_=storm_mark(wind_*vec2(.157,.284)+vec2(.13,.91),2.3);
        float comb_=storm_mark(wind_*vec2(.254,.604)+vec2(.63,.42),1.9);
        float height_=y_+.12*d_.z+.054*wash_+.021*chalk_;
        float shade_=smoothstep(.08,.81,height_);
        vec3 tint_=mix(vec3(.861,.886,.899),vec3(.409,.490,.586),shade_);
        // 눈바람이 구름 아랫면을 쓸고 간 흔적. 붓 배의 넓은 흰 면과 털끝에 띄엄띄엄 남은 흰 선을 나눈다.
        float distance_=smoothstep(.10,.51,y_);
        float drag_=.43*wash_+.45*chalk_+.23*comb_+.40*torn_+.17*dry_+.24*roll_;
        float stroke_=smoothstep(.012,.43,drag_);
        float scratch_=smoothstep(.26,.55,.44*dry_+.33*comb_+.45*chalk_+.36*wash_);
        tint_+=vec3(.115,.105,.094)*(.60*wash_+.40*chalk_)*distance_;
        tint_+=vec3(.127,.120,.106)*stroke_*(.18+.82*distance_);
        tint_+=vec3(.067,.063,.057)*scratch_*distance_;
        cloud_=mix(cloud_,tint_,gust_);
        lid_=mix(lid_,1.,gust_);
    }
    cloud_=mix(STORM_FOOT,cloud_,smoothstep(-.02,.30,y_));
    c_=mix(c_,cloud_,lid_*smoothstep(-.10,.16,y_+.4*storm));
    // 지평선 가까이는 어느 하늘이든 눈발이 먼저 가린다.
    return mix(c_,STORM_FOOT,.90*storm*storm*(1.-smoothstep(-.02,.24,y_)));
}
// 먼 산. 가까운 줄기부터 눈발 너머로 옅어진다. metres_: 눈에서 잰 거리
vec3 still_ranges(vec3 c_,float metres_){
    return mix(c_,STORM_FOOT,.80*storm*smoothstep(150.,900.,metres_));
}
