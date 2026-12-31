#ifndef SS_SANSU
#define SS_SANSU
// 맑은 날의 채색. 햇빛은 온색, 그늘은 하늘빛, 먹이 앉던 자리는 쪽빛. 물체의 외곽 먹선과 먼 산마루의 선만 무채 먹색이다.
// A clear morning in mineral colour. Light is a warm glaze, shade is filled by the
// blue of the sky, and marks that were ink are indigo of the same darkness. So the
// folds, dry strokes and washes keep their tone and only their hue has come alive.
//
// One brush for the whole valley. A mark is measured on the page, not on the
// mountain, so a far ridge takes a few strokes where a near wall takes many.
// Every octave stays fixed to the ground. Only the cross-fade follows distance.
//
// Colours are display-referred. The including shader declares `paper` first.
// Built-ins are not visible in here, so they arrive as arguments. Names end in
// an underscore to stay clear of the uniforms and varyings of the callers.

uniform sampler2D vale : hint_default_black,filter_linear,repeat_disable; // R valley floor (m), G relief (m), B frost, 1을 넘으면 한겨울(M–O)
uniform vec4 vale_bounds = vec4(0.,0.,1.,1.);

// Separate controls for colour strokes and silhouette ink. Only the near field
// changes. Long views go back to the original paper, line and aerial perspective.
const float SS_BARK_STROKE = 1.08;
const float SS_LAND_STROKE = 1.08;
const float SS_TREE_INK = 1.13;
const float SS_ROCK_INK = 1.19;
float ss_near_gain(float gain_,float metres_){
    return mix(gain_,1.,smoothstep(14.,55.,metres_));
}

const vec3 SS_PAPER = vec3(.980,.950,.870);
const vec3 SS_SNOW = vec3(.995,.980,.945);
// 먹 반, 쪽빛 반. The restrained ink of the first painting is ground back into the
// indigo of the second: half of it in the strokes, less in the open stone. Each wash
// keeps its luminance (.14 .38 .63 .81), so the modelling of a cliff is untouched.
const vec3 SS_INK = vec3(.094,.148,.223);
const vec3 SS_INK2 = vec3(.304,.394,.492);
const vec3 SS_INK3 = vec3(.548,.647,.735);
const vec3 SS_INK4 = vec3(.836,.811,.752);
const vec3 SS_MEOK = vec3(.143,.143,.143); // 무채 먹. 물체의 외곽 먹선과 먼 산마루의 선이 함께 쓴다
// Colour of the sun itself. Only what a cast shadow leaves open receives it.
const vec3 SS_GLOW = vec3(1.46,1.26,.95);
const vec3 SS_SUN = vec3(-.386,.734,.559);

