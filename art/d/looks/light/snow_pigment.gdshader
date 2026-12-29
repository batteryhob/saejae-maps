// Display-referred colour for Godot GL Compatibility. Paint only, no displacement.
// paper = greyscale hanji.png as linear data. paths = optional R coverage mask.
// path_bounds = Vector4(x_min, z_min, width, depth) in metres, +Z down the image.
// wall = true keeps the shelves of climbable rock distinct from snowfields.
// fog_disabled avoids applying the world's uniform fog twice over these washes.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform sampler2D paths : hint_default_black, filter_linear, repeat_disable;
uniform vec4 path_bounds = vec4(0.0);
uniform bool wall = false;
varying vec3 position_ws;
varying vec3 normal_ws;
varying vec3 sunlight;

float dab(vec2 uv) {
    return clamp((texture(paper, uv).r - .57) * 3.9, -1.05, 1.05);
}
vec3 lay(vec3 shade, vec3 base, vec3 lit, float v) {
    vec3 band = mix(mix(shade, base, smoothstep(.32,.414,v)), lit, smoothstep(.677,.76,v));
    return mix(band, mix(shade,lit,clamp(v,0.,1.)),.24) / 255.;
}
void vertex() {
    position_ws = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
    normal_ws = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
#include "res://art/d/site/brook.gdshaderinc"
#include "res://art/d/fall/wet.gdshaderinc"
#include "res://art/d/trail/yard.gdshaderinc"
#include "res://art/d/view/jun.gdshaderinc"
const int look_stone = 2;
#include "res://art/shared/season/stone.gdshaderinc"
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
void fragment() {
    vec3 p = position_ws;
    vec3 n = normalize(normal_ws);
    vec2 survey=(p.xz-path_bounds.xy)/path_bounds.zw;
    vec4 meta=texture(site,survey);
    float wet=wall?0.:smoothstep(.38,.503,meta.g);
    float d = length(VERTEX);
    vec3 face = cross(dFdx(p),dFdy(p));
    face *= sign(dot(face,n)) / max(length(face),.0000001);
    vec3 normal = normalize(mix(n,face,.24*(1.-smoothstep(15.,58.,d))));
    float key = dot(normal,vec3(-.386,.734,.559));
    // Keep fibre scale constant across the original mesh seams.
    vec2 g = p.xz + p.y * vec2(.18,.31);
    float wash = dab(g*.046);
    float stroke = dab(g*vec2(.26,.143)+vec2(.31,.06));
    float tooth = dab(g*vec2(.59,.43)+vec2(.21,.64));
    float brush = .192*wash + .113*stroke + .057*tooth;
    if(!wall)brush+=.13*(meta.b-.52);
    // Three washes of blue beneath opaque, near-white snow. Compressed snow
    // on the trail reads cooler and allows a few earthen flecks to show.
    float level = .59 + (key-.68)*.70 + .86*brush;
    vec3 snow = lay(vec3(95,140,216),vec3(182,211,251),vec3(250,249,248),level);
    vec3 earth = lay(vec3(115,142,180),vec3(161,187,209),vec3(210,218,221),.46+.89*brush+.41*(key-.64));
    float track=0.;
    vec4 brushmap=wall ? vec4(0.) : texture(wash_field,survey);
    float shadow=brushmap.b;
    float root=brushmap.a;
    float edge=0.;
    if (!wall) {
        float crown=(.16*wash+.49*stroke+.35*tooth);
        float half_width=1.34+.42*wash+.19*stroke+.22*tooth+.079*sin(.79*p.z+.84*p.x);
        float reach=4.5*(1.-meta.r);
        vec2 frame=min(survey,1.-survey);
        edge=(half_width-reach);
        track=smoothstep(-.48,.21,edge+.28*crown)*step(0.,min(frame.x,frame.y))*smoothstep(.52,.79,n.y);
    }
    float stones=smoothstep(.45,.64,dab(g*.133+.012*stroke)+.235*tooth);
    if (d<37. && track>.01){
        float loose=smoothstep(-.2,.35,stroke+tooth*.6+.23*wash)*(1.-smoothstep(.31,1.23,edge));
        float shelf=smoothstep(.37,.57,dab(g*vec2(.051,.122))+.35*wash-.21*tooth);
        vec3 run=gravel(p.xz*vec2(3.1,5.17)+.18*tooth,tooth,earth,vec3(.935,.818,.60));
        vec3 shale=gravel(p.xz*vec2(1.26,2.42)+.055*stroke,tooth,vec3(.438,.396,.346),vec3(.76,.71,.606));
        earth=mix(earth,mix(run,shale,shelf*.88),max(loose,.84*shelf)*(1.-smoothstep(18.,37.,d)));
    }
    earth=mix(earth,mix(vec3(.33,.31,.34),vec3(.64,.54,.46),smoothstep(-.1,.2,tooth)),.48*stones);
    vec3 field=mix(snow,earth,track)+.022*stroke+.024*tooth+.013*wash;
    // Crossed ink strokes along the grain of granite. Never require authored UVs.
    vec2 cliff = vec2(p.x+.41*p.z-.24*p.y, p.y+.13*p.z);
    vec2 crossgrain = vec2(p.z-.72*p.x+.16*p.y, p.y+.22*p.x);
    float massif = dab(cliff*vec2(.021,.012));
    float split = dab(crossgrain*vec2(.089,.028)+massif*.009);
    float dry = dab(cliff*vec2(.31,.085)+.006*split);
    float cut = .26*massif + .139*split + .075*dry;
    float plane = .408 + .44*key + cut;
    vec3 granite = lay(vec3(33,58,96),vec3(74,114,155),vec3(154,189,211),plane);
    granite += .056*dry+.033*split+.029*wash;
    granite = mix(granite, vec3(.071,.139,.245), .45*smoothstep(.71,.91,-split-.29*dry));
    // Wind scours vertical planes. Snow gathers on upward faces and
    // separates the sunlit edges of ledges from the blue-black rock below.
    if(wall){
        // Ink in joints, then expose a narrow warm edge. Keep upward faces.
        float seam=dab(vec2(.097*p.x+.066*p.z+.012*p.y,p.y*.015)+.01*split+.005*dry);
        float fissure=smoothstep(.39,.66,seam+.132*dry);
        granite=mix(granite,vec3(.09,.17,.242),fissure*.63);
        granite+=vec3(.066,.065,.038)*smoothstep(.56,.63,-seam+.04*split);
    }
    float angle = n.y+.137*massif+.126*split+.064*stroke;
    float ice = smoothstep(.235,.39,angle);
    float cap = smoothstep(.46,.555,angle+.04*dry);
    vec3 frost = lay(vec3(76,127,175),vec3(133,179,213),vec3(197,224,239),.413+.48*key+cut);
    vec3 rock = mix(granite,frost,.86*ice);
    rock = mix(rock,snow+.018*dry,cap);
    float ledge=wall && p.y>119. && p.y<124. && p.z< -144. && p.z> -161. && abs(p.x-4.)<16.? smoothstep(.72,.93,n.y):0.;
    float path=1.-smoothstep(.52,1.45,abs(p.x-3.85+.80*sin((p.z+152.)*.72))+.24*tooth+.15*stroke);
    field=mix(field,earth,path*ledge*.66);
    float plateau = wall ? ledge : smoothstep(.66,.79,n.y)*COLOR.a;
    vec3 col = mix(rock,field,plateau);
    col *= mix(vec3(.62,.722,.82),vec3(1.),COLOR.r);

    if(!wall){
        float under=smoothstep(.24,.45,shadow+.22*stroke+.16*tooth)*smoothstep(.15,.64,shadow);
        float contact=clamp(.48*root+.20*smoothstep(.14,.64,root+.105*tooth),.0,.76);
        vec3 cool=col*vec3(.56,.72,.86)+vec3(.016,.039,.096);
        col=mix(col,cool,under*.88);
        col=mix(col,col*vec3(.38,.57,.71)+vec3(.0,.021,.044),contact);
    }
    if(muk){
        col=geology(col,p,n,d,massif,split,dry,1.-smoothstep(.42,.51,meta.g),1.);
    }
    if (look_stone>0) {
        float exposed=(1.-plateau)*(1.-max(wet,track))*(1.-cap);
        col=jun_stone(col,p,n,key,dry,exposed,1.);
    }
    col=yeoul_wet(col,p,n,massif,dry,tooth,freeze);
    if(!wall)col=shelter_ground(col,p,wash,stroke,tooth,freeze);
    // Mist pools around the valley floors, leaving bright crests legible.
    float far_field=smoothstep(83.,270.,d);
    float slope=dab(p.xz*vec2(.0041,.0057)+vec2(.44,.12));
    float pool=dab(p.xz*vec2(.012,.009)+vec2(.045,.83));
    float valley = p.y-4.*massif-2.8*wash-(24.*slope+14.*pool)*far_field;
    float ribbons = 1.-smoothstep(1.,10.,min(abs(valley-28.),abs(valley-91.)));
    float haze = .26*smoothstep(12.,60.,d) + .42*smoothstep(55.,152.,d)
               + .19*smoothstep(125.,320.,d);
    float cloud = ribbons*smoothstep(25.,103.,d)*.53;
    vec3 air = mix(vec3(.36,.612,.949),vec3(.94,.961,.99),cloud);
    // Break the horizontal contour where the old outer slopes meet the valley.
    float lintel=smoothstep(265.,412.,d);
    float lift=smoothstep(28.,111.,p.y+29.*slope+16.*pool);
    vec3 pearl=mix(vec3(.691,.822,.934),vec3(.826,.926,.973),smoothstep(-.34,.57,pool+.51*slope));
    air=mix(air,mix(pearl,vec3(.331,.585,.795),lift),lintel*.86);
    haze=mix(haze,.68+.12*slope,lintel);
    float mist = haze + cloud*(1.-haze);
    vec3 shade = col*vec3(.5,.63,.85)+vec3(.025,.047,.093);
    if(!wall && meta.g>.39 && n.y>.66){
        // Wet rock and turquoise water stay legible in the shade.
        col=stream_paint(col,p,n,d,smoothstep(.66,.83,n.y),meta,tooth,stroke);
        shade=mix(shade,col*vec3(.681,.85,.96)+vec3(.016,.039,.036),smoothstep(.398,.495,meta.g));
    }
    ALBEDO = vec3(1.);
    EMISSION = mix(shade,air,mist);
    sunlight = max(col-shade,vec3(0.))*(1.-mist);
    EMISSION=air_wash(EMISSION,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
void light() {
    DIFFUSE_LIGHT += sunlight * .165 * smoothstep(.30,.78,ATTENUATION);
}
