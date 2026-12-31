// 해질녘의 먼 산. 한낮의 art/d/view/ranges.gdshader와 같은 산줄기, 같은 바림과 산마루 선이고 물감만 다르다.
// 가까운 줄기는 짙은 남색이고 뒤로 갈수록 연해진다. 해 쪽 줄기와 발치는 살구빛에 잠긴다.
// 빛을 받지 않으므로 ALBEDO가 곧 보이는 색이다.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
varying vec3 wp;
varying vec3 wn;
#include "res://art/shared/season/dusk/light.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"

float bank_seed(vec3 cell_){
	vec3 a_=fract(cell_*.1031);
	a_+=dot(a_,a_.zyx+31.32);
	return fract((a_.x+a_.y)*a_.z);
}
float bank(vec3 at_){
	vec3 i_=floor(at_);
	vec3 f_=at_-i_;
	f_=f_*f_*(3.-2.*f_);
	float a_=mix(mix(bank_seed(i_),bank_seed(i_+vec3(1.,0.,0.)),f_.x),
		mix(bank_seed(i_+vec3(0.,1.,0.)),bank_seed(i_+vec3(1.,1.,0.)),f_.x),f_.y);
	float b_=mix(mix(bank_seed(i_+vec3(0.,0.,1.)),bank_seed(i_+vec3(1.,0.,1.)),f_.x),
		mix(bank_seed(i_+vec3(0.,1.,1.)),bank_seed(i_+vec3(1.,1.,1.)),f_.x),f_.y);
	return mix(a_,b_,f_.z);
}

void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=MODEL_NORMAL_MATRIX*NORMAL;
}

void fragment(){
	vec3 ax=dFdx(wp);
	vec3 ay=dFdy(wp);
	vec3 n=normalize(wn);
	vec3 lens=INV_VIEW_MATRIX[3].xyz;
	if(dot(n,lens-wp)<0.)n=-n;
	float d=length(VERTEX);
	float tier=clamp(UV.x,0.,1.);
	float close=1.-tier;
	float up=UV.y;
	float jun=ss_jun(wp,ax,ay,n,d,1.7);
	vec2 k=vec2(.31,.22);
	float wash=ss_wash(wp.xz+k*wp.y,ax.xz+k*ax.y,ay.xz+k*ay.y,d,8.);
	vec3 low=(wp-vec3(SW_WAY.x,0.,SW_WAY.y)*2.2*TIME)*vec3(.0046,.021,.0046); // 안개 띠도 같은 바람에 밀려간다
	float drift=.65*bank(low)+.35*bank(low*2.3+vec3(7.1,3.7,1.9))-.5;

	float toward=dusk_toward(wp-lens);
	vec3 air=mix(vec3(.680,.690,.820),vec3(1.,.795,.575),toward);
	vec3 front=mix(vec3(.330,.395,.610),vec3(.700,.500,.550),toward);
	vec3 back=mix(vec3(.560,.595,.775),vec3(.955,.700,.580),toward);
	air=mix(air,mix(vec3(.760,.660,.700),vec3(1.,.690,.440),toward),.60*smoke);
	front=mix(front,mix(vec3(.390,.350,.500),vec3(.720,.410,.400),toward),.55*smoke);
	back=mix(back,mix(vec3(.610,.540,.670),vec3(.960,.590,.430),toward),.60*smoke);
	vec3 dye=mix(front,back,pow(tier,.8));
	float sunny=smoothstep(-.10,.45,dot(n,DUSK_SUN)+.16*wash);
	vec3 tone=mix(dye,vec3(.930,.690,.570),.45*close*sunny*smoothstep(.40,.95,up));
	tone=mix(tone,dye*vec3(.74,.78,.88),.38*close*smoothstep(.10,.55,-jun)*smoothstep(.34,.86,up));

	// 바림. 산마루가 가장 짙고 내려오며 안개에 풀린다.
	float lift=up+.22*drift+.05*wash;
	float body=mix(smoothstep(.36,.97,lift),smoothstep(.22,.74,lift),tier);
	body*=smoothstep(.40,1.25,UV2.y+.45*drift);
	vec3 col=mix(air,tone,body);
	col=mix(col,dye*vec3(.64,.69,.86),.32*close*mix(1.,.45,sunny)*smoothstep(.55,1.02,lift)*body);

	// 산마루 선. 한낮의 식과 값이 같다. 끝줄까지 서고 뒤로 갈수록 가늘고 묽어지며, 둘째 줄부터는 붓을 다 들지 않는다(rest).
	float reach=max(1.-smoothstep(.10,.55,tier),.74-.26*tier);
	float rest=.32*smoothstep(.17,.21,tier);
	float off=abs(UV2.x)/max(fwidth(UV2.x),.00001);
	col=ss_hold(col,.32*reach*body*ss_nibline(off,1.45*(1.-.55*tier),mix(rest,1.,ss_crest(wash+.6*jun-.55*smoothstep(0.,.40,tier)))));
	ALBEDO=col;
}
