extends RefCounted
## survey.gd는 접지 음영을 굽는 코드를 실행한 스크립트 곁에서 찾는다. raw.gd가 runtime/의 것을 쓰게 잇는다.
## 음영 파일 이름이 -이면 굽지 않는다. 옛 판은 조사만 하면 되고, 물길 계획이 없으면 구울 수도 없다.
const Bake = preload("../runtime/contact.gd")

static func bake(path: String, stage, assets: Dictionary, rows: Array, adults: Dictionary) -> Error:
	return OK if path == "-" else Bake.bake(path, stage, assets, rows, adults)
