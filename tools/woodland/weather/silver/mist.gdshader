// 폭포 아래의 엷고 넓은 물안개. 붓으로 한 번 번진 물자국을 여러 겹 눕힌다.
// 지면 가까이에서는 스스로 옅어져 땅과 맞닿는 선이 생기지 않는다.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

uniform sampler2D paper : filter_linear_mipmap, repeat_enable;
uniform sampler2D field : filter_nearest, repeat_disable;
uniform vec3 field_map;
varying vec3 spot;
varying vec2 own; // 자리마다 다른 결, 짙기

float land(vec2 g){
    vec2 at=clamp((g-field_map.xy)*field_map.z,vec2(0.),vec2(textureSize(field,0))-2.);
    ivec2 i=ivec2(floor(at));
    vec2 f=fract(at);
    return mix(mix(texelFetch(field,i,0).r,texelFetch(field,i+ivec2(1,0),0).r,f.x),
        mix(texelFetch(field,i+ivec2(0,1),0).r,texelFetch(field,i+ivec2(1,1),0).r,f.x),f.y);
}
void vertex(){
    // custom: 결, 반너비, 반높이, 짙기
    vec3 seat=MODEL_MATRIX[3].xyz;
    own=INSTANCE_CUSTOM.xw;
    float sway=sin(.13*TIME+6.2832*own.x);
    vec3 side=INV_VIEW_MATRIX[0].xyz;
    spot=seat+side*((2.*UV.x-1.)*INSTANCE_CUSTOM.y+1.4*sway)+vec3(0.,(2.*UV.y-1.)*INSTANCE_CUSTOM.z+.25*sway,0.);
    VERTEX=spot-seat;
}
void fragment(){
    vec2 u=2.*UV-1.;
    float puff=clamp((texture(paper,u*vec2(.21,.12)+own.x*vec2(3.1,1.7)+vec2(.004*TIME,0.)).r-.57)*4.,-1.,1.);
    float body=smoothstep(.02,.88,1.-length(u)+.20*puff);
    ALBEDO=mix(vec3(.800,.870,.905),vec3(.950,.974,.985),smoothstep(-.6,.7,u.y+.35*puff));
    ALPHA=own.y*body*smoothstep(-.2,1.6,spot.y-land(spot.xz));
}
