// The D river on its surveyed triangles. Depth and speed come from the map's own
// water model. Clear mountain water after image 10: the bed shows through the shoals,
// the run is silver and white, and what shades it is the grey blue of wet rock. The
// colours live here alone. The jade of the shared water stays with the other valleys.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/shared/hydro/current.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/d/fall/runnel.gdshaderinc"
uniform vec4 pools[2]; // baked impact centres and receiving widths
uniform bool sunk = false; // the lens is under the surface. d_water.gd keeps it
varying vec3 world;
varying float crest;

const vec3 YR_WHITE = vec3(.975,.986,.990);
const vec3 YR_SILVER = vec3(.850,.915,.935);
const vec3 YR_INK = vec3(.360,.520,.620);
const vec3 YR_SLATE = vec3(.140,.280,.375);

// Pale over the shoals, steel in the run, slate only where a foot finds no bottom.
vec3 yr_wash(float depth_m) {
    vec3 c = mix(vec3(.815,.840,.815),vec3(.650,.785,.825),smoothstep(.03,.24,depth_m));
    return mix(c,vec3(.290,.460,.540),smoothstep(.30,.86,depth_m));
}

// The same water looked down into. Pale blue jade that deepens with every hand of depth,
// so the eye can sound a ford before the foot does. Soft as celadon, never the shared jade.
vec3 yr_clear(float depth_m) {
    vec3 c = mix(vec3(.815,.835,.755),vec3(.690,.835,.820),smoothstep(.008,.060,depth_m));
    c = mix(c,vec3(.470,.690,.725),smoothstep(.060,.190,depth_m));
    return mix(c,vec3(.235,.420,.500),smoothstep(.22,.74,depth_m));
}

// River stones on the bed. They lie with the ground and never move with the water.
// Returns x how much of one is under this point, y its lit side, z its own tone and
// w the shade round its foot, deepest on the side away from the sun.
vec4 yr_stones(vec2 at, float ragged) {
    vec2 home = floor(at);
    vec4 found = vec4(0.);
    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 cell = home+vec2(float(i),float(j));
            vec2 dice = ss_hash(cell);
            vec2 turn = ss_hash(cell+vec2(31.7,11.3));
            // Thrown down in handfuls. Some reaches are crowded and some are bare sand.
            if (turn.y > .42+.54*ss_hash(floor(cell/3.)+vec2(7.1,3.9)).x) { continue; }
            vec2 off = at-cell-.5-.84*(dice-.5);
            vec2 axis = vec2(cos(6.2832*turn.x),sin(6.2832*turn.x));
            float heft = fract(9.7*turn.y);
            float size = .15+.36*heft*heft;
            float edge = length(vec2(dot(off,axis),1.45*dot(off,vec2(-axis.y,axis.x))))/size+.13*ragged;
            float side = off.x/size-.25*ragged;
            float on = 1.-smoothstep(.90,1.,edge);
            found.w = max(found.w,(1.-smoothstep(.96,1.27,edge))*mix(.50,1.,smoothstep(-.4,.5,side)));
            if (on > found.x) { found.xyz = vec3(on,1.-smoothstep(-.12,.40,side),dice.y); }
        }
    }
    return found;
}

// Where a jet lands the water is beaten to silver and white rings run out over it.
void silver_pool(vec4 pool, vec3 spot, float now, float tooth, float wave, inout vec3 paint, inout float foam) {
    vec3 offset = spot - pool.xyz;
    if (abs(offset.y) < .75 && dot(offset.xz,offset.xz) < 1.6*pool.w*pool.w) {
        vec2 q = offset.xz / pool.w;
        paint = mix(paint,vec3(.880,.930,.945),.72*(1.-smoothstep(.26,.94,length(q))));
        foam = max(foam,eddy(q,now,tooth,wave));
    }
}

