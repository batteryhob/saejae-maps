shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform bool spring=false;
uniform bool autumn=false;
uniform bool winter=false;
#include "res://art/d/forest/silhouette.gdshaderinc"
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    // Only surveyed tree instances pack a terrain fit. Green stores
    // radius. Ignore the thick trunk, then taper the bend into the foot.
    if(INSTANCE_CUSTOM.b>.5 && VERTEX.y<.43 && COLOR.g<.86){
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
    bool broad=COLOR.r<.31;
    bool muscle=!broad && COLOR.r<.72;
    float grain=dab(world_p.xy*vec2(.15,.117)+world_p.z*.085);
    float rough=dab(g*vec2(4.,.29)+.009*grain);
    float ribs=(COLOR.b-.50)*2.12;
    float age=smoothstep(.094,.66,COLOR.g);
    float lift=dab(g*vec2(1.,.112));
    float vein=dab(g*vec2(2.,.204)+vec2(.032*lift,.014*ribs));
    float rake=.116*lift+.072*vein+.151*ribs+.194*grain;
    float key=dot(n,sun)+rake+.136*age;
    vec3 dark=ink(43,40,58);
    vec3 halfink=broad?ink(96,83,79):(muscle?ink(92,75,64):ink(88,60,46));
    vec3 side=broad?ink(157,146,127):(muscle?ink(142,120,99):ink(143,84,53));
    vec3 ridge=broad?ink(198,180,147):(muscle?ink(189,161,122):ink(208,141,71));
    vec3 pale=ink(235,211,162);
    vec3 paint=mix(dark,halfink,band(key,-.266,.057));
    paint=mix(paint,side,band(key,.39,.056));
    paint=mix(paint,ridge,band(key,.806,.051));
    if(broad){
        // Scaled grey chips with a light edge on old elm-family stems.
        float plates=dab(g*vec2(1.7,.71)+.011*vein);
        float mask=.56*plates+.39*lift+.19*rough+.13*grain;
        paint=mix(paint,paint*.48+pale*.52,age*band(mask,.188,.041));
        paint=mix(paint,halfink,age*.59*band(-mask,.183,.027));
        paint+=age*.082*band(mask,.121,.016)*(1.-band(mask,.174,.017));
    }else{
        float strand=sin((g.x+.009*lift)*43.9823+g.y*1.98+.144*grain);
        float furrow=band(-strand-.532*grain-.47*rough-.143*vein,.86,.072);
        float gleam=band(.64*strand+.55*vein+.46*rough+.87*ribs,.581,.049);
        paint=mix(paint,dark,(muscle?.29:.56)*age*furrow);
        paint=mix(paint,pale,(muscle?.39:.257)*age*gleam);
    }
    float moss=(1.-smoothstep(.0,1.35,local_p.y+.19*grain+.24*lift))
                *band(.6*n.z+.5*n.x+.54*vein+.24*rough,-.17,.09);
    paint=mix(paint,mix(ink(36,74,63),ink(139,151,72),band(key,.08,.063)),moss*.712);
    paint+=.028*vein+.018*rough;
    float turn=abs(dot(VIEW,normalize(NORMAL)));
    paint=mix(paint,dark,(1.-smoothstep(.09,.31,turn))*.43);
    if(winter){
        float drift=band(n.y+.18*grain+.114*lift+.069*ribs,.418,.078);
        drift=max(drift,1.-smoothstep(.06,.274,local_p.y+.092*grain));
        vec3 snow=lay(ink(103,141,196),ink(195,218,248),ink(252,252,251),.329+.43*key+.12*grain);
        paint=mix(paint*vec3(.74,.831,.944)+ink(8,18,33),snow,drift);
    }
    float dist=length(VERTEX);
    float air=.115*smoothstep(16.,62.,dist)+.24*smoothstep(61.,158.,dist)+.44*smoothstep(148.,357.,dist);
    vec3 mist=mix(ink(55,114,165),ink(99,165,222),smoothstep(27.,105.,dist));
    if(winter)mist=mix(ink(116,159,211),ink(187,218,248),smoothstep(42.,201.,dist));
    if(look_bark>0)paint=bark_marks(paint,UV,MODEL_MATRIX[3].xyz,dot(n,sun),grain,length(VERTEX));
    vec3 shade=paint*vec3(.694,.771,.944)+ink(5,9,16);
    ALBEDO=vec3(1.);
    EMISSION=mix(shade,mist,air);
    direct=max(paint-shade,vec3(0.))*(1.-air);
    EMISSION=air_wash(EMISSION,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
void light(){
    DIFFUSE_LIGHT+=direct*.211*band(ATTENUATION,.48,.28);
}
