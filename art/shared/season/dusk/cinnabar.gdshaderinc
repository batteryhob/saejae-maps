// 농묵의 획에 실린 주홍 불티. 먹을 그은 붓에 묻어 온 불씨라 바위의 면에 납작하게 붙은 채 식어 간다. 따로 세운 조각도, 카메라를 보고 도는 것도 없다.
// 낱의 자리, 크기, 꼴은 세계 좌표의 칸과 그 면의 법선에서만 나온다. 눈이 다가가거나 비켜 서도 같은 낱이 같은 바위에 남고, 시간은 밝기만
// 바꾼다. 어느 획에 얼마나 실렸는지는 부르는 쪽(hills)이 구워 둔 획(sumi의 B)에서 읽어 넘긴다. fall_wash.gdshaderinc 다음에 부른다(fw_nib).

// 식어 가는 불씨의 빛깔. 0 먹에 잠긴 검붉은 자리, .4 짙은 주홍, .65 주황, .85 금빛, 1 작은 심의 밝은 금
vec3 cinna_hue(float heat_){
    vec3 m_=mix(vec3(.190,.026,.022),vec3(.640,.108,.045),smoothstep(.10,.42,heat_));
    m_=mix(m_,vec3(.965,.345,.080),smoothstep(.38,.66,heat_));
    m_=mix(m_,vec3(1.,.680,.235),smoothstep(.64,.86,heat_));
    return mix(m_,vec3(1.,.885,.530),smoothstep(.86,1.05,heat_));
}
// 저마다 달아올랐다 사그라든다, 0..1. 낱마다 주기(3~9초)와 때가 다르고, 고갯바람이 훑고 지나가면 함께 조금 더 단다
float cinna_pulse(vec2 dice_,vec3 where_,float time_){
    float own_=6.2832*(time_/mix(3.1,8.8,dice_.x)+dice_.y);
    return clamp(.5+.42*sin(own_+.5*sin(own_))+.16*sin(.80*time_-dot(where_,vec3(.31,.22,.14))),0.,1.);
}
// 한 칸에 많아야 한 낱을 찍는다. at_ 면 위의 자리(m), lay_ 그 자리를 [획을 가로질러, 획을 따라] 잰 길이로 옮기는 식, foot_ 화면에서 옆과 아래로
// 한 점 갈 때의 걸음(xy와 zw, 같은 두 쪽), cell_ 칸, fat_ 반너비의 범위, long_ 길이가 너비의 몇 배인지의 범위, lean_ 칸 안에서 획이 눕는 정도(벽에서는
// 거의 서고 누운 면에서는 어느 쪽이든 간다), dry_ 0이면 아래가 무거운 점이고 1이면 한지의 결에 털이 갈라진 비백, lift_ 붓이 들린 정도, want_ 실린 정도.
// 심은 작고 뜨겁고 가장자리로 식는다. 그 위를 재가 군데군데 덮어 반쯤 깨진 꼴로 남는다. 돌려주는 rgb에는 a가 곱해져 있다.
vec4 cinna_mark(vec2 at_,mat2 lay_,vec4 foot_,vec2 cell_,vec2 fat_,vec2 long_,float lean_,float dry_,float lift_,float want_,float salt_,vec3 where_,float time_){
    vec2 q_=at_/cell_;
    q_.y+=5.*ss_hash(vec2(floor(q_.x),salt_)).y; // 줄마다 어긋나게 쌓아 바둑판이 서지 않는다
    vec2 i_=floor(q_)+salt_*vec2(17.,29.);
    vec2 h_=ss_hash(i_);
    vec2 g_=ss_hash(i_+vec2(31.7,11.3));
    vec2 k_=ss_hash(i_+vec2(7.1,53.9));
    vec2 step_=vec2(length(foot_.xz),length(foot_.yw)); // 화면 한 점이 덮는 자리
    float far_=smoothstep(.35,.75,max(step_.x/cell_.x,step_.y/cell_.y));
    float here_=smoothstep(k_.x,k_.x+.05,want_);
    if(here_*(1.-far_)+far_<.004)return vec4(0.);
    float a_=mix(fat_.x,fat_.y,h_.x*h_.x);
    float b_=a_*mix(long_.x,long_.y,g_.x);
    vec2 room_=max(.48-vec2(a_+lean_*b_,b_)/cell_,vec2(0.)); // 낱은 제 칸 안에 온전히 든다
    vec2 m_=lay_*((fract(q_)-.5-(2.*vec2(h_.y,g_.y)-1.)*room_)*cell_);
    // 화면 한 점보다 가는 낱은 한 점까지 넓히고 그만큼 옅게 한다. 걸어도 깜박이지 않는다
    vec2 wide_=sqrt(vec2(a_*a_,b_*b_)+.30*step_*step_);
    vec2 s_=m_/wide_;
    float soft_=clamp(.60*max(step_.x/wide_.x,step_.y/wide_.y),.07,.75);
    float close_=smoothstep(1.1,3.2,a_/max(step_.x,.0001)); // 낱의 속이 보이는 거리
    vec2 nib_=mix(vec2(.50,2.4),vec2(1.15,8.5),dry_);
    float hair_=clamp((textureGrad(paper,fw_nib(m_,nib_)+vec2(5.3,3.7)*k_,fw_nib(foot_.xy,nib_),fw_nib(foot_.zw,nib_)).r-.57)*4.2,-1.,1.);
    float r_=length(vec2(s_.x/(1.-.34*s_.y),s_.y))-.34*hair_;
    float rim_=pow(abs(s_.x),3.)+pow(abs(s_.y),2.6);
    float torn_=smoothstep(-.16-.4*soft_,.16+.4*soft_,.78*hair_+.52-1.35*rim_-1.7*lift_)*(1.-smoothstep(1.-.5*soft_,1.+soft_,max(abs(s_.x),abs(s_.y))));
    float body_=mix(1.-smoothstep(1.-soft_,1.+soft_,r_),torn_,step(.5,dry_));
    // 온도. 뜨거운 심은 몇 낱뿐이고 대개는 식어 가는 주홍이다
    float fire_=.36+.68*pow(k_.y,2.8);
    float heat_=fire_;
    float crust_=0.;
    if(close_>.01){
        vec2 bit_=mix(vec2(.36,.62),vec2(.40,3.4),dry_); // 점 위에는 비늘로, 비백 위에는 결을 따라 앉는다
        float flake_=clamp((textureGrad(paper,fw_nib(m_,bit_)+vec2(3.1,7.3)*g_,fw_nib(foot_.xy,bit_),fw_nib(foot_.zw,bit_)).r-.57)*4.6,-1.,1.);
        crust_=smoothstep(.02,.34,flake_+mix(-.42,.34,h_.y)+.16*dry_);
        float core_=1.-clamp(mix(r_*max(r_,0.),rim_+1.1*s_.x*s_.x,dry_),0.,1.);
        heat_=mix(fire_,fire_*(.34+(.86-.16*dry_)*core_)+(.30+.14*dry_)*(hair_-.10-.10*dry_)*(.4+.6*core_)-.42*crust_,close_);
    }
    float glow_=mix(1.,smoothstep(.07,.25,heat_),close_);
    float now_=heat_*mix(.60,1.08,cinna_pulse(vec2(g_.y,fract(9.7*h_.x+3.1*k_.y)),where_,time_)); // 꼴은 그대로 두고 밝기만 오르내린다
    float take_=here_*body_*glow_*pow(a_*b_/(wide_.x*wide_.y),.62);
    float dust_=.40*here_*body_*crust_*close_*(1.-glow_*smoothstep(.10,.36,heat_)); // 불씨 위에 앉은 재
    vec4 one_=vec4(cinna_hue(now_)*take_,take_)+vec4(vec3(.330,.292,.290)*dust_,dust_)*(1.-take_);
    float mean_=want_*3.*pow(mix(fat_.x,fat_.y,.33),2.)*mix(long_.x,long_.y,.5)/(cell_.x*cell_.y); // 칸이 한 점보다 작아지면 고르게 섞인 값으로 넘긴다
    return mix(one_,vec4(cinna_hue(.50)*mean_,mean_),far_);
}
// 한 면의 일곱 켜. 먼 데서도 읽히는 긴 비백부터 짧은 비백, 점, 잔점까지다
vec4 cinna_sheet(vec2 at_,mat2 lay_,vec4 foot_,float lean_,float lift_,float want_,vec3 where_,float time_){
    vec4 sum_=vec4(0.);
    for(int n_=0;n_<7;n_++){
        vec4 m_;
        if(n_==0)m_=cinna_mark(at_,lay_,foot_,vec2(mix(1.7,5.6,lean_),6.6),vec2(.050,.125),vec2(12.,20.),lean_,1.,lift_,.9*want_,1.,where_,time_);
        else if(n_==1)m_=cinna_mark(at_,lay_,foot_,vec2(mix(.82,2.5,lean_),2.9),vec2(.030,.074),vec2(10.,16.),lean_,1.,lift_,want_,2.,where_,time_);
        else if(n_==2)m_=cinna_mark(at_,lay_,foot_,vec2(mix(.57,1.8,lean_),2.1),vec2(.021,.054),vec2(10.,17.),lean_,1.,lift_,want_,6.,where_,time_);
        else if(n_==3)m_=cinna_mark(at_,lay_,foot_,vec2(mix(.62,1.1,lean_),1.25),vec2(.026,.070),vec2(3.4,7.),lean_,1.,.5*lift_,want_,3.,where_,time_);
        else if(n_==4)m_=cinna_mark(at_,lay_,foot_,vec2(.44,.60),vec2(.017,.050),vec2(1.2,3.6),lean_,0.,0.,want_,4.,where_,time_);
        else if(n_==5)m_=cinna_mark(at_,lay_,foot_,vec2(.31,.40),vec2(.013,.036),vec2(1.,3.2),lean_,0.,0.,want_,7.,where_,time_);
        else m_=cinna_mark(at_,lay_,foot_,vec2(.19,.23),vec2(.008,.022),vec2(1.,2.6),lean_,0.,0.,want_,5.,where_,time_);
        sum_=sum_*(1.-m_.a)+m_;
    }
    return sum_;
}
// 바위의 면에 바로 찍는다. 면이 가장 마주 보는 축에서 칸을 재고, 두 축이 비기는 데서는 양쪽의 낱을 나누어 남겨 이음매가 없다.
// dx_, dy_ 화면에서 옆과 아래로 한 점 갈 때의 세계 걸음. 돌려주는 rgb에는 a가 이미 곱해져 있다.
vec4 dusk_cinnabar(vec3 at_,vec3 dx_,vec3 dy_,vec3 n_,float want_,float time_){
    vec3 rise_=vec3(0.,1.,0.)-n_*n_.y;
    rise_/=max(length(rise_),.001); // 획이 흐르는 낙수선
    vec3 side_=cross(n_,rise_);
    vec4 foot_=vec4(dot(dx_,side_),dot(dx_,rise_),dot(dy_,side_),dot(dy_,rise_));
    vec3 a_=n_*n_;
    vec3 rest_=max(a_.yzx,a_.zxy);
    vec3 share_=clamp(.5+4.2*(a_-rest_)/(a_+rest_),vec3(0.),vec3(1.));
    float lift_=smoothstep(.62,.80,n_.y); // 바닥으로 꺾이는 발치와 두 축이 갈리는 데서는 긴 획이 접히므로 붓을 들고 점만 남긴다
    vec4 sum_=vec4(0.);
    for(int axis_=0;axis_<3;axis_++){
        float take_=axis_==0?share_.x:(axis_==1?share_.y:share_.z);
        if(take_<.01)continue;
        vec2 q_;
        vec3 u_;
        vec3 v_;
        if(axis_==0){q_=at_.zy; u_=vec3(-n_.z/n_.x,0.,1.); v_=vec3(-n_.y/n_.x,1.,0.);}
        else if(axis_==1){q_=at_.xz; u_=vec3(1.,-n_.x/n_.y,0.); v_=vec3(0.,-n_.z/n_.y,1.);}
        else{q_=at_.xy; u_=vec3(1.,0.,-n_.x/n_.z); v_=vec3(0.,1.,-n_.y/n_.z);}
        mat2 lay_=mat2(vec2(dot(u_,side_),dot(u_,rise_)),vec2(dot(v_,side_),dot(v_,rise_)));
        vec4 one_=cinna_sheet(q_,lay_,foot_,axis_==1?1.:.3,max(lift_,1.-take_),want_*take_,at_,time_);
        sum_=sum_*(1.-one_.a)+one_;
    }
    return sum_;
}
