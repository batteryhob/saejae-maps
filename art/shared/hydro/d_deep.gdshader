// 너럭여울의 절벽 아래에서는 바닥 그물이 수면까지 올라와 소의 끝을 닫는다.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, depth_draw_never;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
uniform vec4 pools[2];
uniform float head = 0.;
uniform bool bed = false;
varying vec3 world;

void vertex() {
    float pull = .0;
    if (bed) {
        // At the foot of the cliff the wash climbs back to the surface and shuts the basin.
        // The net ends inside the rock there, so that end is held further out.
        float low = smoothstep(head,head+.3,UV.y);
        VERTEX.y -= UV2.x*low;
        // Ahead of the ground that swells between two rows. The place on the page is the same.
        pull = mix(.15,.04,low);
    }
    world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
    VERTEX += (vec4((CAMERA_POSITION_WORLD-world)*pull,0.) * MODEL_MATRIX).xyz;
}

void fragment() {
    float d = distance(CAMERA_POSITION_WORLD,world);
    float ripple = ss_tide(world.xz * .13 + vec2(.011, .017) * TIME);
    float boil = max(ss_bubbles(pools[0], world, ripple), ss_bubbles(pools[1], world, ripple));
    if (!bed) { boil *= yeoul_visible(CAMERA_POSITION_WORLD, world); }
    vec4 wash = ss_submerged(world, d, 0., bed, boil);
    ALBEDO = wash.rgb;
    ALPHA = wash.a;
}
