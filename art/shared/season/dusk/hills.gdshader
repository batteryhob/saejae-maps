// 4스테이지의 땅. season/hills.gdshader와 같은 면, 같은 마스크, 같은 붓(ss_land)에 물감만 가을이다.
// 한낮의 가을 색을 끝까지 칠한 다음, 마지막에 비낀 볕과 남색 먹그늘로 가른다. 정점을 옮기지 않으므로 지형은 같다.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform sampler2D paths : filter_linear,repeat_disable;
uniform sampler2D wash_field : filter_linear_mipmap,repeat_disable;
uniform sampler2D root_mask : hint_default_black,filter_linear_mipmap,repeat_disable;
uniform sampler2D litter : hint_default_black,filter_linear,repeat_disable; // R 붉은 잎, G 노란 잎. 실제로 선 나무의 발치다
uniform vec4 bounds;
uniform float aspect;
uniform bool wall;
uniform bool summer_banks = false; // 물이 흐르는 맵의 젖은 물가. 이름은 season/hills.gdshader와 같다
uniform bool dry_fall = false;     // 물이 끊긴 폭포가 지나던 면
uniform vec3 walker = vec3(0.,-9999.,0.);
varying vec3 world_p;
varying vec3 world_n;
varying vec3 direct;
varying float press;
varying vec4 figure;
varying float figure_z;
#include "res://art/shared/season/dusk/light.gdshaderinc"
#include "res://art/shared/season/dusk/coals.gdshaderinc"
#include "res://art/shared/season/sansu_land.gdshaderinc"
#include "res://art/shared/season/fall_wash.gdshaderinc"
#include "res://art/shared/season/dusk/cinnabar.gdshaderinc"

float dab(vec2 at_){
    return clamp((texture(paper,at_).r-.57)*3.95,-1.,1.);
}
// 방향이 없는 얼룩 두 벌, -1..1. 종이의 결은 한쪽으로 누워 있어 넓은 얼룩에 쓰면 마루 널처럼 보인다.
vec2 clod(vec2 at_){
    vec2 i_=floor(at_);
    vec2 f_=at_-i_;
    f_=f_*f_*(3.-2.*f_);
    return 2.*mix(mix(ss_hash(i_),ss_hash(i_+vec2(1.,0.)),f_.x),mix(ss_hash(i_+vec2(0.,1.)),ss_hash(i_+vec2(1.,1.)),f_.x),f_.y)-1.;
}
// 재 위에 부서져 흩어진 숯. 한 칸에 많아야 한 낱이고 꼴과 크기가 저마다 다르다. x 숯의 몸, y 그 속(가운데가 1), z 주사위
vec3 lump(vec2 at_,vec2 own_,float soft_){
    vec2 i_=floor(at_)+own_;
    vec2 h_=ss_hash(i_);
    vec2 g_=ss_hash(i_+vec2(31.7,11.3));
    vec2 o_=fract(at_)-.5-.34*(h_-.5);
    float a_=6.2832*g_.x;
    o_=mat2(vec2(cos(a_),sin(a_)),vec2(-sin(a_),cos(a_)))*o_*vec2(1.,1.6);
    float w_=atan(o_.y,o_.x);
    float s_=mix(.12,.34,h_.x*h_.y)*(1.+.17*sin(3.*w_+9.*h_.y)+.11*sin(5.*w_+23.*g_.y));
    float r_=length(o_);
    return vec3(1.-smoothstep(s_-soft_,s_+soft_,r_),clamp(1.-r_/s_,0.,1.),1.)*step(.36,g_.y)*vec3(1.,1.,fract(7.*h_.x+3.*g_.y));
}

