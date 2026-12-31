// 물가의 땅. 물이 있는 맵의 땅과 벽이 부르고, 물은 여기서 물가까지의 거리와 자리에 붙박인 얼룩만 빌린다.
//
// 물가의 선을 물 그물의 변에 맡기지 않는다. 원화의 개울처럼 땅 쪽에서 물을 따라 가로로 누운 붓이 젖은 흙을 펴고, 붓이 멈춘 자리에
// 먹이 고인다. 그 흙빛은 물 밑으로 이어져 물이 얇은 데서 비친다. 폭은 자리마다 달라 어떤 데는 풀이 물에 바로 닿고 어떤 데는 세
// 걸음쯤 드러난다. 같은 폭의 띠를 두르지 않으며, 강둑과 수면에 돌 무늬를 그리지 않는다. 돌은 심어 둔 돌이 맡는다.
//
// 수면의 높이와 물가까지의 거리는 shore.gd가 그려진 물에서 잰 것이다. 재질에 그 지도가 없으면(shoal_frame.w 0) 아무것도 칠하지 않는다.
// 지형, 수심, 충돌은 읽기만 한다. sansu.gdshaderinc 다음에 부르고, 이름은 거기와 같이 밑줄로 끝낸다.
#ifndef SH_SHOAL
#define SH_SHOAL
uniform sampler2D shoal_field : hint_default_black, filter_nearest, repeat_disable; // R 수면의 높이 m, G 물가에서 벗어난 거리 m. 물속은 음수. BA 물에서 멀어지는 쪽
uniform vec4 shoal_frame = vec4(0.); // 첫 칸의 모서리 x, z, 1 m의 칸 수, 둔치의 너비(물이 없으면 0)

// 자리에 붙박인 얼룩, -1..1. size_: 한지 한 장이 덮는 길이(m). soft_: 잔결을 뭉개는 정도.
float sh_stain(vec2 at_,float size_,float soft_){
    return clamp((textureLod(paper,at_/size_,soft_).r-.57)*mix(3.9,8.,clamp(soft_/5.,0.,1.)),-1.,1.);
}
// x 수면에서 오른 높이, y 물가에서 벗어난 거리, zw 물에서 멀어지는 쪽. 폭포의 위아래처럼 수면이 갈리는 데서는 높이가 맞는 쪽만 읽는다.
vec4 sh_bank(vec3 at_){
    vec2 g_=(at_.xz-shoal_frame.xy)*shoal_frame.z-.5;
    ivec2 i_=ivec2(floor(g_));
    vec2 f_=g_-vec2(i_);
    ivec2 most_=textureSize(shoal_field,0)-1;
    if(any(lessThan(i_,ivec2(-1)))||any(greaterThan(i_,most_)))return vec4(99.,99.,1.,0.); // 맵 밖
    vec4 all_=vec4(0.);
    float sum_=0.;
    for(int n_=0;n_<4;n_++){
        ivec2 o_=ivec2(n_&1,n_>>1);
        vec4 t_=texelFetch(shoal_field,clamp(i_+o_,ivec2(0),most_),0);
        float w_=mix(1.-f_.x,f_.x,float(o_.x))*mix(1.-f_.y,f_.y,float(o_.y));
        w_*=step(t_.y,90.)*(1.-smoothstep(2.2,3.,abs(at_.y-t_.x)));
        all_+=t_*w_;
        sum_+=w_;
    }
    if(sum_<.02)return vec4(99.,99.,1.,0.);
    all_/=sum_;
    float long_=length(all_.zw);
    return vec4(at_.y-all_.x,all_.y,long_>.02?all_.zw/long_:vec2(1.,0.));
}
// 물가를 따라 누인 마른 붓, -1..1. 한지의 결을 붓이 가는 쪽으로 끌어 놓는다. 굽이를 돌아도 자국의 크기가 같다. foot_: 한 화소가 덮는 길이(m).
// 낮은 눈에 비껴 보이는 먼 둑에서는 그만큼 뭉개 읽는다. 잔결을 건너뛰며 읽으면 모래가 점무늬로 끓는다.
float sh_drag(vec2 at_,vec2 along_,float foot_,float metres_){
    float page_=exp2(max(ss_page(metres_)-.4,0.));
    float soft_=max(2.5,log2(max(foot_,.0001)*1254./(7.3*page_)));
    float v_=0.;
    for(int n_=0;n_<7;n_++){
        v_+=textureLod(paper,(at_/page_+along_*(float(n_)-3.)*.33)/7.3,soft_).r;
    }
    return clamp((v_/7.-.57)*7.6,-1.,1.);
}

