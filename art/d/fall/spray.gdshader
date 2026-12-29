shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform sampler2D paper:filter_linear_mipmap,repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
uniform bool winter=false;
uniform int kind=0;
varying float age;
varying float drift;
varying float fade;
void vertex(){
    float phase=UV2.x;
    float radius=UV2.y;
    float tick=TIME*(winter?.26:1.);
    vec3 p=VERTEX;
    vec3 side=INV_VIEW_MATRIX[0].xyz;
    vec3 up=INV_VIEW_MATRIX[1].xyz;
    drift=tick*.017;
    if(kind==1){
        // A crown of accelerating drops, 9.81 m/s².
        float flight=.56+1.51*fract(17.62*phase);
        age=fract(tick/flight+phase*7.);
        float t=age*flight;
        float angle=phase*86.91;
        float speed=1.6+3.45*fract(31.3*phase);
        p+=vec3(sin(angle)*speed*t,4.905*t*(flight-t),cos(angle)*speed*t+.38*t);
        p+=radius*(side*(UV.x+.43*sin(angle)*UV.y)+up*UV.y*(1.+abs(age-.5)*3.42));
    }else if(kind==2){
        age=fract(tick*.26+phase*16.);
        float s=age*3.834;
        float spread=fract(phase*13.39);
        vec3 along=vec3(.94174191,0.,-.336336397);
        vec3 outward=vec3(.336336397,0.,.94174191);
        p+=along*(1.17*(spread-.5)*s+.23*sin(phase*8.+s*1.68));
        p+=outward*s*(3.46+.75*fract(phase*67.));
        p.y-=4.905*s*s;
        float width=radius*(.54+.77*age);
        p+=width*side*(UV.x+.42*sin(phase*27.)*UV.y);
        p+=up*UV.y*width*(1.17+age*7.9);
    }else{
        float k=fract(phase*42.7);
        float big=step(2.1,radius);
        age=fract(tick*(.43+.33*k-.21*big)+phase*8.2);
        // Rooms of vapour broaden as they roll over. Each billow is
        // sampled as a single tapered curl, not a row of circular puffs.
        float hand=sign(p.x+25.);
        p.y+=age*(1.15+1.66*phase+big*1.25);
        p.x+=hand*(.68+1.26*big)*sin(age*1.45)+.22*age;
        p.z+=age*(1.68+phase*1.7);
        float shape=.43+1.12*age;
        p+=radius*shape*(side*(UV.x+hand*UV.y*.105)+up*UV.y*(.56+.31*k));
    }
    VERTEX=p;
    fade=smoothstep(.86,4.,length(p-CAMERA_POSITION_WORLD));
}
void fragment(){
    float radius=length(UV);
    float cycle=sin(PI*age);
    vec3 pos=(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz;
    float show=yeoul_visible(CAMERA_POSITION_WORLD,pos);
    if(kind==1){
        float tapered=length(UV*vec2(1.0+.45*UV.y,1.));
        ALBEDO=mix(vec3(.600,.870,.950),vec3(.990,1.,1.),smoothstep(-.7,.1,UV.y+.43*radius));
        ALPHA=(1.-smoothstep(.578,.854,tapered))*min(1.,cycle*4.)*(winter?.17:.85)*fade*show;
    }else if(kind==2){
        float mark=texture(paper,UV*vec2(.23,.18)+UV2.x+drift).r;
        ALBEDO=vec3(.955,.990,1.);
        ALPHA=(1.-smoothstep(.32,.89,radius+1.17*(mark-.51)))*cycle*(winter?.13:.61)*fade*show;
    }else{
        bool large=UV2.y>2.1;
        float k=fract(UV2.x*42.7);
        vec2 uv=UV*vec2(k>.5?1.:-1.,1.);
        float puff=clamp((texture(paper,uv*.294+UV2.x+drift).r-.57)*4.3,-1.,1.);
        float fibre=clamp((texture(paper,uv*vec2(.67,.58)+UV2.x*2.1-drift).r-.57)*4.3,-1.,1.);
        // Hooks on the sunlit edge of the white puffs, echoing ink cloud
        // ornament; never outline an entire sprite.
        float crest=length(uv-vec2(-.076,.042))-.56;
        crest=min(crest,length(uv-vec2(.33,-.18))-.397);
        crest=min(crest,length(uv-vec2(-.44,-.111))-.387);
        crest=min(crest,length(uv-vec2(.298,.231))-.318);
        vec2 spiral=uv-vec2(.26,.044);
        float r=length(spiral);
        float angle=atan(spiral.y,spiral.x+.0001);
        float curve=r+.139*sin(angle+.67-5.67*r+.5*age);
        float notch=smoothstep(.055,.108,curve)-smoothstep(.132,.182,curve);
        float body=crest+.141*puff+.069*fibre;
        float rim=1.-smoothstep(-.155,.178,body);
        float haze=1.-smoothstep(-.18,.38,crest+.068*puff);
        float wisp=1.-smoothstep(-.052,.017,body);
        float light=smoothstep(-.31,-.067,uv.y+.31*puff-.47*notch);
        // Sunlit vapour. Its underside takes a breath of the sky.
        ALBEDO=mix(vec3(.660,.870,.955),vec3(.980,.995,1.),light);
        float mist=large?.560:.640;
        float pressure=.23*haze+.27*rim+.5*wisp;
        ALPHA=cycle*pressure*mist*(winter?.513:1.)*fade*(.143+.857*show)*(1.-smoothstep(.83,.995,radius));
    }
}
