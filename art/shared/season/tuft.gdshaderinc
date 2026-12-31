const int wash_grass = 1;
// Treat a whole fan as one stroke. The large value field comes from the
// existing root seeds and unbent hanji coordinates, before wind and LOD.
vec3 tuft_pigment(vec3 base, float role, vec2 uv, float height01, float halfpx,
                  float pool, float wash, float stroke, float key, float red_tint){
    float wide=1.-smoothstep(.064,.31,halfpx);
    float field=.71*pool+.38*wash+.13*stroke;
    float warm=smoothstep(-.40,.41,field);
    float gold=smoothstep(.15,.55,field);
    vec3 root_ink, body_ink, tip_ink;
#ifdef SAJ_RIME
    // Blue-grey stems under snow. Keep the exposed tops warm on the trail.
    root_ink=mix(ink(70,103,158),ink(148,106,65),warm);
    body_ink=mix(ink(159,190,224),ink(235,179,93),warm);
    tip_ink=mix(ink(222,245,255),ink(255,235,174),warm);
#else
    root_ink=mix(ink(9,83,86),ink(33,126,69),warm);
    body_ink=mix(ink(23,165,116),ink(94,206,75),warm);
    tip_ink=mix(ink(73,219,141),ink(173,238,93),warm);
    tip_ink=mix(tip_ink,ink(210,240,94),.50*gold);
    // Warm high-pass tints are multiplied by the host after this step.
    tip_ink.r/=max(1.,.80*red_tint);
#endif
    // Miscanthus has separate leaves, stalks and arched seed sprays.
    if(role>.5){
        root_ink=mix(ink(97,100,103),ink(137,90,54),warm);
        body_ink=mix(ink(176,177,150),ink(232,169,73),warm);
        tip_ink=mix(ink(248,242,215),ink(255,226,137),warm);
        if(role>2.5)body_ink=mix(body_ink,tip_ink,.44);
    }
    // One edge runs out of pigment first. As the blade narrows, collapse
    // both boundaries to a single field tone instead of a bright dotted line.
    float fold=smoothstep(.26-halfpx,.57+halfpx,uv.x+.20*height01+.09*stroke);
    float pressure=height01+wide*(.21*(fold-.5)+.047*key)+.073*field;
    float spread=.039+.34*halfpx;
    float foot=smoothstep(.26-spread,.26+spread,pressure);
    float flick=smoothstep(.68-spread,.68+spread,pressure);
    vec3 stroke_ink=mix(mix(root_ink,body_ink,foot),tip_ink,flick);
    vec3 field_ink=mix(body_ink,tip_ink,role>2.5?.47:.19);
    vec3 paint=mix(field_ink,stroke_ink,wide);
    // In the bolder study the warm shoulder of a tuft holds more yellow.
    if(wash_grass==2)paint=mix(paint,tip_ink,.46*gold*(.58+.42*wide*foot));
    return mix(base,paint,wash_grass==2?.90:.68);
}
