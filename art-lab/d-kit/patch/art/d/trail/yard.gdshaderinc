// The approach is worn bare where the path fans into the clearing.
// The floor beyond the rope picks up a cooler stone colour from the recess.
vec3 shelter_ground(vec3 c,vec3 p,float grain,float pull,float fibre,bool winter){
    vec2 uv=p.xz-vec2(38.,-359.);
    if(abs(uv.x)>11. || uv.y< -6. || uv.y>19. || p.y>144.)return c;
    float texture_mix=grain*.24+pull*.33+fibre*.15;
    vec2 gate=abs(uv+vec2(.0,1.58));
    float cave=1.-smoothstep(-.17,.54,max(gate.x-2.23,gate.y-2.19)+texture_mix);
    float shadow=1.-smoothstep(.0,.97,max(gate.x-2.6,gate.y-2.53)+.61*texture_mix);
    float heart=1.-smoothstep(.77,1.13,length((uv-vec2(.0,2.1))/vec2(2.48,1.958))+.22*texture_mix);
    float altar=1.-smoothstep(.50,1.04,length((uv-vec2(-7.,3.5))/vec2(1.69,1.76))+.21*texture_mix);
    float line=-.4-.21*uv.y-.89*sin(uv.y*.42);
    float width=1.03+.15*grain+.34*cos(uv.y*.76);
    float track=(1.-smoothstep(-.35,.61,abs(uv.x-line)-width+texture_mix))*smoothstep(1.43,4.52,uv.y)*(1.-smoothstep(10.,17.,uv.y));
    float verge=1.-smoothstep(-.28,.45,abs(uv.y-4.1-.58*sin(uv.x*1.14))-.54+texture_mix);
    verge*=smoothstep(-7.8,-6.66,uv.x)*(1.-smoothstep(-2.,-.15,uv.x));
    float chalk=max(max(track,heart),max(altar,verge*.55));
    float dab=smoothstep(-.114,.07,texture_mix+.084*fibre);
    vec3 earth=mix(vec3(.527,.384,.243),vec3(.785,.654,.42),dab);
    if(winter)earth=mix(vec3(.496,.602,.707),vec3(.831,.896,.954),dab);
    c=mix(c,earth,clamp(chalk*(.86+.25*fibre),0.,1.));
    float lap=1.-smoothstep(.87,1.36,length((uv-vec2(0.,2.21))/vec2(.74,1.09))+.12*texture_mix);
    lap=max(lap,1.-smoothstep(.45,1.34,length(uv-vec2(-7.,3.5))+.19*texture_mix));
    c=mix(c,c*vec3(.51,.55,.72)+vec3(.014,.028,.034),lap);
    c=mix(c,mix(vec3(.137,.224,.28),vec3(.234,.326,.398),dab),cave);
    return mix(c,c*vec3(.43,.58,.67)+vec3(.018,.012,.014),shadow);
}

// Scuffed lanes of bare ochre follow the direction of play at each of the
// three training grounds. The peripheral grass is interrupted, the centre open.
vec3 training_ground(vec3 c,vec3 p,float grain,float pull,float fibre,bool winter){
    vec2 delta=p.xz-vec2(-4.,36.);
    vec2 trail=vec2(.707,-.707);
    vec2 peg=vec2(-10.,42.);
    if(p.x< -106.){
        delta=p.xz-vec2(-153.,-46.);
        trail=vec2(-.292,-.956);
        peg=vec2(-151.,-38.);
    }else if(p.z< -164.){
        delta=p.xz-vec2(1.,-269.);
        trail=vec2(-.596,-.803);
        peg=vec2(5.7,-263.1);
    }
    if(abs(delta.x)>16. || abs(delta.y)>16.)return c;
    vec2 v=p.xz-peg;
    float along=dot(v,trail);
    float across=dot(v,vec2(-trail.y,trail.x));
    float texture_mix=grain*.24+pull*.33+fibre*.15;
    float track=1.-smoothstep(.41,2.52,abs(across+.24*sin(along*.79)+.38*grain)+1.2*texture_mix);
    track*=smoothstep(-5.96,.29,along)*(1.-smoothstep(7.5,13.2,along));
    vec2 warp=vec2(along*.939,across*1.12);
    float middle=length(warp-vec2(5.2,.15));
    float whorl=(1.-smoothstep(.1,2.5,abs(middle-4.8+.55*grain)+.64*texture_mix))*.61;
    float lane=max(track,whorl*smoothstep(-.46,.08,grain+.44*pull));
    float field=smoothstep(.28,.92,lane+texture_mix*.45);
    float stepmark=smoothstep(.42,.85,lane)*(1.-smoothstep(.08,.27,abs(across-.35*sign(sin(4.41*along+.7*grain)))))*smoothstep(.17,.61,sin(8.82*along+pull));
    float ash=smoothstep(.03,.24,pull+.42*fibre);
    vec3 clay=mix(vec3(.546,.376,.232),vec3(.798,.637,.386),ash);
    if(winter)clay=mix(vec3(.385,.559,.714),vec3(.836,.891,.922),ash);
    float toe=1.-smoothstep(.38,1.03,length(v)+.23*texture_mix);
    float ring=1.-smoothstep(.12,.91,min(length(warp-vec2(4.,0.)),length(warp-vec2(6.32,.0)))+.11*texture_mix);
    float mud=smoothstep(.42,.71,texture_mix+.34*pull);
    c=mix(c,clay,clamp(.27*lane+.59*field+.23*mud*lane,.0,1.));
    c=mix(c,c*vec3(.52,.56,.63)+vec3(.026,.034,.051),max(max(toe,ring*.87),stepmark*.5));
    return c;
}
