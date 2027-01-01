// The same pine as the lintel. G selects a cut of the frame, B its wash.
uniform int inscription_row = -1;
uniform sampler2D inscriptions : filter_linear_mipmap_anisotropic, repeat_disable;

vec3 sign_paint(vec3 wood, vec2 st, vec2 band, float hand, float brush){
    float tooth=.054*hand+.044*brush;
    if(band.x<.125) return wood*band.y;
    if(band.x<.375) return (vec3(.075,.385,.341)+tooth+.12*wood)*band.y;
    if(band.x<.625) return (vec3(.91,.635,.275)+tooth+.09*wood)*band.y;
    if(band.x<.875) return SS_INK*band.y;
    // Fine-grained blue-black lacquer. The raised lettering catches light on its top left edge.
    vec3 lacquer=vec3(.048,.083,.115)+.047*wood+tooth*.38;
    vec2 uv=vec2(st.x,(clamp(st.y,0.,1.)+float(inscription_row))*.25);
    float letter=texture(inscriptions,uv).r;
    float ghost=texture(inscriptions,uv-vec2(.004,.0026)).r;
    float lip=texture(inscriptions,uv-vec2(.0016,.0012)).r;
    vec3 chalk=mix(vec3(.995,.897,.682),vec3(1.,.992,.859),1.-lip);
#ifdef SS_MONSOON
    // Under the eaves in the storm the cream paint loses most of its contrast.
    chalk = mix(chalk, vec3(1.16,1.14,1.08), .8);
#endif
    return mix(lacquer*(1.-.81*ghost),chalk+tooth*.55,letter);
}