// ---- the page -------------------------------------------------------------
// Octave of the brush. Zero from ten to twenty metres, one more per doubling.
float ss_page(float metres_){
    return log2(clamp(metres_,3.,4000.)*.1);
}
float ss_layer(vec2 at_,vec2 dx_,vec2 dy_,float oct_,float blur_){
    float s_=exp2(-oct_);
    return (textureGrad(paper,at_*s_+vec2(.37,.113)*oct_,dx_*(s_*blur_),dy_*(s_*blur_)).r-.57)*3.9;
}
// -1 a loaded, dark mark. +1 bare paper.
float ss_mark(vec2 at_,vec2 dx_,vec2 dy_,float metres_,float blur_,float gain_){
    float page_=ss_page(metres_);
    float oct_=floor(page_);
    float t_=smoothstep(.2,.8,page_-oct_);
    float v_=mix(ss_layer(at_,dx_,dy_,oct_,blur_),ss_layer(at_,dx_,dy_,oct_+1.,blur_),t_);
    return clamp(v_*gain_/sqrt(t_*t_+(1.-t_)*(1.-t_)),-1.,1.);
}
// Hanji's long diagonal fibre is turned to run along the second axis.
vec2 ss_nib(vec2 m_){
    vec2 a_=vec2(m_.x*.33,m_.y*.12);
    return vec2(a_.y+.51*a_.x,a_.x-.60*a_.y);
}
// Strokes along the second axis. size_ is their length in metres, ten metres away.
float ss_stroke(vec2 m_,vec2 mx_,vec2 my_,float metres_,float size_){
    float s_=1./size_;
    return ss_mark(ss_nib(m_)*s_,ss_nib(mx_)*s_,ss_nib(my_)*s_,metres_,1.,1.);
}
// A broad wet wash with no direction.
float ss_wash(vec2 m_,vec2 mx_,vec2 my_,float metres_,float size_){
    float s_=.12/size_;
    return ss_mark(m_*s_,mx_*s_,my_*s_,metres_,4.,1.7);
}
vec2 ss_side(vec3 v_,float pick_){
    return pick_>.5?vec2(v_.z+.13*v_.y,v_.y):vec2(v_.x-.17*v_.y,v_.y);
}
// 수직준. 겸재가 금강산의 바위를 세운 붓이다. 길고 곧은 획이 벽을 따라 나란히 내려오다 끝에서 마른다.
// 한지의 붓결은 27도로 누워 있다. 바로 세워 떨어지게 한다. size_: 한지 한 장이 덮는 가로와 세로(m).
vec2 ss_plumb(vec2 m_,vec2 size_){
    vec2 a_=m_/size_;
    return vec2(.891*a_.y+.454*a_.x,.891*a_.x-.454*a_.y);
}
// 벽이 x쪽을 보는 정도. 모서리에서만 두 면의 붓이 섞인다.
float ss_flank(vec3 nrm_){
    return smoothstep(.30,.70,nrm_.x*nrm_.x/max(nrm_.x*nrm_.x+nrm_.z*nrm_.z,.0001));
}
float ss_sujik(vec3 at_,vec3 dx_,vec3 dy_,float x_,vec2 size_,float metres_){
    float v_=0.;
    if(x_>.01)v_+=x_*ss_mark(ss_plumb(at_.zy,size_),ss_plumb(dx_.zy,size_),ss_plumb(dy_.zy,size_),metres_,1.,1.);
    if(x_<.99)v_+=(1.-x_)*ss_mark(ss_plumb(at_.xy,size_),ss_plumb(dx_.xy,size_),ss_plumb(dy_.xy,size_),metres_,1.,1.);
    return v_;
}
// Jun. The hand falls with the face and spreads into a wash on a ledge.
float ss_jun(vec3 at_,vec3 dx_,vec3 dy_,vec3 nrm_,float metres_,float size_){
    float top_=smoothstep(.70,.90,nrm_.y);
    float x_=smoothstep(.30,.70,nrm_.x*nrm_.x/max(nrm_.x*nrm_.x+nrm_.z*nrm_.z,.0001));
    float v_=0.;
    if(top_<.99){
        if(x_>.01)v_+=(1.-top_)*x_*ss_stroke(ss_side(at_,1.),ss_side(dx_,1.),ss_side(dy_,1.),metres_,size_);
        if(x_<.99)v_+=(1.-top_)*(1.-x_)*ss_stroke(ss_side(at_,0.),ss_side(dx_,0.),ss_side(dy_,0.),metres_,size_);
    }
    if(top_>.01)v_+=top_*ss_wash(at_.xz,dx_.xz,dy_.xz,metres_,size_*1.6);
    return clamp(v_*1.25,-1.,1.);
}

