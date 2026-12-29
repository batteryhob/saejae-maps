// 폭포가 적신 바위의 먹. fall_wash.gd가 적어 둔 물줄기 둘레의 바위에만 선다.
// The same indigo that wet.gdshaderinc grinds for the fall of D, drawn along the real course
// of every other fall. Paint only: no normal, depth or collision changes, and a map without a
// fall leaves at the first line.
//
// 세 겹이다. 넓게 번진 바림, 그 위로 흘러내리다 끊기는 붓결, 물가에 고인 진한 먹.
// Every mark is measured on the rock in metres. Nothing here knows the screen but the brush
// size of ss_page(), which the rest of the valley shares.
const int FW_FALLS=4;
const int FW_KNOTS=12;
uniform int fall_count=0;
uniform vec4 fall_course[48]; // 낙차마다 열두 마디. 물줄기의 x, z와 오른쪽, 왼쪽으로 먹이 풀리는 데까지의 거리
uniform vec4 fall_gauge[4];   // 머리의 높이, 발치의 높이, 물의 반폭, 씨
uniform vec4 fall_way[4];     // 물이 나가는 쪽의 왼쪽(x, z)과 나가는 쪽(x, z)

// 한지의 붓결은 27도로 누워 있다. 바로 세워 벽을 따라 떨어지게 한다. size_: 한지 한 장의 가로와 세로(m).
vec2 fw_nib(vec2 m_,vec2 size_){
    vec2 a_=m_/size_;
    return vec2(.891*a_.y+.454*a_.x,.891*a_.x-.454*a_.y);
}
float fw_stain(vec2 m_,vec2 size_,float soft_){
    return clamp((textureLod(paper,fw_nib(m_,size_),soft_).r-.57)*mix(3.9,7.5,clamp(soft_/5.,0.,1.)),-1.,1.);
}
// 물가에서 0, 먹이 다 풀리는 데서 1. y는 떨어진 거리의 비율, z는 씨.
vec3 fw_near(vec3 at_){
    vec3 best_=vec3(9.,0.,0.);
    for(int i_=0;i_<fall_count;i_++){
        vec4 g_=fall_gauge[i_];
        float drop_=g_.x-g_.y;
        float s_=(g_.x-at_.y)/drop_;
        float k_=clamp(s_,0.,1.)*float(FW_KNOTS-1);
        int n_=min(int(k_),FW_KNOTS-2);
        vec4 c_=mix(fall_course[i_*FW_KNOTS+n_],fall_course[i_*FW_KNOTS+n_+1],k_-float(n_));
        vec2 d_=at_.xz-c_.xy;
        if(dot(d_,d_)>2500.)continue;
        float across_=dot(d_,fall_way[i_].xy);
        float out_=dot(d_,fall_way[i_].zw);
        float reach_=(across_>0.?c_.w:c_.z)-g_.z;
        // 머리에서는 물가에만 젖고 내려가며 벌어진다. 발치에서는 물보라가 한 번 더 벌린다.
        reach_*=mix(.42,1.,smoothstep(0.,.38,s_))*(1.+.22*smoothstep(.72,1.,s_));
        float above_=max(at_.y-g_.x,0.)*1.6;
        float below_=max(g_.y-3.-at_.y,0.);
        float e_=length(vec3(max(abs(across_)-g_.z,0.),.7*max(abs(out_)-1.6,0.),above_+below_))/max(reach_,.5);
        if(e_<best_.x)best_=vec3(e_,s_,g_.w);
    }
    return best_;
}
// rock_: 드러난 바위의 몫. 흙, 풀, 눈, 길은 0이라 물들지 않는다.
void fw_soak(vec3 at_,vec3 dx_,vec3 dy_,vec3 nrm_,float metres_,float rock_,inout vec3 lit_,inout vec3 dark_){
    if(fall_count==0||rock_<.004)return;
    vec3 near_=fw_near(at_);
    if(near_.x>1.7)return;
    float x_=smoothstep(.30,.70,nrm_.x*nrm_.x/max(nrm_.x*nrm_.x+nrm_.z*nrm_.z,.0001));
    vec2 m_=vec2(mix(at_.x,at_.z,step(.5,x_))+31.*near_.z,at_.y);
    vec2 mx_=vec2(mix(dx_.x,dx_.z,step(.5,x_)),dx_.y);
    vec2 my_=vec2(mix(dy_.x,dy_.z,step(.5,x_)),dy_.y);

    float tide_=fw_stain(m_,vec2(34.,130.),4.);
    float tongue_=fw_stain(m_+vec2(7.3,0.),vec2(15.,86.),2.5);
    float q_=near_.x+.34*tide_+.20*tongue_;
    float wash_=1.-smoothstep(-.05,1.05,q_);
    vec2 size_=vec2(10.,42.);
    float stroke_=ss_mark(fw_nib(m_,size_),fw_nib(mx_,size_),fw_nib(my_,size_),metres_,1.,1.);
    size_=vec2(3.6,24.);
    float hair_=ss_mark(fw_nib(m_+vec2(1.7,9.),size_),fw_nib(mx_,size_),fw_nib(my_,size_),metres_,1.,1.);

    vec3 c_=lit_;
    c_=mix(c_,c_*vec3(.340,.500,.680),.90*wash_);
    c_=mix(c_,vec3(.120,.265,.400),.55*wash_*wash_);
    float bar_=mix(-.42,.78,smoothstep(.0,1.15,q_));
    float mark_=smoothstep(bar_,bar_+.26,-stroke_-.22*hair_);
    c_=mix(c_,c_*.35+vec3(.045,.140,.235)*.55,.80*mark_*smoothstep(1.35,.7,q_));
    lit_=mix(lit_,c_,rock_);
    dark_=mix(dark_,ss_shade(lit_,0.),rock_*clamp(1.6*max(wash_,mark_),0.,1.));
}