// The ring a foot leaves. Same place, size and life as before, on a slate trough.
void silver_steps(vec3 spot, float d, float tooth, float wave, float drift, inout vec3 paint, inout float foam) {
    if (d < 21. && length(spot-traveller) < 10.) {
        for (int i = 0; i < 4; i++) {
            vec4 shoe = footprints[i];
            if (shoe.w <= .0 || abs(spot.y-shoe.y) > .56) { continue; }
            float radius = length(spot.xz-shoe.xz);
            float band = radius - (.125 + .493*(1.-shoe.w)) + .028*wave + .011*tooth;
            float arc = 1.-smoothstep(.009,.058,abs(band));
            float hit = smoothstep(.72,.93,shoe.w)*(1.-smoothstep(.06,.232,radius));
            float grain = smoothstep(-.21,.17,tooth+.37*drift+.39*shoe.w);
            float life = shoe.w*(1.-smoothstep(15.,21.,d));
            foam = max(foam,(.93*arc*grain + .51*hit)*life);
            paint = mix(paint,YR_SLATE,.66*life*(1.-smoothstep(.06,.19,abs(band+.048))));
        }
    }
}

void vertex() {
    crest = CUSTOM0.x;
    world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

void fragment() {
    // From inside the water the back of the sheet is left open, or it lies over the walker
    // and the falls like a lid. d_deep.gdshader draws what is seen there. Half a degree short
    // of level still counts as the back. A far pool would flash there as a white thread.
    if (sunk) {
        vec3 eye = CAMERA_POSITION_WORLD-world;
        vec3 rise = normalize(cross(dFdx(world),dFdy(world)));
        if (dot(eye,rise)*sign(rise.y) < .009*length(eye)) { discard; }
    }
    float depth = UV2.x;
    float speed = UV2.y;
    float d = length(VERTEX);
    float close_view = 1. - smoothstep(25.,73.,d);
    float rapid = smoothstep(.5,1.14,speed);
    float now = TIME;
    float tooth = fibre(world.xz*vec2(.19,.28));
    float bed = fibre(world.xz*vec2(.51,.68)+.016*tooth);
    float bend = .17*sin(UV.y*.83) + .08*tooth;
    vec2 course = vec2(UV.x*1.35+bend, UV.y);
    float drift = fibre(course*vec2(.19,.12)-vec2(.0,.043)*now);
    float wave = fibre(course*vec2(.42,.27)-vec2(.0,.269)*now+.014*drift);
    // Every mark gives way round the walker, so that the rings at the ankle can be read.
    float reach = length(world-traveller);
    float calm = 1.-smoothstep(.75,2.2,reach);

    // The wash. Still, attached to the bed, in two or three flat steps.
    float body = depth*.92+.050*tooth+.028*bed+.035*drift;
    body = mix(body,max(body,.27),.75*calm*smoothstep(.04,.14,depth));
    vec3 paint = yr_wash(body);
    paint = mix(paint,yr_wash(floor(body*7.+.5)/7.),.38);
    // Stones lie still under the moving silver. That is what makes the water clear.
    float cobble = fibre(world.xz*vec2(1.31,1.72)+.03*bed);
    float glass = close_view*(1.-smoothstep(.10,.44,body));
    paint = mix(paint,mix(vec3(.430,.545,.595),vec3(.845,.850,.795),smoothstep(-.16,.22,cobble+.4*bed)),.34*glass);
    vec3 pebble = mix(vec3(.430,.520,.560),vec3(.900,.885,.800),smoothstep(-.10,.20,bed+.31*tooth));
    float bar = (1.-smoothstep(.013,.105,depth))*(.36+.24*close_view);
    float stone = smoothstep(.12,.50,-bed-.20*tooth)*(1.-smoothstep(.16,.46,body));
    paint = mix(paint,paint*vec3(.68,.79,.85),.50*close_view*stone);
    paint = mix(paint,pebble,bar);

    // Aslant the river gives back the sky and stays silver, as it does from the path under
    // the falls. Looked down into, at a ford, it lets the eye through to the bed. The basins
    // under the jets are beaten white from every side. pools.w is the reach of the eddy, so
    // the whole basin is half as wide again, and past it the outflow clears.
    float slant = 1.-clamp(normalize(CAMERA_POSITION_WORLD-world).y,0.,1.);
    float clear = smoothstep(.20,.34,1.-slant)*close_view;
    for (int i = 0; i < 2; i++) {
        vec3 off = world-pools[i].xyz;
        clear *= max(smoothstep(.75,1.6,abs(off.y)),smoothstep(1.55,2.3,length(off.xz)/max(pools[i].w,.001)));
    }
    if (clear > .0) {
        float sound = max(depth+.012*tooth+.007*bed,0.);
        float see = exp(-4.*sound);
        vec3 lucid = mix(yr_clear(sound),yr_clear(floor(sound*20.+.5)/20.),.45);
        lucid *= mix(vec3(1.),mix(vec3(.90,.94,.95),vec3(1.04,1.03,1.),smoothstep(-.35,.35,cobble+.4*bed)),see);
        vec4 lay = yr_stones(world.xz*1.5,bed);
        lucid *= 1.-.32*see*lay.w;
        vec3 rock = mix(vec3(.390,.490,.530),mix(vec3(.640,.680,.650),vec3(.900,.870,.765),lay.z),lay.y);
        lucid = mix(lucid,rock,.88*see*lay.x);
        paint = mix(paint,lucid,clear);
    }
    // Seen at a low angle it gives back the bright air above the gorge.
    paint = mix(paint,vec3(.880,.928,.950),.46*slant*slant*slant*slant);

    // Broad silver over the run, thin over a deep pool, none at the feet of the walker.
    float open = 1.-.80*calm;
    float sheet = smoothstep(-.34,.46,.62*wave+.38*drift+.42*rapid);
    paint = mix(paint,YR_SILVER,sheet*(.36+.34*rapid)*(1.-.5*bar)*(1.-.45*smoothstep(.35,.80,body))*open*(1.-.82*clear));
    paint *= mix(vec3(1.),vec3(.76,.85,.885),calm*smoothstep(.04,.14,depth)*(1.-.5*clear));

    // Dry strokes along the current: grey ink in the trough, white where the brush lifts.
    // Over clear water they are fewer and thinner and leave the blue jade between them.
    vec3 hand = ss_galpil(course,now,d,rapid)*(1.-.55*bar);
    hand.xz = mix(hand.xz,vec2(smoothstep(.18,.92,hand.x),hand.z*hand.z),clear);
    paint = mix(paint,mix(YR_INK,vec3(.345,.555,.610),clear),hand.y*(.50-.33*calm));
    paint = mix(paint,YR_SILVER,hand.z*(.60+.18*rapid)*open*(1.-.42*clear));
    paint = mix(paint,YR_WHITE,hand.x*(.84+.14*rapid)*(1.-.92*calm));
    float foam = .42*rapid*smoothstep(.66,1.,hand.x)*(1.-calm);
    foam = max(foam,.90*ss_glitter(world.xz,now,d,.42)*(.30+.70*hand.z)*(1.-calm));

    // The shore. A thin broken rim of paper over the stones, and no drawn outline.
    float rim = smoothstep(.034,.062,depth+.012*wave)*(1.-smoothstep(.080,.135,depth+.018*wave));
    // A ford is that shallow from bank to bank, so over clear water the rim keeps to the edge.
    float lap = smoothstep(.003,.012,depth+.004*wave)*(1.-smoothstep(.018,.034,depth+.008*wave));
    rim = mix(rim,lap,clear);
    foam = max(foam,rim*smoothstep(-.45,.25,drift+.5*tooth)*(.56+.14*rapid));

    // Rings at the ankle: a white line and the dark trough that carries it.
    float splash = (1. - smoothstep(.27,1.50,reach)) * running;
    float rings = sin(27.*length(world.xz-traveller.xz)-10.*now+.6*wave);
    paint = mix(paint,YR_SLATE,.62*splash*smoothstep(.20,.95,-rings));
    float wake = smoothstep(.38,.96,rings+.30*tooth) * splash;
    foam = max(foam,wake);
    for (int i = 0; i < 2; i++) {
        vec4 pool = pools[i];
        silver_pool(pool,world,now,tooth,wave,paint,foam);
    }
    silver_steps(world,d,tooth,wave,drift,paint,foam);
    paint = mix(paint,YR_WHITE,clamp(foam,0.,1.));
    float brink = (1.-smoothstep(.006,.034,depth+.010*tooth))*(1.-smoothstep(50.,120.,d));
    paint = mix(paint,YR_SLATE,.34*brink);
    if (crest > 0.) {
        float roll = clamp(crest + .52*crest*(1.-crest)*wave, 0., 1.);
        paint = mix(paint,yeoul_runnel(world,now),roll);
    }
    vec4 veil = ss_veil(world,d);
    ALBEDO = mix(paint,veil.rgb,veil.a);
}
