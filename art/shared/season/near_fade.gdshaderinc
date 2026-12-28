uniform vec3 actor_base=vec3(9999.);

// Only extra near roots have a distance range in metres. Fold after
// wind so tilted stems and their shadows vanish before tile replacement.
float near_scale(vec2 root_xz, vec2 limits){
    if(limits.y<=1. || actor_base.y>=9000.)return 1.;
    return 1.-smoothstep(limits.x,limits.y,length(root_xz-actor_base.xz));
}

// Short blades can overlap the boots. Flex each connected clump as a unit,
// keeping roots attached. No fragment cutout follows the player's outline.
vec3 brush_aside(vec3 stem, mat4 pose, vec3 eye){
    vec3 root=pose[3].xyz;
    vec2 foot=root.xz-actor_base.xz;
    float d2=dot(foot,foot);
    if(actor_base.y>=9000. || d2>=81. || stem.y<=0.)return stem;
    float scale_m=max(.001,length(pose[1].xyz));
    float height_m=stem.y*scale_m;
    float touch=(1.-smoothstep(.0,.43,d2))*
                (1.-smoothstep(.2,.6,abs(root.y-actor_base.y)));
    // Yaw and uniform scale are per instance. Keep the shove in world space.
    vec2 push=foot*inversesqrt(d2+.024)*(.37*touch*min(.76,height_m));
    stem.xz+=vec2(dot(pose[0].xz,push),dot(pose[2].xz,push))/(scale_m*scale_m);
    stem.y*=1.-.13*touch;
    // When the low camera actually brushes into stems, lay the entire tuft
    // down gradually at its own root. Never mask pixels over the character.
    float lens_gap=length(eye.xz-root.xz);
    float brush=(1.-smoothstep(.72,1.96,lens_gap))*
        (1.-smoothstep(1.48,2.4,abs(eye.y-root.y)));
    stem*=mix(1.,.04,brush);
    height_m=stem.y*scale_m;
    if(height_m<=.45)return stem;

    // Bend only the upper portion of a tall foreground stem that could
    // obscure the chest. Cuts neither a screen-space hole nor a ring of
    // empty ground. MAIN_CAM keeps the shadow and colour poses in sync.
    vec2 ray=eye.xz-actor_base.xz;
    float t=dot(foot,ray)/max(.04,dot(ray,ray));
    float in_front=smoothstep(.0,.17,t)*(1.-smoothstep(.92,1.08,t));
    float offset_m=length(foot-ray*t);
    float weight=in_front*(1.-smoothstep(.09,.70,offset_m));
    float line_y=mix(actor_base.y+1.1,eye.y,clamp(t,.0,1.));
    float above=max(.0,height_m-max(.45,line_y-root.y-.38));
    stem.y-=.62*weight*above/scale_m;
    return stem;
}
