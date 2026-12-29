// 3스테이지 비 오는 여름의 젖은 채색.
// rain.gd가 골짜기 재질마다 fragment() 바로 앞에 끼워 넣고, 햇빛을 셈하는 자리에서 한 번 부른다.
// 원래의 붓질과 형태는 그대로 두고 안료만 적신다. 색은 모두 화면에 보이는 값이다.
// RN_FOOT, RN_ACROSS, RN_HALF, RN_TOP은 폭포의 자리다. rain.gd가 실제 그물에서 재어 앞에 적는다.
// RN_PATHS는 길 지도를 가진 땅 재질에만 적힌다. 그 재질에서만 길 한가운데까지의 거리를 읽을 수 있다.
// 인자와 지역 이름은 밑줄로 끝낸다. 끼워 넣는 재질의 uniform, varying과 겹치지 않게 한다.

float rn_y(vec3 c_){return dot(c_,vec3(.30,.59,.11));}
float rn_hash(vec2 p_){
    vec3 a_=fract(p_.xyx*vec3(.1031,.1030,.0973));
    a_+=dot(a_,a_.yzx+33.33);
    return fract((a_.x+a_.y)*a_.z);
}
// 0..1, middle .5, about .21 to either side.
float rn_noise(vec2 p_){
    vec2 i_=floor(p_);
    vec2 f_=p_-i_;
    f_=f_*f_*(3.-2.*f_);
    return mix(mix(rn_hash(i_),rn_hash(i_+vec2(1.,0.)),f_.x),
        mix(rn_hash(i_+vec2(0.,1.)),rn_hash(i_+vec2(1.,1.)),f_.x),f_.y);
}
float rn_tooth(vec2 at_){return clamp((texture(paper,at_).r-.57)*3.9,-1.,1.);}

// 빗방울이 여는 동그라미. One drop to a cell, a new place every time it falls.
// g_ and cell_ in metres, foot_ the metres under one pixel.
float rn_ring(vec2 g_,float cell_,float salt_,float foot_){
    vec2 q_=g_/cell_;
    vec2 i_=floor(q_);
    float clock_=TIME*(.75+.55*rn_hash(i_+salt_))+7.*rn_hash(i_+salt_+37.2);
    float t_=fract(clock_);
    float turn_=floor(clock_);
    vec2 o_=vec2(rn_hash(i_+vec2(1.7*turn_,salt_+3.1)),rn_hash(i_+vec2(salt_+8.3,2.3*turn_)))-.5;
    float r_=length(q_-i_-.5-.36*o_);
    float soft_=max(.022,.5*foot_/cell_);
    float want_=.05+.27*t_;
    float line_=1.-smoothstep(soft_,2.1*soft_,abs(r_-want_));
    line_=max(line_,.6*step(.34,t_)*(1.-smoothstep(soft_,2.*soft_,abs(r_-.5*want_))));
    return line_*(1.-t_)*smoothstep(0.,.08,t_)*step(rn_hash(i_+salt_+91.7),.74);
}

// 물보라와 폭포 위 물길은 은백색. 떨어지는 물줄기는 아래 rn_fall이 맡는다.
vec3 rn_silver(vec3 c_){
    return mix(vec3(.455,.595,.705),vec3(.985,.996,1.),smoothstep(.50,.90,rn_y(c_)));
}
// 여울은 찬 청회색으로 한 겹 가라앉고 흰 물살은 그대로 희다.
vec3 rn_river(vec3 c_,vec3 p_,vec3 px_,vec3 py_,float d_){
    float y_=rn_y(c_);
    vec3 cool_=mix(vec3(y_)*vec3(.80,1.,1.09),c_,.58)*vec3(.84,.90,.93);
    vec3 wet_=mix(cool_,c_,smoothstep(.78,.96,y_));
    float foot_=.5*(length(px_.xz)+length(py_.xz));
    float ring_=rn_ring(p_.xz,.64,0.,foot_);
    ring_=max(ring_,rn_ring(p_.xz+vec2(.31,.17),.46,9.,foot_));
    ring_=max(ring_,rn_ring(p_.xz+vec2(.12,.43),.87,21.,foot_));
    return mix(wet_,vec3(.935,.972,.988),.80*ring_*(1.-smoothstep(12.,30.,d_)));
}
vec3 rn_far(vec3 c_){
    vec3 grey_=vec3(rn_y(c_))*vec3(.91,1.,1.06);
    return mix(mix(grey_,c_,.30),vec3(.760,.825,.860),.30);
}

