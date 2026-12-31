// D. The surveyed bank is encoded in eight-centimetre steps around 0.5.
uniform sampler2D site : filter_linear,repeat_disable;
uniform sampler2D wash_field : filter_linear,repeat_disable;
uniform bool freeze=false;

// A broken silt wash darkens where it reaches the water.
vec3 stream_paint(vec3 col, float margin, float lay, float tooth, float dry){
    float bank=(margin-.5)*20.;
    vec3 silt=mix(vec3(.640,.690,.690),vec3(.885,.840,.715),smoothstep(-.55,.60,dry+.25*tooth));
    float belt=smoothstep(.40,.60,smoothstep(-1.9,-.35,bank)+.17*tooth+.24*dry);
    vec3 earth=mix(col,silt,.88*lay*belt);
    float soak=smoothstep(.42,.60,smoothstep(-.86,.02,bank)+.19*tooth+.12*dry);
    return mix(earth,earth*vec3(.530,.715,.890),lay*soak);
}
