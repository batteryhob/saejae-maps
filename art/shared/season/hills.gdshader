// The map's own render faces under the one brush of sansu.gdshaderinc.
// No vertex displacement and no full-screen pass. The masks are the baseline's:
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

float dab(vec2 at_){
    return clamp((texture(paper,at_).r-.57)*3.95,-1.,1.);
}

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

void vertex(){
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    // Give the edge of a cast mountain shadow the broken tips of a
    // brush. Only the sun sees this relief. The visible faces stay put.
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

void fragment(){
    vec3 p=world_p;
    vec3 px=dFdx(p);
    vec3 py=dFdy(p);
    vec3 n=normalize(world_n);
    // At a summer spillway the heightfield drops below the rock cap in
    // one cell. Its shared normals lean towards the submerged cliff even
    // on a nearly level triangle. Correct only this extreme mismatch.
    if(summer_banks && !wall){
        vec3 face=normalize(cross(px,py));
        face*=sign(face.y);
        float apron=smoothstep(.87,.98,face.y)*(1.-smoothstep(.68,.92,n.y));
        n=normalize(mix(n,face,apron));
    }
    // 벽 머리를 덮은 판은 뒤끝에서 1 m에 .43 m 기울어 땅에 묻힌다(src/geo/wall.gd의 CAP_LIFT+CAP_DROP). 그 면의 n.y는
    // .9187이고 머리가 옆으로 기운 만큼만 낮아진다. 묻히기 전에 드러난 10 cm는 앞뒤가 모두 누운 땅이다.
    // 벼랑으로 읽으면 물가를 가로지르는 풀빛 줄이 된다.
    if(summer_banks && wall && n.y>.9146 && n.y<.9190)n=vec3(0.,1.,0.);
    float d=length(VERTEX);
    vec2 h=p.xz+vec2(.21,.41)*p.y;
    float wash=dab(.034*h);
    float stroke=dab(h*vec2(.165,.079)+.012*wash);
    float fibre=dab(h*vec2(.522,.414)+.014*stroke);
    float mass=dab(vec2(dot(p.xz,vec2(.81,.57))-.18*p.y,p.y+.28*p.z)*vec2(.023,.011));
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

    // 발치는 기존 길과 한 번만 칠한다. 너럭바위 위는 주초 주변만 열어 둔다.
    vec2 worn_site=ground_wear(p,bounds.xy,n.y,d);
    float lane=max(wall?0.:corridor.r,worn_site.x);
    // Turf climbs the foot of a wall in tongues and stops where the brush did.
    float up=n.y+.089*mass+.067*stroke+.040*fibre;
    float soil=smoothstep(.685,.765,up);
    float path=(wall&&lane<=0.)?0.:smoothstep(.47,.73,lane+.26*stroke+.143*fibre+.11*wash)*smoothstep(.62,.85,n.y);

    float margin=0.;
    float lay=0.;
    float turf=soil;
    if(summer_banks && (!wall || cap>0.)){
        // The surveyed water mask has a half-metre apron. Reveal the wet
        // mineral ground in it, easing into broken ochre above the waterline.
        margin=textureLod(wash_field,uv,2.).g*inside;
        float shore=smoothstep(.12,.58,margin+.18*stroke+.14*fibre+.08*wash);
        soil*=1.-.86*wet;
        // 누운 물가의 모래 사이로 흙과 풀이 비친다.
        lay=smoothstep(.58,.74,n.y)*(wall?cap:1.);
        turf=mix(soil,turf,lay);
        path=max(path,.78*shore*(wall?cap:1.));
    }
    // Snow lingers on cool sheltered faces. The trodden path stays earth.
    float cold=step(.01,thaw);
    float pressure=.17*wash+.125*stroke+.046*fibre+.13*(survey.b-.52)*dry_ground;
    float pool=.34*wash+.15*stroke+.072*fibre+.08*mass+.25*dab(h*.012+vec2(.31));
    float deposit=thaw+pool+.22*(.62-sunlit)+.39*(1.-COLOR.r);
    // Snow is the sheet left bare. Its edge is where a wash stopped, not a blur.
    float snow=cold*smoothstep(.24,.60,up)*smoothstep(.455,.585,deposit)*(1.-.94*path);
    float shoot=smoothstep(.69,1.11,.51+pressure+.41*sunlit-.33*thaw);

    // 11번 겨울 여백. Only the deepest winter (A) comes in here, the other valleys keep
    // every value above. The sheet stays white and the thaw opens it in a few sunny pulls.
    // The trail is trodden snow, with a broken line of wet earth down the middle.
    bool deep=thaw>.55;
    float mud=path;
    if(deep&&!wall){
        float line=smoothstep(.60,.86,lane+.24*stroke+.15*fibre+.10*wash)*smoothstep(.62,.85,n.y);
        mud=line*smoothstep(-.50,.15,.62*stroke+.50*fibre+.30*wash);
        float left=smoothstep(.455,.585,deposit+.17);
        float fleck=.78*smoothstep(.22,.40,fibre+.45*stroke);
        snow=cold*smoothstep(.24,.60,up)*max(left,fleck)*(1.-.92*mud);
    }

    float cast=survey.r*dry_ground*(1.-.41*path);
    float root=max(worn_site.y,max(contact,.45*survey.a)*dry_ground);

    vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-p);
    vec3 lit;
    vec3 shade;
    float nib;
    // Where the thaw has begun the valley is a green meadow already, and last year's
    // straw is left in a few pulls of the brush. Deep in the snow all of it sleeps.
    float winter=smoothstep(.34,.60,thaw);
    float asleep=mix(.17*(1.-shoot),1.,winter);
    // Grass closes in on a path the snow has left, down to the line people walk.
    float worn=smoothstep(.70,1.06,lane+.24*stroke+.13*fibre+.10*wash);
    float trail=path*mix(1.,worn,cold*(1.-winter));
    float straw=cold*asleep*.86;
    if(deep){
        trail=mud;
        straw=.34;
    }
    ss_land(p,px,py,n,eye,d,COLOR.r,wall?mix(.62,1.,max(cap,worn_site.x))*turf:turf,trail,wet,snow,aspect,
            straw,cast,root,lit,shade,nib);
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
