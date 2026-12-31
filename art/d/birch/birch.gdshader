shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool autumn=false;
uniform bool winter=false;
uniform bool spring=false;
uniform float wind=1.;
varying vec3 direct;
varying vec3 p;
varying vec3 n;
varying vec3 q;

const int look_crown = 2;
#include "res://art/shared/season/crown.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/sansu_crown.gdshaderinc"
#include "res://art/d/forest/silhouette.gdshaderinc"
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    q=VERTEX;
    p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    sc_volume=sc_envelope(VERTEX,MODEL_NORMAL_MATRIX,MODEL_MATRIX[3].xz,false);
    float sway=wind*(.022+.004*q.y)*(.74+.26*sin(UV.y*15.));
    VERTEX.xz+=sway*sw_turn(MODEL_MATRIX,sw_bough(p.xz,MODEL_MATRIX[3].xz,q.y,TIME));
}

#include "res://art/d/view/clear.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    if(winter)discard;
    // The mesh card shares its UV region with the broadleaf generator.
    // Birch takes the rice dot, small and light, over a thin wash.
    vec2 card=vec2((UV.x*1254.-303.)/312.,(1246.-UV.y*1254.)/308.);
    vec2 uv_px=fwidth(UV);
    float pix=max(uv_px.x*4.02,uv_px.y*4.07);
    float d=length(VERTEX);
    float mask;
    float tone;
    float heart;
    float twig;
    ss_dabs(card,pix,4.1,COLOR.g,4,mask,tone,heart,twig);
    ALPHA=smoothstep(-pix,pix,max(mask,twig));
    ALPHA_SCISSOR_THRESHOLD=.46;

    float fibre=clamp((texture(paper,vec2(p.x+.49*p.z,p.y+.13*p.x)*vec2(.16,.29)).r-.57)*3.1,-1.,1.);
    float v=ss_crown_light(normalize(sc_volume.xyz+vec3(.0001)),COLOR,fibre)+.06*sc_volume.w;
    v+=.05+tone*(1.-.65*smoothstep(.03,.12,pix));
    vec3 deep=vec3(.100,.430,.310);
    vec3 body=vec3(.340,.705,.310);
    vec3 lightc=vec3(.690,.875,.310);
    vec3 shoot=vec3(.930,.965,.460);
    if(autumn){
        deep=vec3(.560,.330,.070);
        body=vec3(.900,.590,.100);
        lightc=vec3(.995,.790,.220);
        shoot=vec3(1.,.920,.480);
    }
    vec3 col=ss_ramp(deep,body,lightc,shoot,v,.03+.05*smoothstep(12.,60.,d));
    if(twig>mask)col=vec3(.290,.225,.260);

    vec4 veil=ss_veil(p,d);
    vec3 lit=mix(col,veil.rgb,veil.a);
    vec3 shade=mix(ss_shade(col,0.),veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
}
void light(){
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.28,.76,ATTENUATION);
}
