// 가을 해질녘의 하늘. 위는 자주, 산 너머는 살구와 금이고 그 사이를 얇고 긴 분홍 주황 붓구름이 가로지른다.
// 게임 카메라에는 지평선 위 24도까지만 들어오므로 그 안에서 색이 다 바뀐다.
// 해 쪽은 금빛이 높이 오르고 반대쪽은 일찍 식는다. 구름은 게임 하늘과 같이 방위와 높이에 묶여 있다.
shader_type sky;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
// 빛과 같은 방위에서 먼 산마루에 반쯤 걸린 해. 고도 11도.
const vec3 SETTING = vec3(-.5578,.1908,.8078);

float mark(vec2 at_){
    return clamp((texture(paper,at_).r-.57)*4.0,-1.,1.);
}
float flake(vec2 cell_){
    vec3 a_ = fract(cell_.xyx*vec3(.1031,.1030,.0973));
    a_ += dot(a_,a_.yzx+33.33);
    return fract((a_.x+a_.y)*a_.z);
}
float fleece(vec2 at_){
    vec2 i_ = floor(at_);
    vec2 f_ = at_-i_;
    f_ = f_*f_*(3.-2.*f_);
    return mix(mix(flake(i_),flake(i_+vec2(1.,0.)),f_.x),
        mix(flake(i_+vec2(0.,1.)),flake(i_+vec2(1.,1.)),f_.x),f_.y);
}

// 길게 한 번 끈 마른 붓. at_ 가운데의 방위와 높이, r_ 반 길이와 반 두께, tilt_ 오른쪽으로 오르는 기울기.
// 볕이 산 너머 아래에서 올라오므로 배가 밝고 등은 자줏빛이다. 낮은 구름은 금빛, 높은 구름은 분홍 주황.
void wisp(vec2 p, vec2 at_, vec2 r_, float tilt_, float tooth_, float near_, inout vec3 col_){
    float x = mod(p.x-at_.x+PI,TAU)-PI;
    float u = x/r_.x;
    if (abs(u) < 1.) {
        float own = 17.*at_.x+53.*at_.y;
        float size = .45+1.5*at_.y;
        float z = p.y-at_.y-tilt_*x*(1.+.55*u)+.017*(fleece(vec2(x*4.6,own))-.5);
        float in_ = 1.-u*u-z*z/(r_.y*r_.y);
        if (in_ > 0.) {
            vec2 q = vec2(x,z)/size+own;
            float broad = fleece(q*vec2(4.4,64.));
            float pull = .50*broad+.32*fleece(q*vec2(12.,140.))+.18*fleece(q*vec2(38.,260.));
            float thick = pull+.52*in_-.68+.05*tooth_;
            float a_ = .92*smoothstep(0.,.36,thick)*smoothstep(0.,.22,in_);
            a_ = max(a_,.32*in_*broad);
            float belly = 1.-smoothstep(-.70,.70,z/r_.y);
            float high = smoothstep(.21,.38,at_.y);
            vec3 lit = mix(vec3(1.,.890,.650),vec3(1.,.620,.500),high);
            lit = mix(lit*vec3(.95,.88,1.05),lit,near_);
            vec3 back = mix(vec3(.930,.600,.515),vec3(.715,.430,.590),high);
            col_ = mix(col_,mix(back,lit,.28+.72*belly),a_);
        }
    }
}