#ifdef SS_SANSU
// 빗물을 먹은 녹색. The yellow goes out with the sun and the green itself comes up.
vec3 rn_green(vec3 c_){return c_*vec3(.64,.925,.80);}
// 젖은 활엽은 초지보다 가라앉은 중간 녹색이다. 제 명도는 지키고 형광으로 뜨는 채도만 던다.
vec3 rn_leaf(vec3 c_){return mix(rn_y(c_)*vec3(.72,1.08,.72),c_,.60)*vec3(.77,.85,.83);}

// 먹빛 푸른 암벽. The drawing keeps its steps, only the sun has left them.
vec3 rn_rock(vec3 c_,vec3 p_,vec3 px_,vec3 py_,vec3 n_,float d_,float runs_){
    float v_=rn_y(c_);
    // 은회청. 가장 짙은 먹은 그대로 두고 그 위 네 단계만 밝은 회색 쪽으로 올린다.
    vec3 wet_=mix(vec3(.070,.130,.210),vec3(.195,.270,.350),smoothstep(.10,.36,v_));
    wet_=mix(wet_,vec3(.395,.468,.528),smoothstep(.34,.62,v_));
    wet_=mix(wet_,vec3(.575,.636,.670),smoothstep(.60,.84,v_));
    wet_=mix(wet_,vec3(.765,.803,.815),smoothstep(.84,.99,v_));
    // 선 벽만 은회색이다. 냇가에 누운 자갈과 개흙은 본래의 짙은 청회색에 둔다.
    wet_*=mix(vec3(1.),vec3(.69,.81,.90),runs_*smoothstep(.72,.90,n_.y));
    wet_=mix(wet_,c_*vec3(.68,.69,.68),.15*smoothstep(.02,.14,c_.r-c_.b));

    // 세로 붓결. The valley's own dry brush, drawn out down the face: dark where the stone
    // has drunk, a thin cold film where the water still runs.
    float steep_=(1.-smoothstep(.52,.82,n_.y))*runs_*(1.-smoothstep(80.,200.,d_));
    if(steep_>.01){
        vec3 k_=vec3(1.5,.60,1.5);
        float sunk_=ss_jun(p_*k_+vec3(11.3,4.1,2.7),px_*k_,py_*k_,n_,d_,1.5);
        k_=vec3(2.6,.62,2.6);
        float film_=ss_jun(p_*k_+vec3(2.9,17.3,8.1),px_*k_,py_*k_,n_,d_,1.3);
        wet_*=mix(vec3(1.),vec3(.64,.735,.83),steep_*smoothstep(.12,.50,-sunk_));
        wet_=mix(wet_,vec3(.650,.765,.830),.46*steep_*smoothstep(.34,.66,film_)*smoothstep(.16,.50,v_));
    }
    float lid_=smoothstep(.66,.93,n_.y);
    wet_=mix(wet_,vec3(.655,.760,.815),.30*lid_*smoothstep(.46,.60,rn_noise(p_.xz*1.7)));

    // 폭포 양옆의 깊은 그라데이션. Metres from the edge of the sheet, along the face.
    vec2 off_=p_.xz-RN_FOOT.xz;
    float along_=dot(off_,RN_ACROSS);
    float side_=abs(along_)-RN_HALF+5.*(rn_noise(vec2(along_*.21,p_.y*.045))-.5);
    float back_=abs(dot(off_,vec2(-RN_ACROSS.y,RN_ACROSS.x)));
    float tall_=smoothstep(RN_FOOT.y-3.,RN_FOOT.y+5.,p_.y)*(1.-smoothstep(RN_TOP-4.,RN_TOP+6.,p_.y));
    // 푸른 먹은 물줄기 곁에서만 깊어지고 13 m 밖에서는 은회색으로 돌아온다.
    float deep_=(1.-smoothstep(0.,13.,side_))*(1.-smoothstep(10.,22.,back_))*tall_;
    return wet_*mix(vec3(1.),vec3(.38,.54,.72),.88*deep_);
}