// 땅과 벽에서 부른다. nrm_: 면의 법선. ao_: 트인 정도. snow_, path_: 그 자리에 쌓인 눈과 밟힌 길, 0..1.
// strand_: 맵이 물가로 적어 둔 자리(wash_field의 G를 뭉갠 값). 모래톱이 넓은 맵은 그만큼 더 편다. 없으면 0이다.
// lit_, dark_: 땅의 붓이 끝난 볕 색과 그늘 색. 여기에 물가를 얹는다.
void sh_shore(vec3 at_,vec3 dx_,vec3 dy_,vec3 nrm_,float metres_,float ao_,float snow_,float path_,float strand_,
              inout vec3 lit_,inout vec3 dark_){
    if(shoal_frame.w<.01)return;
    vec4 bank_=sh_bank(at_);
    if(bank_.y>4.6||abs(bank_.x)>2.6)return;
    vec2 g_=at_.xz;
    float lie_=smoothstep(.70,.90,nrm_.y); // 흙은 누운 데만 앉는다. 선 자리는 바위로 두고 물만 배게 한다
    float broad_=sh_stain(g_+vec2(5.,23.),53.,5.);
    float mid_=sh_stain(g_+vec2(17.,3.),17.,4.5);
    float foot_=max(length(dx_),length(dy_)); // 한 화소가 덮는 길이
    float drag_=sh_drag(g_,vec2(-bank_.w,bank_.z),foot_,metres_);
    float tooth_=ss_mark(g_*.29,dx_.xz*.29,dy_.xz*.29,metres_,1.,1.);

    // 흙이 드러난 폭. 넓은 얼룩이 정하고 붓결이 그 끝을 들쭉날쭉하게 뜯는다. 좁은 데서는 풀이 물에 바로 닿는다.
    float room_=shoal_frame.w*mix(.05,2.6,smoothstep(-.30,.62,broad_+.45*mid_))*mix(1.,.45,snow_);
    room_=max(room_,.10);
    float off_=(max(bank_.y,0.)+.55*max(bank_.x-.22,0.))/room_;
    float hem_=off_+.36*drag_+.12*tooth_; // 0 물가, 1 흙이 끝나는 자리
    float belt_=1.-smoothstep(.84,1.02,hem_);
    float bar_=smoothstep(.42,.58,smoothstep(.34,.70,strand_+.22*broad_+.10*mid_)+.20*drag_+.15*tooth_);
    belt_=max(belt_,bar_*(1.-smoothstep(3.4,4.4,bank_.y)))*(1.-path_);
    float inner_=1.-smoothstep(-.16,.10,bank_.y); // 물가 안쪽. 물 밑에도 같은 흙이 있다
    belt_=max(belt_,inner_)*lie_;

    // 색면 셋. 마른 모래, 물 먹은 흙, 물에 잠겼다 난 자리. 사이는 번지지 않고 마른 붓의 끝으로 갈린다.
    float tone_=.58*drag_+.28*tooth_+.24*mid_;
    vec3 silt_=mix(vec3(.640,.690,.690),vec3(.885,.840,.715),smoothstep(-.20,.12,tone_));
    silt_=mix(silt_,vec3(.955,.905,.785),.55*smoothstep(.26,.44,tone_)*smoothstep(.30,.68,dot(nrm_,SS_SUN)));
    float wade_=max(bank_.y,0.)+.45*max(bank_.x-.10,0.);
    float soak_=1.-smoothstep(-.10,.10,wade_-min(.46*room_,.20+.34*mid_+.22*broad_)+.26*drag_+.10*tooth_);
    float deep_=1.-smoothstep(-.06,.06,wade_-.10-.12*broad_+.15*drag_+.05*tooth_);
    soak_=max(soak_,inner_);
    // 물이 다 덮지 못하는 가장자리까지 물 밑처럼 짙으면 물 양쪽에 나란한 띠가 서고 합류부에는 잿빛 쐐기가 남는다. 드러난 흙은 한 단만 적시고
    // 짙은 먹은 붓이 멈춘 자리에만 고이게 한다. 물이 덮은 바닥은 제 빛에 남긴다.
    float rim_=smoothstep(-1.50,-1.00,bank_.y+1.-smoothstep(.03,.08,-bank_.x)); // 1 드러난 흙. 거의 잠기지 않은 데는 1 m 더 안쪽까지다
    float held_=smoothstep(.16,.50,sh_stain(g_+vec2(71.,9.),21.,4.5));
    // 젖으면 볕빛이 빠지고 제 밝기의 푸른 잿빛이 된다. 누런 흙에 푸른 물감을 그냥 곱하면 이끼 낀 풀빛이 돌아 장마의 붓이 잎으로 읽는다.
    silt_=mix(silt_,dot(silt_,vec3(.30,.55,.15))*mix(vec3(.695,.750,.800),vec3(.780,.815,.850),rim_),.92*soak_);
    silt_*=mix(vec3(1.),vec3(.720,.800,.860),max(deep_,inner_)*mix(1.,mix(.25,.55,held_),rim_));
    // 붓이 멈춘 자리의 가는 먹선. 굵기는 미터로 재고, 짧게 그었다 뗀다. 흙의 끝을 두르지 않는다.
    float line_=(off_+.30*drag_-.30-.16*mid_)*room_;
    float nib_=(1.-smoothstep(.006+.5*foot_,.014+1.5*foot_,abs(line_)))*held_*step(.0,bank_.y)*(1.-smoothstep(.020,.060,foot_));
    silt_=mix(silt_,silt_*vec3(.42,.50,.60),.80*nib_);
    // 물 밑으로 깊어질수록 옥빛에 잠긴다.
    float bed_=max(-bank_.x,0.)*(1.-smoothstep(.20,.80,bank_.y));
    silt_*=mix(vec3(1.),vec3(.720,.910,.930),smoothstep(.01,.26,bed_));
    silt_*=mix(.86,1.03,smoothstep(.05,.75,dot(nrm_,SS_SUN)+.10*drag_))*mix(vec3(.72,.82,.90),vec3(1.),ao_);

    // 선 기슭과 바위 밑동. 흙을 펴지 않고 제 색에 물이 배어 오른 만큼 먹을 겹친다.
    float climb_=.30*max(1.+.80*mid_+.55*tooth_,.20);
    float reach_=.30*max(1.+.90*mid_+.40*tooth_,.20);
    float stain_=1.-smoothstep(.50,1.10,max(bank_.x/climb_,max(bank_.y,0.)/reach_));
    vec3 near_=lit_*mix(vec3(1.),mix(vec3(.560,.665,.730),vec3(.720,.840,.930),snow_),.88*stain_);
    // 물이 타고 내리는 비탈에는 풀이 앉지 못한다. 낮은 턱의 물줄기 뒤와 바로 곁은 젖은 바위로 두어 흰 가닥을 받친다.
    float slab_=(1.-smoothstep(-.04,.34,bank_.y+.16*drag_+.08*tooth_))*(1.-lie_)*(1.-smoothstep(.10,.40,bank_.x));
    near_=mix(near_,mix(vec3(.330,.405,.470),vec3(.545,.605,.645),smoothstep(-.16,.20,tone_)),.86*slab_);

    lit_=mix(near_,silt_,belt_);
    dark_=mix(dark_*mix(vec3(1.),vec3(.690,.780,.850),.85*stain_),ss_shade(silt_,0.),belt_);
}
#endif
