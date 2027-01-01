// The map's own render faces under the one brush of sansu.gdshaderinc.
// Only deep winter raises the surface for snow. The masks are the baseline's:
// trail, gully, canopy shade, wetness, exposure, root contact, snow deposit.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform sampler2D paths : filter_linear,repeat_disable;
uniform sampler2D wash_field : filter_linear_mipmap,repeat_disable;
uniform sampler2D root_mask : hint_default_black,filter_linear_mipmap,repeat_disable;
uniform vec4 bounds;
uniform float thaw;
uniform float aspect;
uniform bool wall;
uniform bool summer_banks = false;
varying vec3 world_p;
varying vec3 world_n;
varying vec3 direct;
varying float press;
#include "res://art/shared/season/sansu_land.gdshaderinc"
#include "res://art/shared/season/ground_wear.gdshaderinc"
#include "res://art/shared/season/fall_wash.gdshaderinc"

#include "res://art/shared/season/hill_surface.gdshaderinc"


// 물가에 쌓인 모래는 D와 같은 색으로 칠한다. 젖은 자리에서는 먹을 한 겹 더 올린다.
// margin_: 물가 마스크를 2 m로 뭉갠 값. 마스크의 변에서 .5이고 물 쪽으로 1이 된다. hand_: 한지의 wash, stroke, fibre, mass.
// lay_: 모래가 얹힐 만큼 누운 정도. 선 자리는 0이라 바위 붓질이 그대로 남는다.
void summer_bank(float key_,float ao_,float margin_,float lay_,vec4 hand_,
                 inout vec3 lit_,inout vec3 dark_){
    float reach_=margin_+.17*hand_.x+.05*hand_.w;
    float belt_=lay_*smoothstep(.40,.60,smoothstep(.36,.66,reach_)+.17*hand_.z+.24*hand_.y);
    if(belt_<.004)return;
    vec3 silt_=mix(vec3(.640,.690,.690),vec3(.885,.840,.715),smoothstep(-.55,.60,hand_.y+.25*hand_.z));
    // 볕이 드는 자리는 마른 붓이 종이를 남긴다.
    silt_=mix(silt_,vec3(.955,.905,.785),.50*smoothstep(.06,.62,hand_.y+.30*hand_.z)*smoothstep(.30,.68,key_));
    float glow_=mix(.84,1.04,smoothstep(.05,.75,key_+.12*hand_.y));
    float soak_=smoothstep(.42,.60,smoothstep(.62,.94,reach_)+.19*hand_.z+.16*hand_.y);
    float deep_=smoothstep(.42,.60,smoothstep(.80,.98,margin_)+.22*hand_.z-.20*hand_.y);
    vec3 damp_=mix(vec3(1.),vec3(.530,.715,.890),soak_)*mix(vec3(1.),vec3(.620,.810,.850),deep_);
    vec3 bed_=silt_*glow_*damp_;
    bed_*=mix(vec3(.70,.81,.90),vec3(1.),ao_);
    lit_=mix(lit_,bed_,belt_);
    dark_=mix(dark_,ss_shade(bed_,0.),belt_);
}

