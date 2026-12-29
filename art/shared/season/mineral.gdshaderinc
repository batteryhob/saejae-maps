// Lay coloured ink on granite and the shaded shoulders of a hill. The source
// colour, the nib and the broken edge all move with the mesh, never the lens.
#include "res://art/shared/season/dye.gdshaderinc"
uniform bool pigment_on = true;

vec3 mineral_wash(vec3 c, float wash, float stroke, float tooth, float cliff,
                  float protected_area, float dist) {
    float blue = smoothstep(.015,.23,c.b-c.r);
    float green = smoothstep(.055,.25,c.g-c.r);
    float value = dot(c, vec3(.26,.62,.12));
    float shade = 1.-smoothstep(.50,.75,value);
    float pigment = max(blue,green*shade);
    float broken = smoothstep(.12,.45,-stroke-.38*tooth+.27*wash);
    float strength = (.58+.35*cliff)*pigment*(1.-protected_area);
    strength *= 1.-smoothstep(100.,225.,dist);
    vec3 dyed = chaesaek(c,tooth,wash,stroke,.27,broken*.27,strength);
    return pigment_on ? dyed : c;
}
