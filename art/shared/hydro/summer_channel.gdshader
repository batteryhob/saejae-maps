// G–I. The surveyed depth stays still. Broken silver strokes travel along
// the channel's curvilinear metre coordinate, even around the hairpin bends.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/shared/hydro/current.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
uniform vec4 pools[4];
varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
    float depth = UV2.x;
    float rapid = smoothstep(.40, 1.24, UV2.y);
    float d = length(VERTEX);
    float detail = 1. - smoothstep(18., 61., d);
    float reach = distance(world, traveller);
    float calm = 1. - smoothstep(.75, 2.2, reach);
    float tooth = fibre(world.xz * vec2(.19, .28));
    float bed = fibre(world.xz * vec2(.45, .68) + .014 * tooth);
    vec2 course = vec2(UV.x * 1.6 + .14 * sin(UV.y * .83) + .07 * tooth, UV.y);
    float drift = fibre(course * vec2(.19, .12) - vec2(.0, .043) * TIME);
    float wave = fibre(course * vec2(.42, .27) - vec2(.0, .269) * TIME + .014 * drift);

    // Dark blue-green pools, celadon over a gravel bar. Small changes in
    // the bed never travel with the wave above them.
    float tint = depth + .037 * tooth + .025 * bed + .014 * drift;
    vec3 paint = mix(ss_water(tint, .0), ss_water(floor(tint * 9. + .5) / 9., .0), .35);
    float shoal = detail * (1. - smoothstep(.075, .36, depth));
    float gravel = fibre(world.xz * vec2(1.33, 1.63) + .035 * bed);
    vec3 stone = mix(vec3(.26, .44, .45), vec3(.92, .91, .73),
        smoothstep(-.19, .25, gravel + .43 * bed));
    paint = mix(paint, stone, .38 * shoal);
    paint = ss_gleam(paint, normalize(CAMERA_POSITION_WORLD - world).y);

    vec3 hand = ss_galpil(course, TIME, d, rapid);
    paint = ss_stream(paint, hand, rapid, .0, calm);
    float foam = (.10 + .5 * rapid) * smoothstep(.62, .96, hand.x);
    foam += .8 * ss_glitter(world.xz, TIME, d, .42) * (.30 + .70 * hand.z);
    float edge = smoothstep(.77, .98, abs(UV.x) + .045 * wave);
    foam += .5 * edge * smoothstep(-.2, .48, drift + .5 * tooth);
    foam *= 1. - .82 * calm;
    paint = mix(paint, SS_BRINK, .34 * edge * detail);
    for (int i = 0; i < 4; i++) {
        receiving_pool(pools[i], world, TIME, tooth, wave, paint, foam);
    }
    float splash = running * (1. - smoothstep(.27, 1.50, reach));
    float rings = sin(27. * length(world.xz - traveller.xz) - 10. * TIME + .6 * wave);
    paint = mix(paint, SS_BRINK, .60 * splash * smoothstep(.20, .95, -rings));
    foam = max(foam, smoothstep(.38, .96, rings + .30 * tooth) * splash);
    foot_wash(world, d, tooth, wave, drift, paint, foam);
    vec4 veil = ss_veil(world, d);
    ALBEDO = mix(mix(paint, SS_FOAM, clamp(foam, 0., 1.)), veil.rgb, veil.a);
}
