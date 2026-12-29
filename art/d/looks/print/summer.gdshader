shader_type sky;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform float azimuth : hint_range(-3.142,3.142) = 0.0;
uniform float elevation : hint_range(-.15,.2) = 0.0;
// Ochre reserve and vermilion sun. Curling banks are stamped in the sky dome.
float arch(vec2 q,float x,float y,float a,float b){
    return (1.-length((q-vec2(x,y))/vec2(a,b)))*b;
}
float cloud(vec2 q){
    float body=max(arch(q,-.134,.043,.19,.043),arch(q,.046,.023,.27,.024));
    body=max(body,arch(q,-.053,.091,.115,.087));
    body=max(body,arch(q,.074,.059,.089,.056));
    body=max(body,arch(q,-.201,.049,.084,.057));
    body=max(body,arch(q,.179,.037,.091,.03));
    return max(body,arch(q,.071,-.011,.396,.012));
}
void sky(){
    vec3 d=EYEDIR;
    d.xz=mat2(vec2(cos(azimuth),sin(azimuth)),vec2(-sin(azimuth),cos(azimuth)))*d.xz;
    float y=d.y-elevation;
    vec3 cream=vec3(.996,.919,.730);
    float paper_mark=texture(paper,vec2(d.x+.45*d.z,d.y-.23*d.x)).r-.57;
    vec3 base=mix(vec3(.978,.795,.521),vec3(.243,.639,.686),smoothstep(.007,.38,y));
    base=mix(base,vec3(.065,.195,.349),smoothstep(.325,.95,y));
    float radius=distance(d,normalize(vec3(-.09,.118,1.)));
    base=mix(base,cream,1.-smoothstep(.057,.06,radius));
    base=mix(base,vec3(.926,.221,.095),1.-smoothstep(.053,.055,radius));
    if(y<.655 && y>-.042){
        float az=atan(d.x,-d.z);
        float k=az*6./TAU+.165;
        float id=mod(floor(k),6.);
        vec2 q=vec2(fract(k)-.5,y-.163-.044*sin(id*3.47));
        q.y+=.007*sin(8.*az)+.006*paper_mark;
        float mass=cloud(q);
        float line=cloud(q+vec2(.007,-.009));
        base=mix(base,vec3(.105,.391,.49),smoothstep(-.004,.001,mass));
        base=mix(base,cream,smoothstep(-.002,.001,line));
        float vein=min(abs(mass-.024),abs(mass-.037));
        base=mix(base,vec3(.755,.779,.612),.64*(1.-smoothstep(.0008,.003,vein))*smoothstep(.003,.051,q.y));
        float sweep=y-.342-.059*sin(4.*az)-.038*cos(7.*az);
        float reed=abs(sweep)+.009*sin(8.*az)+.003*paper_mark;
        base=mix(base,cream,.86*(1.-smoothstep(-.001,.0035,reed)));
    }
    COLOR=base+.012*paper_mark;
}
