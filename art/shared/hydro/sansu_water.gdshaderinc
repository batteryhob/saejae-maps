// Clear mountain water in sunlight: pale jade over the shoals, jade in the run,
// peacock blue only where it is deep. The brush draws nothing but what moves, long
// dry pulls that run with the current. White water is pure body colour.
// Needs `paper` declared before it. Names end in an underscore, see sansu.
#include "res://art/shared/season/sansu.gdshaderinc"

const vec3 SS_FOAM = vec3(.980,.998,.990);
const vec3 SS_BRINK = vec3(.030,.290,.370);
// A trough, in jade and in snow melt. Then the dry grey edge of a silver hair.
const vec3 SS_DEEP = vec3(.025,.535,.640);
const vec3 SS_DEEP_COLD = vec3(.085,.440,.690);
const vec3 SS_SILVER = vec3(.655,.850,.880);

float ss_tide(vec2 at_){
    return clamp((texture(paper,at_).r-.57)*4.1,-1.,1.);
}
// The stream and the curtain meet on one line. Both use the same pigment,
// coverage and world brush there, regardless of the two meshes' separate UVs.
vec4 ss_spill(vec3 p_,float u_,float now_){
    float wash_=clamp((textureLod(paper,p_.xz*.25+vec2(.0,.2*now_),2.).r-.57)*4.1,-1.,1.);
    return vec4(mix(SS_SILVER,SS_FOAM,.80+.15*wash_),1.-smoothstep(.80,.93,abs(u_)));
}
// depth_ in metres. cold_ 1 is snow melt, the bluest water of all.
vec3 ss_water(float depth_,float cold_){
    vec3 c_=mix(vec3(.610,.925,.845),vec3(.190,.755,.745),smoothstep(.02,.22,depth_));
    c_=mix(c_,vec3(.020,.490,.620),smoothstep(.26,.78,depth_));
    vec3 f_=mix(vec3(.760,.930,.965),vec3(.180,.570,.790),smoothstep(.05,.75,depth_));
    // Nacre. Thin water over a shoal turns from rose to mint to sky, as the inside
    // of a shell does. It follows the depth, so it lies still while the lines run.
    vec3 shell_=cos(6.2832*(2.6*depth_+vec3(0.,.36,.70)));
    return mix(c_,f_,cold_)+.045*shell_*(1.-smoothstep(.06,.42,depth_));
}

// ---- the run of a stream --------------------------------------------------
// Water lies flat, so the page sees it foreshortened and the sheet would blur across
// the split hairs of a stroke. It is read one step sharper here than on a cliff.
float ss_pull(vec2 m_,vec2 dx_,vec2 dy_,vec2 size_,float metres_){
    return ss_mark(ss_nib(m_*size_),ss_nib(dx_*size_),ss_nib(dy_*size_),metres_,.45,1.15);
}
// 은빛 갈필. The sheet of hanji already holds dry strokes with split hairs, pale
// ones and loaded ones. Laid along the current by the same hand that draws the
// cliffs, the pale become silver light on a crest, the loaded the jade of a trough.
// course_: x across and y downstream, about a metre each. metres_: to the eye.
// One long slow pull and one short quick one, each at a single constant pace, so
// nothing is ever sheared apart however long the game has been running.
// Returns x the silver hair, y the trough, z the wet crest that carries the silver.
vec3 ss_galpil(vec2 course_,float now_,float metres_,float rapid_){
    vec2 dx_=dFdx(course_);
    vec2 dy_=dFdy(course_);
    float long_=ss_pull(course_-vec2(0.,.46*now_),dx_,dy_,vec2(.82,1.)/2.1,metres_);
    float short_=ss_pull(course_+vec2(3.,5.3-1.28*now_),dx_,dy_,vec2(1.22,1.)/1.25,metres_);
    float slow_=mix(1.,.70,rapid_);
    float fast_=mix(.55,1.,rapid_);
    float hair_=max(slow_*smoothstep(.50,.74,long_),fast_*smoothstep(.56,.80,short_));
    float sink_=max(slow_*smoothstep(.28,.54,-long_),.8*fast_*smoothstep(.38,.64,-short_));
    float crest_=max(slow_*smoothstep(.20,.50,long_),.8*fast_*smoothstep(.26,.56,short_));
    return vec3(hair_,sink_*(1.-hair_),crest_);
}
// One hand for every stream: the trough, the wet crest over it, the silver last.
// calm_ is 1 beside the walker, where the rings at the ankle are to be read.
vec3 ss_stream(vec3 c_,vec3 hand_,float rapid_,float cold_,float calm_){
    c_=mix(c_,mix(SS_DEEP,SS_DEEP_COLD,cold_),hand_.y*(.68-.50*calm_));
    c_=mix(c_,mix(vec3(.560,.915,.880),vec3(.720,.910,.965),cold_),hand_.z*(.26-.18*calm_));
    return mix(c_,mix(SS_SILVER,SS_FOAM,hand_.x),hand_.x*(.74+.16*rapid_)*(1.-.92*calm_));
}
// Seen at a low angle the sheet gives back the bright air above the gorge.
// slant_: height of the eye in the direction of view, 1 straight above.
vec3 ss_gleam(vec3 c_,float slant_){
    float g_=1.-clamp(slant_,0.,1.);
    return mix(c_,vec3(.680,.890,.940),.34*g_*g_*g_*g_*g_);
}
// 윤슬. Where the sun breaks on a ripple a grain of shell white opens and closes.
// Like every other mark it keeps its size on the page, near or far.
float ss_spark(vec2 at_,float now_,float soft_){
    vec2 h_=ss_hash(floor(at_));
    float open_=smoothstep(.42,1.,sin(now_*(1.4+2.3*h_.x)+6.2832*h_.y));
    float s_=.17*open_;
    return open_*(1.-smoothstep(max(s_-soft_,0.),s_+soft_,length(fract(at_)-.5-.40*(h_-.5))));
}
float ss_glitter(vec2 m_,float now_,float metres_,float size_){
    float page_=ss_page(metres_);
    float oct_=floor(page_);
    float t_=smoothstep(.2,.8,page_-oct_);
    float k_=exp2(-oct_)/size_;
    vec2 w_=fwidth(m_)*k_;
    float soft_=clamp(.5*max(w_.x,w_.y),.03,.22);
    return max((1.-t_)*ss_spark(m_*k_+vec2(17.3,5.1)*oct_,now_,soft_),
        t_*ss_spark(m_*k_*.5+vec2(17.3,5.1)*(oct_+1.),now_,max(.5*soft_,.03)));
}

