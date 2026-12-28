// Tree-space strokes and lighting only. Normal and hue are evaluated on the
// unbent rest mesh so wind, camera motion and LOD changes do not reseed them.
varying vec4 sc_volume;

// Approximate the deciduous dome or layered shelves of a red pine. An
// asymmetric contour pulls neighbouring fans into one plane of sunlight.
vec4 sc_envelope(vec3 pos, mat3 normal_to_world, vec2 root_xz, bool pine){
    float angle=dot(pos.xz,vec2(.72,-.55));
    float lobe=sin(2.84*pos.y+.45*angle+.61*sin(1.74*angle));
    vec3 bulge=vec3(pos.x,pos.y-(pine?4.56:4.08),pos.z);
    bulge.y=bulge.y*(pine?.62:.87)+.68+(pine?1.09:.69)*lobe;
    vec3 mass=normalize(normal_to_world*(bulge+vec3(.001)));
    float seed=.72*sin(dot(root_xz,vec2(.697,.236)))+.28*cos(dot(root_xz,vec2(-.26,.581)));
    return vec4(mass,seed);
}

// Re-illuminate a group with one normal. Preserve part of the fan light and
// the coarsest paper wash, reducing isolated dark and light specks.
float sc_group(float previous, vec4 codes, float wash, vec3 axis){
    vec3 normal=normalize(sc_volume.xyz+vec3(.0001));
    float cap=.429+.315*dot(normal,axis)+.315*(codes.r-.48);
    cap+=.115*(codes.b-.45)+.062*wash;
    return mix(previous,cap,.64);
}

// Shadows cool towards indigo. Light moves to jade, then young yellow shoots.
// Blossom tips stay warm while the recesses retain the pink underpainting.
vec3 sc_ramp(vec3 paint, float value, float stroke, bool pine, bool blossom, bool frost){
    float seed=sc_volume.w;
    float level=value+.073*seed+.041*stroke;
    vec3 low=vec3(.027,.217,.289);
    vec3 mid=vec3(.036,.559,.376);
    vec3 high=vec3(.565,.848,.245);
    vec3 tip=vec3(.934,.963,.484);
    if(pine){
        low=vec3(.036,.156,.257);
        mid=vec3(.031,.379,.358);
        high=vec3(.102,.675,.459);
        tip=vec3(.681,.884,.367);
    }
    if(frost){
        low=vec3(.041,.15,.273);
        mid=vec3(.048,.321,.396);
        high=vec3(.116,.515,.568);
        tip=vec3(.397,.679,.744);
    }
    if(blossom){
        low=vec3(.586,.106,.346);
        mid=vec3(.967,.273,.475);
        high=vec3(1.,.616,.667);
        tip=vec3(1.,.942,.872);
    }
    vec3 dye=mix(low,mid,smoothstep(.233,.341,level));
    dye=mix(dye,high,smoothstep(.541,.634,level));
    dye=mix(dye,tip,smoothstep(.805,.889,level));
    float warmth=clamp(level+.22,0.,1.)*seed;
    dye+=warmth*(blossom?vec3(.0,.062,.015):vec3(.068,.023,-.056));
    return mix(paint,dye,blossom?.46:.68);
}

// The two-sided paper leaves brighten most when looking towards the sun.
// Shape this around the outer envelope instead of outlining cutout cards.
vec3 sc_glaze(vec3 paint, vec3 eye, vec3 axis, float value, float tip, float dist, bool blossom){
    vec3 normal=normalize(sc_volume.xyz+vec3(.0001));
    float edge=1.-smoothstep(.06,.53,abs(dot(eye,normal)));
    float facing=smoothstep(.05,.81,dot(normal,axis));
    float through=smoothstep(.19,.89,dot(-eye,axis));
    float light=(.44*edge*facing+.36*through)*smoothstep(.25,.72,value);
    light*=(.24+.76*clamp(tip,0.,1.))*(1.-smoothstep(24.,85.,dist));
    return mix(paint,blossom?vec3(1.,.978,.846):vec3(.964,1.,.534),light);
}
