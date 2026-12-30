// 3스테이지(G–I)의 장마. 붓질과 먹선, 물감은 맑은 날 그대로 두고 볕, 그늘, 공기, 물기만 바꾼다.
// 셰이더가 sansu.gdshaderinc를 부르는 자리에 대신 놓고, 그 다음 줄에서 swap.gdshaderinc를 부른다(turn.gd).
//
// 지키는 것
//   구름이 해를 가려도 낮이다. 볕의 누른 기를 걷고 그늘을 하늘빛으로 띄울 뿐, 여름 풀빛은 어두워지지 않는다.
//   나무와 바위가 드리운 먹그늘은 옅어지되 사라지지 않는다. 볕과 그늘의 차이를 폭우에서도 남긴다.
//   젖은 것은 검어지지 않고 제 빛깔이 짙어진다. 찬빛은 고인 물, 바위 등, 벽을 타는 빗물에만 짧게 놓는다.
//   가장 밝은 것은 언제나 폭포다.
#ifndef SS_MONSOON
#define SS_MONSOON
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/monsoon/air.gdshaderinc"

const vec3 MON_LUM = vec3(.30,.59,.11);
// 구름을 지난 볕. 맑은 날의 SS_GLOW에서 누른 기를 걷었다.
const vec3 MON_GLOW = vec3(1.22,1.25,1.22);

// 빗방울이 여는 동그라미. 한 칸에 한 방울이고 떨어질 때마다 자리를 옮긴다. 닿는 순간은 흰 점, 그 뒤는 번지며 옅어지는 가는 테다.
// foot_: 한 픽셀이 덮는 미터. some_: 방울이 떨어지는 칸의 몫.
float mon_ring(vec2 g_,float cell_,float salt_,float foot_,float some_){
    vec2 q_=g_/cell_;
    vec2 i_=floor(q_);
    float clock_=TIME*(1.10+.80*mon_hash(i_+salt_))+7.*mon_hash(i_+salt_+37.2);
    float t_=fract(clock_);
    float turn_=floor(clock_);
    vec2 o_=vec2(mon_hash(i_+vec2(1.7*turn_,salt_+3.1)),mon_hash(i_+vec2(salt_+8.3,2.3*turn_)))-.5;
    float r_=length(q_-i_-.5-.40*o_);
    float soft_=max(.011,.55*foot_/cell_);
    float want_=.03+.25*t_;
    float line_=1.-smoothstep(.6*soft_,1.7*soft_,abs(r_-want_));
    line_=max(line_*(1.-t_)*(1.-t_),(1.-smoothstep(.035,.035+soft_,r_))*(1.-smoothstep(.06,.20,t_)));
    // 멀어져 한 칸이 몇 픽셀이 안 되면 테를 그릴 자리가 없다.
    return line_*step(mon_hash(i_+vec2(salt_+91.7,turn_)),some_)*(1.-smoothstep(.10,.30,foot_/cell_));
}

// 맑은 날의 ss_veil과 같은 자리의 공기. 비가 굵을수록 가까운 데서 흐려지고, 높은 벽의 어깨에 비구름이 걸린다.
// 눈앞 스무 걸음은 폭우에서도 맑다. 길과 벽은 언제나 제 붓으로 읽힌다.
vec4 mon_veil(vec3 at_,float metres_){
    vec4 g_=textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.);
    float stir_=clamp((textureLod(paper,at_.xz*.0027+vec2(.31,.17),5.).r-.57)*8.,-1.,1.);
    float h_=at_.y-g_.r+7.*stir_;
    float pour_=smoothstep(.05,.90,weather.y);
    float waist_=clamp(.56*g_.g,12.,64.);
    float low_=(.68*smoothstep(32.,128.,metres_)+.12*smoothstep(170.,420.,metres_))
        *(1.-smoothstep(.05*waist_,waist_,h_))*smoothstep(8.,28.,g_.g);
    float air_=mix(.76,.88,pour_)*(1.-exp(-max(metres_-mix(26.,20.,pour_),0.)/mix(290.,150.,pour_)));
    air_*=1.-.16*smoothstep(24.,90.,h_);
    vec3 far_=mix(mon_haze(),mon_low(),mix(.36,.72,weather.x)*smoothstep(180.,760.,metres_));
    float drift_=mon_noise(vec2(at_.x-.4*at_.z,2.3*at_.y)*.021+vec2(.020,.004)*TIME)-.5;
    float cap_=mix(.12,.58,pour_)*weather.x*smoothstep(46.,118.,h_+44.*drift_)*smoothstep(40.,120.,metres_);
    // 폭우의 장막. 가까운 산부터 한 겹씩 뽀얗게 물러난다.
    float sheet_=.34*pour_*pour_*(1.-exp(-max(metres_-14.,0.)/70.));
    cap_=1.-(1.-cap_)*(1.-sheet_);
    float a_=1.-(1.-air_)*(1.-low_);
    vec3 c_=(far_*air_*(1.-low_)+mon_mist()*low_)/max(a_,.0001);
    float b_=1.-(1.-a_)*(1.-cap_);
    return vec4((c_*a_*(1.-cap_)+mon_low()*cap_)/max(b_,.0001),b_);
}