void sky(){
    vec3 d = EYEDIR;
    vec2 uv = vec2(d.x+.24*d.y-.316*d.z,d.y+.22*d.z+.11*d.x);
    vec2 uv2 = vec2(.94*d.z+.23*d.x,.6*d.y-.92*d.x);
    float painted = smoothstep(.024,.34,abs(dot(d,vec3(.39,-.07,.91))));
    float bloom = mix(mark(uv2*.63),mark(uv*.63),painted);
    float drag = mix(mark(uv2*vec2(1.1,3.4)),mark(uv*vec2(1.1,3.4)),painted);
    float fibre = mix(mark(uv2*7.6),mark(uv*7.6),painted);

    float near = .5+.5*dot(normalize(d.xz+vec2(.0001)),normalize(SETTING.xz)); // 해 쪽 1, 반대쪽 0
    vec3 gold = mix(vec3(.930,.690,.640),vec3(1.,.860,.560),near);
    vec3 peach = mix(vec3(.840,.590,.650),vec3(1.,.700,.460),near);
    vec3 rose = mix(vec3(.670,.470,.640),vec3(.925,.530,.510),near);
    vec3 plum = mix(vec3(.470,.355,.585),vec3(.620,.375,.580),near);
    vec3 night = vec3(.330,.260,.500);
    float t = d.y-.055*near*near+.011*bloom+.006*drag;
    vec3 col = mix(gold,peach,smoothstep(.03,.17,t));
    col = mix(col,rose,smoothstep(.11,.23,t));
    col = mix(col,plum,smoothstep(.20,.33,t));
    col = mix(col,night,smoothstep(.31,.66,t));

    // 산 너머에서 번지는 금빛과, 산마루에 걸린 해. 테두리를 긋지 않고 가장 밝은 자리로만 둔다.
    float disc = acos(clamp(dot(d,normalize(SETTING)),-1.,1.));
    col = mix(col,vec3(1.,.870,.560),.78*exp(-13.*disc*disc));
    col = mix(col,vec3(1.,.970,.800),1.-smoothstep(.026,.054,disc+.003*fibre));

    vec2 p = vec2(atan(d.x,-d.z),d.y);
    float tooth = .6*drag+.4*fibre;
    // C-S3가 보는 남서쪽.
    wisp(p,vec2(-2.62,.392),vec2(.56,.021), .04,tooth,near,col);
    wisp(p,vec2(-1.86,.376),vec2(.46,.018),-.03,tooth,near,col);
    wisp(p,vec2(-2.26,.330),vec2(.60,.019), .03,tooth,near,col);
    wisp(p,vec2(-2.78,.292),vec2(.40,.015),-.03,tooth,near,col);
    wisp(p,vec2(-1.98,.276),vec2(.36,.013), .04,tooth,near,col);
    wisp(p,vec2(-2.40,.247),vec2(.42,.011), .01,tooth,near,col);
    wisp(p,vec2(-2.86,.226),vec2(.28,.009), .02,tooth,near,col);
    // C-S1과 C-S2가 보는 남동쪽.
    wisp(p,vec2( 1.98,.394),vec2(.50,.020), .04,tooth,near,col);
    wisp(p,vec2( 2.80,.380),vec2(.46,.019),-.04,tooth,near,col);
    wisp(p,vec2( 2.30,.338),vec2(.62,.019),-.02,tooth,near,col);
    wisp(p,vec2( 1.80,.290),vec2(.42,.015), .03,tooth,near,col);
    wisp(p,vec2( 2.66,.284),vec2(.46,.014), .02,tooth,near,col);
    wisp(p,vec2( 2.22,.238),vec2(.42,.011),-.01,tooth,near,col);
    wisp(p,vec2( 2.92,.222),vec2(.30,.009), .02,tooth,near,col);
    // 나머지 방위와 머리 위.
    wisp(p,vec2(-1.20,.350),vec2(.50,.018), .03,tooth,near,col);
    wisp(p,vec2( -.52,.300),vec2(.46,.015),-.03,tooth,near,col);
    wisp(p,vec2( -.10,.385),vec2(.54,.020), .03,tooth,near,col);
    wisp(p,vec2(  .46,.262),vec2(.44,.013), .02,tooth,near,col);
    wisp(p,vec2(  .98,.345),vec2(.54,.018),-.03,tooth,near,col);
    wisp(p,vec2( -.90,.226),vec2(.36,.010), .01,tooth,near,col);
    wisp(p,vec2(-2.20,.560),vec2(.56,.040), .05,tooth,near,col);
    wisp(p,vec2( -.60,.600),vec2(.56,.040),-.05,tooth,near,col);
    wisp(p,vec2(  .95,.570),vec2(.56,.040), .06,tooth,near,col);
    wisp(p,vec2( 2.45,.590),vec2(.56,.040),-.04,tooth,near,col);

    COLOR = col+vec3(.005*fibre+.004*drag);
}
