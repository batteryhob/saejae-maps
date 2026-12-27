shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;
uniform sampler2D paper: filter_linear_mipmap,repeat_enable;
uniform float running=0.;
uniform float gait=0.;
uniform float tucked=0.;
varying vec3 world_n;
varying vec3 direct;
varying vec3 local_p;
void vertex(){
	vec3 p=VERTEX;
	local_p=p;
	if(UV2.y>.5 && UV2.y<1.5){
		// Robe: the waist and belt stay pinned while the lower panel hugs 
		// the walking leg. The split in front leaves room for a step.
		float k=UV2.x;
		float drive=sin(gait+.22-k*.68)*running;
		float crosswind=sin(2.6*TIME-6.*k+p.z*8.)*.032+sin(5.*TIME-k*12.+p.x*4.)*.013;
		float rear=smoothstep(-.16,.14,p.z);
		p.x+=k*(crosswind-.056-.063*rear)+k*sign(p.x)*.034*running;
		p.z+=k*(.11*running+.34*running*rear+.21*drive*sign(p.x)+crosswind*1.52);
		p.y+=k*k*((.052+.107*rear)*running+crosswind*.87+.28*tucked);
	} else if(UV2.y>1.5){
		// Wind along two red streamers. The free ends trail during movement.
		float h=UV2.x;
		float second=UV2.y-2.;
		float wave=sin(7.21*h-4.9*TIME+second*2.7)+.4*sin(14.55*h-7.3*TIME+second);
		p.x+=h*(.2*running+.04*wave);
		p.y+=h*(wave*.073+.035*sin(2.1*TIME-3.*h)-.01*running);
		p.z+=h*(.052*wave+.63*running);
	}
	VERTEX=p;
	world_n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	vec3 n=normalize(world_n);
	float sun=dot(n,normalize(vec3(-.57,.79,.43)));
	vec2 xy=vec2(local_p.x+.37*local_p.z,local_p.y);
	float scuff=clamp(4.6*(texture(paper,xy*vec2(2.51,.64)).r-.57),-.84,.87);
	float k=sun+.14*scuff;
	vec3 ink=COLOR.rgb;
	vec3 middle=ink*vec3(.85,.89,.97)+vec3(.006,.011,.036);
	vec3 glow=ink*vec3(1.11,1.08,1.05)+vec3(.035,.027,.02);
	vec3 low=ink*vec3(.49,.53,.73)+vec3(.015,.021,.063);
	vec3 tone=mix(mix(low,middle,smoothstep(-.19,-.08,k)),glow,smoothstep(.37,.45,k));
	float side=1.-abs(dot(NORMAL,VIEW));
	float fold=smoothstep(.57,.74,side+.12*scuff);
	float top=smoothstep(.42,.63,n.y);
	tone=mix(tone,tone*.58+vec3(.003,.007,.013),fold*(1.-top));
	tone+=vec3(.155,.135,.081)*fold*top*smoothstep(.06,.27,k);
	tone+=scuff*.079*ink;
	ALBEDO=vec3(1.);
	EMISSION=tone*.89;
	direct=tone*.081;
}
void light(){
	DIFFUSE_LIGHT+=direct*max(.0,ATTENUATION);
}
