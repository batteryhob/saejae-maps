// The D river seen from inside. While the lens is under the surface d_water.gd hangs this
// behind the channel twice: once let down to the bed, once left on the back of the surface.
// Each lays on as much of the river's own pale blue as the light has crossed water. What
// stands near stays clear and the far bed and the far surface close into one wash.
// The method is that of summer_deep.gdshader. The colours are those of d_channel.gdshader.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, depth_draw_never;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
uniform vec4 pools[2];
uniform float head = 0.;
uniform bool bed = false;
varying vec3 world;

const vec3 YR_WHITE = vec3(.975,.986,.990);
const vec3 YR_SILVER = vec3(.850,.915,.935);
const vec3 YR_BODY = vec3(.470,.690,.725);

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
    float wave = ss_tide(world.xz*.11+vec2(.011,.017)*TIME);
    float cross_wave = ss_tide(world.xz*.17-vec2(.016,.009)*TIME);
    // Under the falls the water is beaten white, on the surface and down to the stones.
    vec3 off = world-pools[0].xyz;
    float boil = 1.-smoothstep(.22,.62,length(off.xz)/pools[0].w+.10*wave+.07*cross_wave);
    boil *= 1.-smoothstep(.75,1.6,abs(off.y));
    if (bed) {
        // The net of light that the ripples throw on the bed.
        float net = (1.-smoothstep(.0,.20,abs(wave+.7*cross_wave)))*(1.-smoothstep(4.,17.,d));
        ALBEDO = mix(mix(YR_BODY,YR_WHITE,.5*net),YR_WHITE,.75*boil);
        ALPHA = max(max(1.-.80*exp(-.11*d),.28*net),.86*boil);
    } else {
        // Overhead and before the walker the foam stays open.
        boil *= smoothstep(1.2,3.6,d)*yeoul_visible(CAMERA_POSITION_WORLD,world);
        ALBEDO = mix(mix(YR_BODY,YR_SILVER,.45+.30*wave),YR_WHITE,.8*boil);
        ALPHA = max(1.-exp(-(.10+.02*cross_wave)*d),.80*boil);
    }
}
