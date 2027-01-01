// 수관의 모양과 빛을 받을 방향은 바람에 휘기 전의 좌표에서 정한다.
// 색상과 붓자국은 sansu_crown.gdshaderinc와 수종별 셰이더가 담당한다.
varying vec4 sc_volume;

vec4 sc_envelope(vec3 pos, mat3 normal_to_world, vec2 root_xz, bool pine){
    float angle=dot(pos.xz,vec2(.72,-.55));
    float seed=.72*sin(dot(root_xz,vec2(.697,.236)))+.28*cos(dot(root_xz,vec2(-.26,.581)));
    // 소나무는 비스듬히 겹친 층으로, 활엽수는 둥근 덩어리로 빛을 받는다.
    float arc=pos.y+(pine?.095:.21)*angle;
    float ledge=sin(arc*(pine?3.63:2.38)+seed*2.7+.61*sin(angle*1.83+seed));
    vec3 bulge=pos;
    bulge.y=(pos.y-(pine?4.56:4.08))*(pine?.41:.78)+.47+(pine?1.54:.81)*ledge;
    bulge.xz+=vec2(.31,-.18)*ledge;
    vec3 mass=normalize(normal_to_world*(bulge+vec3(.001)));
    return vec4(mass,seed);
}
