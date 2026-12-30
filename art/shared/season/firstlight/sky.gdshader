// 1스테이지(A–C)의 하늘. 달밤에서 미명을 지나 해가 드는 새벽까지 fl_hour 하나로 이어진다.
// 구름은 한낮의 하늘(art/d/looks/light/summer.gdshader)과 같은 자리, 같은 붓이다. 방위와 높이에 묶여 있어
// 카메라를 따라 미끄러지지 않는다. TIME은 읽지 않는다. 읽으면 엔진이 매 프레임 하늘을 다시 굽는다.
shader_type sky;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float elevation = -.052;
uniform vec3 moon = vec3(-.530,.358,.768); // 달이 선 자리. A에서는 달빛이 오는 방위, B에서는 서산 위다
uniform vec3 rising = vec3(.888,.200,.414); // 새벽 해가 뜨는 자리
#include "res://art/shared/season/firstlight/hour.gdshaderinc"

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
// 길게 한 번 끈 마른 붓. 뜻은 한낮의 하늘과 같다.
void wisp(vec2 p, vec2 at_, vec2 r_, float tilt_, float tooth_, inout float white_){
    float x = mod(p.x-at_.x+PI,TAU)-PI;
    float u = x/r_.x;
    if (abs(u) < 1.) {
        float own = 17.*at_.x+53.*at_.y;
        float size = .45+1.5*at_.y;
        float z = p.y-at_.y-tilt_*x*(1.+.55*u)+.036*size*(fleece(vec2(x*6.5,own))-.5);
        float in_ = 1.-u*u-z*z/(r_.y*r_.y);
        if (in_ > 0.) {
            vec2 q = vec2(x,z)/size+own;
            float broad = fleece(q*vec2(5.9,50.));
            float pull = .50*broad+.32*fleece(q*vec2(16.,118.))+.18*fleece(q*vec2(47.,238.));
            float thick = pull+.50*in_-.71+.05*tooth_;
            float a_ = .95*smoothstep(0.,.42,thick)*smoothstep(0.,.22,in_);
            a_ = max(a_,.34*in_*broad);
            white_ = 1.-(1.-white_)*(1.-a_);
        }
    }
}
// 붓끝으로 찍은 별. 하늘을 잘게 나눈 칸마다 많아야 하나이고 크기가 저마다 다르다. x 밝기, y 누런 기
vec2 star(vec3 d, float cells, float few){
    vec3 cell = floor(d*cells);
    vec3 a = fract(cell*vec3(.1031,.1030,.0973));
    a += dot(a,a.yxz+33.33);
    vec3 h = fract((a.xxy+a.yxx)*a.zyx);
    if (h.x > few) { return vec2(0.); }
    vec3 at = normalize(cell+.5+.56*(fract(h*17.3+h.zxy*5.1)-.5));
    float size = mix(.0011,.0031,pow(fract(h.y*7.7),3.));
    float r = length(d-at);
    return vec2((1.-smoothstep(.45*size,1.25*size,r))*mix(.42,1.,fract(h.z*9.1)),step(.72,fract(h.y*3.3)));
}

