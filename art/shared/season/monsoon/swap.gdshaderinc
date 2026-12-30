// 게임 셰이더의 ss_veil과 ss_direct를 장마의 식으로 돌리는 매크로. light.gdshaderinc 다음에 빈 줄을 하나 두고 부른다.
// 빈 줄이 필요한 까닭은 dusk/swap.gdshaderinc에 적었다. fragment() 안에서만 펼쳐지고, 두 색은 변수여야 한다.
// 맑은 날의 공기는 걷어 둔다. 물기는 공기 밑의 제 색에 얹혀야 하므로 mon_ray()가 마지막에 공기를 칠한다.
#define ss_veil(at_,metres_) vec4(0.)
#define ss_direct(lit_,dark_) mon_ray(lit_,dark_,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,(INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz,INV_VIEW_MATRIX[3].xyz);EMISSION=dark_
