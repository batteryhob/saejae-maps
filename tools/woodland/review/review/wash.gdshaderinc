// Ambient wash and relief on world-space surfaces, before engine shadow lighting.
vec3 sj_wash(vec3 sj_ink,vec3 sj_p,vec3 sj_n,vec3 sj_view_ray){
    float sj_facing = dot(sj_n,SJ_L);
    float sj_open = smoothstep(-.19,.82,sj_facing);
    float sj_key = smoothstep(.18,.93,sj_facing);
    float sj_lit = smoothstep(.06,.68,dot(sj_ink,vec3(.29,.57,.14)));
    float sj_rim = pow(1.-clamp(abs(dot(sj_n,-sj_view_ray)),0.,1.),3.);
    vec3 sj_surface = sj_ink*SJ_SHADE;
    sj_surface += SJ_RIM * SJ_TINT * (.16+sj_lit*.84) * (.24*sj_open+.47*sj_key+.52*sj_rim*sj_open);
    float sj_meters = length(sj_p);
    float sj_gauze = smoothstep(13.,128.,sj_meters);
    float sj_pool = max(0.,dot(sj_view_ray,SJ_L));
    vec3 sj_haze = mix(SJ_FOG,SJ_EDGE,.35*pow(sj_pool,5.));
    float sj_glow = smoothstep(8.,62.,sj_meters) * pow(sj_pool,10.)*SJ_RIM;
    vec3 sj_distant = mix(sj_surface,sj_haze,SJ_WEIGHT*sj_gauze*(.36+.45*sj_lit));
    return sj_distant + sj_glow*SJ_TINT*.40;
}
