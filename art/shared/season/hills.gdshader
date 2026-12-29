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
uniform vec3 walker = vec3(0.,-9999.,0.);
varying vec3 world_p;
varying vec3 world_n;
varying vec3 direct;
varying float press;
varying vec4 figure;
varying float figure_z;
#include "res://art/shared/season/sansu_land.gdshaderinc"
#include "res://art/shared/season/fall_wash.gdshaderinc"

float dab(vec2 at_){
    return clamp((texture(paper,at_).r-.57)*3.95,-1.,1.);
}

// 여름 물가(G–I). 젖은 자리를 한 가지 바위색으로 메우지 않는다. 마른 모래, 자갈, 젖은 돌이 붓에서 차례로 끊긴다.
// 물감과 돌은 D의 물가(art/d/site/brook.gdshaderinc)에서 왔다. 길의 황토는 섞지 않아 여울과 마른 길이 갈린다.
// 자리는 물가 마스크만 보고 정한다. 수면이 실제로 끝나는 선은 이 재질이 모르고, 바꾸지도 않는다.

// 물살이 가려 놓은 둥근 돌 한 겹. at_: 돌 한 자리가 1인 땅의 좌표, crowd_: 돌이 놓인 몫, rag_: 한지 결, soft_: 반 픽셀.
// x: 배 밑과 발치의 먹, y: 등의 밝기, z: 돌의 몫.
vec3 cobbles(vec2 at_,float crowd_,float rag_,float soft_){
    vec2 cell_=floor(at_);
    vec2 local_=fract(at_);
    vec3 stone_=vec3(0.);
    float foot_=0.;
    for(int u_=-1;u_<=1;++u_){
        for(int v_=-1;v_<=1;++v_){
            vec2 id_=vec2(float(u_),float(v_));
            vec2 kind_=ss_hash(cell_+id_+vec2(41.3,7.1));
            // 무리의 가장자리에서는 돌이 잘리지 않고 잘아진다.
            float grown_=smoothstep(0.,.09,crowd_-kind_.x);
            if(grown_<.2)continue;
            vec2 spot_=ss_hash(cell_+id_+vec2(3.7,11.9));
            float size_=mix(.17,.42,kind_.y*kind_.y)*grown_;
            float turn_=6.283*spot_.x;
            vec2 off_=(local_-id_-.5-.46*(spot_-.5))/size_;
            vec2 lean_=vec2(off_.x*cos(turn_)+off_.y*sin(turn_),(off_.y*cos(turn_)-off_.x*sin(turn_))*1.42);
            float s_=length(lean_)+.09*rag_;
            float up_=dot(off_,normalize(SS_SUN.xz))+.16*rag_;
            float w_=.05+soft_/size_;
            float whole_=1.-smoothstep(.97-w_,.97+w_,s_);
            foot_=max(foot_,(1.-smoothstep(1.06,1.26+w_,s_))*smoothstep(.10,.42,-up_));
            if(whole_>stone_.z){
                stone_=vec3(smoothstep(.72,.90,s_)*smoothstep(.05,.50,-up_),
                    smoothstep(-.70,-.34,up_)*(.34+.66*fract(spot_.y*7.3)),whole_);
            }
        }
    }
    return vec3(max(foot_*(1.-stone_.z),stone_.x*stone_.z),stone_.yz);
}
// margin_: 물가 마스크를 2 m로 뭉갠 값. 마스크의 변에서 .5이고 물 쪽으로 1이 된다. hand_: 한지의 wash, stroke, fibre, mass.
// lay_: 모래가 얹힐 만큼 누운 정도. 선 자리는 0이라 바위 붓질이 그대로 남는다.
void summer_bank(vec3 at_,float pixel_,float metres_,float level_,float key_,float ao_,float margin_,float lay_,vec4 hand_,
                 inout vec3 lit_,inout vec3 dark_){
    float reach_=margin_+.17*hand_.x+.05*hand_.w;
    float belt_=lay_*smoothstep(.40,.60,smoothstep(.36,.66,reach_)+.17*hand_.z+.24*hand_.y);
    if(belt_<.004)return;
    vec3 silt_=mix(vec3(.640,.690,.690),vec3(.885,.840,.715),smoothstep(-.55,.60,hand_.y+.25*hand_.z));
    // 볕이 드는 자리는 마른 붓이 종이를 남긴다.
    silt_=mix(silt_,vec3(.955,.905,.785),.50*smoothstep(.06,.62,hand_.y+.30*hand_.z)*smoothstep(.30,.68,key_));
    float glow_=mix(.84,1.04,smoothstep(.05,.75,key_+.12*hand_.y));
    // 젖은 돌은 같은 돌에 먹을 한 겹, 물에 닿는 데서 한 겹 더 얹은 것이다.
    float soak_=smoothstep(.42,.60,smoothstep(.62,.94,reach_)+.19*hand_.z+.16*hand_.y);
    float deep_=smoothstep(.42,.60,smoothstep(.80,.98,margin_)+.22*hand_.z-.20*hand_.y);
    vec3 damp_=mix(vec3(1.),vec3(.530,.715,.890),soak_)*mix(vec3(1.),vec3(.620,.810,.850),deep_);
    vec3 bed_=silt_*glow_*damp_;
    float seen_=belt_*(1.-smoothstep(18.,42.,metres_));
    if(seen_>.01){
        // 굵은 돌은 누운 자리에만 드물게 얹히고, 잔자갈은 무리를 지어 비탈까지 오른다.
        float family_=smoothstep(-.28,.42,(textureLod(paper,.047*at_.xz+vec2(.41,.17),5.).r-.57)*8.)*smoothstep(.46,.74,margin_);
        for(int k_=0;k_<2;k_++){
            float size_=k_==0?2.07:4.9;
            float crowd_=k_==0?smoothstep(.955,.990,level_)*(.08+.34*family_):smoothstep(.90,.96,level_)*(.02+.56*family_);
            vec3 cob_=cobbles(at_.xz*size_+vec2(17.3*float(k_)),crowd_,hand_.z,.5*size_*pixel_);
            float near_=seen_*(k_==0?1.:1.-smoothstep(11.,24.,metres_));
            vec3 back_=mix(vec3(.470,.645,.750),vec3(.955,.900,.775),cob_.y)*glow_*mix(vec3(1.),damp_,.55);
            bed_=mix(bed_,back_,cob_.z*near_);
            bed_*=1.-.46*cob_.x*near_;
        }
    }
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
    vec4 foot=VIEW_MATRIX*vec4(walker,1.);
    vec4 head=VIEW_MATRIX*vec4(walker+vec3(0.,1.75,0.),1.);
    figure=ss_figure(PROJECTION_MATRIX*foot,PROJECTION_MATRIX*head);
    figure_z=-foot.z;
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

    // Turf climbs the foot of a wall in tongues and stops where the brush did.
    float up=n.y+.089*mass+.067*stroke+.040*fibre;
    float soil=smoothstep(.685,.765,up);
    float path=wall?0.:smoothstep(.47,.73,corridor.r+.26*stroke+.143*fibre+.11*wash)*smoothstep(.62,.85,n.y);

    float margin=0.;
    float lay=0.;
    float turf=soil;
    if(summer_banks && (!wall || cap>0.)){
        // The surveyed water mask has a half-metre apron. Reveal the wet
        // mineral ground in it, easing into broken ochre above the waterline.
        margin=textureLod(wash_field,uv,2.).g*inside;
        float shore=smoothstep(.12,.58,margin+.18*stroke+.14*fibre+.08*wash);
        soil*=1.-.86*wet;
        // 누운 물가는 summer_bank가 모래와 자갈로 덮는다. 그 붓이 끊긴 틈으로는 바위가 아니라 흙과 풀이 비친다.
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
        float line=smoothstep(.60,.86,corridor.r+.24*stroke+.15*fibre+.10*wash)*smoothstep(.62,.85,n.y);
        mud=line*smoothstep(-.50,.15,.62*stroke+.50*fibre+.30*wash);
        float left=smoothstep(.455,.585,deposit+.17);
        float fleck=.78*smoothstep(.22,.40,fibre+.45*stroke);
        snow=cold*smoothstep(.24,.60,up)*max(left,fleck)*(1.-.92*mud);
    }

    float cast=survey.r*dry_ground*(1.-.41*path);
    float root=max(contact,.45*survey.a)*dry_ground;

    vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-p);
    vec3 lit;
    vec3 shade;
    float nib;
    // Where the thaw has begun the valley is a green meadow already, and last year's
    // straw is left in a few pulls of the brush. Deep in the snow all of it sleeps.
    float winter=smoothstep(.34,.60,thaw);
    float asleep=mix(.17*(1.-shoot),1.,winter);
    // Grass closes in on a path the snow has left, down to the line people walk.
    float worn=smoothstep(.70,1.06,corridor.r+.24*stroke+.13*fibre+.10*wash);
    float trail=path*mix(1.,worn,cold*(1.-winter));
    float straw=cold*asleep*.86;
    if(deep){
        trail=mud;
        straw=.34;
    }
    ss_land(p,px,py,n,eye,d,COLOR.r,wall?mix(.62,1.,cap)*turf:turf,trail,wet,snow,aspect,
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

    if(lay>0.)summer_bank(p,max(length(px.xz),length(py.xz)),d,n.y,sunlit,COLOR.r,margin,lay,vec4(wash,stroke,fibre,mass),lit,shade);

    // 폭포가 적신 바위. 흙, 풀, 눈, 길은 그대로 둔다.
    fw_soak(p,px,py,n,d,(1.-soil)*(1.-snow)*(1.-path)*(1.-cap)*(1.-smoothstep(.62,.86,n.y)),lit,shade);

    float halo=ss_halo(SCREEN_UV,figure,VIEWPORT_SIZE.x/VIEWPORT_SIZE.y)*smoothstep(-.4,.8,d-figure_z);
    float moon=1.-halo*mix(.17,.24,snow);
    lit*=moon;
    shade*=moon;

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
