// Far ranges, ridge behind ridge. The first belts still carry strokes. Each belt behind gives
// some of that up, and the last is a clean plane of pale blue. Every crest keeps one line of
// ink, thinner and paler belt by belt. Every ridge lets go on the way down and stands in low
// mist, so the crest before it reads.
// Unshaded, so ALBEDO is the displayed colour.
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool snow;
uniform bool muk = true;
uniform float sumuk = 0.0;
uniform float still = 0.0; // 한겨울(M–O). 눈 덮인 먼 산을 하늘빛에서 밝은 청회색으로 돌린다
varying vec3 wp;
varying vec3 wn;
#include "res://art/shared/season/sansu.gdshaderinc"
#include "res://art/shared/season/wind.gdshaderinc"

float bank_seed(vec3 cell_){
	vec3 a_=fract(cell_*.1031);
	a_+=dot(a_,a_.zyx+31.32);
	return fract((a_.x+a_.y)*a_.z);
}
// Uneven top of the mist: long and level, about 200 m by 45.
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
	vec3 eye=normalize(INV_VIEW_MATRIX[3].xyz-wp);
	if(dot(n,eye)<0.)n=-n;
	float d=length(VERTEX);
	float tier=clamp(UV.x,0.,1.);
	float close=1.-tier;
	float up=UV.y;
	float jun=ss_jun(wp,ax,ay,n,d,1.7);
	vec2 k=vec2(.31,.22);
	float wash=ss_wash(wp.xz+k*wp.y,ax.xz+k*ax.y,ay.xz+k*ay.y,d,8.);
	float key=dot(n,SS_SUN);
	vec3 low=(wp-vec3(SW_WAY.x,0.,SW_WAY.y)*2.2*TIME)*vec3(.0046,.021,.0046); // 안개 띠도 같은 바람에 밀려간다
	float drift=.65*bank(low)+.35*bank(low*2.3+vec3(7.1,3.7,1.9))-.5;

	vec3 air=snow?vec3(.900,.958,.992):vec3(.880,.950,.958);
	// Farther than any painted wall, so paler than all of them. 옥빛이다. 앞줄은 석록에 쪽을 섞고 뒷줄로 갈수록 물을 탄다.
	vec3 dye=mix(vec3(.452,.705,.772),vec3(.650,.825,.866),pow(tier,.8));
	air=mix(air,vec3(.905,.940,.970),still);
	dye=mix(dye,mix(vec3(.520,.655,.795),vec3(.680,.795,.900),pow(tier,.8)),still);
	float lee=1.-smoothstep(-.20,.55,key+.16*wash);
	float mark=smoothstep(.10,.55,-jun)*smoothstep(.34,.86,up);
	vec3 tone=mix(dye,dye*vec3(.900,.940,.980),lee*close);
	tone=mix(tone,vec3(.872,.928,.905),.16*close*(1.-lee));
	if(snow){
		// Close by, sunlit snow and an azure lee. Far off even the snow is a paler plane of
		// the same blue.
		vec3 cap=mix(mix(vec3(.628,.806,.962),vec3(.640,.765,.885),still),vec3(.968,.980,.982),smoothstep(-.30,.45,key+.20*wash));
		tone=mix(cap,mix(vec3(.662,.830,.960),vec3(.715,.810,.900),still),smoothstep(.10,.75,tier));
	}
	tone=mix(tone,dye*vec3(.80,.885,.955),(.38+.15*sumuk)*mark*close);

	// 기준서 3, 바림. Darkest at the crest, let go on the way down. The last plane stays even
	// for longer and only its foot is lost.
	float lift=up+.22*drift+.05*wash;
	float body=mix(smoothstep(.36,.97,lift),smoothstep(.22,.74,lift),tier);
	body*=smoothstep(.40,1.25,UV2.y+.45*drift);
	vec3 col=mix(air,tone,body);
	float barim=mix(.5,1.,lee)*smoothstep(.55,1.02,lift)*body;
	col=mix(col,vec3(.335,.565,.668),.26*close*(snow?.4:1.)*barim);

	// 기준서 1, 산마루. These crests are creases, where a facing ratio never reaches zero, so
	// the line is measured from the crest itself in pixels. Ink and pressure are the shared
	// ones. 앞뒤가 갈리는 산줄기에는 끝줄까지 선이 선다. 뒤로 갈수록 가늘고 묽어지되 reach의 바닥만큼은
	// 남는다. 앞줄(tier .16까지)은 마른 붓이 군데군데 끊기고, 둘째 줄(.22부터)부터는 붓을 다 들지
	// 않아(rest) 옅은 먹이 바림 속에 이어진다. 안개에 잠기는 자리에서는 산과 함께 풀린다(body).
	float reach=max(1.-smoothstep(.10,.55,tier),.74-.26*tier);
	float rest=.32*smoothstep(.17,.21,tier);
	float off=abs(UV2.x)/max(fwidth(UV2.x),.00001);
	if(muk){
		float line=ss_nibline(off,1.45*(1.-.55*tier),mix(rest,1.,ss_crest(wash+.6*jun-.55*smoothstep(0.,.40,tier))));
		col=ss_hold(col,.32*reach*line*body);
	}
	ALBEDO=col;
}
