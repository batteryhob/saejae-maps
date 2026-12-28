shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/shared/hydro/current.gdshaderinc"
uniform vec4 pools[2]; // baked impact centres and receiving widths
varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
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
        receiving_pool(pool,world,now,tooth,wave,paint,foam);
    }
    foot_wash(world,d,tooth,wave,drift,paint,foam);
    paint = mix(paint,vec3(.906,.996,.952),clamp(foam,0.,1.));
    float fog = .115*smoothstep(29.,90.,d)+.35*smoothstep(95.,175.,d)+.38*smoothstep(153.,290.,d);
    ALBEDO = mix(paint,vec3(.59,.782,.923),fog);
}
