// 1스테이지(A–C)의 하늘. 달밤에서 미명을 지나 해가 드는 새벽까지 fl_hour 하나로 이어진다.
// 구름은 한낮의 하늘(art/d/looks/light/summer.gdshader)과 같은 자리, 같은 붓이다. 방위와 높이에 묶여 있어
// 카메라를 따라 미끄러지지 않는다. TIME은 읽지 않는다. 읽으면 엔진이 매 프레임 하늘을 다시 굽는다.
shader_type sky;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float elevation = -.052;
uniform vec3 moon = vec3(-.530,.358,.768); // 달이 선 자리. A에서는 달빛이 오는 방위, B에서는 서산 위다
uniform vec3 rising = vec3(.888,.200,.414); // 새벽 해가 뜨는 자리
#include "res://art/shared/season/firstlight/hour.gdshaderinc"

#include "res://art/shared/season/cloud_brush.gdshaderinc"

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
// 천구의 위쪽을 한 장으로 편다. 방위 이음선이 없고, 별의 중심과 빛 번짐은 같은 하늘 방향에 고정된다.
vec3 starlight(vec2 chart,float count,float amount,float radius,float shine){
    vec2 p=chart*count;
    vec2 cell=floor(p);
    vec2 seed=cell+17.;
    float pick=flake(seed);
    if(pick>amount)return vec3(0.);
    vec2 offset=vec2(flake(seed.yx+7.13),flake(seed.xy+42.55))-.5;
    vec2 delta=(fract(p)-.5-.66*offset)/count;
    float power_=pow(flake(seed+87.2),3.);
    float size=radius*(.68+.54*power_);
    float rr=dot(delta,delta)/(size*size);
    float core=exp(-rr);
    float haze=.30*power_*exp(-.094*rr)+.074*power_*exp(-.024*rr);
    vec3 tint=mix(vec3(.69,.85,1.),vec3(1.,.876,.63),smoothstep(.59,.87,flake(seed+32.1)));
    float fade=1.-smoothstep(.085,.17,length(delta)*count);
    return tint*(core+haze)*fade*shine*(.46+.76*power_);
}

// 은하수는 엷은 바림을 두 번 겹친 뒤 사이를 비운다. 은빛이 남은 데에만 잔별을 모은다.
vec3 night_ink(vec3 d,vec3 hand,float disc){
    vec2 chart=d.xz*inversesqrt(max(.5,.5+.5*d.y));
    float soft=fleece(6.7*chart+27.1);
    float salt=fleece(27.*chart+1.5);
    float lat=dot(d,normalize(vec3(.96,1.,.017)))+.104*(soft-.5)+.028*hand.x;
    float light=exp(-24.*lat*lat);
    float vein=lat+.048*(salt-.5)+.014*hand.z;
    float lane=1.-.86*exp(-670.*vein*vein);
    float pool=light*lane*smoothstep(.04,.93,.62*soft+.38*salt+.21*hand.y+.10*hand.z);
    vec3 ink=mix(vec3(.105,.18,.27),vec3(.243,.15,.23),salt);
    vec3 milk=pool*ink+light*vec3(.016,.022,.05);
    vec3 stars=starlight(chart,12.,.31,.0028,.91);
    stars+=starlight(chart+3.12,26.,.22,.0017,.60);
    if(light>.012)stars+=starlight(chart-12.31,55.,.52,.00124,.41)*(.20*light+pool);
    return (milk+stars)*smoothstep(.050,.29,d.y)*smoothstep(.057,.245,disc);
}

void sky(){
    vec3 d = EYEDIR;
    float y = d.y-elevation;
    float bearing=atan(d.x,-d.z);
    vec3 hand=cloud_fibre(d,bearing);
    float bloom=hand.x;
    float drag=hand.y;
    float fibre=hand.z;
    vec2 sweep=cloud_scroll(vec2(bearing,y),hand);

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

    float night=1.-smoothstep(.16,.42,fl_hour);
    float disc=acos(clamp(dot(d,normalize(moon)),-1.,1.));
    if(night>0.){
        col*=1.-vec3(.24,.18,.10)*night*smoothstep(.15,.55,y);
        col+=night_ink(d,hand,disc)*night;
    }

    // 달빛은 달에 가까울수록 빠르게 밝아지고, 달무리는 멀리서 한지에 풀린다.
    float moon_seen=1.-smoothstep(.56,.80,fl_hour);
    float lamp=1.-smoothstep(.20,.55,fl_hour);
    float rim=max(0.,disc-.039);
    float pearl=lamp*(.27*exp(-39.*rim)+.10*exp(-9.*rim));
    if(moon_seen>0. && disc<1.2){
        float spill=exp(-13.*disc*disc)*lamp;
        col+=vec3(.108,.172,.24)*spill+vec3(.75,.88,1.)*pearl;
        float seal=1.-smoothstep(.037,.041,disc+.0014*fibre);
        vec3 face=d-normalize(moon);
        float sea=smoothstep(.24,.80,.62*fleece(face.xy*58.+vec2(3.1,face.z*36.))+.38*fleece(face.zy*100.));
        vec3 body=mix(vec3(1.,1.,.96),vec3(.785,.851,.932),sea*.76);
        col=mix(col,mix(vec3(.930,.935,.930),body,lamp),seal*mix(.62,1.,lamp)*moon_seen);
    }

    col+=vec3(.036,.024,.021)*(.82*bloom+.46*drag+.20*fibre)*smoothstep(.07,.34,y);
    // 달이 비치는 구름은 푸른 은빛, 미명의 구름은 동쪽 배만 붉고, 해가 들면 살구빛으로 환하다.
    vec3 cloud = fl_three(mix(vec3(.270,.365,.610),vec3(.480,.590,.820),toward),
        mix(vec3(.500,.540,.750),vec3(.985,.735,.680),toward),
        mix(vec3(.945,.880,.905),vec3(1.,.900,.760),toward));
    vec3 foot=cloud-fl_three(vec3(.09,.11,.14),vec3(.14,.125,.11),vec3(.11,.12,.10));
    vec3 paint=mix(foot,cloud,smoothstep(.02,.66,sweep.y+.22*bloom));
    // 역광을 받은 얇은 구름 가장자리. 두꺼운 자리는 별을 가리고 달빛 일부만 통과시킨다.
    float silver=lamp*exp(-20.*disc*disc);
    paint+=vec3(.38,.47,.59)*silver*(1.-.62*sweep.x)+.64*pearl;
    col=mix(col,paint,sweep.x*fl_one(.68,.84,.97)*(1.-.53*silver));

    // 해. 산마루 위에 막 오른 자리다.
    float up = smoothstep(.70,.86,fl_hour);
    if (up > 0.) {
        float sun_ = acos(clamp(dot(d,normalize(rising)),-1.,1.));
        col = mix(col,vec3(1.,.900,.650),up*.72*exp(-7.*sun_*sun_));
        col = mix(col,vec3(1.,.975,.840),up*(1.-smoothstep(.043,.052,sun_+.003*fibre)));
    }
    COLOR = col+vec3(.004*fibre+.003*drag);
}
