shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D sprays : source_color, filter_linear_mipmap,repeat_disable;
uniform int species = 0;
uniform float wind = 1.;
uniform float light_wrap = .28;
varying float forsythia;
const int look_crown = 2;
#include "res://art/shared/season/crown.gdshaderinc"
#include "res://art/d/forest/crown.gdshaderinc"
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
    float phase=TIME*1.52+world_p.x*.78+world_p.z*.41;
    float wave=sin(phase+.54*sin(TIME*1.84+world_p.z*.55))+.46*sin(phase*1.9-world_p.y*1.8);
    float rise=(species==3 || species>=6)? clamp(VERTEX.y,0.,1.9)*.053 : (.032+.007*VERTEX.y)*COLOR.b;
    VERTEX.xz+=wind*.44*rise*vec2(wave, .35*sin(phase+.33));
}
#include "res://art/d/view/clear.gdshaderinc"
const int look_edge = 2;
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    vec4 leaf=texture(sprays,UV,.04);
    vec2 footprint=fwidth(UV)*vec2(textureSize(sprays,0));
    float mip=clamp(log2(max(1.,max(footprint.x,footprint.y))),0.,5.);

    if(species!=3 && species<6){
        ALPHA=COLOR.a<.5 ? 1. : leaf.a;
        float edge=(species==0 ? .29 : .44);
        ALPHA_SCISSOR_THRESHOLD=mix(edge,.19,smoothstep(10.,40.,length(VERTEX)));
        if(look_edge>0){
            float target=species==0?.29+.022*mip:.44+.01*min(mip,4.);
            float strength=look_edge==1?1.:.48;
            ALPHA_SCISSOR_THRESHOLD=mix(ALPHA_SCISSOR_THRESHOLD,target,strength);
        }
        ALBEDO=vec3(1.);
        vec3 dusk;
        vec3 solar;
        crown_ink(leaf.rgb,COLOR,length(VERTEX),true,normalize(CAMERA_POSITION_WORLD-world_p),dusk,solar);
        EMISSION=dusk;
        direct=solar;
    }else{
        // Retain the established herb and shrub palette for species 3, 6, 7.
        ALPHA=leaf.a;
        ALPHA_SCISSOR_THRESHOLD=mix(.318,.186,smoothstep(8.,34.,length(VERTEX)));
        vec2 q=world_p.xy+world_p.z*vec2(.43,.58);
        float layin=dab(q*.108);
        float dry=dab(q*.548+vec2(.13,.41));
        float brush=layin*.123+dry*.058;
        float key=dot(sun,world_n);
        vec3 block=local_p*vec3(1.61,2.4,1.5);
        float clump=.084*sin(block.y+.8*sin(block.x)+.43*block.z)+.065*cos(block.y*.7+block.z*.42);
        float speck=dot(leaf.rgb,vec3(.37,.45,.18))-.55;
        float volume=dot(sun,normalize(vec3(local_p.x,local_p.y-4.9,local_p.z)));
        float level=.456+volume*.239+(key-.4)*light_wrap*.6+brush+clump+speck*.22;
        // Group the white crests in world space so the fall follows whole
        // sprays and their facets. Use the existing alpha, including needle gaps.
        float snowline = .47*world_n.y + .265*volume + .12*key + brush*1.63
            + clump*1.46 + .44*speck;
        float frost = .434 + .316*key + volume*.29 + brush + .092*dry;
        vec3 snow = lay(ink(125,162,210),ink(204,225,247),ink(255,251,244),frost);
        snow = mix(snow,mix(ink(117,151,191),ink(255,254,250),clamp(frost,0.,1.)),.116);
        float drift = band(snowline,.368,.062);
        vec3 under = lay(ink(19,46,74),ink(23,78,94),ink(47,118,123),level);
        if(species==3){
            under=lay(ink(104,83,89),ink(168,144,121),ink(219,201,173),level);
            drift=band(.71*local_p.y+brush,.85,.11);
        }else{
            under=lay(ink(43,72,97),ink(70,107,129),ink(113,153,167),level);
            drift=band(.81*local_p.y+dry*.195+speck*.35,.312,.097);
            if(species==6 && leaf.r>leaf.g*1.28 && forsythia<.46){
                under=lay(ink(107,22,44),ink(185,31,45),ink(245,73,67),level);
                drift*=.22;
            }
        }
        vec3 col=mix(under,snow,drift)+.033*speck+.023*dry+.025*layin;
        ALBEDO=vec3(1.);
        EMISSION=col*vec3(.63,.739,.898)+ink(3,7,15);
        direct=max(col-EMISSION,vec3(0.));
    }
    EMISSION=air_wash(EMISSION,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
void light(){
    DIFFUSE_LIGHT+=direct*.285*band(ATTENUATION,.48,.29);
}
