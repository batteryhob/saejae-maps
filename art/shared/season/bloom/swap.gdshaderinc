// 게임 셰이더의 붓을 봄볕의 식으로 돌리는 매크로. light.gdshaderinc 다음에 빈 줄을 하나 두고 부른다.
// 빈 줄이 필요한 까닭은 dusk/swap.gdshaderinc에 적었다. ss_direct의 두 인자는 변수여야 한다.
// BL_LEAF, BL_TURF, BL_PETAL은 bloom.gd가 셰이더에 맞춰 앞에 적는다. 수관은 한 덩어리로, 돌과 땅과 줄기는 제 면으로
// 볕을 받는다. 풀은 땅과 이어지도록 면을 가르지 않는다.
// 공기는 걷어 두었다가 bl_ray()가 마지막에 한 번 덮는다. 그늘을 앉힌 다음이라야 안개까지 어두워지지 않는다.
#define ss_veil(at_,metres_) vec4(0.)
#define SS_SUN bl_key
#define sun bl_key
#if defined(BL_LEAF)
#define BL_FACE dot(normalize(sc_volume.xyz+vec3(.0001)),bl_key)
#define BL_THIN 1.-smoothstep(.06,.55,abs(dot(normalize(sc_volume.xyz+vec3(.0001)),(INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz)))
#elif defined(BL_TURF)
#define BL_FACE 1.
#define BL_THIN smoothstep(.40,.95,t)
#elif defined(BL_PETAL)
#define BL_FACE 1.
#define BL_THIN 1.
#else
#define BL_FACE dot((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz,bl_key)
#define BL_THIN 0.
#endif
#if defined(BL_LEAF)||defined(BL_TURF)||defined(BL_PETAL)
#define BL_STONE 0.
#else
#define BL_STONE 1.
#endif
#define ss_direct(lit_,dark_) bl_ray(lit_,dark_,BL_FACE,BL_THIN,BL_STONE,(INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz,INV_VIEW_MATRIX[3].xyz);EMISSION=dark_
