// 3스테이지(G–I)의 장마. 붓질과 먹선, 물감은 맑은 날 그대로 두고 볕, 그늘, 공기, 물기만 바꾼다.
// 셰이더가 sansu.gdshaderinc를 부르는 자리에 대신 놓고, 그 다음 줄에서 swap.gdshaderinc를 부른다(turn.gd).
//
// 지키는 것
//   장마는 어둡다. 흐린 날부터 볕이 없고 비가 굵을수록 가라앉는다. 그래도 낮이라 길과 풀과 벽은 늘 갈려 읽힌다.
//   화면에 먹물 한 장을 씌우지 않는다. 물감마다 따로 누른다. 미색 바위는 가운데 밝기의 청회색으로, 쪽빛 먹은 남청으로, 형광 연두는
//   그늘진 풀빛으로, 솔은 깊은 청록으로 간다. 흙은 갈회색, 줄기는 따뜻한 갈색을 지키고 꽃은 거의 그대로 둔다.
//   나무와 바위가 드리운 먹그늘은 옅어지되 사라지지 않는다. 볕과 그늘의 차이를 폭우에서도 남긴다.
//   찬빛은 고인 물, 바위 등, 벽을 타는 빗물에만 짧게 놓는다.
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
    float h_=at_.y-g_.r+ss_bank(at_);
    float pour_=smoothstep(.05,.90,weather.y);
    float waist_=clamp(.56*g_.g,12.,64.);
    float low_=(.68*smoothstep(32.,128.,metres_)+.12*smoothstep(170.,420.,metres_))
        *(1.-smoothstep(.26*waist_,.88*waist_,h_))*smoothstep(8.,28.,g_.g);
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

// 물감마다의 몫. x 잎과 풀, y 흙과 나무, z 꽃. 나머지는 돌이다. 땅과 풀잎이 같은 값을 써서 서로 이어진다.
vec3 mon_share(vec3 c_){
    float green_=smoothstep(-.015,.045,c_.g-max(c_.r,c_.b));
#if defined(MON_WOOD)
    return vec3(0.,1.,0.);
#elif defined(MON_HOUSE)
    // 소나무와 마루널은 줄기처럼, 기와와 화강암은 바위처럼 젖는다. 뇌록은 꽃처럼 제 빛깔을 지킨다. pigment는 건축 채색의 것이다.
    return pigment<2?vec3(0.,1.,0.):pigment==4?vec3(0.,0.,1.):vec3(0.);
#elif defined(MON_LAND) || defined(MON_STONE)
    return vec3(green_,smoothstep(.050,.095,c_.r-c_.g)*smoothstep(.15,.23,c_.r-c_.b)*(1.-green_),0.);
#else
    // 풀포기와 나무갓에는 돌이 없다. 솔의 쪽빛 그늘도 잎이고, 붉거나 희거나 누르거나 보라인 것은 꽃과 열매다.
    float leaf_=max(green_,smoothstep(.02,.09,c_.g-c_.r));
    float twig_=(1.-leaf_)*(1.-smoothstep(.36,.62,max(c_.r,c_.b)));
    return vec3(leaf_,twig_,1.-leaf_-twig_);
#endif
}
// 구름 밑의 제 색. 볕 들던 미색 바위는 청회색으로 앉고 이미 쪽빛인 먹은 제 빛깔을 지킨 채 더 깊어진다.
// 노랑이 많은 풀빛일수록 노랑을 많이 던다. 빛깔을 다 빼지 않는다.
vec3 mon_paint(vec3 c_,vec3 share_){
    float gloom_=weather.w;
    float y_=dot(c_,MON_LUM);
    float ink_=smoothstep(.03,.17,c_.b-c_.r);
    vec3 stone_=mix(y_*vec3(.820,1.,1.195),c_,mix(.10,.60,ink_))*mix(.63,.500,gloom_)*mix(1.,.80,ink_)
        +vec3(.004,.018,.040)*ink_;
    vec3 earth_=mix(y_*vec3(1.085,.970,.850),c_,.50)*mix(.72,.65,gloom_);
    float lime_=smoothstep(.12,.42,c_.g-c_.b);
#if defined(MON_LEAF)
    vec3 grass_=c_*mix(vec3(.58,.68,.73),vec3(.50,.60,.78),lime_)*mix(1.,.82,gloom_);
#else
    vec3 grass_=c_*mix(vec3(.62,.70,.76),vec3(.555,.655,.79),lime_)*mix(1.,.84,gloom_);
#endif
#if defined(MON_WOOD) || defined(MON_HOUSE)
    earth_=c_*mix(vec3(.80,.755,.74),vec3(.68,.630,.61),gloom_);
#endif
#if defined(MON_HOUSE)
    // 다듬은 소나무는 줄기보다 붉다. 볕이 없으면 붉은 기를 반쯤 걷어 젖은 갈색으로 앉힌다.
    earth_=mix(dot(earth_,MON_LUM)*vec3(1.28,.96,.78),earth_,.50)*mix(.94,.83,gloom_);
#endif
    vec3 bloom_=c_*mix(vec3(.92,.89,.92),vec3(.84,.80,.84),gloom_);
    return stone_*(1.-share_.x-share_.y-share_.z)+grass_*share_.x+earth_*share_.y+bloom_*share_.z;
}
// 구름이 볕을 거르고 그늘을 메운다. 그늘은 제 색에서 한 겹만 식는다.
void mon_cloud(inout vec3 lit_,inout vec3 dark_,vec3 share_){
    vec3 own_=mon_paint(lit_,share_);
    vec3 cool_=vec3(.790,.840,.900)*(1.-share_.x-share_.y-share_.z)+vec3(.710,.805,.830)*share_.x
        +vec3(.760,.785,.850)*share_.y+vec3(.830,.790,.880)*share_.z;
    float kept_=dot(own_,MON_LUM)/max(dot(lit_,MON_LUM),.02);
    dark_=mix(dark_,mix(dark_*kept_,own_*cool_,mix(.86,.93,smoothstep(.10,.80,weather.y))),weather.x);
    lit_=mix(lit_,own_,weather.x);
}
// 물기. 풀은 맑은 녹색, 흙길은 갈색, 바위는 은회색으로 한 겹 짙어진다.
vec3 mon_soak(vec3 share_){
    vec3 c_=vec3(.885,.918,.955)*(1.-share_.x-share_.y-share_.z)+vec3(.900,.965,.925)*share_.x
        +vec3(.865,.832,.815)*share_.y+vec3(.970,.965,.975)*share_.z;
    return mix(vec3(1.),c_,weather.z);
}

