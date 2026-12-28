shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
#include "res://art/shared/shaders/paint.gdshaderinc"
uniform sampler2D sprays : source_color, filter_linear_mipmap,repeat_disable;
uniform int species = 0;
uniform bool autumn=false;
uniform float wind = 1.;
uniform float light_wrap = .28;
varying float forsythia;
void vertex(){
	forsythia=sin(MODEL_MATRIX[3].x*1.9+MODEL_MATRIX[3].z);
	local_p=VERTEX;
	world_p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	float phase=TIME*1.52+world_p.x*.78+world_p.z*.41;
	float wave=sin(phase+.54*sin(TIME*1.84+world_p.z*.55))+.46*sin(phase*1.9-world_p.y*1.8);
	float rise=(species==3 || species>=6)? clamp(VERTEX.y,0.,1.9)*.053 : (.031+.009*VERTEX.y)*(.74+.26*sin(UV.y*15.));
	VERTEX.xz+=wind*rise*vec2(wave, .35*sin(phase+.33));
}
void fragment(){
    vec4 leaf=texture(sprays,UV,.39);
    float d=length(VERTEX);
    ALPHA=leaf.a;
    ALPHA_SCISSOR_THRESHOLD=mix(species==3?.27:.455,.205,smoothstep(7.,30.,d));
    // Cut whole masses of foliage in three colours. Let the original cards
    // define the outer leaves, and carve across branches, not across UVs.
    vec3 w=local_p;
    vec2 g=world_p.xy+world_p.z*vec2(.55,.32);
    float value=dot(leaf.rgb,vec3(.39,.46,.15))-.55;
    float lightness=dot(world_n,sun);
    float crown=dot(normalize(w-vec3(0.,4.7,0.)),sun);
    float terrace=sin(w.y*2.7+.72*sin(w.x*2.1)+.67*w.z);
    float shape=.53+.305*crown+light_wrap*(lightness-.35)*.52+.11*terrace+.056*dab(g*.056)+.142*value;
    vec3 a=ink(22,41,60);
    vec3 b=ink(20,88,87);
    vec3 c=ink(53,150,119);
    if(species==1){
        a=ink(157,50,59);b=ink(237,124,104);c=ink(254,220,183);
        shape+=.074;
    }else if(species==2){
        a=ink(129,36,35);b=ink(219,55,26);c=ink(254,121,37);
        shape+=.106+.075*sin(.89*g.x+.91*g.y);
    }else if(species==4){
        a=ink(181,59,23);b=ink(245,148,21);c=ink(255,209,71);
        shape+=.088;
    }else if(species==5){
        a=ink(20,55,68);b=ink(26,117,99);c=ink(157,184,100);
    }else if(species==6){
        if(leaf.g<leaf.r*1.03){
            a=ink(155,35,28);b=ink(224,58,18);c=ink(255,172,78);
            if(forsythia>.749){a=ink(153,64,23);b=ink(236,156,41);c=ink(255,228,122);}
        }
        shape=.19+w.y*.55+.63*value+.14*lightness;
    }else if(species==7){
        a=ink(19,63,69);b=ink(43,117,85);c=ink(135,165,81);
        shape=.15+w.y*.87+.3*value+.19*lightness;
    }else if(species==3){
        a=ink(189,93,35);b=ink(245,174,59);c=ink(255,237,182);
        shape=.57+.49*value+.26*(w.y-1.25)+.14*lightness+.096*sin(g.x*3.1);
    }
    vec3 col=mix(mix(a,b,band(shape,.34,.017)),c,band(shape,.715,.022));
    float lip=band(shape+.24*value,.913,.022);
    col=mix(col,ink(255,236,168),lip*.44);
    // Small cream nicks in the raised edge of illuminated boughs.
    float line=g.x*4.3+g.y*6.8+.41*sin(4.5*g.x);
    float aa=clamp(fwidth(line),.015,.52);
    float cut=(1.-smoothstep(.055,.055+aa,abs(fract(line)-.5)))*(1.-smoothstep(.14,.41,aa));
    col=mix(col,ink(255,231,173),.46*cut*lip);
    float haze=.15*smoothstep(9.,43.,d)+.29*smoothstep(43.,126.,d);
    vec3 air=ink(124,175,158);
    vec3 shade=mix(col,ink(15,35,56),species==3?.145:.32);
    ALBEDO=vec3(1.);
    EMISSION=mix(shade,air,haze);
    direct=max(col-shade,vec3(0.))*(1.-haze);
}
void light(){
    DIFFUSE_LIGHT+=direct*.465*band(ATTENUATION,.48,.12);
}