// ---- ink ------------------------------------------------------------------
// Five washes. Pigment settles in a thin rim where a dark wash stops.
float ss_tone(float v_){
    float k_=clamp(v_,0.,.999)*5.;
    float f_=fract(k_);
    float w_=.30+min(2.5*fwidth(k_),.6);
    float rim_=smoothstep(.70,.92,f_)*(1.-smoothstep(.92,1.,f_));
    return (floor(k_)+smoothstep(0.,w_,f_))*.2-.045*rim_;
}
vec3 ss_rock(float v_){
    vec3 c_=mix(SS_INK,SS_INK2,smoothstep(0.,.30,v_));
    c_=mix(c_,SS_INK3,smoothstep(.30,.55,v_));
    c_=mix(c_,SS_INK4,smoothstep(.55,.78,v_));
    return mix(c_,vec3(.959,.912,.809),smoothstep(.78,.98,v_));
}
// The clear sky fills every shadow. Red earth and bark keep their own warmth in it,
// a stone that is blue already is only deepened, and snow glows a thin sky blue.
vec3 ss_shade(vec3 c_,float snow_){
    vec3 fill_=mix(vec3(.500,.680,.900),vec3(.600,.600,.760),smoothstep(.06,.16,c_.r-c_.g));
    fill_=mix(fill_,vec3(.620,.705,.800),smoothstep(.02,.26,c_.b-c_.r));
    return c_*mix(fill_,vec3(.650,.805,.955),snow_)+vec3(.010,.018,.032);
}

// ---- 그림판 안의 가는 선 ----------------------------------------------------
// 먼 능선의 등과 판석의 줄눈에만 쓴다. 물체의 외곽은 아래 먹선(SS_BACK)만 긋는다. 표면의 셰이더가 제 법선이나
// 낱장의 끝에서 선을 그으면 뒤에 무엇이 있는지 모르므로 가지마다, 부품마다, 풀잎마다 테가 생긴다.
// far_: pixels from the edge. press_: 0 the nib is off the paper, 1 the full belly.
float ss_nibline(float far_,float width_,float press_){
    float w_=width_*(.45+.95*press_);
    return (1.-smoothstep(w_*.55,w_+.6,far_))*smoothstep(.14,.44,press_);
}
// A crest is long and stands against the sky, so the brush stays down on its lit side as
// well. Only the wrist swells, thins and breaks it. hand_: -1..1 from the paper.
float ss_crest(float hand_){
    return clamp(.54+.52*hand_,0.,1.);
}
// Where the ground stops being a floor and becomes a mountain: 0 near the walker, 1 afar.
float ss_afar(float metres_){
    return smoothstep(48.,150.,metres_);
}
// The back of a far ridge, from its normals alone. 가까운 형태에는 쓰지 않는다.
float ss_contour(vec3 nrm_,vec3 eye_,float width_,float press_){
    float f_=abs(dot(nrm_,eye_));
    return ss_nibline(.5*f_/max(fwidth(f_),.0001),width_,press_);
}
// 경계 밖 네 줄 먼 산의 산마루 선. 한낮과 해질녘이 함께 쓴다. 네 줄 모두 SS_MEOK을 같은 농도로 싣고 뒤로 갈수록 붓만
// 가늘어진다. 앞줄(tier_ .16까지)은 마른 붓이 군데군데 끊기고, 둘째 줄(.22부터)부터는 붓을 다 들지 않아(rest_) 이어진다.
// across_: steps across the ridge, 0 on the crest. tier_: 0 the first belt, 1 the last. hand_: -1..1 from the paper.
float ss_ridge(float across_,float tier_,float hand_){
    float rest_=.32*smoothstep(.17,.21,tier_);
    float press_=mix(rest_,1.,ss_crest(hand_-.55*smoothstep(0.,.40,tier_)));
    return .32*ss_nibline(abs(across_)/max(fwidth(across_),.00001),1.45*(1.-.55*tier_),press_);
}
// Which long edge of a blade or a petal faces the sun: -1 the first, 1 the second.
// across_ runs 0..1 over its width.
float ss_sunny(vec3 at_,float across_){
    vec3 way_=dFdx(at_)*dFdx(across_)+dFdy(at_)*dFdy(across_);
    return clamp(3.*dot(way_,SS_SUN)/max(length(way_),.000001),-1.,1.);
}
// The ink is the thing's own colour ground darker with a little indigo, never black.
vec3 ss_hold(vec3 own_,float line_){
    return mix(own_,mix(own_*vec3(.30,.34,.42),vec3(.060,.115,.205),.28),line_);
}

