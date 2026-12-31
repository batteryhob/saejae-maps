// 너럭다리. Project the brush onto the bridge axis in metres, including its
// two sloping landings. The shell still follows the original collision faces.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform vec4 span; // start.xz, end.xz
uniform float width;
uniform bool slab_joints = true;
#include "res://art/shared/season/sansu_land.gdshaderinc"

varying vec3 world_p;
varying vec3 world_n;
varying vec2 deck;
varying vec3 direct;

void vertex(){
    world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    vec2 axis=normalize(span.zw-span.xy);
    vec2 delta=world_p.xz-span.xy;
    deck=vec2(dot(delta,vec2(-axis.y,axis.x)),dot(delta,axis));
}

void fragment(){
    float d=length(VERTEX);
    vec3 n=normalize(world_n);
    float key=dot(n,SS_SUN);
    float top=smoothstep(.55,.82,n.y);
    float cold=ss_frost(world_p);
    float edge=abs(deck.x)*2./width;
    float run=length(span.zw-span.xy);
    float end_dist=min(deck.y,run-deck.y);
    float wash=ss_wash(deck,dFdx(deck),dFdy(deck),d,2.4);
    float mark=ss_stroke(deck,dFdx(deck),dFdy(deck),d,1.8);
    float rim=smoothstep(.53,1.03,edge+.14*wash+.08*mark);
    float foot=1.-smoothstep(-.4,1.1,end_dist+.56*wash+.24*mark);

    // Flat granite flags, return strokes across the grain. The crevices
    // wrap onto the underside. Filter the line at a grazing angle.
    float slab=run/max(1.,round(run/1.82));
    float course=deck.y/slab;
    float drift=(texture(paper,deck*.063).r-.57)*.21;
    float gap=abs(fract(course+drift+.085*sin(2.2*course)+.5)-.5);
    float aa=max(.005,.5*fwidth(course));
    float join=(1.-smoothstep(.012-aa,.024+aa,gap))*(1.-smoothstep(.03,.24,aa));
    float v=.55+.19*key+.11*wash+.11*mark+.075*top-.10*rim;
    vec3 granite=ss_rock(mix(v,ss_tone(v),.52));
    float moss=max(rim,foot)*smoothstep(.06,.61,.8*wash-.56*mark)*top;
    granite=mix(granite,ss_lawn(v,0.,.21,cold),.77*moss);
    // Feet leave a bare central way even in the coldest valley.
    float snow=top*cold*smoothstep(.77,1.18,.56*cold+.6*rim+.45*foot+.48*wash+.22*mark);
    vec3 lit=mix(granite,ss_snowfield(v),snow);
    if(slab_joints){
        lit=ss_hold(lit,.72*join*(1.-snow)*(1.-foot));
    }else{
        // 홍예의 박석 틈으로 거친 밑돌이 하얗게 비치지 않게 흙으로 메운다.
        float bed=smoothstep(-.32,.08,end_dist)*(1.-smoothstep(.97,1.10,edge));
        lit=mix(lit,ss_earth(.19+.10*wash,cold)*vec3(.75,.78,.85),bed);
    }
    vec3 shade=ss_shade(lit,snow);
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
