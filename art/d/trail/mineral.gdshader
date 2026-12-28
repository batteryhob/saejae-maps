shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool snow;
varying vec3 np;
varying vec3 point;
varying vec3 direct;
void vertex(){
	vec3 p=VERTEX;
	if(UV2.y>1.5){
		float breeze=1.5*TIME+VERTEX.x*.73;
		p.x+=UV2.x*(.033+.042*sin(breeze));
		p.z+=UV2.x*(.047+.051*cos(1.71*breeze-UV2.x));
		p.y+=UV2.x*.017*sin(7.*UV2.x+breeze*1.71);
	}
	VERTEX=p;
	point=(MODEL_MATRIX*vec4(p,1.)).xyz;
	np=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
float dry(vec2 q){return clamp((texture(paper,q).r-.57)*4.3,-1.,1.);}
#include "res://art/d/view/clear.gdshaderinc"
void fragment(){
    if(actor_base.y<9000. && PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
	vec3 p=point;
	vec3 n=normalize(np);
	vec2 q=vec2(p.x+.32*p.y+.52*p.z,p.y+.37*p.z);
	float bore=dry(q*vec2(.31,.18));
	float dab=dry(q*vec2(.71,1.71)+bore*.057);
	float patina=dry(q*vec2(1.79,4.7));
	float pigment=.52*bore+.41*dab+.3*patina;
	vec3 dye=COLOR.rgb;
	float sun=dot(n,normalize(vec3(-.72,.87,.31)))+.23*pigment;
	if(UV2.y>.5 && UV2.y<1.5){
		float moss=smoothstep(.35,.52,n.y+.61*pigment+.27*dry(p.xz*.28));
		dye=mix(dye,vec3(.236,.402,.202)+vec3(.257,.21,.01)*smoothstep(.1,.34,pigment),moss);
		if(snow)dye=mix(dye,vec3(.96,.984,1.),smoothstep(.11,.29,n.y+pigment*.46));
		dye*=.92+.19*bore+.13*dab+.055*patina;
	}
	vec3 low=dye*vec3(.46,.51,.69)+vec3(.024,.041,.086);
	vec3 mid=dye*vec3(.81,.85,.96)+vec3(.009,.014,.021);
	vec3 high=dye*vec3(1.04,1.02,1.01)+vec3(.051,.035,.01);
	vec3 tone=mix(mix(low,mid,smoothstep(-.23,-.14,sun)),high,smoothstep(.37,.45,sun));
	float contour=1.-abs(dot(NORMAL,VIEW));
	tone=mix(tone,tone*.62+vec3(.0,.011,.036),smoothstep(.68,.77,contour+.11*dab));
	if(UV2.y>2.5)tone=mix(tone,COLOR.rgb*1.26,.79);
	tone+=pigment*.048*dye;
	float air=smoothstep(25.,102.,length(VERTEX));
	ALBEDO=vec3(1.);
	EMISSION=mix(tone*.874,vec3(.375,.568,.798),air*.68);
	direct=tone*.102*(1.-air*.68);
}
void light(){DIFFUSE_LIGHT+=direct*max(.0,ATTENUATION);}
