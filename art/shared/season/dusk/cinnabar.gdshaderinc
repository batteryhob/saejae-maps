// 식어 가는 숯의 빛깔. 0 먹에 잠긴 검붉은 자리, .35 암적색, .6 짙은 주홍, .8 주황, .95 금빛, 1.1 가장 단 속의 황백
vec3 cinna_hue(float heat_){
    vec3 m_=mix(vec3(.075,.030,.032),vec3(.250,.042,.036),smoothstep(.02,.26,heat_));
    m_=mix(m_,vec3(.520,.072,.038),smoothstep(.22,.48,heat_));
    m_=mix(m_,vec3(.830,.180,.055),smoothstep(.46,.72,heat_));
    m_=mix(m_,vec3(.985,.470,.125),smoothstep(.72,.94,heat_));
    return mix(m_,vec3(1.,.860,.540),smoothstep(.96,1.16,heat_));
}
// 다 식은 숯. 0 틈과 그을음, 1 재가 앉은 면
vec3 cinna_dull(float ash_){
    return vec3(.034,.024,.028)+vec3(.090,.080,.086)*ash_;
}
vec3 cinna_dice(vec3 c_){
    c_=fract(c_*vec3(.1031,.1030,.0973));
    c_+=dot(c_,c_.yxz+33.33);
    return fract((c_.xxy+c_.yxx)*c_.zyx);
}
float cinna_seed(vec3 c_){
    c_=fract(c_*.1031);
    c_+=dot(c_,c_.zyx+31.32);
    return fract((c_.x+c_.y)*c_.z);
}
// 방향이 없는 얼룩, -.5..+.5
float cinna_haze(vec3 at_){
    vec3 i_=floor(at_);
    vec3 f_=at_-i_;
    f_=f_*f_*(3.-2.*f_);
    float a_=mix(mix(cinna_seed(i_),cinna_seed(i_+vec3(1.,0.,0.)),f_.x),
        mix(cinna_seed(i_+vec3(0.,1.,0.)),cinna_seed(i_+vec3(1.,1.,0.)),f_.x),f_.y);
    float b_=mix(mix(cinna_seed(i_+vec3(0.,0.,1.)),cinna_seed(i_+vec3(1.,0.,1.)),f_.x),
        mix(cinna_seed(i_+vec3(0.,1.,1.)),cinna_seed(i_+vec3(1.,1.,1.)),f_.x),f_.y);
    return mix(a_,b_,f_.z)-.5;
}
// 숯이 한 번 달았다 사위는 숨, 0..1. 때와 세기를 숨마다 새로 뽑으므로 박자가 되풀이되지 않는다.
// x 단 정도. rush_초에 달아올라 fade_초쯤에 걸쳐 사윈다. y 뒤늦게 올라와 갑절 오래 남는 잔광
vec2 cinna_puff(vec3 own_,float span_,float rush_,float fade_,float time_){
    float t_=time_/span_+13.*own_.x;
    float i_=floor(t_);
    vec2 a_=vec2(0.);
    for(int k_=0;k_<=1;k_++){
        vec2 r_=fract((i_-float(k_))*vec2(.7549,.5698)+7.*own_.yz);
        r_=fract(vec2(43.7,31.7)*r_.x*r_.y+vec2(5.3,9.1)*r_.yx);
        float s_=(t_-i_+float(k_)-.55*r_.x)*span_; // 달기 시작한 뒤로 흐른 초
        vec2 b_=vec2(1.,1.8)*rush_;
        a_=max(a_,mix(.2,1.,r_.y)*smoothstep(vec2(0.),b_,vec2(s_))*exp(-max(s_-b_,0.)/(vec2(1.,1.9)*fade_))*(1.-smoothstep(.9,1.45,s_/span_)));
    }
    return a_;
}
// 무리 속을 드나드는 바람. 한 아름마다 제 때에 달고 식어 한 획 안에서도 열이 엇갈린다. 자리는 붙박이고 세기만 바뀌므로 흐르지 않는다
vec2 cinna_draft(vec3 at_,float time_){
    vec3 i_=floor(at_);
    vec3 f_=at_-i_;
    f_=f_*f_*(3.-2.*f_);
    vec3 sum_=vec3(0.);
    for(int z_=0;z_<=1;z_++)for(int y_=0;y_<=1;y_++)for(int x_=0;x_<=1;x_++){
        vec3 g_=vec3(float(x_),float(y_),float(z_));
        vec3 w_=mix(1.-f_,f_,g_);
        float k_=w_.x*w_.y*w_.z;
        k_*=k_; // 가까운 하나가 앞서야 이웃한 숨이 서로 뭉개지지 않는다
        if(k_<.0004)continue;
        vec3 h_=cinna_dice(i_+g_+vec3(23.,47.,11.));
        sum_+=k_*vec3(cinna_puff(h_,mix(2.,3.6,h_.z),.60,1.15,time_),1.);
    }
    return sum_.xy/sum_.z;
}
// 비탈에 쌓인 불 무리. 무너진 숯은 아래로 처지므로 위는 목이 좁고 성기며 아래 배에 무게가 실린다. 화면이 아니라 땅의
// 등고선, 내리막, 바위 속(slope_)으로 재므로 비탈이 기울고 굽는 대로 함께 눕는다. 더 흘러내리지 못하는 발치(flat_)에서는 옆으로 낮게 퍼진다.
// x 불의 세기, 무리 밖은 0. y 그 무리의 숨. z 무리의 테두리를 조금 넘어 번지는 빛
vec3 cinna_heap(vec3 at_,mat3 turn_,mat3 slope_,float cell_,vec2 wide_,vec2 long_,float salt_,float want_,float slim_,float flat_,float time_){
    vec3 q_=turn_*at_/cell_+salt_;
    vec3 i_=floor(q_-.5);
    float top_=0.;
    float all_=0.;
    float sway_=0.;
    float ring_=0.;
    for(int z_=0;z_<=1;z_++)for(int y_=0;y_<=1;y_++)for(int x_=0;x_<=1;x_++){
        vec3 k_=i_+vec3(float(x_),float(y_),float(z_));
        vec3 g_=cinna_dice(k_+vec3(31.,7.,53.));
        float here_=smoothstep(g_.y*.55,g_.y*.55+.22,want_);
        if(here_<.01)continue;
        vec3 h_=cinna_dice(k_);
        vec3 c_=q_-k_-.5-.60*(h_-.5);
        vec3 o_=(c_*cell_*turn_)*slope_;
        float w_=mix(wide_.x,wide_.y,g_.x);
        float l_=w_*mix(long_.x,long_.y,fract(5.7*h_.x+3.3*g_.z))*(1.-.66*slim_);
        o_.x+=.36*(h_.y-.5)*o_.y+.15*w_*sin(1.9*o_.y/w_+6.2832*g_.z); // 곧게 떨어지지 않고 저마다 비껴 처진다
        o_.y+=.13*w_*sin(2.7*o_.x/w_+6.2832*h_.x);
        o_.y-=.5*(l_-.85*w_)*(1.-flat_); // 배가 칸의 가운데보다 아래에 온다
        float s_=o_.y/mix(o_.y<0.?l_:.85*w_,.75*w_,flat_);
        float neck_=mix(mix(.24,1.,smoothstep(-.85,-.02,s_)),1.7,flat_);
        float r_=o_.x/(w_*neck_);
        float far_=sqrt(r_*r_+s_*s_);
        if(far_>1.38)continue;
        float own_=here_*mix(.95,1.40,h_.z*h_.z)*(1.-smoothstep(0.,1.02,far_));
        own_*=(1.-.22*(1.-flat_)*smoothstep(0.,.8,-s_))*(1.-smoothstep(.42,.68,abs(o_.z)/cell_));
        top_=max(top_,own_);
        all_+=own_;
        vec2 puff_=cinna_puff(vec3(h_.y,g_.z,h_.x),mix(3.,5.,g_.z),.95,1.8,time_);
        sway_+=own_*puff_.x;
        far_=1.-smoothstep(.80,1.38,far_);
        c_=abs(c_);
        ring_=max(ring_,here_*puff_.y*far_*far_*(1.-smoothstep(.50,.70,max(c_.x,max(c_.y,c_.z)))));
    }
    return vec3(top_+.20*(all_-top_),sway_/max(all_,.05),ring_);
}
// 한두 줌씩 따로 떨어진 불씨. 획이 굽고 갈라지는 데(nook_)에 잦다
float cinna_crumb(vec3 at_,mat3 turn_,float nook_){
    vec3 q_=turn_*at_/1.3+29.;
    vec3 i_=floor(q_);
    vec3 h_=cinna_dice(i_);
    vec3 g_=cinna_dice(i_+vec3(17.,43.,5.));
    float r_=mix(.12,.34,g_.x*g_.x);
    vec3 o_=(fract(q_)-.5-(h_-.5)*(1.-2.*r_))/r_;
    return mix(.8,1.7,g_.z)*(1.-smoothstep(.10,.98,length(o_)))*smoothstep(g_.y,g_.y+.15,nook_);
}
// 맞붙은 숯조각 한 켜. 입체로 쪼갠 덩어리를 바위의 면이 자른 단면이라 면이 어느 쪽으로 기울고 꺾여도 눕거나 늘어지지 않는다.
// gild_ 조각 하나가 잠깐 금빛으로 달 때의 폭. x 그 조각이 단 정도, y 틈을 뺀 조각의 몸, z 주사위, w 식은 겉에 앉은 재
vec4 cinna_coal(vec3 at_,vec3 dx_,vec3 dy_,float now_,float rise_,float grain_,float gild_,float time_){
    vec3 i_=floor(at_);
    vec3 f_=at_-i_;
    float a_=9.;
    float b_=9.;
    vec3 ra_=vec3(0.);
    vec3 rb_=vec3(1.);
    vec3 ha_=vec3(0.);
    vec3 hb_=vec3(0.);
    for(int z_=-1;z_<=1;z_++)for(int y_=-1;y_<=1;y_++)for(int x_=-1;x_<=1;x_++){
        vec3 g_=vec3(float(x_),float(y_),float(z_));
        vec3 h_=cinna_dice(i_+g_);
        vec3 r_=g_+h_-f_;
        float d_=dot(r_,r_)-.30*fract(7.3*h_.x+3.1*h_.y); // 조각의 크기가 저마다 다르다
        if(d_<a_){b_=a_; rb_=ra_; hb_=ha_; a_=d_; ra_=r_; ha_=h_;}
        else if(d_<b_){b_=d_; rb_=r_; hb_=h_;}
    }
    vec3 w_=rb_-ra_;
    float l_=max(length(w_),.001);
    float rim_=.5*(b_-a_)/l_+.12*grain_;
    float soft_=.6*(abs(dot(w_,dx_))+abs(dot(w_,dy_)))/l_;
    float gap_=fract(5.3*(ha_.z+hb_.z)); // 두 조각이 나눠 갖는 틈. 붙은 데도 있고 벌어진 데도 있다
    gap_=.012+.080*gap_*gap_;
    float lit_=smoothstep(.95*ha_.x,.95*ha_.x+.20,min(.34+.72*now_,.90)); // 뜨거운 데서도 열에 한둘은 검다
    float t_=lit_*(rise_+.46*(ha_.y-.52));
    t_-=.20*(1.-smoothstep(0.,.20,rim_))+.28*(dot(ra_,ra_)-.22)+.20*max(grain_,0.);
    t_+=lit_*gild_*cinna_puff(fract(ha_.yzx*vec3(3.7,5.1,7.9)),mix(2.2,4.6,ha_.z),.22,mix(.40,1.10,ha_.x),time_).x;
    t_=min(t_,.90+.35*(t_-.90));
    float dust_=fract(9.7*ha_.y+5.3*ha_.z);
    return vec4(t_,smoothstep(gap_-soft_,gap_+.02+soft_,rim_),ha_.z,dust_*dust_*clamp(.55-.9*ra_.y+.8*grain_,0.,1.));
}
// n_ 면의 법선, want_ 그 획에 실린 정도, nook_ 획이 굽고 갈라진 정도, glut_ 그 자리에 더 고인 열, look_ 면이 눈을 보는 정도
vec4 dusk_cinnabar(vec3 at_,vec3 dx_,vec3 dy_,vec3 n_,float want_,float nook_,float glut_,float look_,float time_){
    const mat3 turn_=mat3(vec3(0.,.8,.6),vec3(-.8,.36,-.48),vec3(-.6,-.48,.64));
    float step_=mix(sqrt(length(dx_)*length(dy_)),max(length(dx_),length(dy_)),.35); // 한 점이 덮는 크기. 낮게 비껴 본 바닥에서도 숯이 콩알처럼 커지지 않는다
    vec3 bent_=at_+.15*sin(at_.yzx*2.1+vec3(1.,4.,2.))+.09*sin(at_.zxy*5.3+vec3(3.,0.,5.));
    vec3 fall_=vec3(n_.x*n_.y,n_.y*n_.y-1.,n_.z*n_.y); // 이 자리의 내리막
    fall_/=max(length(fall_),.05);
    mat3 slope_=mat3(cross(n_,fall_),fall_,n_);
    float flat_=smoothstep(.78,.92,n_.y);
    want_*=smoothstep(-.17,.03,cinna_haze(turn_*at_*.12+70.6)); // 한 획이 능선에서 발치까지 다 타지 않는다. 여남은 걸음마다 꺼진 데가 있다
    float slim_=smoothstep(.35,.85,nook_); // 가는 획에서는 꼬리를 접는다. 길게 처진 채 획을 채우면 불이 줄로 선다
    vec3 big_=cinna_heap(bent_,turn_,slope_,3.9,vec2(1.05,1.70),vec2(2.4,3.8),40.1,want_,slim_,flat_,time_);
    vec3 few_=cinna_heap(bent_.yzx,turn_,mat3(slope_[0].yzx,slope_[1].yzx,slope_[2].yzx),2.4,vec2(.50,.92),vec2(2.4,3.8),17.,want_,slim_,flat_,time_);
    few_.x*=1.-.75*smoothstep(.10,.55,big_.x); // 큰 무리의 식은 꼬리에 작은 무리의 단 배가 겹치지 않는다
    float own_=max(max(big_.x,few_.x)+.20*min(big_.x,few_.x),cinna_crumb(at_,turn_,nook_*(1.-smoothstep(.03,.08,step_))));
    float in_=smoothstep(0.,.25,own_+max(glut_,0.)); // 불 무리의 안. 밖에서는 숯이 먹을 덮지 않아 붓결이 그대로 남는다
    float heat_=own_+glut_-.65+.15*in_;
    vec3 q_=turn_*at_;
    vec3 k_=turn_*q_;
    float ink_=smoothstep(.02,.20,want_);
    heat_+=mix(.70,1.,ink_)*(cinna_haze(q_*1.45+3.1)*(1.-.4*smoothstep(.03,.10,step_)-.6*smoothstep(.20,.55,step_))+.75*cinna_haze(k_*4.1+7.7)*(1.-smoothstep(.04,.12,step_)));
    // 무리가 달 때 바로 곁의 먹에 번졌다가 숨이 잦으면 거두어지는 붉은 잔광. 숯과 같은 얼룩을 따르고 흰 바위에는 앉지 않는다
    float glow_=max(big_.z,.8*few_.z)*smoothstep(-.95,-.30,heat_)*ink_;
    if(heat_<-.50 && glow_<.004)return vec4(0.);
    vec2 draft_=cinna_draft(q_/.78+61.3,time_);
    glow_*=smoothstep(.10,.80,draft_.y);
    vec4 sum_=vec4(vec3(.170,.026,.013),.20)*glow_;
    if(heat_<-.50)return sum_;
    float close_=1.-smoothstep(.012,.030,step_);
    float grain_=close_>.01?close_*cinna_haze(q_*37.):0.;
    q_+=.016*vec3(sin(q_.y*21.+1.),sin(q_.z*19.+2.),sin(q_.x*20.+3.));
    k_=turn_*q_;
    vec3 qx_=turn_*dx_;
    vec3 qy_=turn_*dy_;
    float still_=heat_-.50*(1.-smoothstep(.06,.38,look_)); // 눕혀 볼수록 숯의 겉이 속을 가린다
    still_=min(still_,.72+.20*still_);
    // 그 자리의 바람에 무리 전체의 숨을 얹는다. 오르내림의 가운데가 still_이라 시간을 두고 보면 앞서 잡은 불의 세기와 같다.
    // 조각이 한 점보다 작아지는 먼 데서는 폭을 키워 무리째 숨 쉬는 것이 보이게 한다
    float air_=mix(draft_.x,(big_.x*big_.y+few_.x*few_.y)/max(big_.x+few_.x,.05),.33*smoothstep(.02,.30,big_.x+few_.x));
    float wide_=smoothstep(.03,.10,step_);
    float core_=smoothstep(.50,.95,still_);
    float now_=still_+(mix(.78,1.08,wide_)+.20*core_)*(air_-mix(.335,.315,wide_)+.05*core_)*smoothstep(-.25,.35,heat_);
    float gild_=mix(.16,.46,smoothstep(.12,.60,air_));
    float x_=max(min(now_,.76+.20*now_),0.); // 가장 단 데도 금빛은 몇 조각뿐이다
    float rise_=(.16+.28*x_+.40*x_*x_)*(1.+.34*smoothstep(.022,.070,step_)); // 먼 무리는 배의 열이 한 덩이로 뭉쳐 보인다

    // 큰 숯 두 켜. 멀어지면 손바닥만 한 조각이 한 점보다 작아지므로 그 자리의 아름드리 덩이로 넘긴다
    float far_=smoothstep(.22,.50,step_/.21);
    vec4 chip_=vec4(0.,0.,.5,0.);
    if(far_<.99)chip_=cinna_coal(q_/.21,qx_/.21,qy_/.21,now_,rise_,grain_,gild_,time_);
    if(far_>.01){
        vec4 clod_=cinna_coal(q_/.48+5.,qx_/.48,qy_/.48,now_,.84*rise_,0.,gild_,time_);
        clod_=mix(clod_,vec4(.70*rise_,.62,.5,.2),smoothstep(.22,.60,step_/.48));
        chip_=mix(chip_,clod_,far_);
    }
    // 그 위에 포개진 잔 숯
    float near_=1.-smoothstep(.22,.55,step_/.08);
    vec4 bit_=vec4(0.,0.,.5,0.);
    if(near_>.01)bit_=cinna_coal(k_/.08+11.,turn_*qx_/.08,turn_*qy_/.08,now_-.10,rise_+.05,1.3*grain_,gild_,time_);
    // 번진 열. 무리 밑은 붓결까지 덮은 검은 숯이고 가장자리는 조각째 끊긴다. 그 둘레의 먹에는 붉은 기만 돈다
    float bed_=.90*in_*smoothstep(-.10,.06+.10*far_,heat_+.20*(chip_.z-.5)+.30*near_*(bit_.z-.5)+.30*grain_-.12*far_);
    float lone_=mix(smoothstep(.15,.60,bed_),1.,ink_); // 먹이 없는 흰 바닥에서는 숯바닥을 벗어난 조각이 없다
    float warm_=smoothstep(-.50,.20,now_);
    sum_=sum_*(1.-.30*warm_)+vec4(vec3(.105,.020,.013)*(.50+1.2*draft_.y),.30)*warm_;
    sum_=sum_*(1.-bed_)+vec4(mix(cinna_dull(chip_.w*chip_.y),cinna_hue(.10+.22*now_),.55*smoothstep(-.10,.90,now_))*bed_,bed_);
    float take_=lone_*chip_.y*smoothstep(.02,.12,chip_.x)*smoothstep(-.45,-.10,heat_);
    sum_=sum_*(1.-take_)+vec4(cinna_hue(chip_.x)*take_,take_);
    // 잔 숯은 검은 것과 단 것이 섞인다
    lone_*=smoothstep(-.22,.05,heat_);
    take_=lone_*near_*bit_.y*step(bit_.z,.60);
    sum_=sum_*(1.-take_)+vec4(mix(cinna_dull(bit_.w),cinna_hue(bit_.x),smoothstep(.02,.14,bit_.x))*take_,take_);
    // 부스러기. 한 칸에 많아야 한 낱이고 모가 났다. 뜨거운 데서는 단 것만 남는다
    near_=lone_*(1.-smoothstep(.22,.50,step_/.046));
    if(near_>.01){
        vec3 p_=(turn_*k_)/.046;
        vec3 i_=floor(p_);
        vec3 h_=cinna_dice(i_+vec3(3.,41.,19.));
        vec3 g_=cinna_dice(i_+vec3(61.,5.,23.));
        float r_=mix(.14,.46,g_.x*g_.x);
        vec3 c_=fract(p_)-.5-(h_-.5)*(1.-2.*r_);
        vec3 v_=normalize(g_-.5+.001);
        c_=abs(c_-2.*v_*dot(v_,c_));
        float s_=max(max(c_.x+.45*c_.y,c_.y+.45*c_.z),c_.z+.45*c_.x)/r_;
        float soft_=.7*step_/(.046*r_);
        float hot_=smoothstep(.95*g_.y,.95*g_.y+.2,-.05+.80*now_)*(rise_+.14+.50*(h_.x-.45))-.18*s_;
        float live_=smoothstep(.02,.14,hot_);
        take_=near_*(1.-smoothstep(1.-soft_,1.+soft_,s_+.6*grain_))*step(h_.y,.62)*mix(1.-.9*smoothstep(.25,.70,still_),1.,live_);
        sum_=sum_*(1.-take_)+vec4(mix(cinna_dull(g_.z*g_.z*(1.-.7*s_)),cinna_hue(hot_),live_)*take_,take_);
    }
    return sum_;
}
