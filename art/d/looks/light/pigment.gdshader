// Display-referred colour for Godot GL Compatibility. Paint only, no displacement.
// paper = greyscale hanji.png as linear data. paths = optional R coverage mask.
// path_bounds = Vector4(x_min, z_min, width, depth) in metres, +Z down the image.
// wall = true keeps the shelves of climbable rock distinct from meadow.
// fog_disabled avoids applying the world's uniform fog twice over these washes.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform sampler2D paths : hint_default_black, filter_linear, repeat_disable;
uniform vec4 path_bounds = vec4(0.0);
uniform bool autumn=false;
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
#include "res://art/shared/season/mineral.gdshaderinc"
const int look_stone = 2;
#include "res://art/shared/season/stone.gdshaderinc"
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
#include "res://art/shared/season/ground.gdshaderinc"
// World-space tapered marks for D's broad, protected road shoulders.
// Use derivatives to retire subpixel strokes before they shimmer. No
// extra collision, cameras, screen grain, or foliage in the reserved lane.
vec2 chae_dabs(vec2 plane, float seed, float width){
    vec2 cell=floor(plane);
    vec3 hash3=fract(vec3(cell.xyx)*vec3(.1031,.11369,.13787)+seed);
    hash3+=dot(hash3,hash3.yzx+19.19);
    vec3 ink=fract((hash3.xxy+hash3.yxx)*hash3.zyx);
    vec2 v=fract(plane)-.5-(ink.xy-.5)*vec2(.48,.31);
    float t=v.y*(.86+.6*ink.y);
    float taper=.091-.135*t;
    float nib=abs(v.x-t*(ink.z-.49)*.53+t*t*.19)-taper;
    float contour=max(nib,abs(t)-.254);
    float a=1.-smoothstep(-width,width,contour);
    return vec2(a,ink.z);
}

