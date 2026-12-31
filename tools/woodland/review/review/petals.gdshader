shader_type spatial;
render_mode world_vertex_coords, unshaded, cull_disabled, fog_disabled, depth_draw_never, blend_mix;
uniform float clock_s=0.;
uniform vec3 tint=vec3(1.);
uniform vec3 face;
varying vec3 pigment;
varying float veil;

vec2 turn(vec2 p,float a){
    float c=cos(a), s=sin(a);
    return vec2(c*p.x-s*p.y,s*p.x+c*p.y);
}

void vertex(){
    vec3 anchor=MODEL_MATRIX[3].xyz;
    vec3 fold=VERTEX-anchor;
    float phase=INSTANCE_CUSTOM.x*6.2831853;
    float salt=INSTANCE_CUSTOM.y;
    float lane=INSTANCE_CUSTOM.w;
    float t=clock_s;
    // Keep the first 6.5 s of each filmed pass, then let gusts recur asynchronously.
    float half_cycle=7.6+1.6*salt;
    float dt=mod(t-INSTANCE_CUSTOM.z*6.+half_cycle,2.*half_cycle)-half_cycle;
    float bend=1.53*t-0.155*anchor.z+lane*3.;
    float curl=t*(2.06+salt*.86)+phase;
    // A prevailing easterly drift, meandering in altitude and across the stream.
    vec3 center=anchor+vec3(
        dt*(1.12+.50*salt+.54*lane)+.245*sin(bend)+.17*sin(curl),
        -dt*(.31+.25*salt)+.26*cos(bend*.83)+.115*sin(curl*1.38),
        dt*(-.51+.65*lane)+.64*sin(.88*bend)+.27*cos(curl));
    // Vary the normal around two axes, with a slower roll of the folded petal.
    float flutter=1.08*sin(curl)+.43*sin(curl*1.62+salt);
    fold.yz=turn(fold.yz,flutter);
    fold.xz=turn(fold.xz,.88*cos(curl*.74+phase));
    fold.xy=turn(fold.xy,phase+t*(salt-.48)*2.85+.65*sin(bend));
    vec3 ray=center-CAMERA_POSITION_WORLD;
    float d=max(.001,length(ray));
    vec3 toward=face-CAMERA_POSITION_WORLD;
    float along=max(0.,dot(toward,ray)/(d*d));
    float clear=smoothstep(.34,.81,length(toward-ray*along));
    veil=clear*smoothstep(2.15,3.95,d)*(1.-smoothstep(12.,18.,d));
    veil*=.84+.15*smoothstep(.05,.81,abs(cos(flutter)));
    veil*=1.-smoothstep(6.6,half_cycle-.1,abs(dt));
    VERTEX=center+mat3(INV_VIEW_MATRIX)*fold;
    vec3 root=mix(vec3(.94,.39,.57),vec3(1.,.71,.79),salt);
    vec3 edge=mix(vec3(1.,.78,.85),vec3(1.,.96,.94),salt);
    pigment=mix(root,edge,smoothstep(.12,1.,UV.x+.23*UV.y))*tint;
    pigment+=vec3(.02,.035,.035)*sin(curl+UV.y);
}

void fragment(){
    ALBEDO=pigment;
    ALPHA=veil;
}
