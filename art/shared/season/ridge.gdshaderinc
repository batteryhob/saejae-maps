const int wash_rock = 1;
// Treat a wall as overlapping planes, with just one layer of small dry
// strokes. World units come from the cliff mesh or a scaled boulder frame.
// Two pressure changes along each vertical brush, with a split mineral
// highlight on the exposed side. Keep the taper inside its lattice cell.
vec2 chae_chisel(vec2 uv, float tooth, float fine){
    vec2 cell=floor(uv);
    vec3 hash3=fract(cell.xyx*vec3(.1031,.103,.0973));
    hash3+=dot(hash3,hash3.yzx+33.33);
    vec3 r=fract((hash3.xxy+hash3.yzz)*hash3.zyx);
    vec2 df=fract(uv)-.5;
    float t=df.y+.5;
    float roll=abs(t-.27-.3*r.x);
    float tilt=(r.y-.5)*(.17+.37*df.y)+.11*roll;
    float taper=smoothstep(.03,.20,t)*(1.-smoothstep(.36,1.,t));
    float size=(.08+.235*r.x)*taper;
    float x=df.x-tilt+.026*tooth;
    float aa=.012+.48*min(.24,fwidth(uv.x));
    float dark=1.-smoothstep(size-aa,size+aa,abs(x));
    float split=1.-smoothstep(.011,.026+aa,abs(x-size-.027));
    float fade=smoothstep(.04,.31,taper)*(.54+.46*r.z);
    return vec2(dark,split)*fade*fine;
}

vec3 chae_slab(vec2 st, float drift, float fine){
    vec2 axis=vec2(st.x+st.y*drift,st.y);
    // The paper has a directional fibre. Compress its transverse axis to
    // pull the ink downhill. The mip bias removes the printed grain.
    vec2 a=axis*vec2(.033,.011);
    vec2 uv=vec2(a.y+.51*a.x,a.x-.60*a.y);
    float face=texture(paper,uv,2.25).r;
    float split=texture(paper,uv*3.2+vec2(.047*face,.18),1.85).r;
    float edge=texture(paper,uv*vec2(8.7,12.4)+vec2(.028*split,.185),1.1).r;
    vec3 v=clamp((vec3(face,split,edge)-.57)*vec3(4.44,4.,3.7),vec3(-1.),vec3(1.));
    vec2 cut=chae_chisel(axis*vec2(.504,.109)+vec2(.14*v.x,.13*v.y),v.z,fine);
    v.x+=cut.y*.12-cut.x*.27;
    v.z+=cut.y*1.41-cut.x*.99;
    return v;
}
vec3 chae_ridge(vec3 base, vec3 p, vec3 n, float sun, float dry, float mask, float cold){
    vec3 w=n*n;
    w*=w;
    w/=max(.0001,w.x+w.y+w.z);
    float local=1.-smoothstep(.059,.294,length(fwidth(p)));
    vec3 marks=chae_slab(p.zy+vec2(17.,8.),.145,local)*w.x+
               chae_slab(p.xz+vec2(-7.,21.),-.38,local)*w.y+
               chae_slab(p.xy,-.162,local)*w.z;
    // Suppress distant bristle contrast before thresholding, and use a
    // different scale for the blue-black fold and the warm chipped edge.
    float wide=marks.r;
    float joint=marks.g;
    float fleck=marks.b;
    float luma=dot(base,vec3(.256,.632,.112));
    float value=.269+.33*sun+.225*wide+.093*joint+.018*local*fleck+.22*(luma-.36);
    float aa=.028+.52*min(.13,fwidth(value));
    vec3 dark=mix(vec3(.089,.204,.28),vec3(.143,.239,.405),cold);
    vec3 low=mix(vec3(.192,.351,.411),vec3(.234,.363,.554),cold);
    vec3 high=mix(vec3(.383,.51,.547),vec3(.423,.563,.71),cold);
    vec3 quartz=mix(vec3(.682,.681,.613),vec3(.686,.767,.85),cold);
    vec3 slab=mix(dark,low,smoothstep(.193-aa,.193+aa,value));
    slab=mix(slab,high,smoothstep(.444-aa,.444+aa,value));
    slab=mix(slab,quartz,smoothstep(.692-aa,.692+aa,value));
    // A broken, two-sided cut, leaving plenty of open stone between marks.
    float gouge=joint-.32*wide+.15*fleck;
    float edge=.038+.75*min(.32,fwidth(gouge));
    float seam=1.-smoothstep(.044,.094+edge,abs(gouge+.155));
    float lip=1.-smoothstep(.027,.047+edge,abs(gouge-.039));
    float stroke=smoothstep(.04,.48,-wide+.27*fleck+.10*dry)*(.25+.75*local);
    slab=mix(slab,dark*.72,.57*stroke*seam);
    slab+=vec3(.168,.163,.119)*stroke*lip*smoothstep(-.3,.57,sun);
    slab+=.057*wide+.042*joint+.072*local*fleck;
    if(wash_rock==2){
        float shelf=n.y+.235*wide+.128*joint+.039*fleck;
        float moss=smoothstep(.421,.554,shelf)*smoothstep(.051,.41,wide-.36*joint+.074*fleck);
        vec3 jade=mix(vec3(.065,.319,.276),vec3(.191,.579,.292),smoothstep(.11,.23,value));
        jade=mix(jade,vec3(.61,.796,.295),smoothstep(.54,.65,value));
        slab=mix(slab,jade,moss*(1.-.73*cold)*.87);
    }
    float strength=wash_rock==2?.80:.62;
    return mix(base,clamp(slab,vec3(.01),vec3(.985)),mask*strength);
}
