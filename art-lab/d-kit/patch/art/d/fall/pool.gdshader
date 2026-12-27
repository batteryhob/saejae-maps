shader_type spatial;
render_mode cull_disabled, unshaded, fog_disabled;
uniform sampler2D paper:filter_linear_mipmap, repeat_enable;
#include "res://art/d/fall/sight.gdshaderinc"
uniform bool winter=false;
uniform int kind=0;
float wash(vec2 uv){return clamp((texture(paper,uv).r-.57)*4.1,-1.,1.);}
void vertex(){
    float t=TIME*(winter?.07:1.);
    float d=length(UV);
    float p=atan(UV.x,UV.y+.00001)*8.+UV2.x*27.;
    float crest=.5+.5*cos(d*19.-t*3.48+sin(p)*.37);
    float shoal=sin(2.*p+d*8.31+.8*t)*.46+cos(p-t*1.7)*.54;
    float fold=smoothstep(.042,.32,d)*(1.-smoothstep(.55,.957,d));
    VERTEX.y+=fold*(.255*crest*crest+.121*shoal)*(winter?.32:1.);
    vec3 pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    float show=yeoul_visible(CAMERA_POSITION_WORLD,pos);
    float limit=min(49.995,CAMERA_POSITION_WORLD.y-.128);
    VERTEX.y=mix(min(VERTEX.y,limit),VERTEX.y,show);
}
void fragment(){
    float phase=UV2.x;
    float t=TIME*(winter?.073:1.);
    float r=length(UV);
    vec2 g=UV;
    vec2 eddy=vec2(-g.y,g.x);
    float twist=(1.-r)*1.44+.36*sin(t*1.5+phase*11.);
    vec2 q=g*cos(twist)+eddy*sin(twist);
    float rough=wash(q*.417+phase+vec2(.01,-.015)*t);
    float brush=wash(g*1.33+.031*rough+vec2(.035,.025)*t);
    float curl=wash(q*.85+.017*brush+phase);
    float ripple=.5+.5*cos(r*24.-t*3.94+.9*rough+.57*brush+2.*phase);
    float churn=.41*rough+.165*brush+.311*curl+.74*(1.-r);
    float edge=r+.134*rough+.081*curl;
    if(edge>.84 && (ripple<.883 || edge>1.01)) discard;
    float wake=smoothstep(.115,.21,churn);
    vec3 col=mix(vec3(.063,.534,.633),vec3(.27,.749,.798),wake);
    if(winter)col=mix(vec3(.276,.537,.73),vec3(.535,.80,.951),wake);
    col=mix(col,vec3(.67,.912,.944),smoothstep(.27,.355,churn));
    float crest=smoothstep(.62,.756,ripple+.38*curl);
    float froth=max(crest,smoothstep(.45,.55,churn));
    col=mix(col,vec3(.967,1.,.992),froth);
    if(r>.87 && crest<.41)discard;
    col=mix(col,vec3(.657,.933,.969),.51*(1.-smoothstep(.45,.83,r)));
    ALBEDO=col;
}
