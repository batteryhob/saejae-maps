// Source channel and cliff shading, in metres relative to d_w1.
// We only mix pigment. Never write normals, collision or depth.
// The rock beside the fall takes the darkest indigo of the valley, so that the
// water between reads as pure light. Every indigo here has the luminance of the
// grey ink it replaces. The gradation on both sides is the same, only in colour.
float yeoul_dab(vec2 uv){return clamp((texture(paper,uv).r-.57)*3.9,-1.,1.);}
// Where the lawn meets the cliff. Turf climbs the rock in uneven tongues and the rock
// lays a cool, broken shade back over the lawn, so that no ruled line is left between
// the two. It stays below the height of a man. Beside the fall it dies out, and the
// indigo of the wet rock still goes straight down to the pool.
vec3 yeoul_foot(vec3 c,vec3 p,vec3 n,float dry,float tooth){
    if(abs(p.x)>47. || p.z> -130. || p.z< -156. || p.y<47.4 || p.y>52.6) return c;
    float v=min(dot(p.xz-vec2(-16.,-150.),vec2(.336336,.941742)),
            min(dot(p.xz-vec2(-16.,-150.),vec2(-.062378,.998053)),
                dot(p.xz-vec2(16.,-148.),vec2(-.393919,.919145))));
    float gap=abs(p.x+27.6);
    float away=smoothstep(5.,8.5,gap);
    float rock=1.-smoothstep(.55,.72,n.y);
    float run=p.x+.34*p.z;
    float lobe=.6*sin(.47*run+3.46)+.4*sin(1.13*run-.7);
    float tuft=yeoul_dab(vec2(run*.23,.31+p.y*.045));
    float hair=yeoul_dab(vec2(run*.71,.12+p.y*.11));
    float rise=p.y-49.78+1.15*(1.-smoothstep(2.,12.,gap));
    float damp=rock*(1.-smoothstep(.1,2.4,rise+.5*lobe+.4*dry));
    c=mix(c,c*vec3(.64,.79,.88),.52*damp*away);
    float top=.52+.44*lobe+.42*tuft+.26*hair;
    float turf=rock*(1.-smoothstep(top-.16,top+.07,rise));
    vec3 moss=mix(vec3(.110,.400,.290),vec3(.420,.700,.260),smoothstep(-.35,.55,hair+.5*tuft-.5*rise));
    c=mix(c,moss,.86*turf*away);
    float hem=(1.-rock)*(1.-smoothstep(1.2,4.2,v+.9*dry+.5*lobe+.35*tooth));
    return mix(c,c*vec3(.50,.73,.78),.58*hem*away);
}
vec3 yeoul_wet(vec3 c,vec3 p,vec3 n,float grain,float dry,float tooth,bool frozen){
    if(!frozen)c=yeoul_foot(c,p,n,dry,tooth);
    if(p.x< -48. || p.x> -8. || p.z> -132. || p.z< -168. || p.y<49.78 || p.y>125.2) return c;
    vec2 delta=p.xz+vec2(44.,140.);
    float u=dot(delta,vec2(.94174191,-.336336397));
    float v=dot(delta,vec2(.336336397,.94174191));
    float paper_cut=.40*grain+.23*dry+.22*tooth;
    if(v<.65 && p.y>119.81){
        float t=clamp((v+16.53)/15.05,0.,1.);
        float turn=sin(3.14159265*t);
        float centre=16.42+1.98*(1.-smoothstep(.17,.61,t))-.51*sin(t*12.7-5.)*turn;
        float span=5.1-1.6*smoothstep(.15,.43,t)+3.23*smoothstep(.57,.98,t)+.44*sin(t*16.8)*turn;
        // The last metres narrow to the actual lip. Fade in on the shelf,
        // beyond the switchback where the surveyed banks turn sideways.
        float neck=smoothstep(-2.54,.29,v);
        centre=mix(centre,16.86,neck);
        span=mix(span,4.38,neck);
        float vein=yeoul_dab(p.xz*vec2(.761,.517));
        float chips=yeoul_dab(p.xz*vec2(.31,.26)+vein*.031);
        paper_cut=.4*paper_cut+.463*vein+.35*chips;
        float dist=abs(u-centre)-.5*span+.54*paper_cut;
        float fade_in=smoothstep(-9.,-6.8,v+.35*paper_cut)*(1.-smoothstep(123.,124.4,p.y));
        float shelf=smoothstep(.13,.98,dist+1.13*paper_cut);
        vec3 stone=mix(vec3(.075,.205,.330),vec3(.345,.520,.650),smoothstep(-.11,.16,paper_cut));
        stone=mix(stone,vec3(.800,.715,.560),smoothstep(.21,.41,chips+.24*tooth));
        stone=mix(stone,vec3(.060,.190,.310),.35*(1.-smoothstep(-.24,.39,dist)));
        // The lip apron runs nearly level over a triangulated rock shelf.
        // Leave a broken silver edge only where that shelf breaks the surface.
        float waterline=mix(121.68,121.48,clamp((v+10.18)/10.47,0.,1.));
        float fringe=(1.-smoothstep(.0,.13,abs(p.y-waterline)))*(1.-smoothstep(-.22,.19,dist));
        vec3 silver=mix(vec3(.41,.57,.60),vec3(.91,.97,.94),smoothstep(-.27,.20,paper_cut));
        stone=mix(stone,silver,fringe);
        if(frozen)stone=mix(stone,vec3(.745,.885,.985),.77);
        return mix(c,stone,fade_in*(1.-shelf)*mix(.86,.43,smoothstep(.0,.68,dist)));
    }
    if(v< -3. || v>3.18 || p.y>122.1 || p.y<49.8)return c;
    float band_half=mix(6.7,3.8,smoothstep(89.,121.,p.y));
    float edge=abs(u-16.+1.06*grain)-band_half;
    float seat=(1.-smoothstep(1.9,3.18,abs(v)))*smoothstep(49.8,55.,p.y)*(1.-smoothstep(116.,122.,p.y));
    float soak=(1.-smoothstep(.3,12.5,edge+2.4*paper_cut))*seat;
    // One even pull of deep indigo. The strokes of the wall go quiet here, so that
    // the only thing falling is the water.
    vec3 calm=mix(vec3(.110,.275,.420),vec3(.185,.365,.520),smoothstep(-.5,.6,grain));
    c=mix(c,mix(c*vec3(.300,.490,.680),calm,.35+.60*soak),.88*soak);
    float wet=1.-smoothstep(-.74,2.1,edge+1.13*paper_cut);
    float spray=smoothstep(92.,101.,p.y)+(1.-smoothstep(70.,77.,p.y));
    float gloss=step(.16,dry+tooth*.16)*wet;
    vec3 stone=mix(c*vec3(.420,.570,.740),vec3(.045,.165,.265),.58);
    stone+=vec3(.060,.122,.165)*gloss;
    if(frozen)stone=mix(stone,vec3(.560,.770,.950),.62);
    float moss=(1.-smoothstep(2.35,7.63,edge-4.1*paper_cut))*smoothstep(-.25,.25,edge);
    moss*=smoothstep(.08,.30,n.y+.29*grain+.23*dry);
    if(!frozen)c=mix(c,vec3(.070,.330,.215)+max(0.,paper_cut)*vec3(.390,.370,.020),moss*.62);
    return mix(c,stone,wet*min(.90,.34+.56*spray));
}
