shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

// One atlas-free material for all three families.
// UV.x = slab / stream / shard, UV.y = profile number.
// UV2.x = contact height relative to top. Coordinates stay attached to the stone.
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool winter = false;
uniform bool autumn = false;
varying vec3 wp;
varying vec3 wn;
varying vec3 local_point;
varying vec3 sunlight;
varying float phase;

float wash(vec2 uv) {return clamp((texture(paper,uv).r-.57)*3.9,-1.,1.);}
vec3 swatch(vec3 a,vec3 b,vec3 c,float t){
    vec3 cut=mix(mix(a,b,smoothstep(.304,.398,t)),c,smoothstep(.672,.748,t));
    return mix(cut,mix(a,c,clamp(t,0.,1.)),.205)/255.;
}

void vertex(){
    wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    local_point=VERTEX;
    phase=fract(dot(MODEL_MATRIX[3].xz, vec2(.187,.317))+.218*UV.y);
}
#include "res://art/d/view/clear.gdshaderinc"
const int look_stone = 2;
#include "res://art/shared/season/stone.gdshaderinc"
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    vec3 p=local_point;
    vec3 n=normalize(wn);
    float d=length(VERTEX);
    vec3 face=cross(dFdx(wp),dFdy(wp));
    face*=sign(dot(face,n))/max(length(face),.0000001);
    float roundness=1.-step(.32,abs(UV.x-1.));
    float shard=step(1.5,UV.x);
    float split=mix(.62+.17*shard,.185,roundness);
    vec3 plane=normalize(mix(n,face,split*(1.-smoothstep(17.,62.,d))));
    float key=dot(plane,vec3(-.386,.734,.559));
    float foot=smoothstep(-.068,.43,UV2.x);
    // Orthogonal slashes of mineral pigment. The local grain changes direction
    // slightly with each specimen. No repeated cracks in screen space.
    vec2 g=vec2(p.x+.36*p.z-.13*p.y,p.z+.59*p.y)+vec2(phase,.37*phase);
    vec2 r=vec2(p.x-.64*p.z+.23*p.y,p.y+.13*p.z)+vec2(.73*phase,phase);
    float wide=wash(g*.411);
    float vertical=wash(r*vec2(1.45,.235)+.013*wide);
    float brush=wash(g*vec2(2.42,.88)+.013*vertical);
    float broken=wash(r*vec2(5.77,1.81)+.004*brush);
    float pull=.159*wide+.094*vertical+.061*brush+.027*broken;
    float field=.408+.427*key+.072*phase+pull-.163*(1.-foot);
    // Two rock temperatures and a pale quartz accent. Reserve sharp highlights
    // for the sharp upper terraces. River cobbles have a wet dark lower band.
    vec3 rock=swatch(vec3(43,70,102),vec3(100,126,150),vec3(183,195,193),field);
    float warm=smoothstep(.52,.75,.19+.42*key+.16*phase+.41*wide+.2*vertical);
    rock=mix(rock,swatch(vec3(68,71,91),vec3(143,126,123),vec3(227,195,144),field),
        warm*(autumn?.86:.33));
    float quartz=smoothstep(.559,.689,vertical+.153*brush+.35*broken);
    rock+=vec3(.143,.132,.096)*quartz*(.48+.52*foot);
    rock+=.037*vertical+.034*brush+.021*broken;
    rock*=mix(vec3(1.),vec3(.58,.78,.85),roundness*(1.-smoothstep(.06,.32,UV2.x+.116*wide)));
    // A broken joint continues across the top and the sides of each outcrop.
    float fold=p.x+.27*p.z-.225*p.y+.083*abs(p.z+.23)+.09*(phase-.5);
    float line=fold+.045*wide+.019*vertical+.008*brush;
    float width=clamp(.65*fwidth(line),.001,.024);
    float crack=1.-smoothstep(.003,.004+width,abs(line));
    float lip=1.-smoothstep(.003,.006+width,abs(line-.009));
    float fade=(1.-smoothstep(.006,.021,width))*(1.-.84*roundness);
    fade*=smoothstep(-.32,.15,wide+.68*vertical+.32*brush+.18);
    rock=mix(rock,vec3(.08,.14,.196),crack*fade*.75);
    rock+=vec3(.14,.125,.095)*lip*fade*max(key,.0);
    // Moss follows the upper shoulder and breaks into vertical runs.
    float flatness=.60*n.y+.40*plane.y;
    float bloom=flatness+.44*wide+.31*vertical+.17*brush+.125*broken;
    float moss=smoothstep(.927,1.04,bloom+.21*roundness-.10*shard+.20*(phase-.5));
    vec3 green=swatch(vec3(17,79,80),vec3(54,149,82),vec3(168,216,64),field+.11*brush);
    if(autumn){
        green=swatch(vec3(38,86,75),vec3(107,135,63),vec3(196,187,69),field+.11*brush);
    }
    vec3 surface=mix(rock,green,.88*moss);
    #include "res://art/d/stone/minerals.gdshaderinc"
    if(winter){
        float cap=smoothstep(.290,.501,flatness+.245*wide+.169*vertical+.084*brush);
        vec3 snow=swatch(vec3(79,127,201),vec3(165,200,242),vec3(251,251,247),field+.043);
        surface=mix(rock*vec3(.76,.88,1.11),snow,cap);
    }
    if (look_stone>0) {
        float exposed=winter ? 1.-smoothstep(.290,.501,flatness+.245*wide+.169*vertical+.084*brush)
                             : 1.-.81*moss;
        vec3 site_point=wp*3.86+phase*vec3(7.21,2.053,4.87);
        surface=jun_stone(surface,site_point,n,key,brush,exposed*(1.-.39*roundness),winter?1.:0.);
    }
    surface*=mix(vec3(.64,.74,.83),vec3(1.),foot);
    vec3 shade=surface*vec3(.6,.713,.85)+vec3(.018,.035,.091);
    float haze=.12*smoothstep(18.,64.,d)+.33*smoothstep(72.,176.,d)+.24*smoothstep(125.,320.,d);
    ALBEDO=vec3(1.);
    EMISSION=mix(shade,vec3(.275,.546,.845),haze);
    sunlight=max(surface-shade,vec3(.0))*(1.-haze);
    EMISSION=air_wash(EMISSION,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
void light(){
    DIFFUSE_LIGHT+=sunlight*.182*smoothstep(.31,.77,ATTENUATION);
}
