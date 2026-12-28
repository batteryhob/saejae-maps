shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D bark:source_color,filter_linear_mipmap_anisotropic;
#include "res://art/d/forest/silhouette.gdshaderinc"
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    // Only surveyed tree instances pack a terrain fit. Green stores
    // radius. Ignore the thick trunk, then taper the bend into the foot.
    if(INSTANCE_CUSTOM.b>.5 && VERTEX.y<.43 && COLOR.g<.78){
        VERTEX.xz*=1.-INSTANCE_CUSTOM.r*(1.-smoothstep(.15,.43,VERTEX.y));
        VERTEX.y-=INSTANCE_CUSTOM.g*(1.-smoothstep(-.19,.175,VERTEX.y));
    }
    local_p=VERTEX;
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
#include "res://art/d/view/clear.gdshaderinc"
const int look_bark = 2;
#include "res://art/shared/season/bark.gdshaderinc"
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    vec3 n=normalize(world_n);
    vec2 g=UV;
    float lift=dab(g*vec2(1.,.112));
    float lobe=(COLOR.b-.52)*3.2;
    float age=smoothstep(.15,.82,COLOR.g);
    float flake=texture(bark,g*vec2(1.,.61),.65).r;
    float vein=dab(g*vec2(2.,.204)+vec2(.036*lift,.014*lobe));
    float grain=dab(world_p.xy*vec2(.15,.117)+world_p.z*.085);
    float dry=dab(g*vec2(4.,.23)+.011*vein);
    float rake=.128*lift+.077*vein+.157*lobe+.21*grain+.091*(flake-.5);
    float key=dot(n,sun)+rake+.136*age;
    float warm=smoothstep(.42,.79,COLOR.r);
    float high=smoothstep(.23,3.8,local_p.y);
    // Warm old pine plate, muted plum in the lower forks, light ochre in
    // broken dry lines following arc length rather than world position.
    vec3 dark=ink(44,40,57);
    vec3 mid=mix(ink(84,58,56),ink(109,64,43),warm);
    vec3 warmface=mix(ink(143,84,55),ink(172,98,51),warm);
    vec3 ridge=mix(ink(194,130,68),ink(221,153,76),warm);
    vec3 chip=ink(246,192,109);
    vec3 wood=mix(dark,mid,band(key,-.201,.053));
    wood=mix(wood,warmface,band(key,.41,.054));
    wood=mix(wood,ridge,band(key,.83,.056));
    wood=mix(wood,chip,band(key+.12*lift,1.08,.046));
    float plates=band(.33*vein+.39*lift+.148*lobe+.09*dry,.17,.036);
    float line=band(-.43*vein-.23*lift-.13*dry,.224,.017);
    wood=mix(wood,wood*.66+chip*.34,plates*age);
    wood=mix(wood,ink(28,30,45),.42*line*age);
    // Split broken marks follow the strand-wise UV, including the turns.
    float strand=sin((g.x+.006*grain+.008*vein)*43.9823+g.y*1.98+.144*lift);
    float strand2=sin((g.x-.004*dry+.009*lift)*94.2478-g.y*3.82);
    float fissure=band(-strand-.532*grain-.47*dry-.143*vein,.86,.072);
    float rim=band(.64*strand+.55*vein+.46*dry+.34*strand2,.59,.056);
    float streak=band(.794*strand2-.44*vein+.36*grain,.87,.062);
    wood=mix(wood,ink(30,26,47),.5*age*fissure);
    wood=mix(wood,chip,.36*rim*age*(.63+.37*warm));
    wood=mix(wood,warmface,.2*streak*age);
    
    float foot=1.-smoothstep(.046,.239,local_p.y+.075*grain);
    float gather=smoothstep(.39,.536,n.y+.16*grain+.082*lift+.14*lobe+.062*vein);
    vec3 snow=lay(ink(103,141,196),ink(195,218,248),ink(252,252,251),.329+.43*key+.12*grain);
    wood=mix(wood*vec3(.76,.819,.97)+ink(7,15,24),snow,max(foot,gather));
    wood*=.915+.085*high;
    wood+=.032*vein+.018*dry+.027*(flake-.5);
    // Faint ink along the outer turn without a black silhouette pass.
    float turn=abs(dot(VIEW,normalize(NORMAL)));
    wood=mix(wood,dark,(1.-smoothstep(.09,.31,turn))*.49);
    if(look_bark>0)wood=bark_marks(wood,UV,MODEL_MATRIX[3].xyz,dot(n,sun),grain,length(VERTEX));
    vec3 shade=wood*vec3(.69,.745,.94)+ink(5,11,16);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=max(wood-EMISSION,vec3(0.));
    EMISSION=air_wash(EMISSION,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
void light(){
    DIFFUSE_LIGHT+=direct*.215*band(ATTENUATION,.48,.22);
}
