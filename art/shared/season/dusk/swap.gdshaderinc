// 게임 셰이더의 ss_veil과 ss_direct를 해질녘 식으로 돌리는 매크로. light.gdshaderinc 다음에 빈 줄을 하나
// 두고 부른다. 전처리기는 불러온 파일을 다음 빈 줄에서 한 번 더 펼치므로, 같은 파일에 두거나 바로 이어
// 부르면 sansu.gdshaderinc의 함수 정의까지 바뀐다. dusk.gd가 만드는 셰이더 사본에만 붙는다.
//
// fragment() 안에서만 펼쳐진다. DUSK_LEAF, DUSK_TURF, DUSK_BARK, DUSK_HOUSE, DUSK_FLAT은 dusk.gd가 셰이더에 맞춰 앞에 적는다.
// 수관은 한 덩어리로, 돌과 줄기는 제 면으로 해를 받는다. 풀은 땅과 이어지도록 면을 가르지 않는다.
#define DUSK_AT vec3((INV_VIEW_MATRIX*vec4(VERTEX,1.)).xyz)
#define DUSK_LENS vec3(INV_VIEW_MATRIX[3].xyz)
#ifdef DUSK_LEAF
#define DUSK_KEEP 1.
#define DUSK_DYE(c_) dusk_singe(c_,world_p,local_p.y)
#define DUSK_FACE dot(normalize(sc_volume.xyz+vec3(.0001)),DUSK_SUN)
#define DUSK_EDGE 1.-smoothstep(.06,.46,abs(dot(normalize(sc_volume.xyz+vec3(.0001)),(INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz)))
#else
#ifdef SS_PILE
// 포갠 낙엽도 수관처럼 제 빛을 남긴다. 산불 자리에는 갈색이 비칠 만큼만 재를 앉힌다.
#define DUSK_KEEP 1.
#define DUSK_DYE(c_) mix(c_,dusk_grime(c_,DUSK_AT),.57)
#else
#define DUSK_KEEP 0.
#endif
#ifdef DUSK_TURF
#define DUSK_FACE 1.
#define DUSK_EDGE 0.
#define DUSK_DYE(c_) dusk_blade(c_,world_p,local_p.y)
#else
#define DUSK_FACE dot((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz,DUSK_SUN)
#define DUSK_EDGE 1.-smoothstep(.08,.48,abs(dot(NORMAL,VIEW)))
#ifdef DUSK_BARK
#define DUSK_DYE(c_) dusk_soot(c_,world_p,local_p.y)
#endif
#ifdef DUSK_HOUSE
#define DUSK_DYE(c_) dusk_lick(c_,world_p,local_p.y)
#endif
#ifndef DUSK_DYE
#define DUSK_DYE(c_) dusk_grime(c_,DUSK_AT)
#endif
#endif
#endif
#ifndef DUSK_DYE
#define DUSK_DYE(c_) c_
#endif
#ifdef DUSK_FLAT
// 물. 빛을 받지 않는 재질이라 ss_direct가 없다. 한낮의 공기를 걷고, 다 그린 색은 dusk.gd가 fragment() 끝에
// 적는 dusk_water()가 물들인다.
#define ss_veil(at_,metres_) vec4(0.)
#else
#define ss_veil(at_,metres_) vec4(0.)
#define ss_direct(lit_,dark_) dusk_ray(DUSK_DYE(lit_),DUSK_DYE(dark_),DUSK_KEEP,DUSK_FACE,DUSK_EDGE,DUSK_AT,DUSK_LENS);EMISSION=dusk_base(DUSK_DYE(dark_),DUSK_KEEP,DUSK_FACE,DUSK_EDGE,DUSK_AT,DUSK_LENS)
#endif
