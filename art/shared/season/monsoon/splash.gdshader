// 땅에 닿은 빗방울. 잔 방울이 하나에서 셋까지 낮게 튀었다 가라앉고, 닿은 자리에 눕는 빛 한 줄이 스친다.
// 떨어질 때마다 자리와 방울 수를 새로 뽑아 같은 모양이 되풀이되지 않는다. 물 위의 동그라미는 물의 재질이 그린다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D field : filter_nearest, repeat_disable; // 지면 높이, m
uniform vec3 field_map;                                   // 원점 x, z 그리고 1 m당 칸 수
uniform float reach = 24.;
uniform float strength = 1.;
uniform vec3 cave = vec3(0.,-999.,0.);
uniform vec3 cave_half = vec3(0.);
varying float tone;
varying flat float age;  // 0 닿은 때, 1 가라앉은 때
varying flat float span; // 튀는 자리의 반너비, m
varying flat vec4 dice;  // 이번 방울에만 쓰는 0~1

// 보이는 땅의 삼각형 위 높이. 칸마다 두 끝의 높이차가 작은 대각선으로 가른다. src/geo/ground.gd의 height()와 같은 규칙이다.
float land(vec2 g){
    ivec2 last=textureSize(field,0)-1;
    vec2 at=clamp((g-field_map.xy)*field_map.z,vec2(0.),vec2(last));
    ivec2 i=min(ivec2(at),last-1);
    vec2 f=at-vec2(i);
    float a=texelFetch(field,i,0).r;
    float b=texelFetch(field,i+ivec2(1,0),0).r;
    float c=texelFetch(field,i+ivec2(0,1),0).r;
    float d=texelFetch(field,i+ivec2(1,1),0).r;
    if(abs(a-d)<=abs(b-c))return f.x>=f.y?a+(b-a)*f.x+(d-b)*f.y:a+(d-c)*f.x+(c-a)*f.y;
    return f.x+f.y<=1.?a+(b-a)*f.x+(c-a)*f.y:d+(c-d)*(1.-f.x)+(b-d)*(1.-f.y);
}
void vertex(){
    vec3 seed=MODEL_MATRIX[3].xyz;
    vec3 eye=CAMERA_POSITION_WORLD;
    vec3 ahead=-INV_VIEW_MATRIX[2].xyz;
    float clock=TIME*(2.1+1.4*INSTANCE_CUSTOM.x)+7.*INSTANCE_CUSTOM.y;
    float turn=floor(clock);
    age=clock-turn;
    dice=fract(INSTANCE_CUSTOM.xyzx*vec4(17.3,31.7,53.1,71.9)+turn*vec4(.618,.755,.431,.287));
    vec2 heart=eye.xz+normalize(ahead.xz+vec2(.0001,0.))*.42*reach;
    vec2 spot=fract(seed.xz+turn*vec2(.618,.755))*reach;
    vec2 g=heart+mod(spot-heart+.5*reach,reach)-.5*reach;
    vec3 root=vec3(g.x,land(g)+.012,g.y);
    float far_=length(root-eye);
    span=.070+.095*dice.x;
    vec3 side=normalize(vec3(INV_VIEW_MATRIX[0].x,0.,INV_VIEW_MATRIX[0].z));
    VERTEX=root+side*(UV.x-.5)*2.*span+vec3(0.,1.5*span*UV.y,0.)-seed;
    tone=strength*(.50+.40*dice.w)*(1.-.7*age)*smoothstep(2.4,4.8,far_)*(1.-smoothstep(13.,20.,far_));
    vec3 in_=abs(root-cave)-cave_half;
    tone*=step(0.,max(in_.x,max(in_.y,in_.z)));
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
    float drops=bead(u,1.5*dice.y-.75,.40+.80*dice.z,.0085+.0055*dice.w,px);
    drops=max(drops,.8*step(.40,dice.w)*bead(u,.70-1.4*dice.z,.25+.60*dice.x,.0075,px));
    drops=max(drops,.6*step(.72,dice.x)*bead(u,.8*dice.w-.4,.20+.90*dice.y,.0065,px));
    vec2 lie=vec2((u.x-.4*(dice.z-.5))/(.34+.46*dice.y),u.y/max(.08,1.3*px));
    float glint=(1.-smoothstep(.40,1.,length(lie)))*(1.-smoothstep(.10,.75,age));
    ALBEDO=vec3(.790,.848,.868);
    ALPHA=tone*max(drops,.8*glint);
}
