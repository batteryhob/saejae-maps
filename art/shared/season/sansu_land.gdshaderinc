// Ground, path, snow and rock of one valley, painted by one hand. The A-F hills
// and the D pigment pass both arrive here with their own masks.
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"

// 맵 밖으로 이어 붙인 산(Sky/Distance)의 재질에만 켠다(grove.gd, field.gd). 배경이라 선, 획, 점과 물감이 멎은 테를 두지 않고
// 색과 바림만 남긴다. 거리로 가르지 않는다. 맵 안의 땅과 벼랑은 아무리 멀어도 꺼 둔 채라 제 먹선을 지킨다.
uniform bool backdrop = false;

// 눈이 막 걷힌 골(C, 0.22)에서만 1. 한겨울(A·B)과 눈 없는 골(D·E·F)은 0이라 제 물감을 그대로 쓴다.
float ss_thaw(float cold_){
    return smoothstep(.05,.18,cold_)*(1.-smoothstep(.35,.60,cold_));
}
vec3 ss_lawn(float v_,float side_,float dry_,float cold_){
    // Malachite. Blue-green in the hollows, clear green on the flats, and only the
    // sunlit pulls turn yellow. The woods stay darker and bluer than this, so meadow
    // and forest never merge.
    vec3 m_=mix(vec3(.150,.475,.400),vec3(.245,.605,.390),smoothstep(.20,.40,v_));
    m_=mix(m_,vec3(.400,.735,.410),smoothstep(.40,.60,v_));
    m_=mix(m_,vec3(.585,.830,.445),smoothstep(.60,.82,v_));
    m_=mix(m_,vec3(.745,.890,.540),smoothstep(.86,1.,v_));
    if(side_<-.5)m_*=vec3(.92,1.01,1.06);
    if(side_>.5)m_*=vec3(1.06,1.01,.91);
    // Where the snow has just left, green returns a little olive, never grey.
    m_=mix(m_,vec3(dot(m_,vec3(.30,.55,.15)))*vec3(.94,1.05,.66),.16*cold_);
    // 원화 9의 양지. 민트로 뜨던 낮은 단계만 풀빛으로 돌리고, 밝은 단계는 색상을 지킨 채 형광만 한 겹 던다.
    m_*=mix(vec3(1.),mix(vec3(1.36,.98,.80),vec3(.965,.960,.955),smoothstep(.40,.66,v_)),ss_thaw(cold_));
    // Last year's straw holds the sun.
    vec3 straw_=mix(vec3(.620,.480,.310),vec3(.950,.845,.590),smoothstep(.16,.86,v_));
    return mix(m_,straw_,dry_);
}
// A trodden path is warm ochre, polished by feet. In the snow valleys it is the
// one warm brown that crosses the blue and the white.
vec3 ss_earth(float v_,float cold_){
    vec3 c_=mix(vec3(.565,.430,.310),vec3(.745,.610,.435),smoothstep(.12,.48,v_));
    c_=mix(c_,vec3(.905,.795,.605),smoothstep(.54,.95,v_));
    vec3 f_=mix(vec3(.365,.280,.260),vec3(.590,.455,.350),smoothstep(.12,.48,v_));
    f_=mix(f_,vec3(.790,.650,.490),smoothstep(.54,.95,v_));
    return mix(c_,f_,cold_);
}
// Snow turned from the sun is lit by the sky alone.
vec3 ss_snowfield(float v_){
    vec3 c_=mix(vec3(.510,.735,.955),vec3(.745,.885,.985),smoothstep(.08,.46,v_));
    return mix(c_,SS_SNOW,smoothstep(.42,.82,v_));
}

// 벽과 바위의 볕은 이 법선으로 가른다. 그물은 면마다 법선이 갈라져 있어 낮은 해가 스치면 볕이 세모로 끊긴다.
// ink.gd의 _swell()이 둘레까지 고른 법선을 정점 색의 gba에 적어 두었다. 적지 않은 그물은 흰색이라 제 면의 법선을 쓴다.
// 디딜 턱의 윗면은 제 법선을 지켜 벽에서 또렷이 갈린다.
vec3 ss_swell(vec4 tint_,vec3 face_){
    vec3 way_=tint_.gba*2.-1.;
    return dot(way_,way_)<2.?mix(normalize(way_),face_,smoothstep(.72,.92,face_.y)):face_;
}

