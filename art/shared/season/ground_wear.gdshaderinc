// ground_wear.gd. 지물마다 다른 것은 닳는 영역뿐이다. x는 길의 농도, y는 접지 음영.
uniform sampler2D wear_map : hint_default_black,filter_nearest,repeat_disable;

float wear_box(vec2 p_,vec2 size_){
    vec2 q_=abs(p_)-size_;
    return length(max(q_,vec2(0.)))+min(max(q_.x,q_.y),0.);
}

vec2 wear_site(vec2 p_,int kind_){
    float gap_;
    float reach_;
    float walk_=0.;
    float under_=0.;
    if(kind_==1){
        // 여섯 주초와 계단. 마루 아래에는 그늘만 남긴다.
        vec2 post_=vec2(abs(p_.x)-2.05,min(abs(p_.y),abs(abs(p_.y)-1.75)));
        gap_=min(wear_box(post_,vec2(.195))-.06,wear_box(p_-vec2(0.,2.34),vec2(.84,.34)));
        reach_=.56;
        under_=.55*(1.-smoothstep(-.2,.36,wear_box(p_,vec2(2.06,1.83))));
        vec2 step_=p_-vec2(.03+.16*(p_.y-2.7),2.71);
        walk_=1.-smoothstep(.15,1.4,length(step_/vec2(1.09,1.16)));
    }else if(kind_==2){
        // 소원돌을 들고 서는 곳에서 바깥으로 갈수록 발길이 끊긴다.
        gap_=length(abs(p_)-vec2(.486,.252))-.152;
        reach_=.38;
        under_=.63*(1.-smoothstep(-.1,.30,wear_box(p_,vec2(.51,.29))));
        float end_=smoothstep(.5,2.1,p_.y);
        vec2 front_=p_-vec2(-.04+.21*end_,.89);
        walk_=1.-smoothstep(.16,1.36,length(front_/vec2(.86-.23*end_,1.13)));
    }else{
        // 석등, 이정표, 장승. 밑동이 새 갈래 길처럼 보이지 않도록 짧게 끝낸다.
        gap_=length(p_)-(kind_==3?.4:(kind_==4?.095:.145));
        reach_=kind_==3?.46:.31;
    }
    float foot_=1.-smoothstep(-.03,reach_,gap_);
    float dark_=1.-smoothstep(-.03,.22,gap_);
    return vec2(max(walk_,.9*foot_),max(under_,dark_));
}

vec2 ground_wear(vec3 p_,vec2 origin_,float up_,float metres_){
    if(metres_>=60. || up_<=.64)return vec2(0.);
    ivec2 cell_=ivec2(floor((p_.xz-origin_)/4.))+ivec2(0,2);
    if(cell_.x<0 || cell_.y<2 || any(greaterThanEqual(cell_,textureSize(wear_map,0))))return vec2(0.);
    vec4 ids_=texelFetch(wear_map,cell_,0);
    vec2 wear_=vec2(0.);
    for(int i_=0;i_<4;i_++){
        int id_=int(ids_[i_]);
        if(id_==0)break;
        vec4 site_=texelFetch(wear_map,ivec2(id_,0),0);
        vec3 delta_=p_-site_.xyz;
        // 정자가 선 너럭바위 아래의 길, 절벽의 옆면에는 옮기지 않는다.
        if(abs(delta_.y)>=1.35)continue;
        vec4 basis_=texelFetch(wear_map,ivec2(id_,1),0);
        vec2 q_=vec2(dot(delta_.xz,basis_.xy),dot(delta_.xz,basis_.zw));
        wear_=max(wear_,wear_site(q_,int(site_.w))*(1.-smoothstep(.78,1.35,abs(delta_.y))));
    }
    return wear_*smoothstep(.64,.87,up_)*(1.-smoothstep(38.,60.,metres_));
}

// 길의 자료에서 읽은 농도에 발치를 합친 뒤 한 번만 칠한다.
// 벽에는 아래층 길을 비추지 않는다. 너럭바위 위 주초는 그 높이에서만 남긴다.
struct TrailSample {
    float lane;
    float foot;
    float root;
};

TrailSample trail_at(vec3 p_,vec2 origin_,float up_,float metres_,float route_,
                     float contact_,float shade_,float dry_){
    vec2 wear_=ground_wear(p_,origin_,up_,metres_);
    float lane_=max(wall?0.:route_,wear_.x);
    float root_=max(wear_.y,max(contact_,.45*shade_)*dry_);
    return TrailSample(lane_,wear_.x,root_);
}

float trail_shadow(float canopy_,float dry_,float path_){
    return canopy_*dry_*(1.-.41*path_);
}
