shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform sampler2D bristle : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 half_span;
#include "res://art/shared/season/sansu_land.gdshaderinc"

varying vec3 world_p;
varying vec3 world_n;
varying vec3 direct;
varying vec3 stone;

void vertex(){
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    stone=VERTEX;
}

void fragment(){
    vec3 n=normalize(world_n);
    float d=length(VERTEX);
    float cold=ss_frost(world_p);
    float key=dot(n,SS_SUN);
    float face=smoothstep(.35,.76,n.y);
    float coping=COLOR.b;
    float seam=COLOR.g;
    float tone=COLOR.r-.5;
    float near_gain=1.-smoothstep(12.,35.,d);
    vec2 p=stone.zx+vec2(.31,-.23)*stone.y;
    vec2 dx=dFdx(p),dy=dFdy(p);
    float stain=ss_wash(p,dx,dy,d,2.4);
    float dry=ss_stroke(p,dx,dy,d,1.4);
    vec2 flow=vec2(stone.x+.37*stone.z,stone.y+.83*stone.z);
    vec3 dab=texture(bristle,flow*vec2(.43,.64)+tone,.48).rgb*2.-1.;
    float brush=.78*dab.b+.58*dab.r+.18*dab.g+.23*dry;
    float v=.465+.172*key+.15*tone+.08*stain+.071*brush;
    vec3 rock=ss_rock(mix(v,ss_tone(v),.49));
    rock+=vec3(.11,.092,.063)*smoothstep(.17,.8,brush)*near_gain;
    rock-=vec3(.11,.091,.068)*smoothstep(.19,.78,-brush)*near_gain;

    // Worn earth gathers between flags and thins on their polished high spots.
    float station=half_span.x-abs(stone.x);
    float edge=abs(stone.z)/half_span.y;
    float trail=1.-smoothstep(.18,.84,abs(stone.z/half_span.y+.13*stain));
    float ramp=1.-smoothstep(-.1,1.55,station+.36*stain);
    float deposit=.436*trail+.28*ramp+.58*seam-.36*coping-.32*tone+.48*stain+.29*dry-.16*brush;
    float soil=face*smoothstep(.14,.66,deposit);
    float ochre=.32+.19*key+.17*stain+.14*dry+.12*brush-.145*seam;
    vec3 lit=mix(rock,ss_earth(ochre,cold),.78*soil);
    float moss=smoothstep(.72,1.04,edge)*smoothstep(.04,.65,.76*stain-.57*dry)*face;
    lit=mix(lit,ss_lawn(v,0.,.28,cold),.58*moss);
    float snow=cold*face*smoothstep(.75,1.24,.47*cold+.39*edge+.23*ramp+.47*stain+.16*dry-.23*soil);
    lit=mix(lit,ss_snowfield(v),snow);
    float joint=seam*(.35+.23*coping)*(.42+.58*near_gain);
    // A broken wash on the dressed lip. Keep the middle of the stone light.
    float crease=smoothstep(.72,.99,seam-.14*brush);
    joint+=crease*(.17+.12*coping)*near_gain;
    lit=ss_hold(lit,min(.84,joint)*(1.-.7*snow));
    // Where the coping overlaps the wall there is no depth break. Follow the
    // outer arris on the stone itself. Measure a brush width at 720p.
    float slope=max(length(vec2(dFdx(COLOR.a),dFdy(COLOR.a))),.0001);
    float pixels=(1.-COLOR.a)/slope;
    float hand=clamp(.70+.42*brush+.28*stain,.20,1.);
    float radius=(.36+.72*hand)*VIEWPORT_SIZE.y/720.;
    float edge_ink=1.-smoothstep(radius-.6,radius+.6,pixels);
    float lip=coping*smoothstep(.04,.17,abs(stone.z)-half_span.y);
    float taper=(1.-smoothstep(8.,30.,d))*(1.-smoothstep(.6,1.8,slope));
    lit=ss_hold(lit,lip*edge_ink*taper*(.36+.48*hand));
    vec3 shade=mix(ss_shade(lit,snow),lit,.16);
    vec4 veil=ss_veil(world_p,d);
    lit=mix(lit,veil.rgb,veil.a);
    shade=mix(shade,veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    direct=ss_direct(lit,shade);
}

void light(){
    DIFFUSE_LIGHT+=direct*.195*smoothstep(.28,.78,ATTENUATION);
}
