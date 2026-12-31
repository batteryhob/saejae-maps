shader_type spatial;
// SS_BACK: ink.gd가 거는 먹 사본. 가까운 돌은 화면 크기도 본다. 자갈은 두르지 않는다.
#ifdef SS_BACK
render_mode cull_disabled, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
varying float load;
#else
render_mode specular_disabled, ambient_light_disabled, fog_disabled;
#endif

// One atlas-free material for every stone family, under the cliff's own brush.
// UV.x = slab / stream / shard, UV.y = profile number.
// UV2.x = contact height relative to top. UV2.y < -.999 packs a later family
// (floor) and a personal fleck (fraction). Coordinates stay with the stone.
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool winter = false;
uniform bool autumn = false;
varying vec3 wp;
varying vec3 wn;
varying vec3 local_point;
varying vec3 sunlight;
varying float phase;
varying float press;

float stain(vec2 at_) {return clamp((texture(paper,at_).r-.57)*3.9,-1.,1.);}
#include "res://art/shared/season/sansu.gdshaderinc"

void vertex(){
    wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    local_point=VERTEX;
    phase=fract(dot(MODEL_MATRIX[3].xz, vec2(.187,.317))+.218*UV.y);
#ifdef SS_BACK
    // Every stone mesh is one metre wide, so its scale is its size. Family 2 is gravel.
    vec3 seen=(VIEW_MATRIX*vec4(wp,1.)).xyz;
    float metres=length(seen);
    float wide=length(MODEL_MATRIX[0].xyz);
    float broad=smoothstep(.85,1.25,wide);
    float close_stone=smoothstep(.30,.66,wide)*smoothstep(14.,42.,ss_span(wide,metres,PROJECTION_MATRIX));
    float big=mix(max(broad,close_stone),broad,smoothstep(10.,28.,metres));
    if(UV2.y<-1.999 && UV2.y>-3.)big=0.;
    load=ss_limb(metres,.22*ss_span(wide,metres,PROJECTION_MATRIX))*big;
    POSITION=ss_swell(PROJECTION_MATRIX*vec4(seen,1.),mat3(VIEW_MATRIX)*wn,1.6*load+1.,PROJECTION_MATRIX,VIEWPORT_SIZE);
    if(PROJECTION_MATRIX[3][3]!=0.)POSITION=vec4(2.,2.,2.,1.);
#endif
}
#include "res://art/d/view/clear.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
#ifdef SS_BACK
    float metres=length(VERTEX);
    if(load<=.01)discard;
    float close_stone=1.-smoothstep(10.,28.,metres);
    float gap=mix(.12+.02*metres,.034+.010*metres,close_stone);
    float ink=ss_meok(SCREEN_UV,VIEWPORT_SIZE,-VERTEX.z,load*max(.62*close_stone,ss_touch(wp,metres)),gap,1.6,0.,PROJECTION_MATRIX);
    if(ink<.03)discard;
    ALBEDO=ss_sumi(metres);
    ALPHA=ink*ss_load(metres)*ss_near_gain(SS_ROCK_INK,metres);
