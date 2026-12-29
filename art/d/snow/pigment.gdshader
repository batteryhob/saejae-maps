// Display-referred colour for Godot GL Compatibility. Paint only, no displacement.
// paper = greyscale hanji.png as linear data. paths = optional R coverage mask.
// path_bounds = Vector4(x_min, z_min, width, depth) in metres, +Z down the image.
// wall = true keeps the shelves of climbable rock distinct from snowfields.
// fog_disabled avoids applying the world's uniform fog twice over these washes.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform sampler2D paths : hint_default_black, filter_linear, repeat_disable;
uniform vec4 path_bounds = vec4(0.0);
uniform bool wall = false;
varying vec3 position_ws;
varying vec3 normal_ws;
varying vec3 sunlight;

float dab(vec2 uv) {
    return clamp((texture(paper, uv).r - .57) * 3.9, -1.05, 1.05);
}
vec3 lay(vec3 shade, vec3 base, vec3 lit, float v) {
    vec3 band = mix(mix(shade, base, smoothstep(.32,.414,v)), lit, smoothstep(.677,.76,v));
    return mix(band, mix(shade,lit,clamp(v,0.,1.)),.24) / 255.;
}
void vertex() {
    position_ws = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
    normal_ws = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
    vec3 p = position_ws;
    vec3 n = normalize(normal_ws);
    float d = length(VERTEX);
    vec3 face = cross(dFdx(p),dFdy(p));
    face *= sign(dot(face,n)) / max(length(face),.0000001);
    vec3 normal = normalize(mix(n,face,.24*(1.-smoothstep(15.,58.,d))));
    float key = dot(normal,vec3(-.386,.734,.559));
    // Keep fibre scale constant across the original mesh seams.
    vec2 g = p.xz + p.y * vec2(.18,.31);
    float wash = dab(g*.046);
    float stroke = dab(g*vec2(.26,.143)+vec2(.31,.06));
    float tooth = dab(g*vec2(.59,.43)+vec2(.21,.64));
    float brush = .211*wash + .143*stroke + .079*tooth;
    // Three washes of blue beneath opaque, near-white snow. Compressed snow
    // on the trail reads cooler and allows a few earthen flecks to show.
    float level = .67 + (key-.68)*.70 + .86*brush;
    vec3 snow = lay(vec3(150,185,225),vec3(218,236,249),vec3(255,251,242),level);
    vec3 packed = lay(vec3(115,142,180),vec3(161,187,209),vec3(210,218,221),.46+.89*brush+.41*(key-.64));
    float track = 0.;
    if (path_bounds.z > 0. && path_bounds.w > 0. && !wall) {
        vec2 st = (p.xz-path_bounds.xy)/path_bounds.zw;
        float coverage = texture(paths,st).r;
        vec2 edge = min(st,1.-st);
        track = smoothstep(.55,.84,coverage+.14*stroke+.085*tooth-.088*wash)
                * step(0.,min(edge.x,edge.y)) * smoothstep(.52,.79,n.y);
    }
    float stones = smoothstep(.64,.74,dab(g*.133+.012*stroke)+.165*tooth);
    packed = mix(packed,mix(vec3(.33,.31,.34),vec3(.64,.54,.46),smoothstep(-.1,.2,tooth)),.64*stones);
    vec3 field = mix(snow,packed,track)+.024*stroke+.023*tooth+.011*wash;
    field += vec3(.064,.046,.032)*smoothstep(.72,.86,tooth-.13*stroke);

    // Crossed ink strokes along the grain of granite. Never require authored UVs.
    vec2 cliff = vec2(p.x+.41*p.z-.24*p.y, p.y+.13*p.z);
    vec2 crossgrain = vec2(p.z-.72*p.x+.16*p.y, p.y+.22*p.x);
    float massif = dab(cliff*vec2(.021,.012));
    float split = dab(crossgrain*vec2(.089,.028)+massif*.009);
    float dry = dab(cliff*vec2(.31,.085)+.006*split);
    float cut = .26*massif + .139*split + .075*dry;
    float plane = .408 + .44*key + cut;
    vec3 granite = lay(vec3(33,58,96),vec3(74,114,155),vec3(154,189,211),plane);
    granite += .056*dry+.033*split+.029*wash;
    granite = mix(granite, vec3(.071,.139,.245), .45*smoothstep(.71,.91,-split-.29*dry));
    // Wind scours vertical planes. Snow gathers on upward faces and
    // separates the sunlit edges of ledges from the blue-black rock below.
    float angle = n.y+.137*massif+.126*split+.064*stroke;
    float ice = smoothstep(.235,.39,angle);
    float cap = smoothstep(.46,.555,angle+.04*dry);
    vec3 frost = lay(vec3(76,127,175),vec3(133,179,213),vec3(197,224,239),.413+.48*key+cut);
    vec3 rock = mix(granite,frost,.86*ice);
    rock = mix(rock,snow+.018*dry,cap);
    float plateau = wall ? 0. : smoothstep(.66,.79,n.y)*COLOR.a;
    vec3 col = mix(rock,field,plateau);
    col *= mix(vec3(.62,.722,.82),vec3(1.),COLOR.r);

    // Mist pools around the valley floors, leaving bright crests legible.
    float valley = p.y-4.*massif-2.8*wash;
    float ribbons = 1.-smoothstep(1.,10.,min(abs(valley-28.),abs(valley-91.)));
    float haze = .26*smoothstep(12.,60.,d) + .42*smoothstep(55.,152.,d)
               + .19*smoothstep(125.,320.,d);
    float cloud = ribbons*smoothstep(25.,103.,d)*.53;
    vec3 air = mix(vec3(.53,.712,.883),vec3(.94,.961,.99),cloud);
    float mist = haze + cloud*(1.-haze);
    vec3 shade = col*vec3(.61,.732,.885)+vec3(.025,.047,.093);
    ALBEDO = vec3(1.);
    EMISSION = mix(shade,air,mist);
    sunlight = max(col-shade,vec3(0.))*(1.-mist);
}
void light() {
    DIFFUSE_LIGHT += sunlight * .29 * smoothstep(.30,.78,ATTENUATION);
}
