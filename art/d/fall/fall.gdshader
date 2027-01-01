// The fall is sunlit white, the brightest thing in the valley. The dark is on the
// rock beside it. The sky shows in its folds and in the seams between two bodies of
// water, and the last third goes up into mist.
shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
uniform bool winter=false;
varying vec3 world;
#include "res://art/shared/hydro/sansu_water.gdshaderinc"
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/d/fall/runnel.gdshaderinc"
void vertex(){
    float t=UV.y;
    float phase=UV2.x*39.;
    float travel=t*8.15-TIME*(winter?.15:2.08);
    float wave=.47*sin(travel*2.7+phase+UV.x*4.)+.36*cos(travel*3.1+phase);
    VERTEX.x+=wave*(winter?.025:.135)*smoothstep(.0,.49,t);
    VERTEX.z+=.073*wave*smoothstep(.0,.12,t);
    // The body narrows once below the lip and opens towards the basin.
    float open=smoothstep(.10,.55,t)*(.13*sin(t*8.3+phase)+.30*t*t-.09);
    VERTEX+=vec3(.94174191,0.,-.336336397)*((UV.x-.5)*UV2.y*open);
    world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
    float t=UV.y;
    float a=UV.x;
    float phase=UV2.x;
    float x=(a-.5)*UV2.y;
    float dist=length(VERTEX);
    float clock=TIME*(winter?.22:1.);
    float edge=abs(a-.5)*2.;
    float crest=1.-smoothstep(.0,.121,t);
    float branch=smoothstep(.03,.54,t);
    float fringe=smoothstep(.43,1.,edge);
    float head=t-.257*clock;
    vec3 col=vec3(0.);
    vec3 surface=vec3(0.);
    // UV.y runs with the root of the drop, so equal steps are falling water.
    float sway=ss_tide(vec2(x*.09+phase,t*.61-.05*clock));
    vec2 hair=ss_current(vec2(x*1.25+.75*sway*branch+phase*7.,t*10.5),clock,.86);
    if(t<.121)surface=yeoul_runnel(world,TIME);
    // A gravity-spaced paint coordinate keeps detached marks moving at
    // nearly 9.81m/s². Wider planar shadows separate individual falls.
    vec2 st=vec2(x,head);
    float scroll=ss_tide(st*vec2(.082,.20)+vec2(.34,.80)*phase);
    float swirl=ss_tide(st*vec2(.119,.62)+.008*scroll+vec2(.69,.51)*phase);
    float form=x+.078*scroll+.073*swirl+.134*sin(t*16.+phase*21.);
    float pearl=ss_tide(vec2(form*.24+phase,head*.95+.007*swirl));
    float tip=ss_tide(vec2(form*.74+phase*.47,head*2.39+.006*pearl));
    float fibre=ss_tide(vec2(form*1.108-.072*phase,head*5.13+.016*tip));
    float feather=.46*swirl+.32*scroll+.22*pearl+.1*tip;
    // Two values of paper. The cooler one only where the sheet folds back.
    float fold=.62*feather+.30*sway+.20*(phase-.45);
    vec3 back=winter?vec3(.620,.815,.965):vec3(.600,.855,.955);
    col=mix(back,SS_FOAM,smoothstep(-.34,.02,fold));
    // Each strand turns away from the sun on one side. One thin celadon wash
    // there keeps the strands apart without taking the white off the fall.
    float lee=smoothstep(.52,.80,a+.17*swirl+.10*tip)*(1.-.75*smoothstep(.55,.92,t));
    col=mix(col,winter?vec3(.500,.745,.935):vec3(.420,.765,.900),.52*lee);
    col=mix(col,vec3(.300,.640,.830),.62*hair.y*(1.-.72*smoothstep(.52,.92,t)));
    col=mix(col,vec3(.190,.540,.740),.34*smoothstep(.62,1.,edge)*smoothstep(-.1,.4,-tip)*(1.-smoothstep(.5,.85,t)));
    // 흰 면에 묽은 먹 골 몇 줄이 선다. 골은 뒤의 바위 턱에 붙박여 있고, 떨어지는 물이 그 위를 지나며 군데군데 끊는다.
    float along=dot(world.xz,vec2(.94174191,-.336336397));
    float rock=clamp((textureLod(paper,vec2(along*.235+.07*phase,world.y*.0105),2.2).r-.57)*6.5,-1.,1.);
    float rill=ss_tide(vec2(along*.62+.31*phase,.021*world.y+.55*head));
    float open_=branch*(1.-.70*smoothstep(.72,.97,t));
    float lift=smoothstep(-.42,.20,rill+.55*tip);
    col=mix(col,winter?vec3(.470,.660,.830):vec3(.430,.650,.755),.60*open_*mix(.35,1.,lift)*smoothstep(.20,.50,-rock-.26*rill));
    col=mix(col,winter?vec3(.300,.480,.660):vec3(.185,.370,.480),.62*open_*lift*smoothstep(.48,.70,-rock-.30*rill));
    col+=.012*pearl+.010*tip;
    if(t>.038){
        float show=yeoul_visible(CAMERA_POSITION_WORLD,world);
        if(show<clamp(.467+.34*tip+.24*fibre+.14*swirl,.06,.94))discard;
    }
    float erosion=.134*swirl+.118*scroll+.107*pearl+.083*tip+.044*fibre;
    // Split a dry edge into the rim just after it turns, keeping the crest whole.
    float split=smoothstep(.036,.16,t)*(1.-smoothstep(.20,.42,t));
    float cut=edge+erosion*1.35*branch+.13*branch+split*(.055+.065*tip+.050*fibre);
    if(cut>1. || (t>.22 && feather+.247*tip<-.62+.48*fringe*branch)) discard;
    col=mix(col,surface,crest);
    vec4 veil=ss_veil(world,dist);
    // The foot dissolves before it reaches the basin.
    col=mix(col,vec3(.930,.980,.995),.70*smoothstep(.70,.98,t));
    ALBEDO=mix(col,veil.rgb,mix(.55,1.,crest)*veil.a);
}
