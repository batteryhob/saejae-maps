// A tapered, split ink mark, stamped in the trunk's UV frame. V runs
// along the limb, so a fork redirects the marks along the new branch.
vec2 bark_stamp(vec2 grid, float phase, float load){
    vec2 cell=floor(grid);
    vec2 nib_xy=fract(grid)-.5;
    vec3 rnd=fract(vec3(cell.xyx)*vec3(.1031,.1030,.0973)+phase);
    rnd+=dot(rnd,rnd.yzx+33.33);
    vec2 seed=fract((rnd.xx+rnd.yz)*rnd.zy);
    nib_xy.x+=.26*(seed.x-.5)+nib_xy.y*(seed.y-.5)*.49;
    nib_xy.y+=.21*(seed.y-.5);
    float width=(.052+.106*seed.y)*(1.-smoothstep(.03,.38,abs(nib_xy.y)));
    float aa=clamp(.6*fwidth(grid.x),.012,.22);
    float dry=.041*load;
    float press=1.-smoothstep(width-aa,width+aa,abs(nib_xy.x+dry));
    float edge=1.-smoothstep(.017-aa,.05+aa,abs(nib_xy.x+width+.057+dry));
    return vec2(press,edge)*smoothstep(.018,.087,width)*(1.-smoothstep(.18,.48,aa));
}
vec3 bark_marks(vec3 source, vec2 uv, vec3 anchor, float sunward, float tooth, float metres){
    vec2 fibre=uv*vec2(12.,2.8);
    float shift=fract(dot(anchor.xz,vec2(.127,.35)));
    vec2 stamp=bark_stamp(fibre,shift,tooth);
    if(look_bark==2)stamp+=.83*bark_stamp(fibre*vec2(1.63,.69)+vec2(.33,.51),.61+shift,-tooth);
    float hi=smoothstep(-.16,.62,sunward+tooth*.18);
    vec3 cut=mix(source,vec3(.082,.069,.154),.68*min(stamp.x,1.));
    cut=mix(cut,vec3(.968,.703,.354),min(stamp.y,.95)*(.34+.37*hi));
    return mix(source,cut,1.-smoothstep(6.,23.,metres));
}