// 여름비의 바닥 --------------------------------------------------------------
// 종이에 찍힌 마른 붓자국을 한쪽으로 눕힌다. turn_ 눕는 쪽(라디안), grip_ 자국의 길이와 너비를 정하는 배율.
// 붓은 여덟 방향만 쓰고 이웃한 둘을 겹쳐 잇는다. 그래야 길이 굽어도 자국이 늘어나지 않는다.
float rn_laid(vec2 g_,vec2 gx_,vec2 gy_,float turn_,vec2 grip_,float metres_,float blur_,float gain_){
    float k_=turn_*8./PI+16.;
    float i_=floor(k_);
    float t_=smoothstep(.2,.8,k_-i_);
    float v_=0.;
    for(int j_=0;j_<2;++j_){
        float lane_=mod(i_+float(j_),8.);
        float a_=lane_*PI*.125;
        vec2 l_=vec2(cos(a_),sin(a_))*grip_.x;
        vec2 s_=vec2(-sin(a_),cos(a_))*grip_.y;
        // 종이의 자국은 본디 32도 기울어 있다.
        mat2 hold_=mat2(vec2(.848*l_.x+.530*s_.x,.848*s_.x-.530*l_.x),
            vec2(.848*l_.y+.530*s_.y,.848*s_.y-.530*l_.y));
        v_+=(j_==0?1.-t_:t_)*ss_mark(hold_*g_+lane_*vec2(.37,.19),hold_*gx_,hold_*gy_,metres_,blur_,gain_);
    }
    return clamp(v_/sqrt(t_*t_+(1.-t_)*(1.-t_)),-1.,1.);
}
#ifdef RN_PATHS
// 길의 자리. x 길 한가운데에서 잰 거리(m), y 길이 흐르는 쪽(라디안), z 나무 그늘, w 물가에 가까운 정도.
// 지도 한 칸은 반 미터다. 길 옆에서는 비탈이, 한가운데에서는 마루가 흐르는 쪽을 알려 준다.
vec4 rn_way(vec2 g_){
    vec2 k_=1./path_bounds.zw;
    vec2 at_=(g_-path_bounds.xy)*k_;
    vec4 here_=textureLod(site,at_,0.);
    float far_=4.5*(1.-here_.r);
    if(far_>2.95||min(min(at_.x,at_.y),min(1.-at_.x,1.-at_.y))<0.)return vec4(9.,0.,0.,0.);
    vec2 u_=vec2(1.1*k_.x,0.);
    vec2 v_=vec2(0.,1.1*k_.y);
    float e_=textureLod(site,at_+u_,0.).r;
    float w_=textureLod(site,at_-u_,0.).r;
    float s_=textureLod(site,at_+v_,0.).r;
    float n_=textureLod(site,at_-v_,0.).r;
    float x_=textureLod(site,at_+u_+v_,0.).r+textureLod(site,at_-u_-v_,0.).r
        -textureLod(site,at_+u_-v_,0.).r-textureLod(site,at_-u_+v_,0.).r;
    vec2 fall_=vec2(e_-w_,s_-n_);
    vec2 twice_=vec2(e_+w_-s_-n_,.7*x_)-2.*vec2(fall_.x*fall_.x-fall_.y*fall_.y,2.*fall_.x*fall_.y);
    float shade_=textureLod(wash_field,at_,0.).b*(1.-smoothstep(.38,.503,here_.g));
    return vec4(far_,.5*atan(twice_.y,twice_.x+.0001),shade_,smoothstep(.30,.44,here_.g));
}
#endif

// 잔디 바탕과 풀포기가 함께 쓰는 녹색. 밝기만 받아 그늘진 청록에서 밝은 풀빛까지 좁은 폭으로 옮긴다.
vec3 rn_lawn(float y_){
    vec3 lawn_=mix(vec3(.195,.372,.250),vec3(.328,.560,.305),smoothstep(.28,.62,y_));
    lawn_=mix(lawn_,vec3(.452,.645,.375),smoothstep(.60,.86,y_));
    return lawn_*(.64+.36*smoothstep(.08,.32,y_));
}