// ---- falling water --------------------------------------------------------
// Where one long pull of the brush touches the sheet and where it is lifted.
float ss_reach(float run_,float pick_){
    return .64*sin(run_*.83+6.2832*pick_)+.36*sin(run_*1.97+17.*pick_);
}
// course_: x across the stream counted in lanes, y metres downstream.
// Returns x a line of bare paper, y a line of ink. In still water the lines are
// long and whole. The dry brush only frays them where the water runs fast.
// Each lane keeps one constant pace and the slow and the fast reading are mixed,
// so the lines are never sheared apart however long the game has been running.
vec2 ss_current(vec2 course_,float now_,float rapid_){
    vec2 at_=vec2(course_.x*.052+.13,course_.y*.043-.019*now_);
    float sway_=clamp((textureLod(paper,at_,5.).r-.57)*8.,-1.,1.);
    float phi_=course_.x+.80*sway_+mix(.04,.60,rapid_)*ss_tide(at_)+.16*sin(course_.y*.71+2.3*sway_);
    float w_=fwidth(phi_);
    float f_=abs(fract(phi_)-.5);
    float lane_=floor(phi_);
    float pick_=fract(sin(lane_*12.9898)*43758.5453);
    float slow_=course_.y-now_*.55*(.75+.5*pick_);
    float fast_=course_.y-now_*2.6*(.75+.5*pick_);
    float dash_=mix(.95*ss_reach(slow_,pick_),
        .42*ss_reach(fast_,pick_)+.70*ss_tide(vec2(lane_*.371+.17,fast_*.081)),rapid_);
    // Even a rapid keeps some of its celadon between two whites.
    float wide_=mix(.032,.160,rapid_)+.045*dash_;
    float white_=(1.-smoothstep(wide_,wide_+.05+1.1*w_,f_))
        *smoothstep(mix(.10,-.28,rapid_),mix(.52,.14,rapid_),dash_);
    // The line of ink lies between two lanes and has a hand of its own.
    float own_=fract(sin(floor(phi_+.5)*78.233)*43758.5453);
    float pace_=.75+.5*own_;
    float lift_=mix(ss_reach(course_.y-now_*.55*pace_+3.1,own_),ss_reach(course_.y-now_*2.6*pace_+3.1,own_),rapid_);
    float nib_=smoothstep(.10,.78,-lift_);
    float dark_=(1.-smoothstep(.004+.026*nib_,.028+.042*nib_+1.1*w_,.5-f_))*smoothstep(0.,.22,nib_);
    float seen_=1.-smoothstep(.22,.62,w_);
    return vec2(white_*mix(mix(.16,.42,rapid_),1.,seen_),dark_*seen_);
}
