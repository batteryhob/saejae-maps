// The same white and celadon as the spring falls. UV.y is signed distance
// along the approach, then sqrt(drop / height) to accelerate the strokes.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
varying vec3 world;

void vertex() {
    world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

void fragment() {
    float t = UV.y;
    float across = UV.x * UV2.x;
    float d = length(VERTEX);
    // UV2.y is the travel time in seconds. Over the lip y is negative.
    float fall_time = t * UV2.y;
    float run = fall_time - TIME;
    float sway = ss_tide(vec2(across * .109, .17 * run));
    float stem = across + .15 * sway + .094 * sin(11.6 * t + across);
    float fibres = ss_tide(vec2(.82 * stem, .44 * run));
    float load = ss_tide(vec2(.28 * stem, .12 * run));
    vec2 hair = ss_current(vec2(stem * 1.64, fall_time * 2.6), TIME, 1.);
    float edge = abs(UV.x) + .049 * sway + .036 * fibres;
    float fringe = smoothstep(.49, 1., edge);
    float crest = smoothstep(-.40, .005, fall_time);
    float into_mist = smoothstep(.72, .99, t);

    // From celadon at the brow to a white sheet, separated by blue-grey
    // strands. The full width of the sheet remains connected to the brow.
    vec3 sheet = mix(vec3(.58, .82, .96), SS_FOAM,
        smoothstep(-.53, .14, .42 * sway + .30 * load + .18 * fibres + .26 * hair.x));
    sheet = mix(sheet, vec3(.24, .60, .79),
        .53 * hair.y + .36 * fringe * smoothstep(.10, .64, -load));
    sheet = mix(sheet, SS_FOAM, .65 * into_mist);
    vec3 lip = ss_water(.24 + .13 * load, .0);
    lip = mix(lip, SS_FOAM, .54 * hair.x + .26 * smoothstep(.2, .8, fibres));
    vec3 paint = mix(lip, sheet, crest);
    vec4 veil = ss_veil(world, d);
    float body = 1. - smoothstep(.88, 1.02, edge);
    float visibility = yeoul_visible(CAMERA_POSITION_WORLD, world);
    ALBEDO = mix(paint, veil.rgb, .65 * veil.a);
    ALPHA = mix(1., body * visibility, smoothstep(.0, .13, t));
}