vec3 chae_verge(vec3 base, vec3 p, float grass, float track, float edge, float wet, float shade){
    vec2 q=vec2(.82*p.x+.57*p.z,.82*p.z-.57*p.x)+vec2(.21,-.31)*p.y;
    float fw=max(length(dFdx(q)),length(dFdy(q)));
    float fade=(1.-smoothstep(.028,.097,fw))*grass*(1.-wet);
    vec2 field=q+vec2(.12,.27)*sin(q.y*1.52+.71*q.x);
    vec2 a=chae_dabs(field*vec2(4.65,2.38),.41,clamp(fw*1.85,.012,.16));
    vec2 b=chae_dabs(vec2(field.x+.65*field.y,field.y-.23*field.x)*vec2(6.6,3.8),.76,clamp(fw*2.7,.018,.19));
    float patch=smoothstep(-.28,.6,shade+.36*sin(1.7*q.x+.52*q.y)+.20*cos(3.83*q.y-q.x));
    float verge=fade*(1.-track)*smoothstep(-3.92,-2.14,edge);
    vec3 ink=mix(vec3(.026,.255,.268),vec3(.606,.835,.276),step(.58,a.y));
    vec3 body=mix(base,ink,verge*a.x*(.27+.54*patch));
    body=mix(body,ink*vec3(.67,.88,1.04),verge*b.x*(.24+.58*patch));
    vec2 bud=chae_dabs((q.yx+vec2(.31,-.23)*q)*vec2(7.7,6.3),.15,clamp(fw*3.2,.018,.17));
    float drift=smoothstep(.71,.91,bud.y)*(.24+.76*patch);
    vec3 tip=mix(vec3(1.,.51,.59),vec3(1.,.946,.76),step(.85,bud.y));
    return mix(body,tip,bud.x*drift*fade*(1.-smoothstep(.06,1.13,edge)));
}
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
    float level = .51 + (key-.68)*.59 + brush;
    vec3 meadow = lay(vec3(24,119,99),vec3(78,179,91),vec3(166,220,75),level);
    if (autumn) meadow=lay(vec3(49,106,82),vec3(147,164,65),vec3(219,201,82),level);
    vec3 earth = lay(vec3(114,84,54),vec3(165,125,81),vec3(211,170,112),.51+.7*brush+.37*(key-.64));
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
    float ledge=wall && p.y>119. && p.y<124. && p.z< -144. && p.z> -161. && abs(p.x-4.)<16.? smoothstep(.72,.93,n.y):0.;
    if(ledge>.0)track=1.-smoothstep(.36,1.45,abs(p.x-3.85+.80*sin((p.z+152.)*.72))+.24*tooth+.19*stroke);
    earth=mix(earth,mix(vec3(.37,.421,.38),vec3(.85,.715,.49),smoothstep(-.1,.2,tooth)),.68*stones);
    vec3 field=mix(meadow,earth,track)+.041*stroke+.032*tooth+.024*wash;
    // Crossed ink strokes along the grain of granite. Never require authored UVs.
    vec2 cliff = vec2(p.x+.41*p.z-.24*p.y, p.y+.13*p.z);
    vec2 crossgrain = vec2(p.z-.72*p.x+.16*p.y, p.y+.22*p.x);
    float massif = dab(cliff*vec2(.021,.012));
    float split = dab(crossgrain*vec2(.089,.028)+massif*.009);
    float dry = dab(cliff*vec2(.31,.085)+.006*split);
    float cut = .18*massif + .096*split + .048*dry;
    float plane = .343 + .34*key + cut;
    vec3 granite = lay(vec3(33,69,106),vec3(83,118,149),vec3(185,191,180),plane);
    granite += .056*dry+.033*split+.029*wash;
    granite = mix(granite, vec3(.12,.25,.34), .45*smoothstep(.71,.91,-split-.29*dry));
    if(wall){
        // Ink in joints, then expose a narrow warm edge. Keep upward faces.
        float seam=dab(vec2(.097*p.x+.066*p.z+.012*p.y,p.y*.015)+.01*split+.005*dry);
        float fissure=smoothstep(.39,.66,seam+.132*dry);
        granite=mix(granite,vec3(.09,.17,.242),fissure*.63);
        granite+=vec3(.066,.065,.038)*smoothstep(.56,.63,-seam+.04*split);
    }
    float angle = n.y+.104*massif+.077*split+.051*stroke;
    float rim = smoothstep(.47,.59,angle);
    vec3 moss = lay(vec3(15,77,89),vec3(22,130,95),vec3(135,201,58),.286+.37*key+brush);
    if(autumn){
        granite = mix(granite,lay(vec3(62,68,88),vec3(149,101,77),vec3(232,155,79),plane),smoothstep(.47,.67,key+.185*split)*mix(.08,.99,smoothstep(-3.,27.,p.x)));
        moss = lay(vec3(36,80,74),vec3(81,115,65),vec3(192,173,68),.38+.35*key+brush);
    }
    vec3 rock = mix(granite,moss,rim*(wall ? .56 : .84));
    float lawn = wall ? ledge : smoothstep(.72,.812,angle)*COLOR.a;
    vec3 col = mix(rock,field,lawn);
    if(wash_light>0 && !autumn){
        col=chae_bank(col,p,key,lawn*(1.-wet),track*(1.-wet),0.,0.,0.,1.);
        if(!wall)col=chae_verge(col,p,lawn,track,edge,wet,stroke+.33*wash);
    }
    col *= .69+.31*COLOR.r;

    if(!wall){
        float under=smoothstep(.24,.45,shadow+.22*stroke+.16*tooth)*smoothstep(.15,.64,shadow);
        float contact=clamp(.48*root+.20*smoothstep(.14,.64,root+.105*tooth),.0,.76);
        vec3 cool=col*vec3(.56,.72,.86)+vec3(.016,.039,.096);
        col=mix(col,cool,under*.88);
        col=mix(col,col*vec3(.38,.57,.71)+vec3(.0,.021,.044),contact);
    }
    if(wash_light>0 && !wall && !autumn){
        col=chae_contact(col,survey,(1.-wet)*(.78-.39*root));
    }
    if(muk){
        col=geology(col,p,n,d,massif,split,dry,1.-smoothstep(.42,.51,meta.g),0.);
    }
    col=mineral_wash(col,wash,stroke,tooth,1.-lawn,max(wet,track),d);
    if (look_stone>0) {
        float exposed=(1.-lawn)*(1.-max(wet,track))*(1.-.67*rim);
        col=jun_stone(col,p,n,key,dry,exposed,0.);
    }
    col=yeoul_wet(col,p,n,massif,dry,tooth,freeze);
    if(!wall)col=shelter_ground(col,p,wash,stroke,tooth,freeze);
    // Mist pools around the valley floors, leaving bright crests legible.
    float far_field=smoothstep(83.,270.,d);
    float slope=dab(p.xz*vec2(.0041,.0057)+vec2(.44,.12));
    float pool=dab(p.xz*vec2(.012,.009)+vec2(.045,.83));
    float valley = p.y-4.*massif-2.8*wash-(24.*slope+14.*pool)*far_field;
    float ribbons = 1.-smoothstep(1.,10.,min(abs(valley-28.),abs(valley-91.)));
    float haze = .10*smoothstep(23.,64.,d) + .33*smoothstep(72.,176.,d)
               + .24*smoothstep(125.,320.,d);
    float cloud = ribbons*smoothstep(25.,103.,d)*.73;
    cloud*=.46+.53*smoothstep(-.23,.22,massif+.31*split);
    float bank=(1.-smoothstep(1.,27.,abs(valley-55.+9.*massif)))*smoothstep(32.,81.,d);
    cloud=max(cloud,bank*.66);
    vec3 air = mix(vec3(.275,.546,.845),vec3(.865,.94,1.),cloud);
    // Break the horizontal contour where the old outer slopes meet the valley.
    float lintel=smoothstep(265.,412.,d);
    float lift=smoothstep(28.,111.,p.y+29.*slope+16.*pool);
    vec3 pearl=mix(vec3(.691,.822,.934),vec3(.826,.926,.973),smoothstep(-.34,.57,pool+.51*slope));
    air=mix(air,mix(pearl,vec3(.331,.585,.795),lift),lintel*.86);
    haze=mix(haze,.68+.12*slope,lintel);
    float mist = haze + cloud*(1.-haze);
    float sunshine=.71+.29*smoothstep(-.19,.01,wash+.35*stroke+.15*tooth);
    col=col*(.93+.13*sunshine)+vec3(.012,.01,-.017);
    vec3 shade = col*vec3(.59,.685,.81)+vec3(.021,.055,.14);
    shade=mix(shade,col,sunshine*.19);
    shade*=vec3(.92,.93,1.);
    col+=vec3(.069,.048,-.008)*smoothstep(.405,.445,key+cut);
    if (autumn) shade = mix(shade,col,.18);
    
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
    DIFFUSE_LIGHT += sunlight * .195 * smoothstep(.30,.78,ATTENUATION);
}