// ---- 먹선 -------------------------------------------------------------------
// 산, 벼랑, 큰 바위, 나무, 지은 것이 먼 배경과 갈리는 바깥 실루엣에만 서는 붓선. 표면의 셰이더는 테를 두르지 않는다.
// 한 물체 안에서는 긋지 않는다. 몸통 앞에 내민 주먹처럼 앞뒤로 겹친 가지, 기둥, 바위턱은 깊이가 달라도 한 몸이다.
// 풀, 꽃, 억새, 관목, 잔돌과 작은 바위, 걷는 땅, 물, 구름도 두르지 않는다.
// 테를 둘러 닫지 않는다. 형태는 채색이 세우고, 선은 무채 먹의 여운만 남기며 군데군데 붓을 든다.
// ink.gd pulls each large form once more, a little larger. That pull is never painted as it stands,
// it only tells where a brush may touch the page. ss_meok_at() looks at what is painted round the spot
// and leaves a line just outside the edge of that form, where the land behind it falls away.
// 그래서 발치, 벽과 벽의 이음새, 땅에 묻힌 덮개처럼 뒤가 비지 않은 자리에는 선이 서지 않는다.
#ifdef SS_BACK
uniform sampler2D page_depth : hint_depth_texture, filter_nearest, repeat_disable;
float ss_seed(vec3 c_){
    vec3 a_=fract(c_*.1031);
    a_+=dot(a_,a_.zyx+31.32);
    return fract((a_.x+a_.y)*a_.z);
}
float ss_lump(vec3 at_){
    vec3 i_=floor(at_);
    vec3 f_=at_-i_;
    f_=f_*f_*(3.-2.*f_);
    float a_=mix(mix(ss_seed(i_),ss_seed(i_+vec3(1.,0.,0.)),f_.x),
        mix(ss_seed(i_+vec3(0.,1.,0.)),ss_seed(i_+vec3(1.,1.,0.)),f_.x),f_.y);
    float b_=mix(mix(ss_seed(i_+vec3(0.,0.,1.)),ss_seed(i_+vec3(1.,0.,1.)),f_.x),
        mix(ss_seed(i_+vec3(0.,1.,1.)),ss_seed(i_+vec3(1.,1.,1.)),f_.x),f_.y);
    return mix(a_,b_,f_.z);
}
// The wrist, -1..1. One swell to about two hundred pixels, near or far, and fixed to the ground.
float ss_wrist(vec3 at_,float metres_){
    float page_=max(ss_page(metres_),0.);
    float oct_=floor(page_);
    float t_=smoothstep(.2,.8,page_-oct_);
    float s_=.28*exp2(-oct_);
    float v_=mix(ss_lump(at_*s_+19.7*oct_),ss_lump(at_*(s_*.5)+19.7*(oct_+1.)),t_)-.5;
    return clamp(3.1*v_/sqrt(t_*t_+(1.-t_)*(1.-t_)),-1.,1.);
}
// Width in pixels of a page 720 lines high. 가까운 선도 석 픽셀 남짓이고 먼 능선은 한 픽셀 안팎이다.
float ss_brush(float metres_){
    return 1.15+2.3*exp(-metres_/60.);
}
// 눈앞에 선 몫. 주인공이 선 거리(x)에서 1이고 두 배 멀어질 때마다 0.3씩 줄어 y부터는 0이다. 같은 물체가 화면에서
// 두 배 커지면 붓도 한 단 눌린다는 뜻이다. 0인 원경에서는 이 몫을 쓰는 식이 모두 예전 그대로다.
const vec2 SS_FORE = vec2(5.5,55.);
const float SS_PUSH = 1.2; // 주인공 자리에서 화면을 채우는 몸을 그을 때 제 굵기에 더하는 몫. ss_meok_at()이 준다
float ss_fore(float metres_){
    return clamp(log(SS_FORE.y/max(metres_,.1))/log(SS_FORE.y/SS_FORE.x),0.,1.25);
}
// 붓의 강약. 긴 숨에 짧은 숨을 얹어 굵어졌다 가늘어지고 군데군데 끊긴다. 0에 가까우면 붓이 뜬 자리다.
// 눈앞에서는 가는 자리도 반은 눌러 획이 이어진다. 굵은 자리와는 두 배 남짓 차이가 남는다.
float ss_touch(vec3 at_,float metres_){
    float hand_=clamp(.66+.36*ss_wrist(at_,metres_)+.48*ss_wrist(at_*3.1+4.7,metres_),0.,1.3);
    return mix(hand_,.5+.5*hand_,smoothstep(0.,.5,ss_fore(metres_)));
}
// 줄기와 바위는 앞뒤 두 겹이 포개지므로 땅보다 가늘게 긋는다. 잔가지와 화면에서 작은 돌은 두르지 않는다.
// half_: the radius of the limb in the same pixels.
float ss_limb(float metres_,float half_){
    return min(.8*ss_brush(metres_),.3+.3*half_)*smoothstep(2.5,7.,half_)*(1.-smoothstep(110.,170.,metres_));
}
// 먼 먹은 묽어질 뿐 푸르러지지 않는다. The air takes its strength, whatever the weather behind it.
vec3 ss_sumi(float metres_){
    return mix(vec3(.385,.385,.385),SS_MEOK,exp(-metres_/110.));
}
float ss_load(float metres_){
    return .38+.34*exp(-metres_/80.);
}
// Metres from the lens to what is painted at that spot of the page.
float ss_deep(vec2 uv_,mat4 lens_){
    return lens_[3][2]/(textureLod(page_depth,uv_,0.).r*2.-1.+lens_[2][2]);
}
// How much of a ring round the spot lies on one form, on what stands between near_ and far_ metres.
float ss_lap(vec2 uv_,vec2 ring_,float near_,float far_,mat4 lens_){
    float lap_=0.;
    for(int i_=0;i_<12;i_++){
        float a_=.5236*float(i_)+.2618;
        float z_=ss_deep(uv_+vec2(cos(a_),sin(a_))*ring_,lens_);
        lap_+=step(near_,z_)*step(z_,far_);
    }
    return lap_/12.;
}
// ---- 한 물체 ----------------------------------------------------------------
// 물체마다 몸을 감싼 상자나 기둥이 하나 있다. 뒤에 칠해진 자리가 제 몸 안이면 시선이 그 몸을 빠져나간 곳부터,
// 제 몸 밖이면 이 자리부터 배경까지의 깊이를 잰다.
// 깊이만 재면 제 몸통 앞의 가지와 먼 산 앞의 가지를 가르지 못한다. 몸은 ink.gd가 재어 적는다.
// 가장 긴 변이 x(m)보다 짧은 물체는 두르지 않는다. 잔돌, 작은 바위, 장작, 소원성취돌이 빠진다.
// y의 석등만 한 것은 가는 붓으로 긋고, 커질수록 붓을 눌러 z의 큰 나무와 바위부터 온 붓으로 긋는다.
const vec3 SS_SIZE = vec3(1.5,2.4,9.);
uniform vec2 ss_stand = vec2(4.5,9.); // 나무 그물의 반지름과 높이(m). 심은 크기는 곱하지 않은 값이다
float ss_big(float size_){
    return smoothstep(SS_SIZE.x,SS_SIZE.y,size_)*mix(.60,1.,smoothstep(SS_SIZE.y,SS_SIZE.z,size_));
}
// 눈에서 이 자리까지를 1로 셀 때 시선이 제 몸을 빠져나가는 곳. 1보다 작지 않다.
// whole_: 세계 → 몸을 감싼 상자를 -1~1로 본 칸.
float ss_past_box(vec3 eye_,vec3 at_,mat4 whole_){
    vec3 from_=(whole_*vec4(eye_,1.)).xyz;
    vec3 way_=(whole_*vec4(at_,1.)).xyz-from_;
    vec3 side_=step(vec3(0.),way_)*2.-1.;
    vec3 out_=(side_-from_)/(side_*max(abs(way_),vec3(.00001)));
    return max(1.,min(out_.x,min(out_.y,out_.z)));
}
// 나무는 밑동에 선 기둥이다. 줄기, 가지, 수관이 함께 쓴다. foot_: 밑동, span_: 반지름과 높이(m).
float ss_past_tree(vec3 eye_,vec3 at_,vec3 foot_,vec2 span_){
    vec3 from_=eye_-foot_;
    vec3 way_=at_-eye_;
    float a_=max(dot(way_.xz,way_.xz),.0001);
    float b_=dot(from_.xz,way_.xz);
    float c_=dot(from_.xz,from_.xz)-span_.x*span_.x;
    float side_=(sqrt(max(b_*b_-a_*c_,0.))-b_)/a_;
    float lid_=abs(way_.y)<.001?1000000.:((way_.y>0.?span_.y:0.)-from_.y)/way_.y;
    return max(1.,min(side_,lid_));
}
// 이 자리에 먹이 얼마나 앉는가, 0..1.2. 길이는 모두 m이고 width_와 clump_만 붓의 픽셀이다.
// own_: 이 자리의 깊이. past_: 제 몸이 끝나는 깊이. gap_: 몸 뒤가 이만큼은 비어야 긋기 시작하고 다섯 배쯤 비면
// 온전히 긋는다. 겹친 산은 그만큼 옅다.
// body_: 고리로 셀 때 제 몸으로 치는 두께. 앞을 지나는 풀과 사람은 그 밖이라 두르지 않는다.
// clump_: 수관처럼 성긴 형태를 한 덩어리로 보는 반지름. 꽉 찬 형태는 0.
float ss_meok_at(vec2 uv_,vec2 page_,float own_,float past_,float width_,float gap_,float body_,float clump_,mat4 lens_,float here_){
    float open_=smoothstep(gap_,5.*gap_,here_-past_);
    width_*=.55+.45*open_;
    if(open_<.02||width_<.25)return 0.;
    vec2 px_=vec2(page_.y/720.)/page_;
    float near_=own_-body_;
    float far_=min(here_-gap_,max(own_+body_,past_));
    // 눈앞에 크게 선 몸은 붓을 누른다. 거리만 따르면 가는 기둥과 밧줄 곁까지 굵어지므로, 고리 둘로 이 자리에 보이는
    // 몸의 폭을 어림해 그만큼만 준다. 40 px 기둥은 제 굵기이고 150 px쯤부터 다 누른다. 수관은 잎 사이가 메워져 뺀다.
    // 눈 쪽으로 나온 배도 제 몸이라 앞으로는 거리의 3할까지 센다. 더 가까운 것은 앞을 지나는 사람과 풀이다.
    float hand_=width_/ss_brush(own_);
    float fore_=clump_>0.?0.:ss_fore(own_);
    if(fore_>0.){
        float stout_=ss_lap(uv_,48.*px_,.7*own_,far_,lens_)+ss_lap(uv_,144.*px_,.7*own_,far_,lens_);
        width_*=1.+SS_PUSH*fore_*smoothstep(.3,1.,stout_);
    }
    // Two rings, so that the outer side of the line thins out instead of ending like a cut.
    float ink_=smoothstep(.06,.30,.5*(ss_lap(uv_,1.4*width_*px_,near_,far_,lens_)+ss_lap(uv_,.8*width_*px_,near_,far_,lens_)));
    if(ink_<=0.)return 0.;
    // 넓은 고리로 곁의 덩어리를 본다. 풀잎과 낱잎은 덩어리가 작고, 잎 사이 틈과 움푹한 모서리는 둘레가 이미 찼다. 둘 다 넘긴다.
    float reach_=clump_>0.?clamp(clump_,6.,60.):max(6.,2.8*width_);
    float mass_=ss_lap(uv_,reach_*px_,near_,far_,lens_);
    if(clump_>0.){
        // 잎판은 여러 겹이 포개져 먹이 쌓인다. 한 겹을 묽게 두고, 멀어지면 수관부터 붓을 거둔다.
        ink_*=.40*smoothstep(.10,.24,mass_)*(1.-smoothstep(.46,.62,mass_))*(1.-smoothstep(50.,130.,own_));
    }else{
        ink_*=mix(smoothstep(.26,.36,mass_),1.,smoothstep(40.,90.,own_))*(1.-smoothstep(.56,.70,mass_));
    }
    // 농담. 붓을 누른 굵은 자리는 먹이 고이고, 들린 가는 자리는 묽어지다 끊긴다. 눈앞의 묽은 자리에는 먹빛을 남긴다.
    float tide_=mix(mix(.55,.8,smoothstep(0.,.5,fore_)),1.12,smoothstep(.12,.95,hand_));
    return ink_*open_*tide_*smoothstep(.25,.95,width_);
}
// 나무의 먹. eye_: 눈, at_: 이 자리, foot_: 밑동의 자리와 심은 크기.
float ss_meok_tree(vec2 uv_,vec2 page_,float own_,vec3 eye_,vec3 at_,vec4 foot_,float width_,float gap_,float body_,float clump_,mat4 lens_){
    width_*=ss_big(foot_.w*max(2.*ss_stand.x,ss_stand.y));
    if(width_<.25)return 0.;
    float here_=ss_deep(uv_,lens_);
    if(here_-own_<=gap_)return 0.;
    vec2 span_=ss_stand*foot_.w;
    vec3 back_=mix(eye_,at_,here_/own_)-foot_.xyz; // 배경으로 칠해진 자리를 밑동에서 본 것
    // 밑동 둘레에는 줄기뿐이다. 수관 아래로 보이는 땅과 벼랑은 제 몸이 아니다.
    float mine_=step(length(back_.xz),span_.x*mix(.14,1.,smoothstep(0.,.35,back_.y/span_.y)));
    float past_=own_*mix(1.,ss_past_tree(eye_,at_,foot_.xyz,span_),mine_);
    return ss_meok_at(uv_,page_,own_,past_,width_,gap_,body_,clump_,lens_,here_);
}
// clip_ moved px_ pixels along the normal as it lies on the page.
vec4 ss_swell(vec4 clip_,vec3 n_,float px_,mat4 lens_,vec2 page_){
    vec2 way_=vec2(lens_[0][0]*n_.x,lens_[1][1]*n_.y)*page_;
    way_/=max(length(way_),.00001);
    clip_.xy+=way_*(px_*page_.y/720.)*2./page_*clip_.w;
    return clip_;
}
// Pixels of that page covered by size_ metres.
float ss_span(float size_,float metres_,mat4 lens_){
    return size_*abs(lens_[1][1])*360./max(metres_,.1);
}
#endif
vec2 ss_hash(vec2 c_){
    vec3 a_=fract(vec3(c_.xyx)*vec3(.1031,.1030,.0973));
    a_+=dot(a_,a_.yzx+33.33);
    return fract((a_.xx+a_.yz)*a_.zy);
}
float ss_dot_cell(vec2 at_,float r_){
    vec2 h_=ss_hash(floor(at_));
    vec2 o_=fract(at_)-.5-.30*(h_-.5);
    o_=vec2(o_.x+.35*o_.y,o_.y*1.55);
    float s_=r_*(.55+.90*h_.x);
    return (1.-smoothstep(s_-.04,s_+.06,length(o_)))*step(.32,h_.y);
}
// Taejeom. Moss dots of one size on the page.
float ss_dots(vec2 m_,float metres_,float size_){
    float page_=ss_page(metres_);
    float oct_=floor(page_);
    float t_=page_-oct_;
    vec2 at_=m_*(exp2(-oct_)/size_);
    float a_=ss_dot_cell(at_+vec2(17.3,5.1)*oct_,.18*(1.-t_))*smoothstep(0.,.3,1.-t_);
    float b_=ss_dot_cell(at_*.5+vec2(17.3,5.1)*(oct_+1.),.18*t_)*smoothstep(0.,.3,t_);
    return max(a_,b_);
}

