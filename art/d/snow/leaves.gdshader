shader_type spatial;
// SS_BACK: ink.gd가 거는 먹 사본. looks/light/leaves.gdshader와 같은 식이고 한겨울(M–O)에서만 건다.
#ifdef SS_BACK
render_mode cull_disabled, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
varying flat vec4 rooted; // 밑동의 자리와 심은 크기. 한 그루의 몸을 여기서 세운다
#else
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#endif
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D sprays : source_color, filter_linear_mipmap,repeat_disable;
uniform int species = 0;
uniform float wind = 1.;
uniform float light_wrap = .28;
varying float forsythia;
const int look_crown = 2;
#include "res://art/shared/season/crown.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/sansu_crown.gdshaderinc"
#include "res://art/d/forest/silhouette.gdshaderinc"
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    forsythia=sin(MODEL_MATRIX[3].x*1.9+MODEL_MATRIX[3].z);
    // Retract old needles into the snow without moving the twig anchors.
    if(species==0 && COLOR.a>.23 && COLOR.a<.41){
        VERTEX.xz-=5.9*(UV-vec2(.113,.125));
        VERTEX.y-=.157*COLOR.b;
    }
    local_p=VERTEX;
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    sc_volume=sc_envelope(VERTEX,MODEL_NORMAL_MATRIX,MODEL_MATRIX[3].xz,species==0);
    float rise=(species==3 || species>=6)? clamp(VERTEX.y,0.,1.9)*.053 : (.032+.007*VERTEX.y)*COLOR.b;
    VERTEX.xz+=wind*.44*rise*sw_turn(MODEL_MATRIX,sw_bough(world_p.xz,MODEL_MATRIX[3].xz,VERTEX.y,TIME));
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
    vec2 uv_px=fwidth(UV);
    vec2 g=vec2(local_p.x-.41*local_p.z,local_p.y+.13*local_p.x+.116*local_p.z);
    float wash=dab(g*vec2(.064,.102));
    vec3 mass=normalize(sc_volume.xyz+vec3(.0001));
    float v=ss_crown_light(mass,COLOR,wash)+.04*sc_volume.w;
    float soft=.03+.05*smoothstep(12.,60.,d);
    float mask=1.;
    float pix=.01;
    float cover=0.;
    vec3 col=vec3(.5);
    // Needles stay deep teal under the lid of snow. The lid is white in the sun and
    // clear sky blue where it turns away.
    vec3 deep=vec3(.020,.170,.265);
    vec3 body=vec3(.030,.350,.380);
    vec3 lightc=vec3(.170,.570,.490);
    vec3 shoot=vec3(.510,.780,.530);
    vec3 cap=mix(vec3(.610,.805,.980),SS_SNOW,smoothstep(.34,.66,v+.05*wash));
    vec2 pad=vec2(local_p.x+.23*local_p.y,local_p.z-.31*local_p.y)*2.7;
    float pad_px=max(length(dFdx(pad)),length(dFdy(pad)));
    if(species==0 && COLOR.a>=.5){
        vec2 card=vec2((UV.x/.5016-.483)*2.,(1.-UV.y/.4785)*1.9);
        pix=max(uv_px.x*3.99,uv_px.y*3.97);
        float reach;
        float gap;
        float pool;
        float twig;
        ss_needles(card,pix,COLOR.g,mask,reach,gap,pool,twig);
        float near_mark=1.-smoothstep(.018,.055,pix);
        float value=v+.30*(reach-.62)-.34*pool-.34*near_mark*gap;
        col=ss_ramp(deep,body,lightc,shoot,value,soft);
        // One lid lies over a whole card, not over each fan. Its rim follows
        // the needles. From a distance the lids join along the shelf of a bough.
        float lid=.26*card.y+.24*(reach-.6)+.34*(COLOR.r-.45)+.16*mass.y+.05*wash-.05*near_mark*gap;
        float shelf=.33+.32*(mass.y-.25)+.40*(COLOR.r-.45)+.10*(card.y-1.)+.06*wash;
        lid=mix(lid,shelf,.78*smoothstep(12.,42.,d));
        cover=smoothstep(.290,.345,lid)*(1.-.45*pool*near_mark);
        col=mix(col,cap*(1.-.13*near_mark*gap),cover);
        if(twig>mask){
            col=vec3(.295,.170,.165);
            cover=0.;
            mask=twig;
        }
    }else if(species==0){
        float plate=1.-step(.21,COLOR.a);
        float wheel=plate*(.42*ss_wheels(pad,pad_px)-.13);
        col=ss_ramp(deep,body,lightc,shoot,v-.10+.20*(1.-plate)*COLOR.b+wheel,soft);
        cover=plate*smoothstep(.100,.122,COLOR.a+.010*wash);
        col=mix(col,cap,cover);
    }else{
        vec4 leaf=texture(sprays,UV,.04);
        float luma=dot(leaf.rgb,vec3(.31,.56,.13));
        mask=(leaf.a-.36)*.05;
        pix=.004;
        if(species==3){deep=vec3(.560,.430,.310);body=vec3(.805,.665,.460);lightc=vec3(.945,.845,.650);shoot=vec3(1.,.950,.840);}
        if(species==6 && leaf.r>leaf.g*1.28 && forsythia<.46){deep=vec3(.480,.040,.100);body=vec3(.860,.110,.110);lightc=vec3(.965,.270,.190);shoot=vec3(1.,.520,.400);}
        float value=.46+.7*(luma-.45)+.18*dot(world_n,sun)+.10*wash;
        col=ss_ramp(deep,body,lightc,shoot,value,.05);
        cover=band(.76*local_p.y+.06*wash,species==3?.85:.33,.10)*(species==6 && leaf.r>leaf.g*1.28 ?.2:1.);
        col=mix(col,cap,cover);
    }
    ALPHA=smoothstep(-pix,pix,mask);
    ALPHA_SCISSOR_THRESHOLD=.46;

    vec4 veil=ss_veil(world_p,d);
    vec3 lit=mix(col,veil.rgb,veil.a);
    vec3 shade=mix(ss_shade(col,cover),veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
#endif
}
#ifndef SS_BACK
void light(){
    DIFFUSE_LIGHT+=direct*.195*band(ATTENUATION,.48,.27);
}
#endif
