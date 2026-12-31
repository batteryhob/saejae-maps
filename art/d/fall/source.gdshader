shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled, depth_draw_never;
uniform sampler2D paper:filter_linear_mipmap,repeat_enable;
uniform int kind=0;
uniform bool winter=false;
#include "res://art/d/fall/sight.gdshaderinc"
#include "res://art/d/fall/runnel.gdshaderinc"
varying vec3 world;
void vertex(){
    float phase=UV2.x*39.;
    float travel=UV.y*8.15-TIME*(winter?.15:2.08);
    float wave=.47*sin(travel*2.7+phase+UV.x*4.)+.36*cos(travel*3.1+phase);
    VERTEX.y+=.018*wave*(1.-smoothstep(-.32,0.,UV.y));
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    vec3 col=yeoul_runnel(world,UV.x,UV.y,TIME*(winter?.22:1.));
    float haze=.115*smoothstep(33.,96.,length(VERTEX))+.35*smoothstep(96.,200.,length(VERTEX));
    ALBEDO=mix(col,vec3(.559,.79,.957),haze);
    // The existing spring bed is up to 1.69 m below the brim. Let the
    // figure remain legible under this little reach without lifting it.
    float show=0.;
    if(yeoul_focus.y>119. && yeoul_focus.y<123.36){
        float depth=world.y-yeoul_focus.y+.96;
        float eye=smoothstep(.04,.33,world.y-CAMERA_POSITION_WORLD.y+.17);
        float body=1.-yeoul_visible(CAMERA_POSITION_WORLD,world);
        show=max(eye*(1.-smoothstep(1.45,5.75,length(VERTEX))),body*smoothstep(.39,1.08,depth));
    }
    ALPHA=1.-.782*show;
}
