// 게임 셰이더의 ss_veil과 ss_direct를 해질녘 식으로 돌리는 매크로. dusk.gdshaderinc 다음에 빈 줄을 하나
// 두고 부른다. 전처리기는 불러온 파일을 다음 빈 줄에서 한 번 더 펼치므로, 같은 파일에 두거나 바로 이어
// 부르면 sansu.gdshaderinc의 함수 정의까지 바뀐다. 게임 셰이더의 사본에만 붙고 연구용 물감은 쓰지 않는다.
//
// fragment() 안에서만 펼쳐진다. DUSK_LEAF와 DUSK_TURF는 study.gd가 셰이더에 맞춰 앞에 적는다.
// 수관은 한 덩어리로, 돌과 줄기는 제 면으로 해를 받는다. 풀은 땅과 이어지도록 면을 가르지 않는다.
#define DUSK_AT vec3((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz)
#define DUSK_LENS vec3(INV_VIEW_MATRIX[3].xyz)
#ifdef DUSK_LEAF
#define DUSK_KEEP 1.
#define DUSK_FACE dot(normalize(sc_volume.xyz+vec3(.0001)),DUSK_SUN)
#define DUSK_EDGE 1.-smoothstep(.06,.46,abs(dot(normalize(sc_volume.xyz+vec3(.0001)),(INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz)))
#else
#define DUSK_KEEP 0.
#ifdef DUSK_TURF
#define DUSK_FACE 1.
#define DUSK_EDGE 0.
#else
#define DUSK_FACE dot((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz,DUSK_SUN)
#define DUSK_EDGE 1.-smoothstep(.08,.48,abs(dot(NORMAL,VIEW)))
#endif
#endif
#define ss_veil(at_,metres_) vec4(0.)
#define ss_direct(lit_,dark_) dusk_ray(lit_,dark_,DUSK_KEEP,DUSK_FACE,DUSK_EDGE,DUSK_AT,DUSK_LENS);EMISSION=dusk_base(dark_,DUSK_KEEP,DUSK_FACE,DUSK_EDGE,DUSK_AT,DUSK_LENS)
