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
    vec3 meadow = lay(vec3(44,119,79),vec3(103,177,76),vec3(176,207,92),level);
    if (autumn) meadow=lay(vec3(70,108,66),vec3(148,158,76),vec3(213,194,81),level);
    vec3 earth = lay(vec3(123,94,58),vec3(185,136,80),vec3(216,179,116),.51+.7*brush+.37*(key-.64));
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
    float plane = .343 + .34*key + cut;
    vec3 granite = lay(vec3(46,83,111),vec3(95,139,161),vec3(193,206,194),plane);
    granite += .056*dry+.033*split+.029*wash;
    granite = mix(granite, vec3(.12,.25,.34), .45*smoothstep(.71,.91,-split-.29*dry));
    float angle = n.y+.104*massif+.077*split+.051*stroke;
    float rim = smoothstep(.47,.59,angle);
    vec3 moss = lay(vec3(24,92,81),vec3(49,135,90),vec3(139,181,91),.286+.37*key+brush);
    if(autumn){
        granite = mix(granite,lay(vec3(54,75,93),vec3(170,77,52),vec3(250,122,56),plane),smoothstep(.47,.67,key+.185*split)*mix(.08,.99,smoothstep(-3.,27.,p.x)));
        moss = lay(vec3(36,80,74),vec3(81,115,65),vec3(192,173,68),.38+.35*key+brush);
    }
    vec3 rock = mix(granite,moss,rim*(wall ? .56 : .84));
    float lawn = wall ? ledge : smoothstep(.72,.812,angle)*COLOR.a;
    vec3 col = mix(rock,field,lawn);
    col *= .69+.31*COLOR.r;

    // Mist pools around the valley floors, leaving bright crests legible.
    float valley = p.y-4.*massif-2.8*wash;
    float ribbons = 1.-smoothstep(1.,10.,min(abs(valley-28.),abs(valley-91.)));
    float haze = .2*smoothstep(13.,60.,d) + .31*smoothstep(55.,152.,d)
               + .24*smoothstep(125.,320.,d);
    float cloud = ribbons*smoothstep(25.,103.,d)*.73;
    cloud*=.46+.53*smoothstep(-.23,.22,massif+.31*split);
    float bank=(1.-smoothstep(1.,27.,abs(valley-55.+9.*massif)))*smoothstep(32.,81.,d);
    cloud=max(cloud,bank*.79);
    vec3 air = mix(vec3(.42,.654,.84),vec3(.88,.96,.99),cloud);
    float mist = haze + cloud*(1.-haze);
    float sunshine=.71+.29*smoothstep(-.19,.01,wash+.35*stroke+.15*tooth);
    col=col*(.93+.13*sunshine)+vec3(.012,.01,-.017);
    vec3 shade = col*vec3(.59,.685,.81)+vec3(.021,.055,.14);
    shade=mix(shade,col,sunshine*.186);
    if (autumn) shade = mix(shade,col,.18);
    
    ALBEDO = vec3(1.);
    EMISSION = mix(shade,air,mist);
    sunlight = max(col-shade,vec3(0.))*(1.-mist);
}
void light() {
    DIFFUSE_LIGHT += sunlight * .195 * smoothstep(.30,.78,ATTENUATION);
}
