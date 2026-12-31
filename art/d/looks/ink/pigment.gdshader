// Display-referred colour for Godot GL Compatibility. Paint only, no displacement.
// paper = greyscale hanji.png as linear data. paths = optional R coverage mask.
// path_bounds = Vector4(x_min, z_min, width, depth) in metres, +Z down the image.
// wall = true keeps the shelves of climbable rock distinct from meadow.
// fog_disabled avoids applying the world's uniform fog twice over these washes.
shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform sampler2D paths : hint_default_black, filter_linear, repeat_disable;
uniform vec4 path_bounds = vec4(0.0);
uniform bool autumn=false;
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
    float level = .51 + (key-.68)*.59 + brush;
    vec3 meadow = lay(vec3(67,83,78),vec3(146,150,117),vec3(219,211,167),level);
    if (autumn) meadow=lay(vec3(88,80,61),vec3(165,149,100),vec3(234,209,152),level);
    vec3 earth = lay(vec3(122,107,85),vec3(205,186,149),vec3(247,230,191),.573+.7*brush+.37*(key-.64));
    float track = 0.;
    if (path_bounds.z > 0. && path_bounds.w > 0. && !wall) {
        vec2 st = (p.xz-path_bounds.xy)/path_bounds.zw;
        float coverage = texture(paths,st).r;
        vec2 edge = min(st,1.-st);
        track = smoothstep(.55,.84,coverage+.14*stroke+.085*tooth-.088*wash)
                * step(0.,min(edge.x,edge.y)) * smoothstep(.52,.79,n.y);
    }
    // Narrow path on the exposed ledge matches the meandering grass edge.
    float ledge=wall && p.y>119. && p.y<124. && p.z< -144. && p.z> -161. && abs(p.x-4.)<16.? smoothstep(.72,.93,n.y):0.;
    if(ledge>.0)track=1.-smoothstep(.36,1.45,abs(p.x-3.85+.80*sin((p.z+152.)*.72))+.17*tooth+.15*stroke);
    float stones = smoothstep(.64,.74,dab(g*.133+.012*stroke)+.165*tooth);
    earth = mix(earth,mix(vec3(.44,.42,.36),vec3(.84,.72,.53),smoothstep(-.1,.2,tooth)),.72*stones);
    vec3 field = mix(meadow,earth,track)+.051*stroke+.037*tooth+.024*wash;

    // Crossed ink strokes along the grain of granite. Never require authored UVs.
    vec2 cliff = vec2(p.x+.41*p.z-.24*p.y, p.y+.13*p.z);
    vec2 crossgrain = vec2(p.z-.72*p.x+.16*p.y, p.y+.22*p.x);
    float massif = dab(cliff*vec2(.021,.012));
    float split = dab(crossgrain*vec2(.089,.028)+massif*.009);
    float dry = dab(cliff*vec2(.31,.085)+.006*split);
    float cut = .26*massif + .139*split + .075*dry;
    // Vertical dry strokes on the folds, blue ink in the recessed planes.
    float split2 = dab(crossgrain*vec2(.21,.027)+massif*.024+dry*.009);
    float plane = .423+.408*key + cut+.075*split2;
    vec3 granite = lay(vec3(34,53,67),vec3(85,118,136),vec3(187,203,195),plane);
    float rifts = smoothstep(.49,.76,-split-.41*dry-.39*split2);
    granite = mix(granite, vec3(.064,.101,.136), .86*rifts);
    granite += .076*dry+.033*split+.039*wash;
    float scuff=smoothstep(.71,.85,split2+.34*dry+.62*massif);
    granite=mix(granite,vec3(.959,.935,.857),scuff*.77);
    float angle = n.y+.104*massif+.077*split+.051*stroke;
    float rim = smoothstep(.47,.59,angle);
    vec3 moss = lay(vec3(19,39,47),vec3(47,76,80),vec3(124,147,132),.355+.37*key+brush);
    vec3 rock = mix(granite,moss,rim*(wall ? .34 : .65));
    float lawn = wall ? ledge : smoothstep(.72,.812,angle)*COLOR.a;
    vec3 col = mix(rock,field,lawn);
    col *= .69+.31*COLOR.r;
    // Unpainted paper pools over the two lower basins, with quieter
    // bleeds well behind the player and a darker range in front.
    float valley = p.y-4.*massif-2.8*wash;
    float ribbons = 1.-smoothstep(2.,11.,min(abs(valley-28.),abs(valley-91.)));
    float haze = .19*smoothstep(12.,52.,d) + .28*smoothstep(49.,141.,d)
               + .35*smoothstep(125.,298.,d);
    float cloud = ribbons*smoothstep(21.,92.,d)*.91;
    cloud*=.41+.58*smoothstep(-.32,.19,massif+.23*split);
    float bank=(1.-smoothstep(5.,33.,abs(valley-54.+8.*massif)))*smoothstep(32.,89.,d);
    cloud=max(cloud,bank*.975);
    vec3 sheet=vec3(.98,.956,.892);
    vec3 air = mix(vec3(.596,.699,.729),sheet,smoothstep(84.,282.,d));
    air=mix(air,sheet,cloud);
    float mist = haze + cloud*(1.-haze);
    vec3 shade = col*vec3(.665,.712,.734)+vec3(.011,.026,.043);
    ALBEDO = vec3(1.);
    EMISSION = mix(shade,air,mist);
    sunlight = max(col-shade,vec3(0.))*(1.-mist);
}
void light() {
    DIFFUSE_LIGHT += sunlight * .222 * smoothstep(.30,.78,ATTENUATION);
}
