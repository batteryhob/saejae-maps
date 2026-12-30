// 게임 셰이더의 ss_direct를 한겨울 식으로 돌리는 매크로. light.gdshaderinc 다음에 빈 줄을 하나 두고 부른다.
// 빈 줄이 필요한 까닭은 dusk/swap.gdshaderinc에 적었다. fragment() 안에서만 펼쳐지고, 두 인자는 변수여야 한다.
#define ss_direct(lit_,dark_) still_ray(lit_,dark_,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,(INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz,UV,INV_VIEW_MATRIX[3].xyz,TIME);EMISSION=dark_
