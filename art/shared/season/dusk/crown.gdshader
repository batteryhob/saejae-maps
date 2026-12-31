// 4스테이지의 단풍과 황엽. 잎 그림판, 바람, 수관의 빛은 looks/light/leaves.gdshader와 같은 식이고 물감만
// 새로 갠다. 원화 12의 단풍은 그늘에서도 검붉게 죽지 않는다. 두세 단계의 붉은색을 잎 뭉치만 한 점으로
// 고르게 찍고, 볕 드는 어깨만 주황으로 뜬다. 그늘은 남색 쪽으로 식고, 해를 마주 보는 쪽의 얇은 잎은
// 볕을 통과시키며, 수관의 가장자리 한 겹이 금빛으로 뜬다.
shader_type spatial;
// SS_BACK: ink.gd가 거는 먹 사본. 뜻은 게임의 leaves.gdshader와 같다.
#ifdef SS_BACK
render_mode cull_disabled, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
varying flat vec4 rooted; // 밑동의 자리와 심은 크기. 한 그루의 몸을 여기서 세운다
#else
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#endif
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D sprays : source_color, filter_linear_mipmap, repeat_disable;
uniform bool gold = false; // 거짓이면 붉은 단풍, 참이면 노란 단풍
uniform float wind = 1.;
varying flat vec2 own; // x 나무마다의 빛깔, y 나무마다의 명도
const int look_crown = 2;
#include "res://art/shared/season/crown.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"
#include "res://art/shared/season/dusk/light.gdshaderinc"
#include "res://art/shared/season/sansu_crown.gdshaderinc"
#include "res://art/d/forest/silhouette.gdshaderinc"

