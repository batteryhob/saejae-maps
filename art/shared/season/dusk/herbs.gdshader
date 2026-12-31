// 4스테이지의 억새와 물든 떨기. 낮은 풀은 다른 맵의 풀을 그대로 쓰고 빛만 기울인다.
// 이삭과 물든 잎은 얇다. 해를 마주 보면 볕이 비쳐 나오고, 해 쪽 가장자리는 가는 금빛 선으로 선다.
// 정점의 바람, 몸을 비키는 휨, 거리별 접힘은 게임의 meadow.gdshaderinc와 같은 식이라 움직임이 같다.
// 부위 번호(UV.y의 정수부)는 메시에 적힌 것이다. 1 억새 잎, 2 대, 3 이삭, 9·11 떨기 잎, 10 가지, 나머지 꽃잎.
shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform float wind=1.;
uniform sampler2D site : hint_default_white,filter_linear,repeat_disable;
uniform vec4 site_bounds=vec4(-240.,-432.,474.,726.);
varying vec2 tint_seed;
varying float bank_shadow;
varying vec4 shell; // 떨기 한가운데에서 바깥으로 향한 방향, w는 겉에서 1
#include "res://art/shared/season/near_fade.gdshaderinc"
#include "res://art/shared/season/dusk/light.gdshaderinc"

