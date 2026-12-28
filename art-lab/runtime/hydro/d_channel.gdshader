shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform vec3 traveller = vec3(0.,-100.,0.);
uniform float running = 0.;
uniform vec4 footprints[4]; // world XYZ and remaining lifetime
uniform vec4 pools[2]; // baked impact centres and receiving widths
varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
}

float fibre(vec2 uv) {
    return clamp((texture(paper,uv).r - .57)*4.1,-1.,1.);
}

// The wash sits on the surveyed water triangles. It cannot cover a bar,
// climb the falling sheet or cut across a bank. Opposing curls follow
// the two shear lobes where each jet spreads into its receiving reach.
float eddy(vec2 q, float t, float tooth, float wave) {
    float r = length(q);
    float hand = q.x > .0 ? 1. : -1.;
    vec2 lobe = q - vec2(.32 * hand, .18);
    float twist = hand * (3.4 * length(lobe) - .68 * t);
    vec2 ink = lobe * cos(twist) + vec2(-lobe.y, lobe.x) * sin(twist);
    float curl = fibre(ink * .66 + .034 * wave);
    float brush = fibre(ink * 1.57 + .013 * tooth);
    float edge = r + .089 * tooth + .072 * curl;
    float arc = .5 + .5 * cos(24. * edge - 3.94 * t + brush);
    float froth = smoothstep(.34, .58, .54 * curl + .21 * brush + .72 * (1.-r));
    float crest = smoothstep(.61, .85, arc + .37 * curl + .12 * wave);
    return max(crest, froth) * (1. - smoothstep(.58, 1.06, edge));
}

void fragment() {
    float depth = UV2.x;
    float speed = UV2.y;
    float edge = abs(UV.x);
    float d = length(VERTEX);
    float close_view = 1. - smoothstep(25.,73.,d);
    float shallow = 1. - smoothstep(.07,.62,depth);
    float rapid = smoothstep(.5,1.14,speed);
    // Materials stay attached to the bank. Advect only drawn highlights
    // along the surveyed flowlines, with separate slow and fast currents.
    float now = TIME;
    float tooth = fibre(world.xz*vec2(.19,.28));
    float bed = fibre(world.xz*vec2(.51,.68)+.016*tooth);
    float bend = .17*sin(UV.y*.83) + .08*tooth;
    vec2 course = vec2(UV.x*1.35+bend, UV.y);
    float drift = fibre(course*vec2(.19,.12)-vec2(.0,.043)*now);
    float wave = fibre(course*vec2(.42,.27)-vec2(.0,.269)*now+.014*drift);
    float ripple = mix(drift,wave,rapid);
    float flash = fibre(course*vec2(.81,.48)-vec2(.0,.61)*now+.017*wave);
    float sky = .19 + .47*shallow + .23*tooth + .085*bed + .20*ripple;
    vec3 paint = mix(vec3(.045,.327,.461),vec3(.070,.606,.661),smoothstep(.14,.42,sky));
    paint = mix(paint,vec3(.296,.820,.775),smoothstep(.49,.70,sky));
    vec3 pebble = mix(vec3(.242,.382,.387),vec3(.692,.743,.551),smoothstep(-.05,.17,bed+.31*tooth));
    float bar = (1.-smoothstep(.013,.072,depth))*(.33+.36*close_view);
    paint = mix(paint,pebble,bar);
    float crest = .42*wave + .43*ripple + .15*flash*close_view;
    float broken = smoothstep(.30,.53,crest + .16*rapid);
    float line = sin(course.y*9.1-9.2*now+2.6*drift+course.x*1.2);
    float white = smoothstep(.78,1.15,line+.32*flash)*smoothstep(.02,.53,ripple+.28*wave);
    float trim = smoothstep(.82,.95,edge+.064*wave)*(1.-smoothstep(.942,1.,edge));
    float splash = (1. - smoothstep(.27,1.36,length(world-traveller))) * running;
    float rings = sin(27.*length(world.xz-traveller.xz)-10.*now+wave);
    float wake = smoothstep(.38,.96,rings+.35*tooth) * splash;
    float foam = max(wake,max(broken*(.24+.52*rapid),white*close_view));
    foam = max(foam,trim*(.48+.38*drift));
    for (int i = 0; i < 2; i++) {
        vec4 pool = pools[i];
        vec3 offset = world - pool.xyz;
        if (abs(offset.y) < .75 && dot(offset.xz,offset.xz) < 1.6*pool.w*pool.w) {
            vec2 q = offset.xz / pool.w;
            float churn = eddy(q,now,tooth,wave);
            paint = mix(paint,vec3(.29,.80,.85),.68*(1.-smoothstep(.26,.94,length(q))));
            foam = max(foam,churn);
        }
    }
    if (d < 21. && length(world-traveller) < 10.) {
        for (int i = 0; i < 4; i++) {
            vec4 shoe = footprints[i];
            if (shoe.w <= .0 || abs(world.y-shoe.y) > .56) { continue; }
            float radius = length(world.xz-shoe.xz);
            float band = radius - (.125 + .493*(1.-shoe.w)) + .028*wave + .011*tooth;
            float arc = 1.-smoothstep(.009,.058,abs(band));
            float hit = smoothstep(.72,.93,shoe.w)*(1.-smoothstep(.06,.232,radius));
            float grain = smoothstep(-.21,.17,tooth+.37*drift+.39*shoe.w);
            float life = shoe.w*(1.-smoothstep(15.,21.,d));
            foam = max(foam,(.93*arc*grain + .51*hit)*life);
            paint = mix(paint,vec3(.046,.278,.383),.45*life*(1.-smoothstep(.06,.19,abs(band+.048))));
        }
    }
    paint = mix(paint,vec3(.906,.996,.952),clamp(foam,0.,1.));
    float fog = .115*smoothstep(29.,90.,d)+.35*smoothstep(95.,175.,d)+.38*smoothstep(153.,290.,d);
    ALBEDO = mix(paint,vec3(.59,.782,.923),fog);
}
