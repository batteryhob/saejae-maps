// Artist's display RGB palette. Targets are *not* historical pigment measurements.
// Three marks: coloured sumi, malachite/turquoise and opaque mineral light.
// The grouping is luminance-preserving only at t=0. Shadow inks are chromatic.
uniform bool muk=true;
uniform float sumuk=0.0;
vec3 chaesaek(vec3 c,float dry,float flow,float fiber,float hard,float stroke,float amount){
    float y=dot(c,vec3(.263,.62,.117));
    float dark=1.-smoothstep(.195,.52,y+.02*dry);
    float chrom=max(c.r,max(c.g,c.b))-min(c.r,min(c.g,c.b));
    float green=smoothstep(-.04,.15,c.g-c.r)*smoothstep(-.04,.31,c.g-c.b);
    float cool=smoothstep(.04,.21,c.b-c.r)*(1.-green);
    float warm=smoothstep(.063,.29,c.r-c.b);
    float red=warm*smoothstep(.048,.27,c.r-c.g);
    float leaf=smoothstep(.069,.31,chrom)*green;
    float sea=smoothstep(.05,.35,chrom)*cool;
    float tone=y+.018*dry+.016*flow;
    // In the half-tones, paint a cool opaque layer then wipe it back for light.
    vec3 blue=mix(vec3(.038,.136,.254),vec3(.061,.368,.543),smoothstep(.21,.43,tone));
    blue=mix(blue,vec3(.324,.674,.804),smoothstep(.43,.62,tone));
    blue=mix(blue,vec3(.772,.882,.944),smoothstep(.63,.86,tone));
    vec3 jade=mix(vec3(.017,.124,.144),vec3(.035,.369,.309),smoothstep(.2,.35,tone));
    jade=mix(jade,vec3(.082,.603,.421),smoothstep(.34,.51,tone));
    jade=mix(jade,vec3(.454,.82,.313),smoothstep(.55,.65,tone));
    jade=mix(jade,vec3(.918,.912,.398),smoothstep(.73,.89,tone));
    vec3 clay=mix(vec3(.36,.095,.077),vec3(.876,.16,.081),smoothstep(.19,.42,tone));
    clay=mix(clay,vec3(1.,.385,.062),smoothstep(.39,.55,tone));
    clay=mix(clay,vec3(1.,.828,.306),smoothstep(.56,.78,tone));
    vec3 dye=mix(c,jade,.63*leaf);
    dye=mix(dye,blue,.58*sea);
    dye=mix(dye,clay,.33*red*smoothstep(.12,.53,c.g-c.b+.19));
    // Yellow light, celadon understory, almost-black indigo folds.
    vec3 soot=mix(vec3(.028,.079,.149),vec3(.104,.055,.098),warm);
    dye=mix(dye,soot,clamp(.19*dark+.34*stroke,0.,.66));
    float tier=4.75*(tone+.023*fiber);
    float band=(floor(tier)+smoothstep(.37,.59,fract(tier)))/4.75;
    float mask=smoothstep(.13,.41,y)*(1.-smoothstep(.79,.99,y));
    dye+=(band-y)*vec3(.71,.64,.54)*mask*(1.-.75*hard);
    float dry_white=smoothstep(.7,.925,y-.017*flow);
    dye=mix(dye,dye*vec3(.989,.985,.975)+vec3(.04,.031,.011),dry_white);
    return mix(c,dye,clamp((.94+.23*sumuk)*amount,0.,1.));
}
