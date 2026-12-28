#include "res://art/d/view/clear.gdshaderinc"

// Only extra near roots have a distance range in metres. Fold after
// wind so tilted stems and their shadows vanish before tile replacement.
float near_scale(vec2 root_xz, vec2 limits){
    if(limits.y<=1. || actor_base.y>=9000.)return 1.;
    return 1.-smoothstep(limits.x,limits.y,length(root_xz-actor_base.xz));
}
