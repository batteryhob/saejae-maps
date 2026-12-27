// Source channel and cliff shading, in metres relative to d_w1.
// We only mix pigment. Never write normals, collision or depth.
float yeoul_dab(vec2 uv){return clamp((texture(paper,uv).r-.57)*3.9,-1.,1.);}
vec3 yeoul_wet(vec3 c,vec3 p,vec3 n,float grain,float dry,float tooth,bool winter){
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
        float vein=yeoul_dab(p.xz*vec2(.761,.517));
        float chips=yeoul_dab(p.xz*vec2(.31,.26)+vein*.031);
        paper_cut=.4*paper_cut+.463*vein+.35*chips;
        float dist=abs(u-centre)-.5*span+.54*paper_cut;
        float fade=smoothstep(-17.48,-14.5,v)*(1.-smoothstep(123.,124.4,p.y));
        float shelf=smoothstep(.13,.98,dist+1.13*paper_cut);
        vec3 stone=mix(vec3(.115,.227,.259),vec3(.328,.556,.554),smoothstep(-.11,.16,paper_cut));
        stone=mix(stone,vec3(.507,.679,.591),smoothstep(.21,.41,chips+.24*tooth));
        stone=mix(stone,vec3(.097,.255,.261),.35*(1.-smoothstep(-.24,.39,dist)));
        if(winter)stone=mix(stone,vec3(.595,.815,.943),.77);
        c=mix(c,stone,fade*(1.-shelf));
        return c;
    }
    if(v< -3. || v>3.18 || p.y>122.1 || p.y<49.8)return c;
    float band=mix(6.7,3.8,smoothstep(89.,121.,p.y));
    float edge=abs(u-16.+1.06*grain)-band;
    float wet=1.-smoothstep(-.74,2.1,edge+1.13*paper_cut);
    float spray=smoothstep(92.,101.,p.y)+(1.-smoothstep(70.,77.,p.y));
    float gloss=step(.16,dry+tooth*.16)*wet;
    vec3 stone=mix(c*vec3(.46,.60,.71),vec3(.133,.432,.451),.46);
    stone+=vec3(.09,.124,.138)*gloss;
    if(winter)stone=mix(stone,vec3(.443,.669,.895),.62);
    float moss=(1.-smoothstep(2.35,7.63,edge-4.1*paper_cut))*smoothstep(-.25,.25,edge);
    moss*=smoothstep(.08,.30,n.y+.29*grain+.23*dry);
    if(!winter)c=mix(c,vec3(.093,.377,.316)+max(0.,paper_cut)*vec3(.425,.332,.015),moss*.65);
    return mix(c,stone,wet*(.21+.53*spray));
}
