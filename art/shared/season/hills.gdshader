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
varying float brow_np; // 정점의 법선·자리(수평). 벼랑 턱과 발치를 가른다(ss_brow)
varying vec3 direct;
varying float press;
#include "res://art/shared/season/sansu_land.gdshaderinc"
#include "res://art/shared/season/ground_wear.gdshaderinc"
#include "res://art/shared/season/fall_wash.gdshaderinc"
#include "res://art/shared/hydro/shoal.gdshaderinc"

#include "res://art/shared/season/hill_surface.gdshaderinc"

void fragment(){
    vec3 p=world_p;
    vec3 px=dFdx(p);
    vec3 py=dFdy(p);
    float d=length(VERTEX);
    vec3 lean=normalize(world_n);
    vec3 n=hill_normal(lean,px,py,dFdx(world_n),dFdy(world_n),COLOR.r,brow_np-dot(world_n.xz,p.xz),d);
    // 철의 볕(ss_direct)은 NORMAL을 읽는다. 벼랑 턱을 고친 자리만 넘기고, G–J의 물가는 장마의 붓이 읽던 값을 지킨다.
    if(!summer_banks && n!=lean)NORMAL=normalize((VIEW_MATRIX*vec4(n,0.)).xyz);
#ifdef STILL_LAND
    float still_deep=still_level(p);
    lean=n; // 눈이 눕힌 결을 더하기 전의 땅
    if(!wall)n=still_tilt(n,p,d);
#endif
    // 벽 머리를 덮은 판은 뒤끝에서 1 m에 .43 m 기울어 땅에 묻힌다(src/geo/wall.gd의 CAP_LIFT+CAP_DROP). 그 면의 n.y는
    // .9187이고 머리가 옆으로 기운 만큼만 낮아진다. 묻히기 전에 드러난 10 cm는 앞뒤가 모두 누운 땅이다.
    // 벼랑으로 읽으면 물가를 가로지르는 풀빛 줄이 된다.
    if(summer_banks && wall && n.y>.9146 && n.y<.9190)n=vec3(0.,1.,0.);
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

    float tread=path; // 사람이 밟은 길. 물가의 흙은 길을 덮지 않는다
    float strand=0.; // 맵이 물가로 적어 둔 자리
    float turf=soil;
    if(summer_banks && (!wall || cap>0.)){
        // The surveyed water mask has a half-metre apron. Reveal the wet
        // mineral ground in it, easing into broken ochre above the waterline.
        float margin=textureLod(wash_field,uv,2.).g*inside;
        float shore=hill_shore(margin,wash,stroke,fibre);
        soil*=1.-.86*wet;
        // 누운 물가의 모래 사이로 흙과 풀이 비친다.
        turf=mix(soil,turf,smoothstep(.58,.74,n.y)*(wall?cap:1.));
        strand=margin*(wall?cap:1.);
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
        snow*=still_shed(p,px,py,lean,d);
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
    // 잔설이 녹는 B·C에서는 풀이 길을 끊지 않도록 가을(hill_tread)보다 넓게 남긴다.
    float worn=smoothstep(.52,.84,site.lane+.24*stroke+.13*fibre+.10*wash);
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
    sh_shore(p,px,py,n,d,COLOR.r,snow,tread,strand,lit,shade);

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