// 구름이 볕을 거르고 그늘을 띄운다. 볕 들던 미색 바위만 은백색으로 식고 쪽빛 먹은 그대로 남는다. 흙길은 황토를 지키며,
// 풀은 노랑만 덜어 푸르러진다.
// green_, clay_: 풀과 흙의 몫. 나머지는 돌이다. 땅과 풀잎이 같은 값을 써서 서로 이어진다.
void mon_cloud(inout vec3 lit_,inout vec3 dark_,float green_,float clay_){
    float y_=dot(lit_,MON_LUM);
    vec3 stone_=mix(lit_,y_*vec3(.955,1.,1.055),.55*smoothstep(-.04,.12,lit_.r-lit_.b))*vec3(.922,.955,.992);
    vec3 earth_=lit_*vec3(.905,.925,.950);
    vec3 grass_=lit_*vec3(.835,.945,.990);
    lit_=mix(lit_,mix(mix(stone_,earth_,clay_),grass_,green_),weather.x);
    vec3 fill_=lit_*mix(vec3(.690,.795,.900),vec3(.700,.810,.860),green_);
    dark_=mix(dark_,fill_,weather.x*mix(.60,.80,smoothstep(.10,.80,weather.y)));
}
// 물기. 풀은 짙고 맑은 녹색, 흙길은 따뜻한 갈색, 바위는 은회색으로 젖는다.
vec3 mon_soak(float green_,float clay_){
    vec3 c_=mix(vec3(.845,.898,.955),vec3(.825,.775,.745),clay_);
    return mix(vec3(1.),mix(c_,vec3(.880,.965,.910),green_),weather.z);
}

