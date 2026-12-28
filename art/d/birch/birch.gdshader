shader_type spatial;
render_mode cull_disabled, specular_disabled, ambient_light_disabled, fog_disabled;

uniform sampler2D paper : filter_linear_mipmap,repeat_enable;
uniform bool autumn=false;
uniform bool winter=false;
uniform bool spring=false;
uniform float wind=1.;
varying vec3 direct;
varying vec3 p;
varying vec3 n;
varying vec3 q;

const int look_crown = 2;
#include "res://art/shared/season/crown.gdshaderinc"
#include "res://art/d/forest/silhouette.gdshaderinc"
void vertex(){
    tree_envelope(VERTEX,INSTANCE_CUSTOM.a);
    q=VERTEX;
    p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    sc_volume=sc_envelope(VERTEX,MODEL_NORMAL_MATRIX,MODEL_MATRIX[3].xz,false);
    float phase=TIME*1.38+p.x*.72+p.z*.51;
    float sway=wind*(.022+.004*q.y)*(.74+.26*sin(UV.y*15.));
    VERTEX.xz+=sway*vec2(sin(phase+.4*cos(phase*1.7)),.51*cos(phase*.85));
}

// A tapering fan bounding one shoot and three offset pairs of leaves.
// t points from petiole to tip, shaped with a weighted ovate curve.
float leaf(vec2 uv,vec2 span,float width,float teeth){
    vec2 l=vec2(dot(uv,span),dot(uv,vec2(span.y,-span.x)))/dot(span,span);
    float t=clamp(l.x,0.,1.);
    float body=sqrt(max(0.,t*(1.-t)))*(1.114-.32*t);
    float saw=.93+.07*fract(t*10.4+teeth);
    return min(min(t,1.-t),body*width*saw-abs(l.y))*length(span);
}

#include "res://art/d/view/clear.gdshaderinc"
const int look_air = 1;
#include "res://art/shared/season/air.gdshaderinc"
void fragment(){
    if (PROJECTION_MATRIX[3][3]==0. && -VERTEX.z<7.72 && body_line(VERTEX,VIEW_MATRIX,INV_VIEW_MATRIX)>.0)discard;
    if(winter)discard;
    // mesh card UV region is shared with the broadleaf generator. The
    // cutout is a procedural leaf mask. No oak silhouette is sampled.
    vec2 uv=vec2((UV.x*1254.-303.)/624.,(1246.-UV.y*1254.)/617.);
    float height=uv.y;
    uv.x+=.043*height*(COLOR.g-.59)+.013*sin(height*7.+COLOR.b);
    float vert=abs(uv.x);
    float side=step(0.,uv.x);
    float offset=.111*side;
    float age=COLOR.g-.55;
    float stem=.009-.005*height-vert;
    float top=leaf(vec2(uv.x,height-.601),vec2(age*.15,.396),.716,COLOR.b);
    float local=height-.07-offset;
    float k=clamp(floor((local-.36*vert+.041)/.203),.0,2.);
    vec2 span=vec2(.457-.062*k+.036*age,.153+.061*k+.023*COLOR.b);
    float blade=leaf(vec2(vert,local-.203*k),span,.556+.034*COLOR.b,side);
    float mask=max(max(top,blade),min(stem,.74-height));
    float d=length(VERTEX);
    ALPHA=smoothstep(-.0035,.004,mask);
    ALPHA_SCISSOR_THRESHOLD=.54-.34*smoothstep(7.,32.,d);
    vec3 sun=vec3(-.386,.734,.559);
    float fibre=(texture(paper,vec2(p.x+.49*p.z,p.y+.13*p.x)*vec2(.16,.29)).r-.57)*3.1;
    float key=.22*dot(n,sun)+.21*COLOR.r+.18*height+.066*age+.094*fibre;
    key+=.134+.12*sin(p.x*1.7+p.y*1.82+.6*sin(1.7*p.z))+.045*k;
    vec3 low=vec3(.039,.263,.306);
    vec3 mid=vec3(.105,.535,.32);
    vec3 hi=vec3(.52,.81,.255);
    if(spring){
        low=vec3(.065,.319,.272);mid=vec3(.31,.693,.257);hi=vec3(.776,.904,.347);
    }else if(autumn){
        low=vec3(.461,.236,.127);mid=vec3(.886,.504,.093);hi=vec3(1.,.844,.282);
    }
    if(look_crown>=1)key=sc_group(key,COLOR,fibre,sun);
    vec3 pigment=mix(mix(low,mid,smoothstep(.35,.422,key)),hi,smoothstep(.693,.755,key));
    pigment+=vec3(.038,.041,.018)*fibre;
    if(look_crown>=2 && !autumn){
        pigment=sc_ramp(pigment,key,fibre,false,false,false);
        if(look_crown>=3)pigment=sc_glaze(pigment,normalize(CAMERA_POSITION_WORLD-p),sun,key,height,d,false);
    }
    if(stem>max(top,blade))pigment=mix(pigment,vec3(.197,.155,.132),.47);
    float haze=.16*smoothstep(14.,55.,d)+.30*smoothstep(55.,142.,d)+.36*smoothstep(138.,362.,d);
    vec3 shade=pigment*vec3(.68,.75,.893)+vec3(.011,.026,.057);
    ALBEDO=vec3(1.);
    EMISSION=mix(shade,vec3(.316,.616,.835),haze);
    direct=max(vec3(.0),pigment-shade)*(1.-haze);
    EMISSION=air_wash(EMISSION,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,length(VERTEX));
}
void light(){
    DIFFUSE_LIGHT+=direct*.168*smoothstep(.28,.76,ATTENUATION);
}
