const int wash_air = 1;
// Low saddles take pale mineral blue. Upper shoulders keep a deeper blue
// even at the same distance. Preserve the foreground and rose silhouettes.
vec3 chae_depth(vec3 base, vec3 point_ws, float d){
    float middle=smoothstep(14.,55.,d);
    float far_bank=smoothstep(58.,159.,d);
    float far_peak=smoothstep(174.,375.,d);
    float y=clamp(dot(base,vec3(.26,.64,.10)),.0,1.);
    vec3 blue=mix(vec3(.069,.247,.397),vec3(.424,.773,.87),smoothstep(.07,.62,y));
    blue=mix(blue,vec3(.885,.942,.99),smoothstep(.56,.96,y));
    float red=smoothstep(.045,.31,base.r-base.g);
    vec3 dye=mix(base,blue,middle*(.40-.21*red+.105*far_bank));
    float altitude=point_ws.y+3.1*sin(.068*point_ws.x-.027*point_ws.z)+1.85*sin(.095*point_ws.z+.053*point_ws.x);
    float banks=1.-smoothstep(.4,16.,min(abs(altitude-33.),abs(altitude-87.)));
    float lightwell=smoothstep(35.,99.,d)*banks;
    vec3 lapis=mix(vec3(.356,.65,.854),vec3(.72,.878,.968),y);
    dye=mix(dye,lapis,.136*far_bank+.09*far_peak);
    return mix(dye,vec3(.741,.894,.958),lightwell*(wash_air==2?.37:.105));
}