#if defined(MON_LAND)
// 땅과 벽. paths, bounds, wall은 hills.gdshader의 것이다.
void mon_ground(inout vec3 lit_,inout vec3 dark_,vec3 at_,vec3 nrm_,vec3 eye_,float metres_,float green_,float clay_){
    float damp_=weather.z;
    float pour_=smoothstep(.30,1.,weather.y);
    vec3 px_=dFdx(at_);
    vec3 py_=dFdy(at_);
    float foot_=.5*(length(px_.xz)+length(py_.xz));

    // 선 바위. 빗물이 스민 세로 번짐과, 그 위를 타고 내리는 가는 물줄기. 벽마다 몇 갈래로 모이고 그 사이의 바위는 비워 둔다.
    float steep_=(1.-smoothstep(.46,.78,nrm_.y))*(1.-green_)*(1.-smoothstep(80.,210.,metres_));
    if(steep_*damp_>.01){
        float gather_=smoothstep(.46,.72,.72*mon_noise(at_.xz*.21+7.7)+.28*mon_noise(at_.xz*.67+2.3));
        vec3 k_=vec3(1.5,.52,1.5);
        float sunk_=ss_jun(at_*k_+vec3(11.3,4.1,2.7),px_*k_,py_*k_,nrm_,metres_,1.5);
        float seep_=damp_*steep_*smoothstep(.10,.48,-sunk_)*mix(.16,1.,gather_);
        lit_*=mix(vec3(1.),vec3(.640,.765,.890),seep_);
        dark_*=mix(vec3(1.),vec3(.780,.860,.935),seep_);
        if(pour_>.01){
            k_=vec3(3.1,.40,3.1);
            vec3 run_=at_+vec3(0.,3.4*TIME,0.);
            float film_=ss_jun(run_*k_+vec3(2.9,17.3,8.1),px_*k_,py_*k_,nrm_,metres_,1.3);
            float slip_=.46*pour_*steep_*gather_*smoothstep(.40,.70,film_)*(1.-smoothstep(60.,120.,metres_));
            lit_=mix(lit_,vec3(.850,.905,.930),slip_);
            dark_=mix(dark_,vec3(.660,.745,.800),slip_);
        }
    }
    // 누운 바위와 물가의 돌. 등에만 하늘이 얇게 비친다.
    float lie_=smoothstep(.72,.95,nrm_.y);
    float lid_=.30*damp_*lie_*(1.-green_)*(1.-clay_)*smoothstep(.42,.66,mon_noise(at_.xz*1.9));
    lit_=mix(lit_,mon_low(),lid_);
    dark_=mix(dark_,mon_low()*vec3(.80,.86,.91),lid_);

    // 흙길. 밟혀 팬 자리에 빗물이 고인다. 고인 물은 짙게 가라앉은 흙빛이고, 구름은 그 위에 가로누운 붓자국으로만 비친다.
    if(!wall && clay_>.02 && damp_>.10 && metres_<90.){
        float trail_=textureLod(paths,(at_.xz-bounds.xy)/bounds.zw,0.).r;
        float level_=smoothstep(.945,.988,nrm_.y);
        float tooth_=clamp((texture(paper,at_.xz*.31).r-.57)*3.9,-1.,1.);
        float bowl_=.58*mon_noise(at_.xz*vec2(.86,1.04)+3.1)+.42*mon_noise(at_.xz*2.3+5.3)+.055*tooth_;
        float brim_=mix(.86,.565,smoothstep(.10,1.,damp_))-.05*pour_;
        float fill_=(bowl_+.10*(trail_-.75)-brim_)*level_;
        float pool_=smoothstep(0.,.030,fill_)*smoothstep(.30,.80,clay_)*(1.-smoothstep(55.,90.,metres_));
        float brink_=smoothstep(-.085,-.010,fill_)*(1.-pool_)*level_*clay_;
        lit_*=mix(vec3(1.),vec3(.800,.775,.780),brink_);
        dark_*=mix(vec3(1.),vec3(.850,.840,.850),brink_);
        if(pool_>.004){
            float low_=1.-clamp(eye_.y,0.,1.);
            // 낮은 눈에는 땅의 얼룩이 저절로 가로획으로 눕는다. 바람에 조금씩 밀린다.
            vec2 lap_=at_.xz+.045*vec2(sin(.9*TIME+2.1*at_.z),cos(.7*TIME+1.7*at_.x));
            float sweep_=.56*mon_noise(lap_*vec2(1.9,2.3)+7.3)+.44*mon_noise(lap_*vec2(5.1,6.2)+2.9)+.07*tooth_;
            float shine_=mix(.14,.92,smoothstep(.42,.58,sweep_))*mix(.50,1.,low_*low_);
            vec3 deep_=lit_*vec3(.640,.640,.690);
            lit_=mix(lit_,mix(deep_,mon_low()*1.03,shine_),pool_);
            dark_=mix(dark_,mix(deep_*vec3(.82,.87,.93),mon_low()*vec3(.86,.90,.94),shine_),pool_);
            float near_=1.-smoothstep(10.,22.,metres_);
            if(near_*weather.y>.004){
                float drop_=mix(.22,1.,weather.y);
                float ring_=max(mon_ring(at_.xz,.34,5.,foot_,drop_),mon_ring(at_.xz+vec2(.17,.29),.25,13.,foot_,drop_));
                lit_=mix(lit_,vec3(.965,.985,.990),.72*ring_*pool_*near_);
            }
        }
    }
    // 굵은 비가 땅에서 튀어 오르며 바닥이 뽀얘진다.
    float dash_=.17*pour_*pour_*lie_*smoothstep(5.,38.,metres_);
    lit_=mix(lit_,mon_mist(),dash_);
    dark_=mix(dark_,mon_mist(),.8*dash_);
}
#endif

