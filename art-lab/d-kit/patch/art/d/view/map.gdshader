shader_type canvas_item;
render_mode unshaded;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool broad = false;
void fragment(){
    vec4 frag=COLOR;
    float pigment=frag.r;
    float silk=clamp((texture(paper,SCREEN_UV*vec2(4.5,2.1)).r-.57)*4.5,-1.,1.);
    // The existing map has one-channel contours, wall marks, pins and its own fog.
    // Keep their source opacity and location. The player can still spread the sheet.
    vec3 ink=vec3(.039,.099,.149);
    vec3 tone=mix(ink,vec3(.092,.20,.205),smoothstep(.085,.18,pigment));
    tone=mix(tone,vec3(.392,.433,.353),smoothstep(.19,.42,pigment));
    tone=mix(tone,vec3(.846,.674,.363),smoothstep(.40,.70,pigment));
    tone=mix(tone,vec3(1.,.945,.755),smoothstep(.73,.96,pigment));
    tone+=silk*(.019+.019*pigment);
    if(!broad && frag.a<.75 && pigment>.85) tone=vec3(.967,.789,.444);
    COLOR=vec4(tone,frag.a);
}
