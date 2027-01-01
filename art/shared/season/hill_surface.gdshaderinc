// 공통 산비탈과 가을 산비탈이 같은 길을 읽는다. 잔설과 억새는 이 값 위에 칠한다.
float dab(vec2 at_){
    return clamp((texture(paper,at_).r-.57)*3.95,-1.,1.);
}

void vertex(){
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    brow_np=dot(world_n.xz,world_p.xz);
    if(wall)NORMAL=ss_swell(COLOR,NORMAL);
#ifdef STILL_LAND
    still_up=0.;
    if(!wall){
        still_up=still_heap(world_p.xz,bounds)*smoothstep(.70,.88,world_n.y)*still_part(world_p,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
        VERTEX+=inverse(mat3(MODEL_MATRIX))*vec3(0.,still_up,0.);
        world_p.y+=still_up;
    }
#endif
    // 산 그림자 끝에만 붓결을 준다. 화면과 충돌에 쓰는 면은 그대로다.
    if(IN_SHADOW_PASS && !wall){
        float low=textureLod(vale,(world_p.xz-vale_bounds.xy)/vale_bounds.zw,0.).r;
        float relief=smoothstep(4.,16.,world_p.y-low);
        vec2 st=world_p.xz+world_p.y*vec2(.21,.41);
        float grain=textureLod(paper,.08*st,2.).r;
        float mark=textureLod(paper,.023*st,2.).r;
        float cut=smoothstep(.35,.76,.65*grain+.35*mark);
        VERTEX.y-=.62*relief*cut;
    }
}

// 누운 땅이 이웃 벼랑의 법선을 받아 벽으로 칠해지는 자리를 바로잡는다. 벽은 제 면의 법선이라 고칠 것이 없다.
// 맡는 자리를 맵으로 가른다. 물가의 풀과 젖은 흙을 맞춘 맵(G–J)은 물 어귀에서 정한 아래 식이 턱까지 맡고,
// 나머지 맵은 벼랑 턱만 고친다(ss_brow). bx_, by_: world_n의 화면 미분. sky_: COLOR.r. part_: brow_np에서 잰 벌어짐
vec3 hill_normal(vec3 n_,vec3 dx_,vec3 dy_,vec3 bx_,vec3 by_,float sky_,float part_,float metres_){
    if(wall)return n_;
    if(!summer_banks)return ss_brow(n_,dx_,dy_,bx_,by_,sky_,part_,metres_);
    // 물 어귀의 평평한 삼각형에서 법선이 물속 절벽을 따라 기운 경우만 바로잡는다.
    vec3 face_=normalize(cross(dx_,dy_));
    face_*=sign(face_.y);
    float apron_=smoothstep(.87,.98,face_.y)*(1.-smoothstep(.68,.92,n_.y));
    return normalize(mix(n_,face_,apron_));
}

void hill_grain(vec3 p_,vec2 h_,out float wash_,out float stroke_,out float fibre_,out float mass_){
    wash_=dab(.034*h_);
    stroke_=dab(h_*vec2(.165,.079)+.012*wash_);
    fibre_=dab(h_*vec2(.522,.414)+.014*stroke_);
    mass_=dab(vec2(dot(p_.xz,vec2(.81,.57))-.18*p_.y,p_.y+.28*p_.z)*vec2(.023,.011));
}

// 길섶의 끊긴 붓끝과 발이 자주 닿는 안쪽을 구분한다.
float hill_path(float lane_,float up_,float wash_,float stroke_,float fibre_){
    if(wall && lane_<=0.)return 0.;
    return smoothstep(.47,.73,lane_+.26*stroke_+.143*fibre_+.11*wash_)*smoothstep(.62,.85,up_);
}

float hill_tread(float lane_,float wash_,float stroke_,float fibre_){
    return smoothstep(.70,1.06,lane_+.24*stroke_+.13*fibre_+.10*wash_);
}

float hill_shore(float margin_,float wash_,float stroke_,float fibre_){
    return .78*smoothstep(.12,.58,margin_+.18*stroke_+.14*fibre_+.08*wash_);
}