#else
    vec3 p=local_point;
    vec3 n=normalize(wn);
    vec3 ax=dFdx(wp);
    vec3 ay=dFdy(wp);
    float d=length(VERTEX);
    vec3 face=cross(ax,ay);
    face*=sign(dot(face,n))/max(length(face),.0000001);
    float roundness=1.-step(.32,abs(UV.x-1.));
    float shard=step(1.5,UV.x);
    float split=mix(.66+.17*shard,.185,roundness);
    vec3 plane=normalize(mix(n,face,split*(1.-smoothstep(17.,62.,d))));
    float key=dot(plane,SS_SUN);
    float foot=smoothstep(-.068,.43,UV2.x);
    float wide=stain(vec2(p.x+.36*p.z-.13*p.y,p.z+.59*p.y)*.411+vec2(phase,.37*phase));

    // Axe-cut strokes fall down the flanks. The upper faces stay paper.
    float jun=ss_jun(wp+vec3(7.21,2.053,4.87)*phase,ax,ay,n,d,.62);
    float top=smoothstep(.52,.84,plane.y+.09*wide);
    float mark=smoothstep(.12,.52,-jun)*(1.-top)*(1.-.45*roundness);
    float v=.65+.34*(key-.25)+.11*wide+.05*(phase-.5);
    v=mix(v,.97,.80*top*smoothstep(-.20,.40,key));
    v-=.33*mark+.30*(1.-foot);
    v=mix(v,ss_tone(v),.62);
    vec3 rock=ss_rock(v);
    if(UV2.y<-.999){
        // Every pebble keeps a slight colour of its own.
        float family=floor(-UV2.y);
        float fleck=fract(-UV2.y)/.875;
        float own=family>1.5&&family<2.5?1.:.35;
        rock*=mix(vec3(1.),mix(vec3(.90,.98,1.03),vec3(1.06,.97,.87),fleck),own);
    }
    if(autumn)rock*=vec3(1.05,.99,.92);
    rock*=mix(vec3(1.),vec3(.46,.735,.83),roundness*(1.-smoothstep(.06,.32,UV2.x+.116*wide)));

    // One broken joint continues across the top and the sides of each outcrop.
    float fold=p.x+.27*p.z-.225*p.y+.083*abs(p.z+.23)+.09*(phase-.5)+.045*wide;
    float thick=clamp(.8*fwidth(fold),.0015,.024);
    float crack=1.-smoothstep(.004,.005+1.6*thick,abs(fold));
    crack*=(1.-smoothstep(.007,.023,thick))*(1.-.84*roundness)*smoothstep(-.28,.20,wide+.6*jun+.12);
    rock=mix(rock,SS_INK,.72*crack);

    // A thin moss wash on the shoulder, then dots where it meets the drop.
    float shoulder=.60*n.y+.40*plane.y+.24*wide;
    float moss=smoothstep(.72,.98,shoulder-.10*shard+.10*(phase-.5))*(1.-.6*roundness);
    vec3 green=mix(vec3(.120,.450,.240),vec3(.590,.820,.240),smoothstep(.35,.85,.5+.5*key+.2*wide));
    if(autumn)green=mix(vec3(.400,.440,.150),vec3(.850,.730,.220),smoothstep(.35,.85,.5+.5*key+.2*wide));
    vec3 surface=mix(rock,green,.56*moss);
    float dots=ss_dots(wp.xz+.7*wp.y*vec2(1.,-.6),d,.30)*smoothstep(.34,.60,shoulder)*(1.-smoothstep(.90,1.12,shoulder));
    dots*=(1.-.7*roundness)*(1.-smoothstep(40.,90.,d));
    surface=mix(surface,vec3(.060,.255,.195),.74*dots);

    float cover=0.;
    if(winter){
        cover=smoothstep(.30,.48,.60*n.y+.40*plane.y+.20*wide);
        vec3 cap=mix(vec3(.625,.810,.980),SS_SNOW,smoothstep(.10,.62,key+.12*wide));
        surface=mix(rock,cap,cover);
    }

    vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-wp);
    float line=ss_contour(n,eye,mix(1.8,1.2,roundness),ss_press(wide,key));
    surface=ss_hold(surface,.80*line*ss_carry(d)*ss_near_gain(SS_ROCK_INK,d));
    press=wide;

    vec4 veil=ss_veil(wp,d);
    vec3 lit=mix(surface,veil.rgb,veil.a);
    vec3 shade=mix(ss_shade(surface,cover),veil.rgb,veil.a);
    ALBEDO=vec3(1.);
    EMISSION=shade;
    sunlight=ss_direct(lit,shade);
#endif
}
#ifndef SS_BACK
void light(){
    float open=ATTENUATION+.2*press*(1.-abs(2.*ATTENUATION-1.));
    DIFFUSE_LIGHT+=sunlight*.195*smoothstep(.31,.77,open);
}
#endif