void sky(){
    vec3 d = EYEDIR;
    float y = d.y-elevation;
    vec2 uv = vec2(d.x+.24*d.y-.316*d.z,d.y+.22*d.z+.11*d.x);
    vec2 uv2 = vec2(.94*d.z+.23*d.x,.6*d.y-.92*d.x);
    float painted = smoothstep(.024,.34,abs(dot(d,vec3(.39,-.07,.91))));
    float bloom = mix(mark(uv2*.63),mark(uv*.63),painted);
    float drag = mix(mark(uv2*vec2(1.1,3.4)),mark(uv*vec2(1.1,3.4)),painted);
    float fibre = mix(mark(uv2*7.6),mark(uv*7.6),painted);

    float toward = fl_toward(d);
    vec3 low = fl_low(toward);
    vec3 mid = fl_three(mix(vec3(.118,.200,.440),vec3(.165,.260,.510),toward),
        mix(vec3(.415,.480,.735),vec3(.860,.715,.730),toward),
        mix(vec3(.800,.800,.885),vec3(1.,.870,.735),toward));
    vec3 high = fl_three(vec3(.066,.126,.330),vec3(.255,.365,.650),vec3(.510,.670,.875));
    vec3 top = fl_three(vec3(.040,.078,.235),vec3(.145,.245,.520),vec3(.320,.530,.815));
    float wet = y+.010*bloom+.005*drag;
    // 이 고갯길에서는 산마루가 하늘을 30°쯤 가린다. 밝아 오는 띠를 그 위까지 끌어올려야 길에서 보인다.
    float lift = fl_one(1.,1.55,1.55);
    vec3 col = mix(low,mid,smoothstep(0.,.24*lift,wet));
    col = mix(col,high,smoothstep(.17*lift,.50*lift,wet));
    col = mix(col,top,smoothstep(.48*lift,1.05,wet));

    float night = 1.-smoothstep(.16,.42,fl_hour);
    if (night > 0.) {
        vec2 s = star(d,19.,.17);
        vec2 t = star(d.zxy,34.,.075)*vec2(.62,1.);
        vec2 dot_ = s.x > t.x ? s : t;
        col = mix(col,mix(vec3(.800,.885,1.),vec3(1.,.930,.760),dot_.y),dot_.x*night*smoothstep(.02,.22,y));
    }

    // 달. 종이를 비워 달을 남기고 둘레의 어둠과 달무리로 떠오르게 한다. 날이 밝으면 낮달로 바랜다.
    float moon_seen = 1.-smoothstep(.56,.80,fl_hour);
    float disc = acos(clamp(dot(d,normalize(moon)),-1.,1.));
    if (moon_seen > 0. && disc < 1.2) {
        float lamp = 1.-smoothstep(.20,.55,fl_hour);
        col = mix(col,vec3(.470,.585,.830),(.46*exp(-15.*disc*disc)+.30*exp(-120.*disc*disc))*lamp);
        col = mix(col,vec3(.560,.660,.870),.16*lamp*exp(-pow((disc-.205)/.017,2.))*(.8+.2*drag));
        float seal = 1.-smoothstep(.0455,.0495,disc+.0022*fibre);
        vec3 face = d-normalize(moon);
        float sea = smoothstep(.10,.75,fleece(face.xy*46.+vec2(3.1,face.z*31.))*.62+fleece(face.zy*92.)*.38);
        vec3 body = mix(vec3(1.,.985,.905),vec3(.905,.900,.850),.62*sea);
        col = mix(col,mix(body,vec3(.930,.935,.930),1.-lamp),seal*mix(.62,1.,lamp)*moon_seen);
    }

    vec2 p = vec2(atan(d.x,-d.z),y);
    float tooth = .6*drag+.4*fibre;
    float white = 0.;
    wisp(p,vec2(-2.55,.580),vec2(.50,.066), .06,tooth,white);
    wisp(p,vec2(-1.10,.630),vec2(.52,.070),-.05,tooth,white);
    wisp(p,vec2(  .42,.570),vec2(.46,.062), .07,tooth,white);
    wisp(p,vec2( 1.98,.610),vec2(.50,.068), .04,tooth,white);
    wisp(p,vec2(-2.94,.335),vec2(.31,.036), .05,tooth,white);
    wisp(p,vec2(-2.22,.375),vec2(.36,.042),-.06,tooth,white);
    wisp(p,vec2(-1.52,.310),vec2(.30,.031), .05,tooth,white);
    wisp(p,vec2( -.80,.385),vec2(.37,.043), .12,tooth,white);
    wisp(p,vec2( -.10,.320),vec2(.32,.035),-.04,tooth,white);
    wisp(p,vec2(  .56,.355),vec2(.30,.034), .06,tooth,white);
    wisp(p,vec2( 1.30,.345),vec2(.36,.041), .06,tooth,white);
    wisp(p,vec2( 2.16,.370),vec2(.36,.042),-.10,tooth,white);
    wisp(p,vec2( 2.80,.290),vec2(.28,.028), .04,tooth,white);
    wisp(p,vec2(-2.62,.425),vec2(.24,.020), .03,tooth,white);
    wisp(p,vec2(-1.86,.430),vec2(.22,.018),-.03,tooth,white);
    wisp(p,vec2( -.44,.435),vec2(.22,.018),-.02,tooth,white);
    wisp(p,vec2(  .90,.405),vec2(.24,.020), .04,tooth,white);
    wisp(p,vec2( 1.72,.400),vec2(.25,.021),-.03,tooth,white);
    wisp(p,vec2(-2.58,.220),vec2(.21,.015), .03,tooth,white);
    wisp(p,vec2(-1.86,.240),vec2(.23,.017),-.03,tooth,white);
    wisp(p,vec2( -.46,.240),vec2(.23,.017), .02,tooth,white);
    wisp(p,vec2(  .20,.215),vec2(.20,.014),-.03,tooth,white);
    wisp(p,vec2(  .96,.262),vec2(.20,.017), .05,tooth,white);
    wisp(p,vec2( 1.68,.258),vec2(.24,.019),-.04,tooth,white);
    wisp(p,vec2( 2.46,.228),vec2(.22,.016), .03,tooth,white);
    // 달이 비치는 구름은 푸른 은빛, 미명의 구름은 동쪽 배만 붉고, 해가 들면 살구빛으로 환하다.
    vec3 cloud = fl_three(mix(vec3(.270,.365,.610),vec3(.480,.590,.820),toward),
        mix(vec3(.500,.540,.750),vec3(.985,.735,.680),toward),
        mix(vec3(.945,.880,.905),vec3(1.,.900,.760),toward));
    col = mix(col,cloud,white*fl_one(.62,.80,.92)*smoothstep(.05,.16,y));

    // 해. 산마루 위에 막 오른 자리다.
    float up = smoothstep(.70,.86,fl_hour);
    if (up > 0.) {
        float sun_ = acos(clamp(dot(d,normalize(rising)),-1.,1.));
        col = mix(col,vec3(1.,.900,.650),up*.72*exp(-7.*sun_*sun_));
        col = mix(col,vec3(1.,.975,.840),up*(1.-smoothstep(.043,.052,sun_+.003*fibre)));
    }
    COLOR = col+vec3(.004*fibre+.003*drag);
}