void vertex(){
    local_p=VERTEX;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    vec2 g=MODEL_MATRIX[3].xz;
    float size_m=max(.001,length(MODEL_MATRIX[1].xyz));
    float exposure=textureLod(site,(g-site_bounds.xy)/site_bounds.zw,0.).b;
    bank_shadow=1.-smoothstep(.21,.66,exposure);
    float part=floor(UV.y);
    shell=vec4(0.,1.,0.,1.);
    if(part>4.5){
        vec3 outward=(VERTEX-vec3(0.,.64,-.04))/.46;
        shell=vec4(mat3(MODEL_MATRIX)*outward/size_m,length(outward));
    }
    float phase=.76*g.x+.42*g.y;
    float swell=sin(phase*.56+.6*sin(.76*g.y));
    tint_seed=vec2(swell,sin(1.09*g.y-1.482*g.x+1.79));
    float broad=sin(phase+TIME*1.52+.44*sin(1.11*TIME+g.y*.48));
    float fine=sin(phase*1.93+TIME*2.7+.35*world_p.x-1.7*local_p.y);
    float h=max(0.,VERTEX.y);
    float front=sin(.48*phase+TIME*.96+.52*tint_seed.x);
    broad=mix(broad,front,.57);
    fine*=mix(.21,.91,smoothstep(.08,.51,h))*(.8+.2*front);
    float stiff=part>=9.5?.24:1.;
    float lean=.136+.227*h;
    if(part>=1. && part<=3.)lean=.049+.138*h;
    if(part>3.5)lean*=.46;
    vec2 direction=vec2(.904,.427);
    vec2 flow=h*(direction*(lean+.096*swell+.119*broad+.038*fine)
               +vec2(-.427,.904)*(.097*tint_seed.y+.036*fine));
    if(part==3.){
        float s=COLOR.a;
        flow+=direction*s*(.124+(.368+.063*broad)*s);
    }
    vec2 local=vec2(dot(MODEL_MATRIX[0].xz,flow),dot(MODEL_MATRIX[2].xz,flow))/max(.001,length(MODEL_MATRIX[0].xyz));
    VERTEX.xz+=wind*stiff*local;
    VERTEX=brush_aside(VERTEX,MODEL_MATRIX,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
    VERTEX*=near_scale(g,INSTANCE_CUSTOM.rg);
}

void fragment(){
    vec3 v=COLOR.rgb;
    vec3 p=world_p;
    vec2 q=p.xz+.22*p.y;
    float wash=dab(q*vec2(.046,.039));
    float stroke=dab(vec2(.274*q.x+.131*q.y-.081*p.y,.153*q.y+.031*p.y));
    float part=floor(UV.y);
    float t=clamp((fract(UV.y)-.065)/.87,0.,1.);
    float key=dot(sun,world_n);
    float h=local_p.y;
    float distance_m=length(VERTEX);
    float halfpx=min(.43,.64*fwidth(UV.x));
    float cut=smoothstep(.31,.43,UV.x+.037*t);
    float value_wash=.132*wash+.068*stroke+.049*tint_seed.x;
    float warm=smoothstep(-.40,.44,.52*tint_seed.x+.15*tint_seed.y+.37*wash+.17*stroke-.46*bank_shadow);
    float level;
    float held=.45;
    float leafy=0.;
    vec3 a;
    vec3 b;
    vec3 c;
    if(part<1.5){
        // 억새 잎은 아직 푸르고 끝만 마른다. 이삭의 밀짚색은 이 녹색 위에서 산다.
        float dry=smoothstep(.30,.95,t)*mix(.35,1.,warm);
        a=vec3(.175,.430,.225);
        b=mix(vec3(.400,.655,.275),vec3(.720,.690,.310),dry);
        c=mix(vec3(.665,.830,.370),vec3(.950,.860,.500),dry);
        level=.05+.43*v.g+.14*t+.18*h+.12*key+value_wash+.08*cut;
    }else if(part<2.5){
        a=vec3(.585,.470,.225);
        b=vec3(.850,.715,.380);
        c=vec3(.970,.875,.590);
        level=.162+.42*v.g+.28*t+.11*key+value_wash;
    }else if(part<3.5){
        // 이삭은 밀짚색 두 단계의 불투명한 덩어리다. 밑동만 갈색이 돌고 마른 털이 결을 낸다.
        a=vec3(.785,.610,.370);
        b=vec3(.915,.790,.545);
        c=vec3(.980,.905,.695);
        level=.17+.40*v.g+.13*t+.18*key+.16*COLOR.a+.05*cut+.7*value_wash;
        level-=.15*smoothstep(.29,.46,abs(fract(3.*UV.x+.9*t+tint_seed.y)-.5))*(1.-smoothstep(.10,.27,halfpx));
        held=.50;
    }else if(part==10.){
        a=vec3(.215,.130,.150);
        b=vec3(.455,.270,.200);
        c=vec3(.700,.470,.300);
        level=.115+.47*v.g+.132*t+.17*h+.14*(key-.44)+value_wash;
        held=0.;
    }else{
        // 떨기는 꽃이던 자리까지 모두 물든 잎이다. 한가운데는 진홍, 볕 드는 겉은 주황.
        leafy=1.;
        float ember=smoothstep(-.60,.70,tint_seed.x+.45*tint_seed.y);
        a=mix(vec3(.450,.095,.105),vec3(.590,.225,.105),ember);
        b=mix(vec3(.745,.205,.135),vec3(.870,.400,.155),ember);
        c=mix(vec3(.935,.430,.205),vec3(.980,.665,.290),ember);
        float sunward=dot(normalize(shell.xyz+vec3(.0001)),sun);
        level=.12+.36*t+.12*key+.28*(sunward-.25)+.26*(smoothstep(.45,1.,shell.w)-.60)+value_wash+.10*cut;
        if(part==9. || part==11.)level=.10+.34*v.g+.20*t+.24*h+.16*key+value_wash;
        // 가운데 잎맥 하나. 꽃잎 다섯 장이 가지 끝에 돌려난 잎 다섯 장으로 읽힌다.
        level-=.20*(1.-smoothstep(.03,.09+halfpx,abs(UV.x-.5)))*(1.-smoothstep(.10,.34,halfpx))*(1.-t);
    }
    level-=bank_shadow*(.110-.050*smoothstep(.22,.96,h));
    vec3 pigment=lay(a,b,c,level);
    pigment=mix(pigment,mix(a,c,clamp(level,0.,1.)),.30);
    // 억새 잎은 풀과 같은 식으로 마른다. 불이 스친 자리의 이삭과 대는 숯빛 밑동 위로 붉게 그을렸다.
    if(part<1.5)pigment=dusk_blade(pigment,world_p,h);
    else{
        float burnt=dusk_burnt(world_p);
        float bright=dot(pigment,DUSK_LUM);
        pigment=mix(pigment,dusk_sear(bright),.80*smoothstep(.10,.42,burnt));
        pigment=mix(pigment,dusk_coal(bright),smoothstep(.45,.75,burnt)*(1.-.55*smoothstep(.30,.95,h)));
    }
    float lit_side;
    float line=held*ss_ribbon(p,UV.x,.7*stroke+.5*wash,lit_side)*ss_carry(distance_m);
    // 이삭과 대의 결은 먹이 아니라 젖은 밀짚색이다.
    if(part>1.5 && part<3.5)pigment=mix(pigment,vec3(.655,.460,.250),line);
    else pigment=ss_hold(pigment,line);
    pigment*=mix(.84,1.,smoothstep(-.031,.127,h));
    pigment*=mix(vec3(1.),vec3(.80,.91,.95),bank_shadow*(1.-leafy));

    vec3 lens=INV_VIEW_MATRIX[3].xyz;
    float toward=dusk_toward(world_p-lens);
    vec3 gilt=dusk_gild(pigment,toward);
    vec3 cool=dusk_cool(ss_shade(pigment,0.),0.);
    float thin=.20*toward; // 비쳐 나오는 볕
    if(part>1.5 && part<3.5){
        // 이삭은 그늘에서도 밀짚색을 지키되 남빛으로 가라앉는다.
        cool=pigment*vec3(.600,.580,.700)+vec3(.018,.024,.075);
        gilt=min(pigment*vec3(1.03,.965,.830)+vec3(.040,.028,.018),vec3(1.,.950,.790));
        thin=(part==3.?.70:.35)*toward;
    }
    if(leafy>.5){
        cool=pigment*vec3(.690,.510,.760)+vec3(.020,.020,.070);
        gilt=pigment*vec3(1.10,.98,.80)+vec3(.060,.045,.010);
        thin=.50*toward;
    }
    cool=mix(cool,gilt*vec3(.960,.870,.860),thin);
    // 해 쪽 가장자리.
    float brink=smoothstep(.52,.94,mix(1.-UV.x,UV.x,.5+.5*lit_side))*abs(lit_side);
    gilt=mix(gilt,vec3(1.,.955,.740),brink*(part==3.?.60:.34)*(.45+.55*toward));

    vec4 veil=dusk_veil(world_p,distance_m,lens);
    gilt=mix(gilt,veil.rgb,veil.a);
    cool=mix(cool,veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=cool;
    direct=dusk_add(gilt,cool)*(1.-.52*bank_shadow);
}
void light(){
    DIFFUSE_LIGHT+=direct*.195*band(ATTENUATION,.54,.27);
}