// 흙과 잔디를 한 장에 칠한다. way_는 rn_way()의 값이다.
// 흙은 살짝 따뜻하고 옅은 황토 회갈색이고 어깨로 갈수록 풀빛이 배어 회녹색이 된다. 짧은 붓결이 흙과 풀빛을 섞는다.
// 물은 맑다. 물기는 군데군데 엷게 모이고, 하늘은 그 안에 가로누운 짧은 붓자국에만 맺힌다. 어디서나 흙빛이 비친다.
// 길가에는 선을 두지 않는다. 같은 붓의 짙은 자국은 풀이 되어 길로 들어오고, 빈 자국은 흙으로 남아 풀 사이에 박힌다.
vec3 rn_floor(vec3 c_,vec3 p_,vec3 px_,vec3 py_,vec3 n_,vec3 e_,float d_,vec4 way_){
    float y_=rn_y(c_);
    float graze_=1.-clamp(e_.y,0.,1.);
    graze_*=graze_;
    vec2 g_=p_.xz;
    vec2 gx_=px_.xz;
    vec2 gy_=py_.xz;
    float path_=1.-smoothstep(1.9,2.9,way_.x);
    float over_=way_.y+.5*PI;
    float broad_=0.;
    float hand_=0.;
    float under_=0.;
    float own_=y_;
    if(path_>0.){
        broad_=ss_wash(g_,gx_,gy_,d_,3.2);
        hand_=rn_laid(g_,gx_,gy_,over_,vec2(.080,.100),d_,mix(1.,.5,graze_),1.1);
        under_=smoothstep(.20,.48,way_.z+.10*broad_);
        // 맑은 날의 그림이 길가에 두른 갈색 테는 여기서 지운다. 아주 깊은 그늘만 남긴다.
        own_=mix(y_,.61+.08*broad_+.07*hand_-.12*under_,path_*smoothstep(.18,.40,y_));
    }
    // 잔디 바탕. 맑은 날의 붓질과 명암을 좁은 폭의 중간 녹색으로 옮긴다.
    vec3 lawn_=rn_lawn(own_);
    lawn_=mix(lawn_,vec3(.600,.710,.630),.18*graze_*smoothstep(.58,.82,own_));
    if(path_<=0.)return lawn_;

    // 물기는 크게 번진 붓이라 테두리가 없다. dab_은 그 위에 얹는 짧은 붓결이고 화면에서 길이가 쉰 픽셀 남짓이다.
    float level_=smoothstep(.88,.97,n_.y);
    float run_=rn_laid(g_+vec2(5.3,1.7),gx_,gy_,way_.y,vec2(.018,.060),d_,12.,1.9);
    float long_=rn_laid(g_+vec2(2.1,7.9),gx_,gy_,over_,vec2(.055,.110),d_,mix(5.,2.,graze_),1.4);
    float dab_=rn_laid(g_+vec2(7.3,3.9),gx_,gy_,over_,vec2(.130,.155),d_,mix(1.2,.8,graze_),1.2);
    float water_=.75*long_+.30*run_+.12*broad_;
    float damp_=smoothstep(-.40,.12,water_);
    float pool_=smoothstep(.22,.78,water_)*level_;
    float t_=.66+.18*broad_-.22*damp_+.10*hand_+.12*dab_;
    vec3 soil_=mix(vec3(.530,.478,.385),vec3(.640,.580,.468),smoothstep(0.,.50,t_));
    soil_=mix(soil_,vec3(.765,.705,.580),smoothstep(.45,1.,t_));

    // 어깨. out_은 길의 가장자리에서 0, 0.6 m 바깥에서 1이다. 개울 가까이의 흙은 모래톱의 잿빛을 닮아 간다.
    float out_=(way_.x-1.20-.32*broad_)/.62;
    float stain_=smoothstep(-1.40,.25,out_-.25*run_);
    soil_=mix(soil_,vec3(.485,.545,.405)*(.86+.28*t_),.70*stain_);
    soil_=mix(soil_,vec3(.500,.560,.405),(.20+.25*stain_)*smoothstep(.10,.60,-dab_));
    soil_=mix(soil_,vec3(.475,.500,.475),.75*way_.w);

    // 비단 같은 반사. 넓은 물기는 흙빛을 식히기만 하고 짧은 붓자국만 밝다. 비껴 볼수록 또렷하다.
    // 짙은 붓자국이 지나간 자리에서 끊기고, 길 어깨의 물에는 하늘 대신 풀빛이 비친다.
    float clear_=1.-.55*stain_;
    float film_=pool_*(.10+.16*graze_)*(1.-.60*smoothstep(.10,.60,-hand_));
    float glint_=smoothstep(.20,.60,dab_)*mix(.16,1.,pool_)*level_*(.20+.24*graze_);
    soil_=mix(soil_,mix(vec3(.740,.780,.775),vec3(.600,.690,.600),stain_),film_*clear_);
    soil_=mix(soil_,mix(vec3(.850,.875,.862),vec3(.640,.720,.620),stain_),glint_*clear_);
    float ring_=rn_ring(g_,.62,5.,.5*(length(gx_)+length(gy_)))*smoothstep(-.45,.25,hand_);
    soil_=mix(soil_,vec3(.900,.930,.935),.45*ring_*damp_*level_*(.25+.75*pool_)*(1.-.7*stain_)*(1.-smoothstep(8.,16.,d_)));
    soil_*=mix(vec3(1.),vec3(.86,.90,.93),under_)*(.66+.34*smoothstep(.12,.38,y_));

    lawn_=mix(lawn_,vec3(.440,.545,.350),.36*(1.-smoothstep(0.,1.5,out_)));
    return mix(soil_,lawn_,.95*smoothstep(-.28,.32,out_-.72*hand_-.42*dab_));
}

