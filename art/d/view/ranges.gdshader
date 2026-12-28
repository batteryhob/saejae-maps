shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool snow;
varying vec3 wp;
varying vec3 wn;
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	wn=MODEL_NORMAL_MATRIX*NORMAL;
}
float wet(vec2 p){return clamp((texture(paper,p).r-.57)*4.1,-1.,1.);}
#include "res://art/d/view/jun.gdshaderinc"
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
void fragment(){
	vec3 p=wp;
	vec3 face=cross(dFdx(p),dFdy(p));
	vec3 n=normalize(mix(wn,sign(dot(wn,face))*normalize(face),.51));
	float key=dot(n,normalize(vec3(-.72,.44,.49)));
	float tier=UV.x;
	vec2 q=vec2(dot(p.xz,vec2(.73,.59))+.27*p.y,p.y);
	float wash=wet(q*.006);
	float pull=wet(q*vec2(.015,.0021)+.018*wash);
	float tooth=wet(q*vec2(.036,.024)+.014*pull);
	float stroke=.3*wash+.3*pull+.12*tooth;
	float l=smoothstep(-.153,-.016,key+stroke);
	float edge=smoothstep(.34,.52,key+.6*stroke);
	vec3 dye=mix(vec3(.171,.379,.624),vec3(.303,.558,.757),l);
	dye=mix(dye,vec3(.507,.726,.828),edge);
	dye+=.051*pull+.021*tooth+.049*wash;
	if(snow){
		float peaks=smoothstep(.31,.43,n.y+.29*stroke+.15*UV.y);
		dye=mix(vec3(.15,.366,.632),mix(vec3(.486,.704,.939),vec3(.95,.98,1.),edge),peaks);
	}
	if(muk){
        // Scale the strokes up with the size of the sculpted peaks.
        vec3 local=vec3(p.x*.109,p.y*.127,p.z*.109);
        dye=geology(dye,local,n,144.,wash,pull,tooth,1.,float(snow));
        float white=smoothstep(.22,.37,key+.16*pull+.11*tooth)*smoothstep(.41,.89,UV.y);
        dye=mix(dye,vec3(.88,.94,.901),white*(snow?.15:.37));
        dye-=vec3(.053,.068,.071)*smoothstep(.2,.48,-key+.21*pull);
    }
    float height=p.y+13.*pull+9.*wash;
	float milk=1.-smoothstep(74.+tier*24.,148.+tier*27.,height);
	float h=clamp(.17+.208*tier+.13*(1.-UV.y),.1,.78);
	vec3 tone=mix(dye,vec3(.704,.86,.968),h);
	float ledge=.53*(1.-smoothstep(.0,24.,abs(height-78.-tier*40.)));
	tone=mix(tone,vec3(.873,.944,.983),max(milk*.72,ledge));
	ALBEDO=tone;
    ALBEDO=air_wash(ALBEDO,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