// ---- light ----------------------------------------------------------------
// The sun is added after display encoding. This is the inverse, so that a
// sunlit surface arrives on `lit_` and a shadowed one on `dark_`.
vec3 ss_direct(vec3 lit_,vec3 dark_){
    return 1.857*SS_GLOW*pow(max(lit_-dark_,vec3(0.)),vec3(1.64));
}

// ---- space ----------------------------------------------------------------
// 골 안개의 윗선이 오르내리는 폭(m). 스무 걸음이 넘는 완만한 굽이만 있고 골바람을 따라 걸음걸이로 흘러간다.
// 높이에 따른 무늬를 넣으면 먼 벽에서 지층처럼 읽힌다. 네 철의 공기(ss_veil, fl_veil, mon_veil, dusk_veil)가 함께 읽는다.
float ss_bank(vec3 at_){
    return 7.*clamp((textureLod(paper,(at_.xz-vec2(1.72,.81)*TIME)*.0027+vec2(.31,.17),5.).r-.57)*8.,-1.,1.);
}
// Blue above, bright below. Two different things happen with distance.
// Air: a far mountain is one pull of clear azure, darker than the sky behind it.
// Mist: sunlit vapour lying on the floor of each valley, not at one altitude of
// the map. Crests keep their marks. RGB = what covers the colour, A = how much.
vec4 ss_veil(vec3 at_,float metres_){
    vec4 g_=textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.);
    float h_=at_.y-g_.r+ss_bank(at_);
    float cold_=clamp(g_.b,0.,1.);
    float still_=clamp(g_.b-1.,0.,1.);
    // It climbs to the waist of its own mountain, a tall one or a low one.
    float waist_=clamp(.56*g_.g,12.,64.);
    float low_=(.68*smoothstep(32.,128.,metres_)+.12*smoothstep(170.,420.,metres_))
        *(1.-smoothstep(.26*waist_,.88*waist_,h_))*smoothstep(8.,28.,g_.g);
    float air_=.76*(1.-exp(-max(metres_-26.,0.)/290.));
    air_*=1.-.16*smoothstep(24.,90.,h_);
    // 맑은 날의 먼 산은 하늘빛이 아니라 옥빛이다. 석록에 쪽을 섞은 물감이 물러날수록 묽어진다.
    vec3 mist_=mix(vec3(.850,.930,.932),vec3(.900,.955,.985),cold_);
    vec3 far_=mix(vec3(.468,.725,.800),vec3(.590,.795,.965),cold_);
    // 눈 덮인 산줄기 너머의 공기는 푸르지 않고 밝은 청회색이다.
    mist_=mix(mist_,vec3(.930,.955,.985),still_);
    far_=mix(far_,vec3(.640,.760,.890),still_);
    // The farther the clearer: past 260 m the jade thins towards that of the ranges behind.
    far_=mix(far_,mix(vec3(.590,.795,.845),vec3(.695,.800,.905),still_),smoothstep(260.,820.,metres_));
    float a_=1.-(1.-air_)*(1.-low_);
    return vec4((far_*air_*(1.-low_)+mist_*low_)/max(a_,.0001),a_);
}
float ss_frost(vec3 at_){
    return clamp(textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.).b,0.,1.);
}
// Height above the floor of the same valley, in metres.
float ss_rise(vec3 at_){
    return at_.y-textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.).r;
}
#endif
