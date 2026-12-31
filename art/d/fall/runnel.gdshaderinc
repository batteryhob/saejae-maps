// The approach, sheet and three narrower ribbons have different local UVs.
// Sample a single brush in cliff coordinates, including its mip level, so a
// change in surface angle cannot shift the stroke at the lip.
float yeoul_wash(vec2 at_){
    return clamp((textureLod(paper,at_,2.).r-.57)*4.1,-1.,1.);
}
vec3 yeoul_runnel(vec3 p, float clock) {
    vec2 st = vec2(dot(p.xz,vec2(.9417419,-.3363364)),dot(p.xz,vec2(.3363364,.9417419))-clock*1.7);
    float broad = yeoul_wash(st*vec2(.15,.08));
    float split = yeoul_wash(st*vec2(.51,.17)+.016*broad);
    float ink = smoothstep(-.58,.22,.62*broad+.38*split-.06);
    return mix(vec3(.595,.795,.845),SS_FOAM,.34+.66*ink);
}