#if defined(MON_LAND)
// 땅과 벽. paths, bounds, wall은 hills.gdshader의 것이다.
void mon_ground(inout vec3 lit_,inout vec3 dark_,vec3 at_,vec3 nrm_,vec3 eye_,float metres_,float green_,float clay_,float inked_){
    float damp_=weather.z;
    float pour_=smoothstep(.30,1.,weather.y);
    vec3 px_=dFdx(at_);
    vec3 py_=dFdy(at_);
    float foot_=.5*(length(px_.xz)+length(py_.xz));

    // 선 바위. 젖은 벽은 한 색으로 서지 않는다. 구름빛을 받는 어깨는 옅고 빗물이 내려 모이는 발치로 갈수록 먹이 고인다(바림).
    // 그 위로 빗물이 스민 세로 번짐과 타고 내리는 가는 물줄기가 몇 갈래로 모이고, 그 사이의 바위는 비워 둔다.
    float rise_=(1.-smoothstep(.46,.78,nrm_.y))*(1.-green_)*(1.-clay_);
    if(rise_>.01){
        float climb_=at_.y-textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.).r;
        float broad_=.56*mon_noise(vec2(at_.x+at_.z,.46*at_.y)*.071+1.7)+.44*mon_noise(vec2(at_.x-at_.z,.27*at_.y)*.173+6.1);
        float laden_=broad_+.20*(1.-smoothstep(3.,40.,climb_))-.12*smoothstep(30.,100.,climb_);
        laden_=mix(.46,laden_,1.-smoothstep(90.,260.,metres_));
        float ink_=smoothstep(.46,.74,laden_);
        float mist_=1.-smoothstep(.22,.46,laden_);
        float take_=rise_*mix(.55,1.,damp_)*(1.-.75*inked_); // 폭포가 이미 적신 먹에는 비를 한 번 더 얹지 않는다. 거기서는 물가부터 풀리는 농담이 남는다
        lit_*=mix(vec3(1.),vec3(.680,.765,.865),take_*ink_)*mix(vec3(1.),vec3(1.170,1.150,1.110),take_*mist_);
        dark_*=mix(vec3(1.),vec3(.770,.835,.910),take_*ink_)*mix(vec3(1.),vec3(1.090,1.080,1.050),take_*mist_);
    }
    float steep_=rise_*(1.-smoothstep(80.,210.,metres_));
    if(steep_*damp_>.01){
        float side_=ss_flank(nrm_);
        float gather_=smoothstep(.46,.72,.72*mon_noise(at_.xz*.21+7.7)+.28*mon_noise(at_.xz*.67+2.3));
        float sunk_=ss_sujik(at_+vec3(11.3,4.1,2.7),px_,py_,side_,vec2(3.6,30.),metres_);
        float seep_=damp_*steep_*smoothstep(.02,.44,-sunk_)*mix(.16,1.,gather_)*(1.-.60*inked_);
        lit_*=mix(vec3(1.),vec3(.640,.765,.890),seep_);
        dark_*=mix(vec3(1.),vec3(.780,.860,.935),seep_);
        if(pour_>.01){
            float film_=ss_sujik(at_+vec3(2.9,17.3+3.4*TIME,8.1),px_,py_,side_,vec2(1.5,19.),metres_);
            float slip_=.46*pour_*steep_*gather_*smoothstep(.30,.62,film_)*(1.-smoothstep(60.,120.,metres_));
            vec3 silver_=mix(mon_low(),vec3(.800,.860,.890),.40);
            lit_=mix(lit_,silver_,slip_);
            dark_=mix(dark_,silver_*vec3(.80,.85,.89),slip_);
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
                lit_=mix(lit_,vec3(.810,.865,.888),.72*ring_*pool_*near_);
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
    vec4 air_=mon_veil(at_,metres_);
    vec3 share_=mon_share(lit_);
#if defined(MON_LAND)
    share_.y*=smoothstep(.50,.72,nrm_.y); // 선 바위의 볕 든 미색은 흙이 아니다. 누런 얼룩으로 남기지 않고 청회색으로 앉힌다
    float ink_=(1.-share_.x-share_.y)*smoothstep(.07,.20,lit_.b-lit_.r)*(1.-smoothstep(.42,.70,dot(lit_,MON_LUM)));
#else
    float ink_=0.;
#endif
    float green_=share_.x;
    float clay_=share_.y;
    vec3 soak_=mon_soak(share_);
    mon_cloud(lit_,dark_,share_);
    lit_*=soak_;
    dark_*=mix(vec3(1.),soak_,.75);
#if defined(MON_LAND)
    mon_ground(lit_,dark_,at_,nrm_,eye_,metres_,green_,clay_,ink_);
#elif defined(MON_TURF)
    // 잎끝마다 물방울이 하늘을 문다.
    float bead_=.16*weather.z*green_*smoothstep(.34,.52,dot(lit_,MON_LUM));
    lit_=mix(lit_,vec3(.610,.745,.690),bead_);
#elif defined(MON_WOOD)
    // 줄기를 타고 내리는 가는 물길
    float vein_=.26*weather.z*smoothstep(.62,.78,mon_noise(vec2((at_.x-.6*at_.z)*7.,at_.y*1.1)));
    lit_=mix(lit_,vec3(.450,.495,.520),vein_);
#elif defined(MON_HOUSE)
    // 지붕과 돌턱의 등에 하늘이 비친다. 처마 밑의 나무에는 물이 흐르지 않는다.
    float roof_=.46*weather.z*float(pigment==2||pigment==3)*smoothstep(.45,.88,nrm_.y)*smoothstep(.36,.62,mon_noise(at_.xz*4.1+at_.y));
    lit_=mix(lit_,mon_low(),roof_);
    dark_=mix(dark_,mon_low()*vec3(.80,.86,.91),roof_);
#elif defined(MON_STONE)
    float top_=.42*weather.z*smoothstep(.45,.88,nrm_.y)*(1.-green_)*smoothstep(.38,.60,mon_noise(at_.xz*5.3+at_.y));
    lit_=mix(lit_,mon_low(),top_);
    dark_=mix(dark_,mon_low()*vec3(.80,.86,.91),top_);
#endif
    // 쪽빛 먹은 빗속에서도 남는다. 폭포 뒤의 젖은 바위가 뿌옇게 뜨면 흰 물줄기가 기댈 데가 없다.
    air_.a*=1.-.62*ink_*(1.-smoothstep(120.,300.,metres_));
    lit_=mix(lit_,air_.rgb,air_.a);
    dark_=mix(dark_,air_.rgb,air_.a);
    return ss_direct(lit_,dark_)*mix(vec3(1.),MON_GLOW/SS_GLOW,weather.x);
}

// 빛을 받지 않는 것 --------------------------------------------------------------
// 하늘이 어두운 만큼 옥빛도 깊은 청록으로 가라앉는다. 카메라가 소에 잠겼을 때의 물빛도 이 색이다.
vec3 mon_jade(vec3 c_){
    vec3 deep_=mix(dot(c_,MON_LUM)*vec3(.780,1.015,1.095),c_,.44)*mix(.74,.57,weather.w);
    return mix(c_,deep_,weather.x);
}
// 물길과 낙수는 같은 흰색으로 이어진다. 비와 안개를 입힌 뒤에도 접점에는 같은 농담을 남긴다.
vec3 mon_silver(vec3 c_){
    float y_=dot(c_,MON_LUM);
    vec3 silver_=mix(vec3(.395,.520,.615),vec3(.968,.986,.992),smoothstep(.50,.90,y_));
    vec3 own_=mix(c_,silver_,.82*weather.x);
    // 물이 불면 골이 메워진다
    return mix(own_,vec3(.965,.984,.990),.14*smoothstep(.30,1.,weather.y));
}
// 흐르는 물. 흰 물살만 밝게 남는다. 빗방울은 가까운 수면에서 동그라미, 먼 수면에서 잔 점이다.
vec3 mon_river(vec3 c_,vec3 at_,vec3 lens_,float contact_){
    float metres_=length(at_-lens_);
    float foam_=smoothstep(.78,.96,min(c_.r,c_.g));
    vec3 own_=mix(mon_jade(c_),c_*mix(1.,mix(.93,.86,weather.w),weather.x),foam_);
    float foot_=.5*(length(dFdx(at_).xz)+length(dFdy(at_).xz));
    float rain_=weather.y;
    if(rain_>.02 && metres_<46.){
        float some_=mix(.16,1.,rain_);
        float ring_=mon_ring(at_.xz,.46,0.,foot_,some_);
        ring_=max(ring_,mon_ring(at_.xz+vec2(.31,.17),.33,9.,foot_,some_));
        ring_=max(ring_,mon_ring(at_.xz+vec2(.12,.43),.62,21.,foot_,some_));
        own_=mix(own_,vec3(.800,.868,.890),.80*ring_*(1.-smoothstep(18.,46.,metres_)));
    }
    // 굵은 비에 두들겨 맞은 수면은 거울이 아니라 젖빛이다.
    own_=mix(own_,mon_mist(),.22*smoothstep(.35,1.,rain_)*smoothstep(6.,50.,metres_));
    vec4 air_=mon_veil(at_,metres_);
    own_=mix(own_,mon_silver(c_),contact_);
    return mix(own_,air_.rgb,mix(1.,.34,contact_)*air_.a);
}
// 떨어지는 물. 하늘이 어두워도 흰빛은 살아 있다. 가닥 사이의 푸른 골만 청회색으로 눌러 흰 줄기가 도드라진다.
vec3 mon_fall(vec3 c_,vec3 at_,vec3 lens_){
    float metres_=length(at_-lens_);
    vec4 air_=mon_veil(at_,metres_);
    return mix(mon_silver(c_),air_.rgb,.34*air_.a);
}
// 경계 밖의 먼 산. 골 안의 산보다 늘 옅다. 흐린 날에는 옥빛을 반쯤 남긴 채 물러나고, 비가 굵으면 뒤의 산부터 하늘에 녹는다. tier_: 앞줄 0, 끝줄 1.
vec3 mon_range(vec3 c_,float tier_){
    float y_=dot(c_,MON_LUM);
    vec3 own_=mix(c_,mix(c_,y_*vec3(.905,1.,1.050),mix(.48,.72,weather.w))*mix(.84,.64,weather.w),weather.x);
    float lost_=mix(.24,.44,tier_)*weather.x+mix(.24,.42,tier_)*smoothstep(.10,1.,weather.y);
    return mix(own_,mon_low(),clamp(lost_,0.,.94));
}
#endif
