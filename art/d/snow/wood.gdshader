shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D bark:source_color,filter_linear_mipmap_anisotropic;
#include "res://art/d/forest/silhouette.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/sansu_bark.gdshaderinc"
varying float press;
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
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    vec3 n=normalize(world_n);
    float d=length(VERTEX);
    float grain=dab(world_p.xy*vec2(.15,.117)+world_p.z*.085);
    float vein=dab(UV*vec2(2.,.204)+.014*grain);
    float lobe=(COLOR.b-.52)*3.2;
    float age=smoothstep(.15,.82,COLOR.g);
    float key=dot(n,SS_SUN);
    int kind=COLOR.r>.60?0:(COLOR.r>.31?1:2);
    vec3 wood=ss_bark(UV,age,lobe,key,local_p.y,d,.7*grain+.4*vein,kind);
    // Snow is the sheet left bare on every upper side and at the foot.
    float foot=1.-smoothstep(.046,.239,local_p.y+.075*grain);
    float gather=smoothstep(.36,.50,n.y+.16*grain+.13*lobe+.08*vein);
    float cover=max(foot,gather);
    vec3 cap=mix(vec3(.640,.820,.980),SS_SNOW,smoothstep(-.15,.45,key+.12*grain));
    wood=mix(wood,cap,cover);
    vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-world_p);
    float nib=clamp(.62+.42*vein+.20*grain,0.,1.);
    float line=ss_contour(n,eye,mix(1.3,2.1,age),nib)*(1.-smoothstep(38.,96.,d));
    wood=mix(wood,vec3(.110,.115,.195),.80*line);
    press=vein;

    vec4 veil=ss_veil(world_p,d);
    vec3 lit=mix(wood,veil.rgb,veil.a);
    vec3 shade=mix(ss_shade(wood,cover),veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
}
void light(){
    float open=ATTENUATION+.2*press*(1.-abs(2.*ATTENUATION-1.));
    DIFFUSE_LIGHT+=direct*.195*band(open,.50,.23);
}
