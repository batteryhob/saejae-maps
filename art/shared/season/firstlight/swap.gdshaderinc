// 게임 셰이더의 붓을 밤과 새벽의 식으로 돌리는 매크로. light.gdshaderinc 다음에 빈 줄을 하나 두고 부른다.
// 빈 줄이 필요한 까닭은 dusk/swap.gdshaderinc에 적었다. ss_direct의 둘째 인자는 변수여야 한다.
// FL_LEAF, FL_TURF, FL_FLAT은 dawn.gd가 셰이더에 맞춰 앞에 적는다. 수관은 한 덩어리로, 돌과 줄기는 제 면으로
// 빛을 받는다. 풀은 땅과 이어지도록 면을 가르지 않는다.
#define ss_veil(at_,metres_) vec4(0.)
#define ss_sumi(metres_) fl_sumi(metres_)
// 농담과 붓의 무게도 그 시각의 빛 쪽을 따른다.
#define SS_SUN fl_key
#define sun fl_key
#ifndef FL_FLAT
#define FL_AT (INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz
#if defined(FL_LEAF)
#define FL_FACE dot(normalize(sc_volume.xyz+vec3(.0001)),fl_key)
#elif defined(FL_TURF)
#define FL_FACE 1.
#else
#define FL_FACE dot((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz,fl_key)
#endif
#define ss_direct(lit_,dark_) fl_ray(lit_,dark_,FL_FACE,FL_AT,INV_VIEW_MATRIX[3].xyz);EMISSION=dark_
#endif