// 벼랑 턱 위의 누운 땅은 제 면의 법선으로 칠한다. 땅의 정점 법선은 앞뒤 칸을 고른 값이라(surface.gd의 Grid.normal)
// 벼랑에 닿은 한 칸은 평평해도 벽으로 읽히고, 내려긋는 먹이 윗면에 길게 눕는다.
// 땅이 꺾여 떨어지는 턱에서만 듣는다. 벽면, 벼랑 속의 좁은 턱, 비탈이 솟는 발치, 완만한 둔덕은 그대로다.
// 산마루의 가는 획(ss_contour)도 이 법선으로 서므로 그 획이 드는 48 m 전에 손을 뗀다.
// dx_, dy_: 자리의 화면 미분. bx_, by_: 정점 법선의 화면 미분. sky_: 땅의 정점 색 r, 다 트이면 1.
// part_: 정점에서 구한 법선·자리(수평)의 보간값에서, 보간한 법선·보간한 자리를 뺀 값. 세 변의 (법선 차)·(자리 차)를
// 무게로 더한 것과 같아 변을 따라 법선이 벌어지면 +, 오므라들면 -다.
// 들지 않는 자리에서는 n_을 그대로 돌려준다.
vec3 ss_brow(vec3 n_,vec3 dx_,vec3 dy_,vec3 bx_,vec3 by_,float sky_,float part_,float metres_){
    vec3 face_=normalize(cross(dx_,dy_));
    face_*=sign(face_.y);
    float take_=smoothstep(.87,.94,face_.y)*(1.-smoothstep(36.,48.,metres_));
    if(take_<=0.)return n_;
    // 법선이 가장 빨리 눕는 쪽과 1 m마다 눕는 정도. 법선이 기운 쪽과 같으면 턱이고 반대면 발치다.
    vec2 fall_=vec2(bx_.y*dy_.z-by_.y*dx_.z,by_.y*dx_.x-bx_.y*dy_.x)/(dx_.z*dy_.x-dx_.x*dy_.z);
    float bend_=dot(n_.xz,fall_);
    float full_=length(n_.xz)*length(fall_);
    // 턱이 비스듬히 꺾인 칸에서는 두 쪽이 직각으로 엇갈려 0이 된다. 그때는 하늘이 다 트인 칸과 변을 따라 법선이 벌어지는
    // 칸을 턱으로 본다. 뒤의 것은 높은 벼랑 곁이라 하늘이 좁은 턱을 맡는다.
    float lip_=max(smoothstep(.95,.985,sky_),smoothstep(.004,.012,part_)*smoothstep(-.4,-.1,bend_/max(full_,1e-5)));
    bend_=mix(bend_,.5*(bend_+full_),lip_);
    take_*=smoothstep(.05,.16,bend_);
    return take_>0.?normalize(mix(n_,face_,take_)):n_;
}

