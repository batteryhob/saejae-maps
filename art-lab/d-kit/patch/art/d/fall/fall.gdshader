shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
uniform bool winter=false;
uniform int kind=0;
varying vec3 world;
#include "res://art/d/fall/runnel.gdshaderinc"
void vertex(){
    float t=UV.y;
    float phase=UV2.x*39.;
    float travel=t*8.15-TIME*(winter?.15:2.08);
    float wave=.47*sin(travel*2.7+phase+UV.x*4.)+.36*cos(travel*3.1+phase);
    VERTEX.x+=wave*(winter?.025:.135)*smoothstep(.0,.49,t);
    VERTEX.z+=.073*wave*smoothstep(.0,.12,t);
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
    if(t<.121)surface=yeoul_runnel(world,a,t,clock);
    if(t>=0.){
        // A gravity-spaced paint coordinate keeps detached marks moving at
        // nearly 9.81m/s². Wider planar shadows separate individual falls.
        vec2 st=vec2(x,head);
        float scroll=wash(st*vec2(.082,.20)+vec2(.34,.80)*phase);
        float swirl=wash(st*vec2(.119,.62)+.008*scroll+vec2(.69,.51)*phase);
        float form=x+.078*scroll+.073*swirl+.134*sin(t*16.+phase*21.);
        float pearl=wash(vec2(form*.24+phase,head*.95+.007*swirl));
        float tip=wash(vec2(form*.74+phase*.47,head*2.39+.006*pearl));
        float fibre=wash(vec2(form*1.108-.072*phase,head*5.13+.016*tip));
        // Large white ink bands. Each band has a leading hairline shadow
        // and a wider, broken core where light catches the aerated flow.
        float feather=.46*swirl+.32*scroll+.22*pearl+.1*tip;
        float core=.5+.5*sin(form*3.23+1.93*phase+t*1.5);
        float under=.5+.5*cos(form*5.51+t*2.11+phase*37.);
        float block=core*.56+under*.44+.23*feather+.049*tip;
        float edgeLight=1.-smoothstep(.013,.072,abs(block-.47));
        float impact=smoothstep(.854,.985,t);
        float foam=.227+.114*branch+.042*impact+.316*smoothstep(.39,.482,block)+.315*feather+.076*tip+.026*fibre;
        foam+=.286*exp(-abs(t-.112)*12.)+.063*fringe;
        vec3 deep=vec3(.118,.409,.572);
        vec3 blue=vec3(.19,.616,.751);
        vec3 jade=vec3(.437,.819,.899);
        vec3 milk=vec3(.754,.91,.978);
        vec3 sun=vec3(.987,1.,1.);
        if(winter){
            deep=vec3(.149,.37,.599);
            blue=vec3(.366,.621,.851);
            jade=vec3(.595,.82,.976);
            foam-=.071;
        }
        col=mix(deep,blue,smoothstep(.112,.238,foam));
        col=mix(col,jade,smoothstep(.301,.378,foam));
        col=mix(col,milk,smoothstep(.45,.529,foam));
        col=mix(col,sun,smoothstep(.629,.736,foam));
        col+=.022*pearl+.017*tip+.011*fibre;
        float brushrim=smoothstep(.47,.67,tip+.36*pearl+.16*swirl);
        col=mix(col,sun,brushrim*.67);
        col=mix(col,sun,.624*edgeLight);
        if(t>.038){
            float show=yeoul_visible(CAMERA_POSITION_WORLD,world);
            if(show<clamp(.467+.34*tip+.24*fibre+.14*swirl,.06,.94))discard;
        }
        float erosion=.134*swirl+.118*scroll+.107*pearl+.083*tip+.044*fibre;
        if(kind==1){
            float spray=.324*scroll+.271*swirl+.227*pearl+.179*tip;
            if(spray<-.28+.384*branch || edge+erosion>.91 || t<.055 || t>.953+.023*phase+.011*swirl)discard;
            col=mix(milk,sun,smoothstep(-.26,.32,pearl+.44*swirl));
        }else{
            float cut=edge+erosion*.966*branch+.099*branch;
            if(cut>1. || (t>.22 && feather+.247*tip<-.67+.44*fringe*branch)) discard;
        }
    }
    col=mix(col,surface,crest);
    float haze=.115*smoothstep(33.,96.,dist)+.35*smoothstep(96.,200.,dist);
    ALBEDO=mix(col,vec3(.559,.79,.957),haze);
}
