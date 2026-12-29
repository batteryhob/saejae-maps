// The jointed stone round the D shelter, under the same brush as the cliffs.
// UV2.y: 1 stone, 2 cloth that moves, 3 a bright accent, otherwise plain dye.
shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool snow;
varying vec3 np;
varying vec3 point;
varying vec3 direct;
#include "res://art/shared/season/sansu.gdshaderinc"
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
	vec3 ax=dFdx(p);
	vec3 ay=dFdy(p);
	float d=length(VERTEX);
	vec2 q=vec2(p.x+.32*p.y+.52*p.z,p.y+.37*p.z);
	float bore=dry(q*vec2(.31,.18));
	float pull=dry(q*vec2(.71,1.71)+bore*.057);
	float pigment=.60*bore+.40*pull;
	vec3 dye=COLOR.rgb;
	float key=dot(n,SS_SUN);
	float jun=ss_jun(p,ax,ay,n,d,.62);
	float top=smoothstep(.50,.84,n.y+.10*bore);
	float v=.60+.32*(key-.25)+.10*pigment+.45*(dot(dye,vec3(.30,.50,.20))-.43);
	v=mix(v,.95,.72*top*smoothstep(-.20,.40,key));
	v-=.33*smoothstep(.12,.52,-jun)*(1.-top);
	v=mix(v,ss_tone(v),.62);
	float cover=0.;
	vec3 tone;
	if(UV2.y>.5 && UV2.y<1.5){
		tone=ss_rock(v);
		float moss=smoothstep(.52,.80,n.y+.30*pigment);
		vec3 green=mix(vec3(.120,.450,.240),vec3(.590,.820,.240),smoothstep(.35,.85,.5+.5*key+.2*bore));
		tone=mix(tone,green,.54*moss);
		if(snow){
			cover=smoothstep(.30,.50,n.y+.22*pigment);
			tone=mix(tone,SS_SNOW,cover);
		}
	}else{
		tone=dye*(.80+.24*smoothstep(-.10,.50,key+.10*pigment));
		if(UV2.y>2.5)tone=mix(tone,dye*1.26,.79);
	}
	vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-p);
	float line=ss_contour(n,eye,1.8,clamp(.58+.5*bore,0.,1.))*(1.-smoothstep(36.,90.,d));
	tone=mix(tone,vec3(.075,.150,.260),.78*line);

	vec4 veil=ss_veil(p,d);
	vec3 lit=mix(tone,veil.rgb,veil.a);
	vec3 shade=mix(ss_shade(tone,cover),veil.rgb,veil.a);
	ALBEDO=vec3(1.);
	EMISSION=shade;
	direct=ss_direct(lit,shade);
}
void light(){DIFFUSE_LIGHT+=direct*.195*smoothstep(.28,.78,ATTENUATION);}