void vertex(){
    // 원화의 수관은 둥글게 다듬어지지 않았다. 잎 뭉치가 두어 뼘씩 제멋대로 나오고 들어간다.
    vec2 ruffle=vec2(VERTEX.x+.71*VERTEX.y,VERTEX.z-.63*VERTEX.y)*.075;
    VERTEX+=normalize(vec3(VERTEX.x,.4*(VERTEX.y-4.6),VERTEX.z)+vec3(.001))
        *clamp((textureLod(paper,ruffle,1.5).r-.57)*3.9,-1.,1.)*.42;
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    local_p=VERTEX;
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    sc_volume=sc_envelope(VERTEX,MODEL_NORMAL_MATRIX,MODEL_MATRIX[3].xz,false);
    own=ss_hash(floor(MODEL_MATRIX[3].xz*4.));
    float rise=(.032+.007*VERTEX.y)*COLOR.b;
    VERTEX.xz+=wind*rise*sw_turn(MODEL_MATRIX,sw_bough(world_p.xz,MODEL_MATRIX[3].xz,VERTEX.y,TIME));
#ifdef SS_BACK
    vec3 seen=(VIEW_MATRIX*MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    rooted=vec4(MODEL_MATRIX[3].xyz,length(MODEL_MATRIX[1].xyz));
    POSITION=ss_swell(PROJECTION_MATRIX*vec4(seen,1.),mat3(VIEW_MATRIX)*sc_volume.xyz,ss_brush(length(seen)),PROJECTION_MATRIX,VIEWPORT_SIZE);
    if(PROJECTION_MATRIX[3][3]!=0.||distance(MODEL_MATRIX[3].xyz,INV_VIEW_MATRIX[3].xyz)>240.)POSITION=vec4(2.,2.,2.,1.);
#endif
}
#include "res://art/d/view/clear.gdshaderinc"

void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    float d=length(VERTEX);
#ifdef SS_BACK
    float size=rooted.w;
    float width=.85*ss_brush(d)*ss_touch(world_p,d)*min(1.,1.4*size);
    float ink=ss_meok_tree(SCREEN_UV,VIEWPORT_SIZE,-VERTEX.z,INV_VIEW_MATRIX[3].xyz,world_p,rooted,width,
        .3*size+.01*d,4.*size,ss_span(.8*size,d,PROJECTION_MATRIX),PROJECTION_MATRIX)*(1.-smoothstep(170.,235.,d));
    if(ink<.04)discard;
    ALBEDO=ss_sumi(d);
    ALPHA=ink*ss_load(d)*ss_near_gain(SS_TREE_INK,d);
#else
    vec4 leaf=texture(sprays,UV,.04);
    vec2 uv_px=fwidth(UV);
    float luma=dot(leaf.rgb,vec3(.31,.56,.13));
    float calm=dot(texture(sprays,UV,4.2).rgb,vec3(.31,.56,.13));
    float near_mark=1.-smoothstep(.003,.014,max(uv_px.x,uv_px.y));

    // 잎 뭉치의 점과 가지 하나의 덩어리. 종이 위에서 크기가 늘 같아 먼 나무도 같은 손이 찍은 듯하다.
    vec2 tip=vec2(local_p.x+.43*local_p.y,local_p.z-.37*local_p.y);
    vec2 tx=dFdx(tip);
    vec2 ty=dFdy(tip);
    float touch=ss_mark(tip*.44,tx*.44,ty*.44,d,1.,1.1);
    float clump=ss_mark(tip*.082+vec2(.31,.57),tx*.082,ty*.082,d,2.,1.3);

    vec2 g=vec2(local_p.x-.41*local_p.z,local_p.y+.13*local_p.x+.116*local_p.z);
    float wash=dab(g*vec2(.064,.102));
    float top=smoothstep(1.7,7.0,local_p.y);
    vec3 mass=normalize(sc_volume.xyz+vec3(.0001));
    float v=.05+ss_crown_light(mass,COLOR,wash)+.08*(own.y-.5)+.12*(top-.45)+.07*dot(world_n,sun);
    v+=.18*touch+.11*clump+.62*clamp(luma-calm,-.26,.26)*near_mark;

    vec3 deep;
    vec3 body;
    vec3 lightc;
    vec3 shoot;
    if(gold){
        float amber=smoothstep(.62,.95,own.x+.16*wash);
        deep=mix(vec3(.745,.495,.095),vec3(.610,.370,.090),amber);
        body=mix(vec3(.955,.690,.105),vec3(.850,.565,.110),amber);
        lightc=mix(vec3(.995,.815,.140),vec3(.960,.715,.150),amber);
        shoot=mix(vec3(1.,.900,.270),vec3(.995,.850,.270),amber);
    }else{
        // 진홍, 주홍, 등황. 이웃한 나무끼리도 다르고, 한 그루 안에서도 볕 쪽 가지가 먼저 주황이 된다.
        float scarlet=smoothstep(.08,.46,own.x+.14*wash+.10*clump);
        float orange=smoothstep(.58,1.02,own.x+.20*wash+.15*clump+.24*(top-.4));
        deep=mix(mix(vec3(.455,.090,.110),vec3(.540,.120,.105),scarlet),vec3(.645,.245,.115),orange);
        body=mix(mix(vec3(.660,.140,.135),vec3(.760,.215,.140),scarlet),vec3(.855,.395,.145),orange);
        lightc=mix(mix(vec3(.820,.265,.175),vec3(.905,.385,.180),scarlet),vec3(.960,.570,.205),orange);
        shoot=mix(mix(vec3(.945,.455,.240),vec3(.990,.600,.270),scarlet),vec3(1.,.770,.360),orange);
    }
    float soft=.03+.04*smoothstep(30.,140.,d);
    vec3 col=ss_ramp(deep,body,lightc,shoot,v,soft);
    // 넓은 그늘과 넓은 볕 안에도 한 단계 밝거나 어두운 잎 점이 늘 섞인다.
    col=mix(col,ss_ramp(deep,body,lightc,shoot,v+.27,soft),.62*smoothstep(.10,.34,touch));
    col=mix(col,ss_ramp(deep,body,lightc,shoot,v-.27,soft),.62*smoothstep(.10,.34,-touch));

    // 멀어질수록 밉맵이 잎 사이를 비우므로 문턱을 낮춰 덩어리를 지킨다. 가까이서는 잎 뭉치 사이로
    // 뒤의 가지와 하늘이 조금 비친다.
    float cut=mix(.36,.20,smoothstep(20.,120.,d));
    float gap=smoothstep(.50,.72,-touch-.30*clump)*(1.-smoothstep(18.,60.,d));
    ALPHA=smoothstep(-.004,.004,(leaf.a-cut-gap)*.05);
    ALPHA_SCISSOR_THRESHOLD=.46;

    col=dusk_singe(col,world_p,local_p.y);
    vec3 lens=INV_VIEW_MATRIX[3].xyz;
    float toward=dusk_toward(world_p-lens);
    float face=dot(mass,DUSK_SUN);
    // 황엽은 그늘에서도 노랑이다. 녹색 기를 덜 눌러 주황으로 무너지지 않게 한다.
    vec3 cool=gold?col*vec3(.770,.690,.660)+vec3(.020,.020,.070)
                  :col*vec3(.700,.520,.760)+vec3(.020,.020,.075);
    cool=mix(cool,col*vec3(1.02,.880,.760),.50*toward);
    float edge=1.-smoothstep(.06,.50,abs(dot(mass,normalize(lens-world_p))));
    float rim=dusk_rim(face,edge,toward,d);
    cool=mix(cool,max(cool,vec3(.960,.680,.300)),.45*rim*smoothstep(-.25,.25,face));
    vec3 gilt=mix(cool,col*vec3(1.10,1.,.82)+vec3(.060,.045,.010),smoothstep(-.20,.40,face));
    gilt=mix(gilt,max(gilt,vec3(1.,.800,.420)),rim);
    gilt=mix(cool,gilt,dusk_open(world_p,d));

    vec4 veil=dusk_veil(world_p,d,lens);
    // 원화는 먼 비탈에서도 붉은 점이 흐려지지 않는다. 공기는 받되 삼 할을 덜 받는다.
    veil.a*=.70;
    gilt=mix(gilt,veil.rgb,veil.a);
    cool=mix(cool,veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=cool;
    direct=dusk_add(gilt,cool);
#endif
}
#ifndef SS_BACK
void light(){
    DIFFUSE_LIGHT+=direct*.195*band(ATTENUATION,.48,.27);
}
#endif
