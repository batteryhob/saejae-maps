shader_type spatial;
render_mode specular_disabled, ambient_light_disabled, fog_disabled, depth_draw_never;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform int site;
#include "res://art/shared/season/sansu_land.gdshaderinc"
varying vec3 world_p;
varying vec2 soil;
varying vec3 direct;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	soil = VERTEX.xz;
}

// 모서리 가까이에는 짙은 흙, 안쪽으로는 그늘이 진다.
float box_dist(vec2 p, vec2 extent) {
	vec2 q = abs(p) - extent;
	return length(max(q,vec2(0.))) + min(max(q.x,q.y),0.);
}

void fragment() {
	float d = length(VERTEX);
	vec2 at = world_p.xz;
	float wash = ss_wash(at,dFdx(at),dFdy(at),d,.38);
	float grain = ss_wash(at,dFdx(at),dFdy(at),d,.081);
	// 문에서 풀밭으로 나가는 붓결은 건물 방향으로, 얼룩은 지면에 고정한다.
	vec2 drag = (soil + MODEL_MATRIX[3].xz) * vec2(.83,.62);
	float dry = ss_stroke(drag,dFdx(drag),dFdy(drag),d,.44);
	float edge = .285*wash + .16*dry + .10*grain;
	float tread = 0.;
	float eaves = 0.;
	float gap;
	float spread;
	if (site == 0) {
		// 정자 주초 여섯, 계단 끝에서만 앞으로 뻗는 흙길.
		vec2 pier = vec2(abs(soil.x)-2.05,min(abs(soil.y),abs(abs(soil.y)-1.75)));
		gap = min(box_dist(pier,vec2(.195))-.06,box_dist(soil-vec2(0.,2.34),vec2(.84,.34)));
		spread = .49;
		eaves = 1.-smoothstep(-.18,.34,box_dist(soil,vec2(2.06,1.83))+.28*edge);
		vec2 path = soil-vec2(.03+.16*(soil.y-2.7),2.71);
		tread = 1.-smoothstep(.59,1.2,length(path/vec2(1.05,1.14))+edge);
	} else if (site == 1) {
		// 사당의 돌을 들어 올리는 자리가 가장 많이 닳는다.
		gap = length(abs(soil)-vec2(.486,.252))-.152;
		spread = .33;
		eaves = 1.-smoothstep(-.08,.32,box_dist(soil,vec2(.51,.29))+.22*edge);
		float reach = smoothstep(.5,2.1,soil.y);
		vec2 path = soil-vec2(-.04+.21*reach,.89);
		tread = 1.-smoothstep(.47,1.21,length(path/vec2(.78-.22*reach,1.15))+edge+.12*reach);
	} else {
		// 석등과 길 표식은 밑동만. 가리키는 길에 새 동선을 그리지 않는다.
		float radius = site == 2 ? .4 : (site == 3 ? .095 : .145);
		gap = length(soil) - radius;
		spread = site == 2 ? .39 : .26;
	}
	float contact = 1.-smoothstep(-.065,.16,gap+.09*edge);
	float foot = 1.-smoothstep(.12,1.08,gap/spread+edge);
	float cold = ss_frost(world_p);
	float v = .36+.15*tread+.215*wash+.205*dry+.095*grain;
	vec3 clay = ss_earth(v,cold);
	vec3 moss = ss_lawn(.32+.20*wash,0.,.28,cold);
	float damp = smoothstep(.10,.62,wash-.53*dry+.32*grain) * (1.-.84*tread);
	vec3 colour = mix(clay,moss,.65*damp*(1.-cold));
	colour = mix(colour,ss_snowfield(v),cold*(.16+.42*(1.-tread)));
	colour = mix(colour,vec3(.105,.142,.168),max(.48*eaves,.81*contact));
	float coverage = max(max(.9*tread,.56*eaves),max(.79*foot,.91*contact));
	vec2 border = abs(UV-.5);
	ALPHA = coverage*(1.-.22*cold)*(1.-smoothstep(.425,.50,max(border.x,border.y)))*(1.-smoothstep(24.,41.,d));
	vec4 mist = ss_veil(world_p,d);
	vec3 day = mix(colour,mist.rgb,mist.a);
	vec3 shade = mix(ss_shade(colour,0.),mist.rgb,mist.a);
	ALBEDO = vec3(1.);
	EMISSION = shade;
	direct = ss_direct(day,shade);
}

void light() {
	DIFFUSE_LIGHT += direct * .195 * smoothstep(.31,.77,ATTENUATION);
}