void vertex(){
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    // 산 그림자의 끝을 붓끝처럼 흩는다. season/hills.gdshader와 같은 식이고 해만 이것을 본다.
    if(IN_SHADOW_PASS && !wall){
        float low=textureLod(vale,(world_p.xz-vale_bounds.xy)/vale_bounds.zw,0.).r;
        vec2 st=world_p.xz+world_p.y*vec2(.21,.41);
        float cut=smoothstep(.35,.76,.65*textureLod(paper,.08*st,2.).r+.35*textureLod(paper,.023*st,2.).r);
        VERTEX.y-=.62*smoothstep(4.,16.,world_p.y-low)*cut;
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
    if(summer_banks && !wall){
        // 물 어귀에서 한 칸 만에 꺼지는 바닥의 법선만 바로잡는다.
        vec3 face=normalize(cross(px,py));
        face*=sign(face.y);
        n=normalize(mix(n,face,smoothstep(.87,.98,face.y)*(1.-smoothstep(.68,.92,n.y))));
    }
    float d=length(VERTEX);
    vec2 h=p.xz+vec2(.21,.41)*p.y;
    vec2 hx=px.xz+vec2(.21,.41)*px.y;
    vec2 hy=py.xz+vec2(.21,.41)*py.y;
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
    float cap=(summer_banks && wall)?smoothstep(.92,.99,n.y)*corridor.b:0.;
    float wet=summer_banks?(wall?cap:1.)*inside*smoothstep(.06,.68,survey.g):0.;
    float dry_ground=wall?0.:inside*(1.-wet);

    float up=n.y+.089*mass+.067*stroke+.040*fibre;
    float soil=smoothstep(.685,.765,up);
    float path=wall?0.:smoothstep(.47,.73,corridor.r+.26*stroke+.143*fibre+.11*wash)*smoothstep(.62,.85,n.y);
    if(summer_banks && (!wall || cap>0.)){
        float margin=textureLod(wash_field,uv,2.).g*inside;
        float shore=smoothstep(.12,.58,margin+.18*stroke+.14*fibre+.08*wash);
        soil*=1.-.86*wet;
        path=max(path,.78*shore*(wall?cap:1.));
    }
    // 불탄 자리(light.gdshaderinc). 가장자리는 붓이 멎은 자리처럼 들쭉날쭉하다. 터의 한가운데는 재가 쓸려 옅다.
    vec2 relic=dusk_scar(p); // x 탄 정도, y 오목한 정도
    float scar=relic.x;
    float singed=scar>.004?scar+(.24*stroke+.15*fibre+.13*wash)*smoothstep(0.,.25,scar):0.;
    float side=smoothstep(.30,.70,n.x*n.x/max(n.x*n.x+n.z*n.z,.0001)); // 벽이 x쪽을 보는 정도
    float sheer=1.-smoothstep(.74,.92,n.y);
    if(brushed>.5 && scar>.004 && scar<.98)singed+=.34*sheer*fw_brush(p,px,py,side,vec2(5.2,34.),d)*smoothstep(0.,.25,scar); // 벼랑에서는 탄 끝이 내려그은 붓이다
    float gone=smoothstep(.34,.58,singed);
    float cast=survey.r*dry_ground*(1.-.41*path)*(1.-.85*gone);
    float root=max(contact,.45*survey.a)*dry_ground;

    // 억새와 풀이 길섶까지 들어와 사람이 밟는 줄만 남는다.
    float worn=smoothstep(.70,1.06,corridor.r+.24*stroke+.13*fibre+.10*wash);
    vec2 field=texture(reeds,uv).rg*inside;
    float stand=smoothstep(.16,.62,field.r+.20*wash+.13*stroke);
    vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-p);
    vec3 lit;
    vec3 shade;
    float nib;
    ss_land(p,px,py,n,eye,d,COLOR.r,wall?mix(.62,1.,cap)*soil:soil,path*mix(worn,1.,.35),wet,0.,aspect,
            mix(mix(.24,.66,stand),.86,.80*parch),cast,root,lit,shade,nib);
    press=nib*2.-1.;
    float relief=dot(lit,DUSK_LUM); // 준법이 세운 농담. 다 탄 비탈에도 바위의 꼴로 비친다

    float turf=soil*(1.-.8*path*worn)*(wall?.62:1.);
    float ripe=max(smoothstep(.10,.62,.62*wash+.30*stroke+.22*mass),max(.75*stand,parch));
    lit=dusk_olive(lit,ripe,mix(.66,.92,max(.6*stand,parch))*turf);
    shade=dusk_olive(shade,ripe,mix(.66,.92,max(.6*stand,parch))*turf);

    // 억새벌. 가까이서는 포기가 서고 바닥은 마른 붓결만 남긴다. 포기가 끝나는 데서부터 땅이 이삭 빛을 잇는다.
    float far_field=smoothstep(22.,48.,d);
    float plume=stand*turf*(.18+.62*far_field);
    if(plume>.02){
        float comb=ss_stroke(vec2(h.x*.94+h.y*.34,h.y*.94-h.x*.34),vec2(hx.x*.94+hx.y*.34,hx.y*.94-hx.x*.34),
            vec2(hy.x*.94+hy.y*.34,hy.y*.94-hy.x*.34),d,1.5);
        vec3 ear=mix(vec3(.700,.620,.400),vec3(.965,.895,.690),smoothstep(-.45,.55,comb+.30*wash));
        float laid=plume*smoothstep(-.62,.12,comb+.35*stroke);
        lit=mix(lit,ear,laid);
        shade=mix(shade,ear*vec3(.560,.570,.720),laid);
    }

    // 낙엽. 종이 위에서 크기가 같은 점을 무리 지어 찍고, 사이로는 바탕의 녹색을 남긴다.
    vec2 pile=texture(litter,uv).rg*inside;
    float heap=max(max(pile.r,pile.g),.92*field.g);
    float drift=step(.02,heap)*smoothstep(.10,.85,heap+.34*stroke+.22*fibre);
    // 비탈에서 등고선을 따라 길게 눕는 주황 띠. 멀리 선 떨기 숲이다.
    float ledge=dab(vec2(.017*dot(p.xz,vec2(.74,-.67))+.21,.071*p.y+.013*dot(p.xz,vec2(.67,.74))));
    float belt=smoothstep(.06,.56,ledge+.34*stroke+.16*fibre)*smoothstep(13.,28.,d)*(1.-smoothstep(.90,.975,n.y))*(1.-.7*stand);
    float flock=max(drift,belt)*smoothstep(.25,.70,turf)*(1.-smoothstep(.12,.40,singed));
    if(flock>.02){
        float speck=ss_mark(h*.74,hx*.74,hy*.74,d,1.,1.2);
        float tone=clamp(.5+.55*fibre+.75*ss_mark(h*.27+vec2(.61,.23),hx*.27,hy*.27,d,1.,1.),0.,1.);
        vec3 red=mix(vec3(.700,.215,.135),vec3(.915,.450,.200),tone);
        vec3 yellow=mix(vec3(.870,.590,.160),vec3(.985,.810,.275),tone);
        vec3 ember=mix(vec3(.760,.370,.165),vec3(.945,.635,.280),tone);
        vec3 brown=mix(vec3(.560,.330,.180),vec3(.860,.590,.320),tone);
        vec3 leaf=mix(ember,mix(red,yellow,step(pile.r,pile.g)),step(belt,drift));
        leaf=mix(leaf,brown,.75*smoothstep(.1,.5,field.g-max(pile.r,pile.g)));
        // 무리 한가운데는 절반쯤 덮고 가장자리로 갈수록 점이 드물어진다.
        float bar=mix(.80,-.04,flock);
        float cover=.94*smoothstep(bar,bar+.16,speck);
        float soaked=.30*flock;
        lit=mix(mix(lit,leaf,soaked),leaf,cover);
        shade=mix(mix(shade,leaf*vec3(.62,.60,.78),soaked),leaf*vec3(.640,.590,.800),cover);
    }

    // 산불이 지나간 땅. 먹이 번지듯 뭉친 그을음, 그 사이에 앉은 재, 불길이 스치기만 한 붉은 흙이다.
    // 재는 비탈에서 등고선을 따라 눕고 오목한 데로 모이며, 그을음은 도드라진 데 남는다. 평지에서는 어느 쪽으로도 눕지 않는다.
    // 볕의 금빛이 앉으면 재가 모래로 보이므로 제 빛은 볕을 다 칠한 뒤에 얹는다(remains).
    float ash=0.;
    vec3 remains=vec3(0.);
    if(singed>.02){
        float field_=soil*(1.-path*worn)*(wall?.70:1.);
        float hollow=2.*relic.y-1.;
        float open_=smoothstep(.20,.80,corridor.b); // 결투터와 지물 둘레. 큰 그을음을 거두어 신호가 먼저 읽힌다
        float close_=1.-smoothstep(14.,46.,d);
        // 한지의 결은 27도로 누워 있다. 직각으로 돌린 것과 엮어 어느 쪽 줄도 서지 않게 한다
        vec2 woof=vec2(h.y,-h.x);
        float grain=.66*(ss_mark(h*.63,hx*.63,hy*.63,d,1.,.8)+ss_mark(woof*.63,vec2(hx.y,-hx.x)*.63,vec2(hy.y,-hy.x)*.63,d,1.,.8));
        float weave=.66*(fibre+dab(woof*vec2(.47,.51)+vec2(.31,.77)));
        vec2 lie=p.xz+vec2(1.9,3.1)*p.y;
        vec2 herd=clod(lie*.0667+vec2(3.1,8.7));
        vec2 blot=clod(mat2(vec2(.80,.60),vec2(-.60,.80))*lie*.238+.28*herd+.10*vec2(stroke,wash));
        vec2 crumb=clod(mat2(vec2(.33,.945),vec2(-.945,.33))*h*.714+.22*blot);
        float wide=smoothstep(30.,110.,d);
        float rag=.18*weave+.13*grain+.06*stroke;
        // 터의 바닥은 그을음을 걷은 만큼 밝은 재로 채운다. 남은 그을음은 낱낱이 점을 찍지 않고 한두 무리로 모인다
        float soot_=(.62+.08*open_)*herd.x+(.86-.26*wide-.08*open_)*blot.x+.40*close_*crumb.x+rag-.02-.22*hollow+.30*(1.-smoothstep(.45,.95,singed))-.24*open_;
        float lay_=.62*herd.y+(.80-.26*wide)*blot.y+.30*close_*crumb.y+.7*rag+.04+.55*hollow-.24*soot_+.22*open_;
        float sear_=field_*smoothstep(.06,.30,singed);
        ash=field_*gone;
        float tone_=clamp(.5+.28*blot.y+.13*close_*crumb.y+.21*weave+.15*grain,0.,1.);
        vec3 rust=dusk_sear(clamp(.08+.90*tone_+.14*wash,0.,1.));
        lit=mix(lit,rust,.92*sear_);
        shade=mix(shade,ss_shade(lit,0.),sear_);
        remains=dusk_ember(soot_,lay_,tone_,.5*blot.x-.6*crumb.y+.25*weave-.55*open_,
            crumb.x+.34*grain+.20*weave-.36*(1.-smoothstep(-.42,.06,soot_)),grain,close_); // 튄 숯은 그을음 곁에만 흩어진다
        // 먼 비탈은 덩어리의 꼴만 남기고 농담을 줄인다
        remains=mix(remains,vec3(.440,.385,.375),.52*smoothstep(50.,190.,d));
    }
    // 남김없이 탄 비탈(L). 재를 종이 삼아, 흙과 바위를 가리지 않고 능선에서 발치까지 한 폭으로 다시 칠한다. 큰 획의 자리와
    // 마름은 구워 둔 먹(sumi)이 정하고, 털이 갈라지는 결과 종이의 이는 여기서 얹는다. 터와 지물 둘레에서는 붓을 들어 여백을 남긴다.
    float inked=0.;
    float stain=0.; // 끝에 보이는 농묵. 주홍은 이 안에만 앉는다
    float carried=0.; // 그 획에 실린 주홍
    if(brushed>.5 && gone>.004){
        float hair=.55*stroke+.60*fibre;
        float pull=stroke;
        float thread=0.; // 옅은 먹의 잔 붓. 여백에도 바위의 결은 남는다
        if(sheer>.01){
            thread=sheer*fw_brush(p+vec3(5.3,2.1,8.7),px,py,side,vec2(.95,9.),d);
            hair=mix(hair,fw_brush(p,px,py,side,vec2(2.1,17.),d),sheer);
            pull=mix(pull,fw_brush(p+vec3(1.7,9.,4.1),px,py,side,vec2(5.2,34.),d),sheer);
        }
        float tooth=ss_mark(h*.63,hx*.63,hy*.63,d,1.,.8);
        float open_=smoothstep(.20,.80,corridor.b);
        vec2 blot=clod(mat2(vec2(.80,.60),vec2(-.60,.80))*(p.xz+vec2(1.9,3.1)*p.y)*.17+.12*vec2(stroke,wash));
        float close_=1.-smoothstep(14.,46.,d);
        vec3 load=texture(sumi,uv).rgb*(1.-smoothstep(0.,26.,length(max(abs(uv-.5)-.5,0.)*bounds.zw))); // 맵 밖의 등 너머에는 재만 남는다
        float deep=smoothstep(.42,.56,load.r*(1.-.20*open_)+.19*hair+.09*pull+.05*tooth);
        float thin=smoothstep(.27,.39,load.g+.13*hair+.07*pull+.04*tooth);
        float half_=smoothstep(.62,.76,load.g*(1.-.30*open_)+.17*hair+.08*pull+.05*tooth);
        vec3 page=mix(vec3(.585,.530,.510),vec3(.855,.795,.735),clamp(.50+.26*wash+.26*hair+.12*tooth+.70*(relief-.52)+.30*blot.x,0.,1.));
        page*=mix(vec3(1.),vec3(.660,.640,.665),max(thin*.9,smoothstep(.16,.62,-thread-.25*wash)));
        page=mix(page,mix(vec3(.225,.192,.206),vec3(.400,.352,.360),clamp(.5+.6*hair,0.,1.)),.86*half_);
        if(sheer<.99 && close_>.01){ // 누운 재 위에는 튄 숯이 몇 줌씩 흩어진다
            vec2 crumb=clod(h*1.05+.30*blot);
            page=mix(page,vec3(.150,.124,.134),.86*close_*(1.-sheer)*smoothstep(.50,.62,crumb.x+.36*tooth+.22*fibre-.34*smoothstep(-.10,.50,blot.y)));
        }
        // 먹 속에도 마른 결이 비치고, 먹이 덜 실린 획은 한 단 옅다
        remains=mix(page,mix(vec3(.064,.053,.060),vec3(.300,.258,.262),clamp(smoothstep(-.30,1.10,.70*hair+.46*pull+.20*wash)+.26*(1.-smoothstep(.60,.95,load.r)),0.,1.)),deep);
        ash=gone*(1.-path*worn);
        inked=ash*max(deep,.45*half_);
        stain=ash*deep*(1.-open_);
        carried=smoothstep(.05,.62,load.b);
    }
    float rock=(1.-soil)*(1.-path)*(1.-cap)*(1.-smoothstep(.62,.86,n.y));
    float soot=0.;
    float lime=0.;
    float dried=0.;
    if(dry_fall){
        // 물이 끊긴 자리. 깎인 바위 위로 옛 물길이 검은 때와 흰 석회 줄로 남고, 가장자리 이끼는 갈색으로 말랐다.
        vec2 m=vec2(mix(p.x,p.z,step(.5,side)),p.y);
        vec2 mx=vec2(mix(px.x,px.z,step(.5,side)),px.y);
        vec2 my=vec2(mix(py.x,py.z,step(.5,side)),py.y);
        float run=ss_mark(fw_nib(m,vec2(9.,58.)),fw_nib(mx,vec2(9.,58.)),fw_nib(my,vec2(9.,58.)),d,1.,1.1);
        float hair=ss_mark(fw_nib(m+vec2(2.3,7.),vec2(3.2,31.)),fw_nib(mx,vec2(3.2,31.)),fw_nib(my,vec2(3.2,31.)),d,1.,1.);
        float tide=clamp((textureLod(paper,fw_nib(m,vec2(31.,120.)),4.).r-.57)*7.,-1.,1.);
        vec3 worn_rock=mix(lit,vec3(dot(lit,DUSK_LUM))*vec3(1.05,1.02,.97)+.03,.55);
        soot=rock*smoothstep(-.10,.62,-run+.45*tide);
        lime=rock*smoothstep(.34,.66,run+.25*hair-.30*tide);
        dried=rock*smoothstep(.30,.70,hair-.55*run)*(1.-lime);
        worn_rock=mix(worn_rock,worn_rock*vec3(.400,.420,.480),.80*soot);
        worn_rock=mix(worn_rock,vec3(.905,.880,.820),.62*lime);
        worn_rock=mix(worn_rock,vec3(.420,.330,.190),.45*dried);
        lit=mix(lit,worn_rock,rock);
        shade=mix(shade,ss_shade(lit,0.),rock);
    }
    // 불길이 핥고 올라간 바위. 결을 따라 오르다 끊기는 그을음이 넓은 얼룩으로 모이고, 디딜 턱과 붓결은 남는다.
    float licked=0.;
    if(scar>.10 && rock>.01){
        // 벽이 꺾이는 데서 얼룩이 끊기지 않도록 x쪽과 z쪽에서 읽어 겹친다
        float run=fw_brush(p,px,py,side,vec2(7.,46.),d);
        vec2 tug=vec2(7.7,1.9)+.16*vec2(run,stroke);
        float smear=0.;
        if(side>.01)smear+=side*clod(p.zy*vec2(.115,.047)+tug).x;
        if(side<.99)smear+=(1.-side)*clod(p.xy*vec2(.115,.047)+tug).x;
        licked=rock*smoothstep(.10,.60,scar)*smoothstep(-.18,.42,.95*smear-.60*run+.30*mass);
        lit=mix(lit,lit*vec3(.500,.455,.470),.66*licked);
        shade=mix(shade,shade*vec3(.540,.510,.560),.66*licked);
        if(brushed<.5){
            // 비탈을 통째로 다시 칠하지 않은 K에서는 불길이 그을음 한가운데를 훑고 간 자리만 먹획으로 짙어진다. 아래 끝에서는 드문드문,
            // 재 너머 L에 가까울수록 굵고 잦다. 거리에 따라 크기가 바뀌지 않는 붓이라 다가가도 같은 자리에 있다
            float climb=smoothstep(blaze.x,blaze.y,p.y);
            float herd=side*clod(p.zy*vec2(.052,.024)+vec2(2.9,6.3)).x+(1.-side)*clod(p.xy*vec2(.052,.024)+vec2(2.9,6.3)).x;
            float blur=log2(1254.*max(length(px),length(py))); // 멀어지면 크기는 두고 흐리기만 한다
            float lash=.85*herd+.86*fw_stain(p+vec3(3.1,0.,6.7),side,vec2(34.,130.),max(1.6,blur-5.1))+.30*fw_stain(p+vec3(8.3,2.,1.7),side,vec2(4.6,42.),max(1.6,blur-2.2));
            float bar=mix(1.20,.70,climb);
            stain=rock*smoothstep(.25,.75,scar)*smoothstep(bar,bar+.13,lash);
            carried=mix(.30,.85,climb)*smoothstep(bar+.04,bar+.60,lash);
        }
    }
    float ink=fw_soak(p,px,py,n,d,rock,lit,shade);

    float halo=ss_halo(SCREEN_UV,figure,VIEWPORT_SIZE.x/VIEWPORT_SIZE.y)*smoothstep(-.4,.8,d-figure_z);
    float moon=1.-halo*.17;
    lit*=moon;
    shade*=moon;

    // 풀밭은 풀잎과 같은 식으로 물든다. 드러난 바위만 볕에서 살구색, 그늘에서 남색 먹이 된다.
    vec3 lens=INV_VIEW_MATRIX[3].xyz;
    vec3 gilt=dusk_gild(lit,dusk_toward(p-lens));
    vec3 cool=dusk_cool(shade,0.);
    float bare=.86*(1.-(wall?.62*soil:soil));
    float tone=dot(lit,DUSK_LUM);
    gilt=mix(gilt,dusk_cliff(tone,vec3(.315,.240,.310),vec3(.630,.460,.440),vec3(.915,.690,.545),vec3(.995,.845,.650)),bare);
    // 그늘에서는 볕의 도움이 없으므로 준법의 농담을 벌려 붓결이 남게 한다.
    // 같은 농담을 두 벌의 물감으로 칠한다. 해 쪽 먼 산은 장밋빛과 살구, 해에서 먼 산은 남색이다.
    float glow=dusk_glow(p,d,lens);
    float grade=clamp(.50+1.45*(tone-.50)+.14*glow,0.,1.);
    vec3 navy=dusk_cliff(grade,vec3(.070,.105,.225),vec3(.190,.255,.450),vec3(.370,.430,.610),vec3(.600,.610,.730));
    vec3 rose=dusk_cliff(grade,vec3(.220,.165,.265),vec3(.690,.465,.500),vec3(.875,.630,.565),vec3(.975,.790,.650));
    cool=mix(cool,mix(navy,rose,glow),bare);
    // 그을린 산의 바위는 볕에서도 그늘에서도 잿빛으로 가라앉는다. 흰 바위가 눈처럼 뜨지 않게 푸른 기를 던다.
    // 연기가 짙은 L에서는 타지 않은 바위도 한 겹 가라앉는다.
    float sooty=bare*max(smoothstep(.10,.60,scar),mix(1.,.55,brushed)*smoothstep(.55,1.,smoke));
    if(sooty>.01){
        gilt=mix(gilt,dot(gilt,DUSK_LUM)*vec3(1.080,.935,.835),.50*sooty);
        cool=mix(cool,dot(cool,DUSK_LUM)*vec3(.965,.900,1.030),.72*sooty);
        gilt=mix(gilt,gilt*vec3(.560,.500,.520),.52*licked*bare);
        cool=mix(cool,cool*vec3(.620,.580,.640),.52*licked*bare);
    }
    if(brushed<.5 && stain>.01){
        vec3 lashed=mix(vec3(.070,.058,.066),vec3(.265,.226,.234),smoothstep(-.35,.95,.7*stroke+.6*fibre))*moon;
        gilt=mix(gilt,lashed,.92*stain);
        cool=mix(cool,lashed*vec3(.760,.735,.830),.92*stain);
    }
    if(ash>.01){
        remains*=moon*(1.-.42*root); // 산 나무와 돌의 발치에 앉는 그늘은 재 위에도 남는다
        gilt=mix(gilt,remains,ash);
        cool=mix(cool,brushed>.5?remains*vec3(.660,.625,.690)+vec3(.008,.007,.014):dusk_gloam(remains),ash);
    }
    if(dry_fall){
        // 바위는 밝기만 보고 다시 칠했으므로, 물이 끊긴 자리의 때와 석회와 마른 이끼는 그 위에 제 빛깔로 얹는다.
        gilt=mix(mix(mix(gilt,vec3(.345,.265,.285),.62*soot),vec3(.560,.410,.250),.42*dried),vec3(1.,.950,.860),.72*lime);
        cool=mix(mix(mix(cool,vec3(.100,.118,.190),.62*soot),vec3(.330,.300,.335),.42*dried),vec3(.800,.815,.890),.72*lime);
    }
    // 아직 꺼지지 않은 자리(coals.gd). 소복한 재에 부서진 숯이 흩어져 있고, 그 가운데 몇 낱만 속이 은근히 달아 있다.
    float live=ash>.01?dusk_hearth(p)*smoothstep(.66,.80,n.y):0.; // 벼랑으로 흘러내리지 않는다
    if(live>.004){
        vec2 q=p.xz;
        float bit=.70*(ss_mark(q*.92,px.xz*.92,py.xz*.92,d,1.,1.)
            +ss_mark(vec2(q.y,-q.x)*.92,vec2(px.z,-px.x)*.92,vec2(py.z,-py.x)*.92,d,1.,1.));
        vec2 bend=clod(q*.83+vec2(5.3,2.9));
        float rim=live+smoothstep(0.,.25,live)*(.24*bend.x+.18*clod(q*2.3+vec2(1.7,6.1)).x+.12*bit);
        float heap=ash*smoothstep(.17,.30,rim);
        vec3 big=lump(q*1.75+.10*bend,vec2(3.,71.),.03+.0045*d);
        vec3 small=lump(mat2(vec2(.80,-.60),vec2(.60,.80))*q*4.1+.12*bend,vec2(19.,5.),.05+.009*d);
        small*=1.-smoothstep(11.,24.,d); // 잔 숯은 멀어지면 재에 섞인다
        float thick=smoothstep(.20,.50,rim+.10*bend.y); // 가운데로 갈수록 숯이 배다
        float black=max(big.x*step(1.-.95*thick,big.z+.35),small.x*step(1.-.80*thick,small.z+.25));
        float breath=dusk_breath(p,2.*big.z-1.,TIME);
        float awake=smoothstep(.30,.62,rim+.22*bend.y+.07*breath);
        // 숯은 가운데부터 달고 겉은 검게 남는다. 크고 단 것은 몇 낱뿐이다
        float hot=max(smoothstep(.10,.70,big.y+.22*bit)*step(.60,big.z),.86*smoothstep(.05,.60,small.y+.20*bit)*step(.66,small.z))*awake*black;
        float glow=smoothstep(.10,.42,hot);
        vec3 dust=mix(vec3(.480,.440,.432),vec3(.790,.745,.710),clamp(.5+.35*bend.y+.30*bit,0.,1.));
        dust=mix(dust,vec3(.110,.088,.094),.90*max(black,.55*smoothstep(.40,.72,-bit-.25*bend.x)))*moon;
        vec3 fire=cinna_hue(clamp(.20+.86*hot,0.,1.05)*(.84+.16*breath));
        vec3 warm=vec3(.120,.030,0.)*awake*smoothstep(.35,.80,rim)*(.75+.25*breath);
        gilt=mix(gilt,mix(dust+warm,fire,glow),heap);
        cool=mix(cool,mix(dust*vec3(.660,.625,.690)+warm,fire,glow),heap);
        inked*=1.-heap;
        stain*=1.-heap;
    }
    // 낮은 해는 저를 보는 면만 스친다. 볕의 가장자리는 붓이 멎은 자리다.
    float rake=smoothstep(.02,.20,dot(n,DUSK_SUN)+.09*press+.05*stroke)*dusk_open(p,d)
        *dusk_behind(p,d,lens,dot(n,eye))*(1.-.85*ink); // 물에 젖은 먹은 볕에서도 쪽빛이다

    vec4 veil=dusk_veil(p,d,lens);
    veil.a*=1.-.52*inked; // 농묵은 먼 데서도 먹빛으로 남아 덩어리가 읽힌다
    gilt=mix(gilt,veil.rgb,veil.a);
    cool=mix(cool,veil.rgb,veil.a);
    // 획에 실린 주홍(cinnabar.gdshaderinc). 보이는 농묵의 안에만 먹과 같은 면에 앉는다. 누운 바닥은 잔불의 자리다.
    // 제 빛이 있어 볕과 그늘에서 같은 값이고, 먼 공기에는 먹보다 덜 묻힌다.
    stain*=1.-smoothstep(.66,.84,n.y);
    vec4 cinna=stain*carried>.004?dusk_cinnabar(p,px,py,n,carried,TIME)*stain:vec4(0.);
    cinna.rgb=mix(cinna.rgb*moon,cinna.a*veil.rgb,.25*veil.a);
    gilt=gilt*(1.-cinna.a)+cinna.rgb;
    cool=cool*(1.-cinna.a)+cinna.rgb;
    ALBEDO=vec3(1.);
    EMISSION=cool;
    direct=dusk_add(mix(cool,gilt,rake),cool);
}
void light(){
    float open=ATTENUATION+.24*press*(1.-abs(2.*ATTENUATION-1.));
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.28,.78,open);
}
