// 땅에 닿은 빗방울. 맑은 물이라 흰 표시로 남지 않는다. 잔 방울이 하나에서 셋까지 제각각 낮게 튀었다 가라앉고,
// 닿은 자리에는 눕는 빛 한 줄이 잠깐 스친다. 떨어질 때마다 방울 수, 크기, 튀는 쪽을 새로 뽑아 같은 모양이 되풀이되지 않는다.
// 젖은 흙길에 열리는 동그라미는 wet.gdshaderinc의 rn_floor가 그린다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D field : filter_nearest, repeat_disable; // 지면 높이, m
uniform vec3 field_map;                                   // 원점 x, z 그리고 1 m당 칸 수
uniform float reach = 24.;
varying float tone;
varying flat float age;  // 0 닿은 때, 1 가라앉은 때
varying flat float span; // 튀는 자리의 반너비, m
varying flat vec4 dice;  // 이번 방울에만 쓰는 0~1

float land(vec2 g){
    vec2 at=clamp((g-field_map.xy)*field_map.z,vec2(0.),vec2(textureSize(field,0))-2.);
    ivec2 i=ivec2(floor(at));
    vec2 f=fract(at);
    return mix(mix(texelFetch(field,i,0).r,texelFetch(field,i+ivec2(1,0),0).r,f.x),
        mix(texelFetch(field,i+ivec2(0,1),0).r,texelFetch(field,i+ivec2(1,1),0).r,f.x),f.y);
}
void vertex(){
    vec3 seed=MODEL_MATRIX[3].xyz;
    vec3 eye=CAMERA_POSITION_WORLD;
    vec3 ahead=-INV_VIEW_MATRIX[2].xyz;
    float clock=TIME*(1.7+1.2*INSTANCE_CUSTOM.x)+7.*INSTANCE_CUSTOM.y;
    float turn=floor(clock);
    age=clock-turn;
    dice=fract(INSTANCE_CUSTOM.xyzx*vec4(17.3,31.7,53.1,71.9)+turn*vec4(.618,.755,.431,.287));
    vec2 heart=eye.xz+normalize(ahead.xz+vec2(.0001,0.))*.42*reach;
    vec2 spot=fract(seed.xz+turn*vec2(.618,.755))*reach;
    vec2 g=heart+mod(spot-heart+.5*reach,reach)-.5*reach;
    vec3 root=vec3(g.x,land(g)+.012,g.y);
    float far_=length(root-eye);
    span=.050+.055*dice.x;
    vec3 side=normalize(vec3(INV_VIEW_MATRIX[0].x,0.,INV_VIEW_MATRIX[0].z));
    VERTEX=root+side*(UV.x-.5)*2.*span+vec3(0.,1.5*span*UV.y,0.)-seed;
    tone=(.42+.36*dice.w)*(1.-.7*age)*smoothstep(1.6,3.2,far_)*(1.-smoothstep(12.,17.,far_));
}
// 포물선을 그리는 방울 하나. big은 반지름(m)이고, 한 픽셀보다 작아지면 크기 대신 짙기를 줄인다.
float bead(vec2 u,float lean,float tall,float big,float px){
    vec2 at=vec2(lean*age,4.*tall*age*(1.-age));
    float r=max(big/span,.6*px);
    return (1.-smoothstep(.6*r,r+.4*px,length((u-at)*vec2(1.,.75))))*min(1.,big/span/r);
}
void fragment(){
    vec2 u=vec2(2.*UV.x-1.,1.5*UV.y);
    float px=max(fwidth(u.x),.01);
    float drops=bead(u,1.5*dice.y-.75,.40+.80*dice.z,.0055+.0035*dice.w,px);
    drops=max(drops,.8*step(.40,dice.w)*bead(u,.70-1.4*dice.z,.25+.60*dice.x,.0050,px));
    drops=max(drops,.6*step(.72,dice.x)*bead(u,.8*dice.w-.4,.20+.90*dice.y,.0045,px));
    // 닿은 자리의 빛은 언제나 가로로 눕는다. 높이는 한 픽셀 남짓이다.
    vec2 lie=vec2((u.x-.4*(dice.z-.5))/(.34+.46*dice.y),u.y/max(.08,1.3*px));
    float glint=(1.-smoothstep(.40,1.,length(lie)))*(1.-smoothstep(.10,.75,age));
    ALBEDO=vec3(.870,.905,.915);
    ALPHA=tone*max(drops,.8*glint);
}
