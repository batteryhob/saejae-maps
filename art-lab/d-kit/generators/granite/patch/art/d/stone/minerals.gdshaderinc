// Include INSIDE stone.gdshader after the initial surface mix, before winter.
// New stone groups reserve the negative half of UV2.y. Old stones skip this.
if (UV2.y<-.999) {
    float family=floor(-UV2.y);
    float fleck=fract(-UV2.y)/.875;
    float height=UV2.x;
    float gloss=smoothstep(.15,.43,key+.16*brush);
    float upturn=smoothstep(.23,.89,flatness);
    float grain_hi=.52*vertical+.31*brush+.17*broken;
    float bank_soft=mix(.82,1.,smoothstep(.10,.51,height));
    if (family<1.5) {
        // Fresh, angular fracture faces. Sheet edges stay light and dry.
        vec3 cut_colour=swatch(vec3(54,58,77),vec3(139,118,111),vec3(224,195,150),field+.11*grain_hi);
        float side=.3+.65*smoothstep(.24,.63,fleck+.23*wide);
        float split_rim=smoothstep(.48,.79,grain_hi+.46*key);
        rock=mix(rock,cut_colour,.21+.36*side);
        rock+=vec3(.113,.084,.049)*split_rim;
        rock*=mix(.67,1.08,smoothstep(.04,.67,height));
        surface=mix(rock,green,moss*.63*smoothstep(.16,.47,1.-fleck));
    } else if (family<2.5) {
        // Each pebble carries its own tint. The lower band is wet and dark.
        vec3 cold=swatch(vec3(30,53,83),vec3(63,96,129),vec3(154,182,193),field);
        vec3 jade=swatch(vec3(28,66,79),vec3(68,125,122),vec3(176,207,181),field);
        vec3 umber=swatch(vec3(60,49,60),vec3(149,107,83),vec3(222,181,137),field);
        vec3 ivory=swatch(vec3(83,99,117),vec3(152,165,165),vec3(233,222,193),field);
        vec3 mineral=mix(cold,jade,smoothstep(.21,.32,fleck));
        mineral=mix(mineral,umber,smoothstep(.49,.57,fleck));
        mineral=mix(mineral,ivory,smoothstep(.73,.82,fleck));
        float nick=smoothstep(.809,.907,key+.19*brush)*smoothstep(.68,.92,height);
        rock=mix(rock,mineral,.79)*bank_soft+vec3(.104,.147,.128)*nick;
        rock+=.037*grain_hi;
        surface=mix(rock,green,moss*.39*(1.-smoothstep(.16,.22,fleck)));
    } else if (family<3.5) {
        // Long, inky joint shadows with short, dry granite highlights.
        float runoff=smoothstep(.28,.61,-vertical+.34*wide-.23*brush);
        float weather=smoothstep(.36,.67,grain_hi+.34*key+.12*fleck);
        float edge_dark=(1.-upturn)*runoff;
        rock*=mix(vec3(.57,.612,.773),vec3(1.),1.-.83*edge_dark);
        rock*=mix(.72,1.04,smoothstep(.06,.68,height));
        rock+=vec3(.143,.118,.074)*weather*gloss;
        float tuft=moss*smoothstep(.25,.68,height+.26*vertical+.11*fleck);
        surface=mix(rock,green,.81*tuft);
    } else {
        // Water-polished ledges carry narrow seams along the local X axis.
        float vein=p.z+.068*p.x-.117*p.y-.123*(fleck-.5)+.013*wide+.003*brush;
        float edge_w=clamp(fwidth(vein)*.72,.001,.031);
        float thread=1.-smoothstep(.003,.005+edge_w,abs(vein));
        thread*=smoothstep(-.44,.05,wide+.21*brush)*(1.-smoothstep(.008,.028,edge_w));
        float damp=1.-smoothstep(.37,.84,height+.27*wide+.12*brush);
        vec3 worn=swatch(vec3(25,63,89),vec3(81,123,136),vec3(175,188,183),field+.064*grain_hi);
        rock=mix(rock,worn,.56)*mix(vec3(1.),vec3(.49,.78,.833),damp);
        rock+=vec3(.227,.246,.235)*thread*gloss;
        float tuft=moss*smoothstep(.18,.48,wide+.18*vertical)*(1.-damp);
        surface=mix(rock,green,.69*tuft);
    }
}