// 폭포는 은백색이되 흰 종이로 비우지 않는다. 맑은 날 푸른빛으로 갈리던 주름을 은회색 깊이로 옮기고,
// 절벽을 그은 붓을 떨어지는 물에 실어 세로 결을 발치의 물안개까지 잇는다.
// uv_.y runs with the root of the drop, so head_ falls at 9.81 m/s². own_: 가닥마다 다른 결, 너비 m.
vec3 rn_fall(vec3 c_,vec2 uv_,vec2 own_,float d_){
    float x_=(uv_.x-.5)*own_.y;
    float head_=uv_.y-.257*TIME;
    vec2 m_=vec2(1.5*x_+7.*own_.x,45.*head_+31.*own_.x);
    float hand_=ss_mark(ss_nib(m_),ss_nib(dFdx(m_)),ss_nib(dFdy(m_)),d_,.7,1.2);
    float sheet_=rn_noise(vec2(1.1*x_+11.*own_.x,5.*head_+3.*own_.x))-.5;
    float tone_=.77-.80*(.98-c_.r)+.46*hand_+.30*sheet_-.14*smoothstep(.60,1.,abs(uv_.x-.5)*2.);
    tone_=mix(tone_,.88,.55*smoothstep(.90,1.,uv_.y));
    vec3 silver_=mix(vec3(.470,.580,.670),vec3(.600,.700,.775),smoothstep(.15,.45,tone_));
    silver_=mix(silver_,vec3(.800,.865,.905),smoothstep(.42,.70,tone_));
    silver_=mix(silver_,vec3(.955,.975,.985),smoothstep(.68,.92,tone_));
    return mix(rn_silver(c_),silver_,smoothstep(-.02,.08,uv_.y));
}

// 비 오는 날의 공기. The azure of a clear day goes grey, a thin curtain hangs in the depth
// and a little cloud lies on the shoulders of the tall walls. Nothing near is touched.
vec3 rn_air(vec3 c_,vec4 old_,vec3 p_,float d_){
    vec3 haze_=mix(vec3(rn_y(old_.rgb))*vec3(.90,1.,1.07),old_.rgb,.25);
    float curtain_=.36*(1.-exp(-max(d_-36.,0.)/160.));
    float stir_=rn_noise(vec2((p_.x-.4*p_.z)*.030+.010*TIME,p_.y*.085))-.5;
    float cloud_=.38*smoothstep(46.,96.,ss_rise(p_)+16.*stir_)*smoothstep(20.,60.,d_);
    vec3 seen_=mix(c_,haze_,old_.a);
    seen_=mix(seen_,vec3(.690,.775,.825),curtain_);
    return mix(seen_,vec3(.835,.885,.910),cloud_);
}