// at_, dx_, dy_: world position and its screen derivatives. nrm_: world normal.
// eye_: towards the lens. ao_: 1 in the open. soil_: 1 where earth covers rock.
// tread_, wet_, snow_, cast_ (canopy shade), root_ (contact): 0..1.
// lit_ is what the sun shows. dark_ is the same place under one wash of ink.
void ss_land(vec3 at_,vec3 dx_,vec3 dy_,vec3 nrm_,vec3 eye_,float metres_,float ao_,
             float soil_,float tread_,float wet_,float snow_,float side_,float dry_,
             float cast_,float root_,out vec3 lit_,out vec3 dark_,out float nib_){
    vec2 k_=vec2(.21,.41);
    vec2 g_=at_.xz+k_*at_.y;
    vec2 gx_=dx_.xz+k_*dx_.y;
    vec2 gy_=dy_.xz+k_*dy_.y;
    float brush_=ss_near_gain(SS_LAND_STROKE,metres_);
    float wash_=ss_wash(g_,gx_,gy_,metres_,6.5);
    float stain_=ss_wash(g_+vec2(13.7,41.3),gx_,gy_,metres_,1.9);
    // The tooth of the sheet itself, two or three pixels wide at any distance.
    float grain_=ss_mark(g_*.63,gx_*.63,gy_*.63,metres_,1.,.8);
    float key_=dot(nrm_,SS_SUN);
    vec4 basin_=textureLod(vale,(at_.xz-vale_bounds.xy)/vale_bounds.zw,0.);
    float cold_=clamp(basin_.b,0.,1.);
    float rise_=at_.y-basin_.r;
    float high_=smoothstep(6.,55.,rise_);
    float steep_=1.-smoothstep(.62,.86,nrm_.y+.08*stain_);
    nib_=clamp(.5+.55*stain_,0.,1.);

    // Rock. Long folds first. Short strokes gather inside a fold and leave the
    // sheet empty between two folds, so a cliff has a few dark places and rest.
    // Far away the hand spends fewer, larger strokes, then only the one wash.
    float far_=smoothstep(48.,210.,metres_);
    // 중경. The mountains past this valley, seen through clear air. Nothing within 120 m of
    // the eye is touched by it.
    float mid_=smoothstep(120.,380.,metres_);
    float gather_=0.;
    float mark_=0.;
    float hair_=0.;
    float jun_=0.;
    if(backdrop){
        // 배경의 산은 획을 긋지 않는다. 같은 골을 네 곱 적신 붓으로 읽고, 획에 실리던 먹은 그 골에 한 겹으로 풀어 농도만 지킨다.
        float fold_=1.25*ss_sujik(at_+vec3(31.7,3.1,12.9),4.*dx_,4.*dy_,ss_flank(nrm_),vec2(17.,92.),metres_*(1.+.9*far_));
        gather_=(1.-smoothstep(-.34,.26,fold_+.55*(key_-.30)-.10*high_))*steep_;
        mark_=.25*gather_;
    }else if(steep_>.005){
        float reach_=metres_*(1.+.9*far_);
        float flank_=ss_flank(nrm_);
        float fold_=1.25*ss_sujik(at_+vec3(31.7,3.1,12.9),dx_,dy_,flank_,vec2(17.,92.),reach_);
        jun_=1.25*ss_sujik(at_,dx_,dy_,flank_,vec2(4.6,37.),reach_);
        gather_=(1.-smoothstep(-.34,.26,fold_+.55*(key_-.30)-.10*high_))*steep_;
        // 접힌 골에서는 획이 서로 붙어 굵은 먹 덩어리가 되고, 골과 골 사이는 종이를 비운다. 고른 간격으로 그으면 빗자국이 된다.
        float bar_=.16+.12*far_+mix(.12,-.11,gather_);
        mark_=smoothstep(bar_,bar_+.42,-jun_)*mix(.30,1.,gather_)*steep_;
        if(metres_<120.)hair_=smoothstep(.10,.62,-1.25*ss_sujik(at_+vec3(5.3,2.1,8.7),dx_,dy_,flank_,vec2(1.9,21.),metres_))
            *mix(.16,1.,gather_)*steep_*(1.-smoothstep(45.,110.,metres_));
    }
    // The strokes themselves decide where one tone gives way to the next. Without
    // them a tone would stop along the straight edge of a triangle of the mesh.
    float v_=.68+(.28-.06*steep_)*(key_-.30)+.11*wash_+.06*stain_+.065*jun_*steep_*brush_+.07*(1.-high_);
    v_=mix(v_,.97,.78*(1.-steep_)*smoothstep(-.25,.45,key_));
    v_-=.15*gather_*(1.-.35*far_);
    v_=mix(v_,.64,.42*far_*steep_);
    v_-=(mix(.29,.42,high_)*mark_*(1.-.66*far_)+.12*hair_)*brush_;
    v_-=.24*(1.-ao_);
    // 기준서 3, 바림. Beyond the walls one can touch, a mountain is one graded wash, dark
    // under the crest and open at the foot. The sunny flank takes half of it. Near walls
    // keep their steps. A crest stands about one relief above its floor. The wash is thinned
    // by a third in 중경, so that the crest is held by its line and not by grey. 선이 없는 배경에서는 덜지 않는다.
    float lee_=far_*steep_*mix(1.,.5,smoothstep(-.10,.55,key_+.18*wash_));
    v_+=lee_*mix(.12,mix(-.36,-.23,backdrop?0.:mid_),smoothstep(.30,1.05,rise_/max(basin_.g,24.)));
    // Air fills the darks first. A far face keeps its folds but no longer turns grey.
    v_=mix(v_,.26+.74*v_,mid_);
    // 큰 바림. 한 벽도 한 색으로 서지 않는다. 볕에 바랜 미색과 이끼 앉은 푸른 돌이 서른 걸음마다 넓게 번갈아 든다.
    float tide_=0.;
    if(steep_>.005)tide_=steep_*clamp((textureLod(paper,vec2(.0083,.0049)*vec2(at_.x+at_.z,at_.y)+vec2(.23,.61),5.).r-.57)*8.,-1.,1.);
    v_+=.045*tide_*(1.-mid_);
    // 획이 없는 배경에서는 단의 끝이 그물의 변을 따라 테로 선다. 단을 두지 않고 바림으로 넘긴다.
    if(!backdrop)v_=mix(v_,ss_tone(v_),.62*(1.-.5*far_)*(1.-.7*lee_));
    // A wall gives its red up to the air long before it gives up its drawing.
    vec3 rock_=ss_rock(v_)*mix(vec3(1.),vec3(.80,.96,1.08),far_);
    rock_*=vec3(1.)+tide_*(1.-.6*mid_)*vec3(.045,.002,-.026);

    // Living ground. Flat pulls of a wide brush laid beside each other. Each
    // stops with an edge, and on the lit flats the dry end of a pull leaves the
    // sheet showing.
    vec2 r_=vec2(g_.x*.83+g_.y*.56,g_.y*.83-g_.x*.56);
    vec2 rx_=vec2(gx_.x*.83+gx_.y*.56,gx_.y*.83-gx_.x*.56);
    vec2 ry_=vec2(gy_.x*.83+gy_.y*.56,gy_.y*.83-gy_.x*.56);
    float pull_=ss_stroke(r_,rx_,ry_,metres_,3.6);
    float near_=1.-smoothstep(70.,180.,metres_);
    float lv_=.55+.60*(key_-.62)+.17*wash_+.13*pull_*brush_+.04*stain_;
    // What the cliffs taught, laid flat. Short blades gather where a pull runs dark
    // and leave the lit side of it open. They cross the pull, or grass looks raked.
    if(near_>.01&&soil_>.01&&!backdrop){
        mat2 turn_=mat2(vec2(.79,-.61),vec2(.61,.79));
        float blade_=ss_stroke(turn_*r_+vec2(7.1,2.9),turn_*rx_,turn_*ry_,metres_,1.2);
        lv_-=.13*brush_*near_*smoothstep(.08,.52,-blade_)*(1.-smoothstep(-.30,.50,pull_+.45*wash_));
    }
    if(!backdrop)lv_=mix(lv_,ss_tone(lv_),.74*near_);
    // New green and last year's straw are not stirred together on the palette,
    // which only makes mud. Each pull of the brush is loaded with one of them.
    float load_=smoothstep(.36,.62,dry_+(.40*pull_+.24*stain_)*4.*dry_*(1.-dry_));
    vec3 lawn_=ss_lawn(lv_,side_,load_,cold_);
    float fly_=smoothstep(.30,.66,pull_+.30*stain_+.22*grain_)*smoothstep(.34,.70,key_)*(1.-smoothstep(26.,90.,metres_));
    lawn_=mix(lawn_,vec3(.915,.945,.600),.34*fly_*(1.-.5*load_));
    // 바람머리가 지나간 자리는 풀잎이 누워 밝다. 눈 덮인 골의 묵은 풀에는 들지 않는다.
    lawn_*=mix(vec3(1.),sw_sheen(at_.xz,TIME),(1.-cold_)*(1.-mid_));
    // Turf on a far shoulder is part of the mountain. It turns blue-green with the rock.
    lawn_=mix(lawn_,dot(lawn_,vec3(.30,.55,.15))*vec3(.76,1.02,1.04),.58*mid_);

    // The path keeps a clear edge only where the ochre wash stopped and dried. 테가 고르게 둘리면 오려 붙인
    // 종이가 된다. 절반이 넘는 자리에서는 풀빛이 흙 위로 그냥 넘어온다.
    float ev_=.58+.40*(key_-.60)+.15*wash_+.11*pull_*brush_+.05*stain_;
    ev_=mix(ev_,ss_tone(ev_),.55*near_);
    vec3 earth_=ss_earth(ev_,cold_);
    float path_=smoothstep(.36,.58,tread_);
    float rim_=smoothstep(.16,.42,tread_)*(1.-smoothstep(.46,.78,tread_))*mix(.10,1.,smoothstep(.04,.36,.70*stain_+.45*pull_));
    vec3 field_=mix(lawn_,earth_,path_);
    field_*=vec3(1.)-vec3(.20,.30,.42)*rim_*(1.-.6*snow_);

    vec3 c_=mix(rock_,field_,soil_);
    // Moss dots come in small families, and only where turf breaks over a steep
    // lip of rock. On an open slope they would only read as stains.
    float lip_=smoothstep(.10,.40,soil_)*(1.-smoothstep(.62,.95,soil_))*smoothstep(.24,.58,steep_);
    float moss_=backdrop?0.:ss_dots(g_,metres_,.40)*lip_*smoothstep(.05,.45,-stain_)*(1.-path_)*(1.-smoothstep(90.,200.,metres_));
    c_=mix(c_,vec3(.070,.325,.225),.58*moss_);
    c_*=mix(vec3(1.),vec3(.58,.80,.86),.75*wet_);

    // In a thawing valley the last patches of a far slope would only read as white specks.
    float cover_=snow_*(1.-.72*mark_)*(1.-.55*mid_*(1.-cold_));
    vec3 fall_=ss_snowfield(.60+.60*(key_-.55)+.15*wash_+.06*pull_*brush_+.04*stain_);
    // 풀밭에 남은 잔설은 볕에서 순백으로 날아가지 않게 한지빛으로 한 겹 누른다.
    fall_*=mix(vec3(1.),vec3(.905,.910,.890),ss_thaw(cold_));
    c_=mix(c_,fall_,cover_);
    c_=mix(c_,vec3(.140,.290,.400),.40*moss_*snow_);
    c_*=1.+.036*grain_*(1.-.4*cover_);

    // Shade of the canopy, and of what stands on the ground.
    float under_=smoothstep(.22,.46,cast_+.13*stain_+.05*pull_);
    // It is sky light through leaves, cool on turf and snow, milder on bare earth.
    vec3 cool_=mix(vec3(.600,.820,1.),vec3(.770,.800,.870),path_*soil_);
    c_*=mix(vec3(1.),mix(cool_,vec3(.765,.900,.985),cover_),under_);
    c_*=vec3(1.)-mix(vec3(.42,.31,.18),vec3(.34,.22,.08),cover_)*root_;
    c_*=mix(mix(vec3(.70,.81,.90),vec3(.82,.92,.99),cover_),vec3(1.),ao_);

    // 가까운 벼랑의 바깥 선은 먹선(ink_land)만 긋는다. 돌아가는 면마다 여기서 또 그으면 한 바위 안에 테가 생긴다.
    // Farther off the same ground is a mountain, and its crest is drawn whatever covers it.
    // The air pales that line but does not end it, and in 중경 the brush is a finer one.
    // 맵 안의 땅과 벼랑만 긋는다. 맵 밖의 배경은 선 없이 바림이 산마루를 세운다.
    if(!backdrop){
        float line_=ss_contour(nrm_,eye_,mix(1.5,1.05,mid_),ss_crest(stain_))*(1.-.35*cover_)*ss_afar(metres_);
        c_=ss_hold(c_,.48*line_*ss_near_gain(SS_ROCK_INK,metres_));
    }

    lit_=c_;
    dark_=ss_shade(c_,cover_);
}
