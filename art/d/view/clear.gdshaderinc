// Thin obstructing pigment in the narrow cone between the eye and the
// traveller. World shadows still see every stem. Limit to perspective passes.
uniform vec3 actor_base=vec3(9999.);
float body_cover(vec3 lens_view_pos, mat4 lens_view, bool wood){
    float lens_z=length(lens_view_pos);
    if(lens_z>7.72 || actor_base.y>9000.)return 0.;
    vec3 lens_ray=lens_view_pos/max(.001,lens_z);
    vec3 lens_foot=(lens_view*vec4(actor_base+vec3(0.,.26,.0),1.)).xyz;
    vec3 lens_height=(lens_view*vec4(0.,1.44,.0,.0)).xyz;
    vec3 lens_side=cross(lens_ray,lens_height);
    float lens_h=dot(lens_side,cross(lens_foot,lens_ray))/max(.0001,dot(lens_side,lens_side));
    vec3 lens_center=lens_foot+lens_height*clamp(lens_h,0.,1.);
    float lens_d=dot(lens_center,lens_ray);
    float lens_mul=smoothstep(.0,.17,lens_d-lens_z);
    float lens_radial=length(lens_center-lens_ray*lens_d);
    // Wood keeps a thin, continuous wash across the sightline. Start
    // lifting the brush on the outer limbs, well before it reaches the body.
    if(wood){
        float depth=smoothstep(.0,.42,lens_d-lens_z);
        float through=depth*(1.-smoothstep(.20,1.34,lens_radial));
        return max(through,1.-smoothstep(.35,1.75,lens_z));
    }
    float lens_cover=lens_mul*(1.-smoothstep(.41,.845,lens_radial));
    lens_cover=max(lens_cover,1.-smoothstep(.61,1.56,lens_z));
    return lens_cover;
}
float body_line(vec3 lens_view_pos, mat4 lens_view, mat4 lens_inv){
    float lens_cover=body_cover(lens_view_pos,lens_view,false);
    // Keep an opaque depth pass. A single narrow ink edge follows the
    // surface in world metres. No per-pixel threshold, no screen lattice.
    if (lens_cover<.34 || lens_cover>.66) return lens_cover-.5;
    vec3 surface=(lens_inv*vec4(lens_view_pos,1.)).xyz;
    float edge=.5+.075*sin(dot(surface,vec3(19.,5.,-12.)))
                  +.04*sin(dot(surface,vec3(-29.,10.,37.)));
    return lens_cover-edge;
}
