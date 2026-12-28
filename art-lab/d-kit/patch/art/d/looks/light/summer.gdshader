// Summer above the pass. Analytic banks and brush trails live on the sky
// sphere, so the sky follows the view direction and cannot slide with the eye.
// Godot GL Compatibility, paper = hanji.png data texture (not source_color).
shader_type sky;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float azimuth : hint_range(-3.142,3.142) = 0.0;
uniform float elevation : hint_range(-.15,.2) = 0.0;

float mark(vec2 q){
    return clamp((texture(paper,q).r-.57)*4.0,-1.,1.);
}

float dome(vec2 p, float x, float y, float sx, float sy){
    return (1.-length((p-vec2(x,y))/vec2(sx,sy)))*sy;
}

// A swelling line of overlapping cloud towers, with windswept bases.
vec4 cumulus(vec2 p, float variation, vec3 brush){
    float size = .56 + .57 * variation;
    p.y = (p.y-.105)/size;
    p.x *= 1.21-.11*variation;
    p.x += p.y*(.14+.14*variation) + .014*brush.x+.008*brush.y;
    p.x *= sign(variation-.72);
    p.y += .018*brush.x + .008*brush.y+.003*brush.z;
    float base = dome(p,-.04,.055,.52,.057);
    float tower = dome(p,-.084,.210,.142,.173);
    tower = max(tower,dome(p,-.193,.17,.126,.118));
    tower = max(tower,dome(p,-.159,.27,.078,.073));
    tower = max(tower,dome(p,.044,.175,.094,.131));
    tower = max(tower,dome(p,.008,.291,.067,.058));
    tower = max(tower,dome(p,.196,.12,.099,.075));
    tower = max(tower,dome(p,.256,.104,.083,.05));
    tower = max(tower,dome(p,-.300,.115,.084,.085));
    tower = max(tower,dome(p,-.345,.074,.115,.045));
    tower = max(tower,dome(p,-.397,.092,.062,.032));
    tower = max(tower,dome(p,-.444,.138,.047,.021));
    float low = dome(p,-.202,.101,.136,.083);
    low = max(low,dome(p,-.136,.135,.071,.061));
    low = max(low,dome(p,-.008,.114,.10,.043));
    low = max(low,dome(p,.103,.119,.093,.092));
    low = max(low,dome(p,.162,.065,.114,.061));
    low = max(low,dome(p,.321,.073,.093,.043));
    float edge = max(max(tower,low),base);
    float light = p.y*1.7 + .28 - tower*2.85 - p.x*.38;
    light = mix(light,.47 + p.y*2.8 - low*5.7,smoothstep(-.003,.009,low));
    light += dot(brush,vec3(.145,.097,.046));
    float ivory = smoothstep(.575,.675,light);
    float accent = smoothstep(.76,.87,light);
    vec3 tint = mix(vec3(.604,.772,.894),vec3(.833,.925,.951),smoothstep(.26,.39,light));
    tint = mix(tint,vec3(.993,.968,.888),ivory);
    tint = mix(tint,vec3(1.,.997,.971),accent);
    tint += dot(brush,vec3(.021,.017,.024));
    return vec4(tint,smoothstep(-.002,.003,edge));
}

void sky(){
    vec3 d = EYEDIR;
    d.xz = mat2(vec2(cos(azimuth),sin(azimuth)),vec2(-sin(azimuth),cos(azimuth)))*d.xz;
    float h = max(0.,d.y);
    float y = d.y - elevation;
    // Projection of the fibres is continuous at the panorama seam and poles.
    vec2 uv = vec2(d.x+.24*d.y-.316*d.z, d.y+.22*d.z+.11*d.x);
    vec2 uv2 = vec2(.94*d.z+.23*d.x, .6*d.y-.92*d.x);
    float painted = smoothstep(.024,.34,abs(dot(d,vec3(.39,-.07,.91))));
    float bloom = mix(mark(uv2*.91),mark(uv*.81),painted);
    float drag = mix(mark(uv2*2.7),mark(uv*vec2(2.64,3.15)+vec2(.13,.01)),painted);
    float fibre = mix(mark(uv2*8.32),mark(uv*8.64+d.z*.25),painted);
    float glaze = bloom*.012 + drag*.009 + fibre*.011;
    vec3 blue = mix(vec3(.68,.872,1.),vec3(.128,.555,.97),smoothstep(-.075,.311,h));
    blue = mix(blue,vec3(.064,.338,.72),smoothstep(.165,1.,h));
    float glow = max(0.,dot(d,normalize(vec3(-.386,.734,.559))));
    blue += pow(glow,9.)*vec3(.085,.089,.045);
    // High trailing dry brush strokes and the much smaller banks on the horizon.
    vec2 veils = vec2(d.x*.71+d.z*.37,d.y+.13*d.x-.1*d.z+.053*bloom+.018*drag);
    float sweep = mark(veils*vec2(.54,5.91));
    float bristle = mark(veils*vec2(.94,9.7)+.018*fibre);
    float streak = .65*sweep+.27*bristle+.32*bloom+.10*fibre;
    float wisp = .115*smoothstep(.22,.62,streak)+.18*smoothstep(.66,.8,streak);
    blue = mix(blue,vec3(.978,.991,.976),wisp*(1.-smoothstep(.58,.93,h)));
    if (y < .66 && y > -.055) {
        float angle = atan(d.x,-d.z);
        // Small pools of distant light tucked below the main banks.
        float foot = .096 + .021*sin(7.*angle) + .012*cos(11.*angle) + .023*bloom;
        float shoals = .046*sqrt(abs(.45+.45*cos(17.*angle)+.16*sin(23.*angle)));
        float beach = abs(y-foot-.021*drag-.014*fibre)-shoals;
        float glimmer = smoothstep(-.012,.003,-beach)*smoothstep(.032,.132,y);
        blue = mix(blue,vec3(.968,.979,.958),glimmer*.58);
        
        float lane = angle * (6./TAU) + .43;
        float index = mod(floor(lane),6.);
        float variation = .5+.5*cos(index*2.0943951+index*3.14159265+.54);
        float v = y-.055*variation-.066*sin(index*2.0943951);
        float side = fract(lane)-.5;
        vec4 mass = cumulus(vec2(side, v), variation, vec3(bloom,drag,fibre));
        float fray = 1.-smoothstep(.45,.5,abs(side)+.017*drag+.016*fibre);
        fray *= 1.-smoothstep(.48,.50,abs(side));
        float horizon = smoothstep(.028,.22,y);
        blue = mix(blue,mass.rgb,mass.a*fray*horizon);
        float w = v-.115+.058*side+.054*sin(angle*7.)+.013*bloom+.006*drag;
        float tail = (1.-smoothstep(.002,.022,abs(w)+.009*bristle)) * smoothstep(.1,.46,side);
        blue = mix(blue,vec3(.986,.985,.931),tail*horizon*.83*fray);
    }
    // High-troposphere trailing brush flicks aligned with the wind.
    float scroll = d.y - .532 + .195*sin(4.*d.z-.45*d.x) + .009*bloom+.009*drag;
    float feather = 1.-smoothstep(.0,.017,abs(scroll)+.014*bristle);
    float trail = 1.-smoothstep(.0,.014,abs(scroll-.042+.063*d.x)+.016*bristle);
    float head = smoothstep(.44,.846,d.z-.13*d.x) + smoothstep(.36,.955,-d.x-.21*d.z);
    blue = mix(blue,vec3(.96,.977,.95),clamp(.16*feather+.24*trail,0.,1.)*head);
    COLOR = blue + vec3(glaze*.7);
}