vec3 mon_ray(inout vec3 lit_,inout vec3 dark_,vec3 at_,vec3 nrm_,vec3 lens_){
    float metres_=length(at_-lens_);
    vec3 eye_=(lens_-at_)/max(metres_,.01);
#if defined(MON_WOOD)
    float green_=0.;
    float clay_=.75;
#else
    float green_=smoothstep(-.015,.045,lit_.g-max(lit_.r,lit_.b));
    float clay_=smoothstep(.050,.095,lit_.r-lit_.g)*smoothstep(.15,.23,lit_.r-lit_.b)*(1.-green_);
#endif
    vec3 soak_=mon_soak(green_,clay_);
    mon_cloud(lit_,dark_,green_,clay_);
    lit_*=soak_;
    dark_*=mix(vec3(1.),soak_,.75);
#if defined(MON_LAND)
    mon_ground(lit_,dark_,at_,nrm_,eye_,metres_,green_,clay_);
#elif defined(MON_TURF)
    // 잎끝마다 물방울이 하늘을 문다.
    float bead_=.13*weather.z*green_*smoothstep(.46,.70,dot(lit_,MON_LUM));
    lit_=mix(lit_,vec3(.800,.930,.850),bead_);
#elif defined(MON_WOOD)
    // 줄기를 타고 내리는 가는 물길
    float vein_=.26*weather.z*smoothstep(.62,.78,mon_noise(vec2((at_.x-.6*at_.z)*7.,at_.y*1.1)));
    lit_=mix(lit_,vec3(.640,.690,.715),vein_);
#elif defined(MON_STONE)
    float top_=.42*weather.z*smoothstep(.45,.88,nrm_.y)*(1.-green_)*smoothstep(.38,.60,mon_noise(at_.xz*5.3+at_.y));
    lit_=mix(lit_,mon_low(),top_);
    dark_=mix(dark_,mon_low()*vec3(.80,.86,.91),top_);
#endif
    vec4 air_=mon_veil(at_,metres_);
    lit_=mix(lit_,air_.rgb,air_.a);
    dark_=mix(dark_,air_.rgb,air_.a);
    return ss_direct(lit_,dark_)*mix(vec3(1.),MON_GLOW/SS_GLOW,weather.x);
}

// 빛을 받지 않는 것 --------------------------------------------------------------
// 흐르는 물. 쪽빛이 한 겹 가라앉고 흰 물살은 희게 남는다. 빗방울은 가까운 수면에서 동그라미, 먼 수면에서 잔 점이다.
vec3 mon_river(vec3 c_,vec3 at_,vec3 lens_){
    float metres_=length(at_-lens_);
    float y_=dot(c_,MON_LUM);
    float foam_=smoothstep(.76,.95,min(c_.r,c_.g));
    vec3 grey_=mix(vec3(y_)*vec3(.80,1.01,1.05),c_,.62)*vec3(.92,.955,.955);
    vec3 own_=mix(c_,mix(grey_,c_,foam_),weather.x);
    float foot_=.5*(length(dFdx(at_).xz)+length(dFdy(at_).xz));
    float rain_=weather.y;
    if(rain_>.02 && metres_<46.){
        float some_=mix(.16,1.,rain_);
        float ring_=mon_ring(at_.xz,.46,0.,foot_,some_);
        ring_=max(ring_,mon_ring(at_.xz+vec2(.31,.17),.33,9.,foot_,some_));
        ring_=max(ring_,mon_ring(at_.xz+vec2(.12,.43),.62,21.,foot_,some_));
        own_=mix(own_,vec3(.950,.985,.990),.80*ring_*(1.-smoothstep(18.,46.,metres_)));
    }
    // 굵은 비에 두들겨 맞은 수면은 거울이 아니라 젖빛이다.
    own_=mix(own_,mon_mist(),.22*smoothstep(.35,1.,rain_)*smoothstep(6.,50.,metres_));
    vec4 air_=mon_veil(at_,metres_);
    return mix(own_,air_.rgb,air_.a);
}
// 떨어지는 물. 하늘이 흐려도 흰빛은 그대로다. 가닥 사이의 푸른 골만 은회색으로 옮긴다.
vec3 mon_fall(vec3 c_,vec3 at_,vec3 lens_){
    float metres_=length(at_-lens_);
    float y_=dot(c_,MON_LUM);
    vec3 silver_=mix(vec3(.500,.640,.740),vec3(.982,.994,.994),smoothstep(.52,.90,y_));
    vec3 own_=mix(c_,silver_,.62*weather.x);
    // 물이 불면 골이 메워진다
    own_=mix(own_,vec3(.975,.990,.992),.14*smoothstep(.30,1.,weather.y));
    vec4 air_=mon_veil(at_,metres_);
    return mix(own_,air_.rgb,.42*air_.a);
}
// 경계 밖의 먼 산. 푸른 기를 걷고, 비가 굵으면 뒤의 산부터 하늘에 녹는다. tier_: 앞줄 0, 끝줄 1.
vec3 mon_range(vec3 c_,float tier_){
    float y_=dot(c_,MON_LUM);
    vec3 own_=mix(c_,vec3(y_)*vec3(.925,1.,1.055),.74*weather.x);
    float lost_=mix(.10,.34,tier_)*weather.x+mix(.34,.52,tier_)*smoothstep(.10,1.,weather.y);
    return mix(own_,mon_low(),clamp(lost_,0.,.94));
}
#endif
