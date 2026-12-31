// Relative ordering of marks in Jeong Seon's Geumgang jeondo.
// Rock needles take upright, tapering strokes. Forested shoulders take rice dots.
// These functions evaluate on 3D surfaces. Shadows, air and the screen pass follow.
uniform bool muk=true;
uniform float sumuk=0.0;

vec3 jang_seed(vec2 cell){
    vec3 u=fract(vec3(cell.xyx)*vec3(.1031,.1030,.0973));
    u+=dot(u,u.yzx+33.33);
    return fract((u.xxy+u.yzz)*u.zyx);
}
vec2 rice(vec2 q,float grain){
    vec2 l=fract(q)-.5;
    vec3 c=jang_seed(floor(q));
    l-=vec2(.21,.42)*(c.xy-.5);
    l.y+=l.x*(.72*c.z-.34)-.47*l.x*l.x+.062;
    vec2 f=l*vec2(2.42+1.12*c.y,4.84+3.1*c.x);
    float v=dot(f,f)-.34*grain;
    float mark=1.-smoothstep(.42,1.22,v);
    return vec2(mark,mark*smoothstep(-.05,.08,l.y));
}
vec2 seal_knife(vec2 q,float split,float dry){
    // Within a vertical cell the nib turns once and lifts off to a hairline.
    vec2 id=floor(q);
    vec3 r=jang_seed(id);
    vec2 l=fract(q)-.5;
    float h=l.y+.5;
    float t=.05+.94*smoothstep(.018,.21,h)*(1.-smoothstep(.32,1.,h));
    float stem=.19*(r.x-.5)+.19*(r.y-.5)*l.y+.052*abs(l.y-.08);
    float x=(l.x-stem-.038*split-.018*dry)/(.034+(.095+.16*r.z)*t);
    float glaze=smoothstep(.04,.19,h)*(1.-smoothstep(.68,.969,h));
    float chisel=smoothstep(-.43,.04,.47*dry+.57*split+r.z-.2);
    float press=(1.-smoothstep(.52,1.05,abs(x)))*glaze;
    float white=(1.-smoothstep(.12,.52,abs(x-.99)))*glaze;
    return vec2(press,white)*chisel;
}
vec3 geology(vec3 c,vec3 p,vec3 n,float d,float wash,float split,float dry,float height_mask,float snow_jun){
    vec2 axis=vec2(dot(p.xz,vec2(.84,.59))+.133*p.y,p.y+.13*p.z);
    float bleed=.73*wash+.47*split+.19*dry;
    vec2 fq=axis+vec2(.46*wash+.077*split,.49*wash);
    vec2 nib=seal_knife(fq*vec2(.57,.059)+.1,split,dry);
    vec2 narrow=seal_knife(vec2(.922*fq.x+.066*p.z,.137*axis.y)+.61,split,dry);
    float aa=1.-smoothstep(.26,.64,length(fwidth(fq.x)));
    vec2 pair=(nib+.73*narrow*aa);
    float stone=1.-smoothstep(.43,.71,n.y+.14*bleed);
    float broken=smoothstep(-.71,-.1,.44*dot(n,vec3(-.69,.06,.65))+bleed);
    float bank=smoothstep(4.,28.,d);
    vec3 ink=vec3(.026,.104,.168)+vec3(.067,.10,.138)*snow_jun;
    vec3 col=mix(c,mix(c*.63,ink,.68),(.48+.19*sumuk)*pair.x*stone*(.64+.36*bank));
    col+=vec3(.217,.193,.137)*pair.y*stone*(.33+.67*broken);
    // Granite tips remain pale against pigment pooling in the joint.
    float ridge=smoothstep(.23,.36,split+.26*wash+.083*dry);
    col=mix(col,col*vec3(1.,.992,.943)+vec3(.104,.086,.055),ridge*stone*.65*broken);
    vec2 contour=vec2(.82*p.x+.54*p.z,p.y+.15*p.z-.25*p.x);
    contour+=vec2(.38*split,.32*wash+.14*split);
    vec2 mi=rice(contour*vec2(.47,.94),dry);
    mi+=.71*rice((contour+vec2(.39,.14))*vec2(.81,1.44),dry);
    float coverage=smoothstep(.25,.55,n.y+.24*wash)*(1.-smoothstep(.9,1.02,n.y-.12*bleed));
    float cluster=smoothstep(-.46,.21,split+.57*wash);
    float clump=coverage*cluster*(.14+.86*bank)*mix(1.,.57,snow_jun)*height_mask;
    vec3 dot_ink=mix(vec3(.019,.121,.121),vec3(.114,.162,.286),snow_jun);
    dot_ink=mix(dot_ink,vec3(.259,.079,.049),smoothstep(.07,.24,col.r-col.g));
    col=mix(col,dot_ink,clamp((.59+.19*sumuk)*mi.x*clump,.0,.78));
    col+=vec3(.096,.129,.072)*mi.y*clump;
    return col;
}