void fragment(){
    vec3 p=world_p;
    vec3 px=dFdx(p);
    vec3 py=dFdy(p);
    vec3 n=normalize(world_n);
#ifdef STILL_LAND
    float still_deep=still_level(p);
    if(!wall)n=still_tilt(n,p,length(VERTEX));
#endif
    n=hill_normal(n,px,py);
    // 벽 머리를 덮은 판은 뒤끝에서 1 m에 .43 m 기울어 땅에 묻힌다(src/geo/wall.gd의 CAP_LIFT+CAP_DROP). 그 면의 n.y는
    // .9187이고 머리가 옆으로 기운 만큼만 낮아진다. 묻히기 전에 드러난 10 cm는 앞뒤가 모두 누운 땅이다.
    // 벼랑으로 읽으면 물가를 가로지르는 풀빛 줄이 된다.
    if(summer_banks && wall && n.y>.9146 && n.y<.9190)n=vec3(0.,1.,0.);
    float d=length(VERTEX);
    vec2 h=p.xz+vec2(.21,.41)*p.y;
    float wash,stroke,fibre,mass;
    hill_grain(p,h,wash,stroke,fibre,mass);
    float sunlit=dot(n,SS_SUN);

    vec2 uv=(p.xz-bounds.xy)/bounds.zw;
    vec2 frame=min(uv,vec2(1.)-uv);
    float inside=step(0.,min(frame.x,frame.y));
    vec4 corridor=texture(paths,uv)*inside;
    vec4 survey=texture(wash_field,uv);
    float contact=texture(root_mask,uv).r;
    // Continue the meadow and its wet margin onto the walkable wall cap.
    float cap=(summer_banks && wall)?smoothstep(.92,.99,n.y)*corridor.b:0.;
    float wet=(wall?cap:1.)*inside*smoothstep(.06,.68,survey.g);
    float dry_ground=wall?0.:inside*(1.-wet);

    TrailSample site=trail_at(p,bounds.xy,n.y,d,corridor.r,contact,survey.a,dry_ground);
    // Turf climbs the foot of a wall in tongues and stops where the brush did.
    float up=n.y+.089*mass+.067*stroke+.040*fibre;
    float soil=smoothstep(.685,.765,up);
    float path=hill_path(site.lane,n.y,wash,stroke,fibre);

    float margin=0.;
    float lay=0.;
    float turf=soil;
    if(summer_banks && (!wall || cap>0.)){
        // The surveyed water mask has a half-metre apron. Reveal the wet
        // mineral ground in it, easing into broken ochre above the waterline.
        margin=textureLod(wash_field,uv,2.).g*inside;
        float shore=hill_shore(margin,wash,stroke,fibre);
        soil*=1.-.86*wet;
        // 누운 물가의 모래 사이로 흙과 풀이 비친다.
        lay=smoothstep(.58,.74,n.y)*(wall?cap:1.);
        turf=mix(soil,turf,lay);
        path=max(path,shore*(wall?cap:1.));
    }
    // Snow lingers on cool sheltered faces. The trodden path stays earth.
    float cold=step(.01,thaw);
    float pressure=.17*wash+.125*stroke+.046*fibre+.13*(survey.b-.52)*dry_ground;
    float pool=.34*wash+.15*stroke+.072*fibre+.08*mass+.25*dab(h*.012+vec2(.31));
    float depth=thaw;
#ifdef STILL_LAND
    depth+=still_more(still_deep);
#endif
    float deposit=depth+pool+.22*(.62-sunlit)+.39*(1.-COLOR.r);
    // Snow is the sheet left bare. Its edge is where a wash stopped, not a blur.
    float snow=cold*smoothstep(.24,.60,up)*smoothstep(.455,.585,deposit)*(1.-.94*path);
    float shoot=smoothstep(.69,1.11,.51+pressure+.41*sunlit-.33*thaw);

    // 잔설이 깊거나 한겨울인 곳은 눈 사이로 밟힌 흙만 드러낸다.
    // The trail is trodden snow, with a broken line of wet earth down the middle.
    bool deep=thaw>.55;
    float mud=path;
    if(deep&&!wall){
        float line=smoothstep(.60,.86,site.lane+.24*stroke+.15*fibre+.10*wash)*smoothstep(.62,.85,n.y);
        mud=line*smoothstep(-.50,.15,.62*stroke+.50*fibre+.30*wash);
        float left=smoothstep(.455,.585,deposit+.17);
#ifdef STILL_LAND
        mud*=1.-smoothstep(.30,.80,still_deep);
#endif
        float fleck=.78*smoothstep(.22,.40,fibre+.45*stroke);
        snow=cold*smoothstep(.24,.60,up)*max(left,fleck)*(1.-.92*mud);
#ifdef STILL_LAND
        // 눈이 흘러내리는 급경사는 밟힌 길과 구별한다.
        snow*=still_shed(p,px,py,normalize(world_n),d);
#endif
    }

    float cast=trail_shadow(survey.r,dry_ground,path);

    vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-p);
    vec3 lit;
    vec3 shade;
    float nib;
    // Where the thaw has begun the valley is a green meadow already, and last year's
    // straw is left in a few pulls of the brush. Deep in the snow all of it sleeps.
    float winter=smoothstep(.34,.60,thaw);
    float asleep=mix(.17*(1.-shoot),1.,winter);
    // Grass closes in on a path the snow has left, down to the line people walk.
    float worn=hill_tread(site.lane,wash,stroke,fibre);
    float trail=path*mix(1.,worn,cold*(1.-winter));
    float straw=cold*asleep*.86;
    if(deep){
        trail=mud;
        straw=.34;
    }
    ss_land(p,px,py,n,eye,d,COLOR.r,wall?mix(.62,1.,max(cap,site.foot))*turf:turf,trail,wet,snow,aspect,
            straw,cast,site.root,lit,shade,nib);
    press=nib*2.-1.;
    if(deep){
        // Turf the snow has left is olive, neither straw nor malachite. Earth is wet and cool.
        const vec3 LUM=vec3(.30,.55,.15);
        float bare=(wall?.62*soil:soil)*(1.-snow);
        float earth=smoothstep(.36,.58,trail);
        lit=mix(lit,dot(lit,LUM)*vec3(1.01,1.07,.71),.55*bare*(1.-earth));
        shade=mix(shade,dot(shade,LUM)*vec3(.84,1.02,.92),.50*bare*(1.-earth));
        lit=mix(lit,dot(lit,LUM)*vec3(.93,.92,.93),.58*bare*earth);
        shade=mix(shade,dot(shade,LUM)*vec3(.80,.90,1.04),.50*bare*earth);
        // Clean white in the sun, open sky in the shade.
        lit=min(lit*mix(vec3(1.),vec3(.985,1.,1.045),snow),vec3(1.));
        shade=min(shade*mix(vec3(1.),vec3(.965,.99,1.045),snow),lit);
        // Feet press the snow a tone down and leave a soft lip, so the way still reads.
        float tamp=path*snow;
        float lip=4.*path*(1.-path)*snow;
        lit*=mix(vec3(1.),vec3(.85,.905,.965),tamp)*(1.-vec3(.10,.07,.03)*lip);
        shade*=mix(vec3(1.),vec3(.88,.925,.975),tamp)*(1.-vec3(.08,.05,.02)*lip);
    }

#ifdef STILL_LAND
    still_drift(p,px,py,n,d,still_deep,snow,path,soil,vec4(wash,stroke,fibre,mass),lit,shade);
#endif
    if(lay>0.)summer_bank(sunlit,COLOR.r,margin,lay,vec4(wash,stroke,fibre,mass),lit,shade);

    // 폭포가 적신 바위. 흙, 풀, 눈, 길은 그대로 둔다.
    fw_soak(p,px,py,n,d,(1.-soil)*(1.-snow)*(1.-path)*(1.-cap)*(1.-smoothstep(.62,.86,n.y)),lit,shade);

    vec4 veil=ss_veil(p,d);
    lit=mix(lit,veil.rgb,veil.a);
    shade=mix(shade,veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
}
void light(){
    // The edge of a cast shadow lifts and presses with the brush.
    float open=ATTENUATION+.24*press*(1.-abs(2.*ATTENUATION-1.));
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.28,.78,open);
}