// kind_: 0 땅과 벽, 1 돌, 2 나뭇잎과 꽃, 3 풀, 4 줄기.
// Returns the open side of the surface, dark_ the side under a cast shadow.
vec3 rn_soak(int kind_,vec3 lit_,vec3 p_,vec3 px_,vec3 py_,vec3 n_,vec3 lens_,out vec3 dark_){
    vec3 e_=lens_-p_;
    float d_=length(e_);
    e_/=max(d_,.001);
    vec4 old_=ss_veil(p_,d_);
    vec3 c_=clamp((lit_-old_.rgb*old_.a)/max(1.-old_.a,.08),vec3(0.),vec3(1.));
    float green_=smoothstep(-.015,.045,c_.g-max(c_.r,c_.b));
    float open_=.5+.5*n_.y;
    vec3 wet_=c_;
    vec3 cast_=vec3(.745,.805,.870);
    if(kind_==2){
        // 젖은 솔은 침착한 청록, 활엽은 중간 녹색. 꽃은 그늘에서도 보라로 식지 않고 분홍을 지킨다.
        float leaf_=smoothstep(-.06,.06,c_.g-c_.r);
        float teal_=smoothstep(.55,.95,c_.b/max(c_.g,.02));
        wet_=mix(c_*vec3(.96,.93,.93),mix(rn_leaf(c_),mix(vec3(rn_y(c_)),c_,.90)*vec3(.82,.87,.90),teal_),leaf_);
        cast_=mix(vec3(.850,.830,.860),cast_,leaf_);
        open_=.62;
    }else if(kind_==3){
        // 풀포기는 잔디 바탕의 녹색을 입는다. 명암도 바탕 쪽으로 좁혀 경계를 낮추고, 제 빛깔을 삼 할 남겨 생기를 지킨다.
        float dye_=max(c_.r,max(c_.g,c_.b))-min(c_.r,min(c_.g,c_.b));
        vec3 blade_=mix(rn_lawn(mix(rn_y(c_),.58,.38)),rn_green(c_),.30);
        wet_=mix(c_*vec3(.90,.87,.93),blade_,green_*smoothstep(.04,.14,dye_));
        open_=.75;
    }else if(kind_==4){
        // 따뜻한 갈색 줄기에 가는 물길.
        wet_=c_*vec3(.87,.79,.76);
        wet_=mix(wet_,vec3(.560,.600,.620),.26*smoothstep(.62,.78,rn_noise(vec2((p_.x-.6*p_.z)*7.,p_.y*1.1))));
        wet_=mix(wet_,rn_green(c_),green_);
    }else if(kind_==1){
        wet_=rn_rock(c_,p_,px_,py_,n_,d_,0.)*.93;
        wet_=mix(wet_,vec3(.720,.810,.855),.46*smoothstep(.40,.85,n_.y)*smoothstep(.40,.58,rn_noise(p_.xz*5.3+p_.y)));
        wet_=mix(wet_,rn_green(c_),green_);
    }else{
        // 색으로 가른다. 흙은 붉은 기가 크고 풀은 녹색이 앞서며 둘 다 푸른 기가 적다. 나머지는 바위다.
        float earth_=smoothstep(.055,.095,c_.r-c_.g)*smoothstep(.15,.23,c_.r-c_.b)*(1.-green_);
        float drunk_=smoothstep(.42,.62,rn_noise(p_.xz*.31+vec2(4.7,.9)));
        wet_=rn_rock(c_,p_,px_,py_,n_,d_,1.);
        // 바닥인 정도. walk_는 풀, bare_는 흙의 몫이다. 가파른 비탈의 풀과 이끼는 산의 것이라 바닥 색을 쓰지 않는다.
        float walk_=smoothstep(.68,.80,n_.y);
        float bare_=1.;
        vec4 way_=vec4(9.*(1.-earth_),0.,0.,0.);
#ifdef RN_PATHS
        // 벼랑 재질에서는 폭포 위 능선 길만 바닥이다. 범위는 pigment.gdshader의 ledge와 같다.
        if(wall){
            walk_=smoothstep(.72,.93,n_.y)*step(119.,p_.y)*step(p_.y,124.)
                *step(-161.,p_.z)*step(p_.z,-144.)*step(abs(p_.x-4.),16.);
            bare_=walk_;
        }else way_=rn_way(p_.xz);
#endif
        // 물가 모래에 번진 풀빛은 채도가 낮다. 민트색으로 뜨지 않게 회녹색으로 눌러 둔다.
        float lush_=smoothstep(.10,.36,1.-min(c_.r,c_.b)/max(c_.g,.02));
        vec3 moss_=rn_green(c_)*mix(vec3(1.03),vec3(.84,.93,.92),drunk_);
        wet_=mix(wet_,mix(moss_,vec3(.385,.500,.425),walk_),green_*mix(1.,.70+.30*lush_,walk_));
        float floor_=max(green_*lush_,1.-smoothstep(.68,.84,c_.b/max(max(c_.r,c_.g),.02)))*mix(bare_,walk_,green_);
        if(floor_>0.)wet_=mix(wet_,rn_floor(c_,p_,px_,py_,n_,e_,d_,way_),floor_);
    }
    // 흐린 하늘 전체가 빛이다. A cast shadow is only one thin cool wash.
    wet_*=mix(.90,1.02,open_);
    dark_=rn_air(wet_*cast_+vec3(.004,.008,.014),old_,p_,d_);
    return rn_air(wet_,old_,p_,d_);
}
// Same inverse as ss_direct(), without the gold of the clear sun.
vec3 rn_direct(vec3 lit_,vec3 dark_){
    return 1.857*vec3(1.22,1.26,1.28)*pow(max(lit_-dark_,vec3(0.)),vec3(1.64));
}
#endif
