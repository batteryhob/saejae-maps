extends RefCounted
## 맵마다의 바람 세기. 쪽과 바람머리의 꼴은 wind.gdshaderinc 하나에 있고, 여기서는 재질의 `wind`에 넘길 크기만 정한다.
## 비 오는 G–I는 monsoon.gd가, 눈 오는 M–O는 flurry.gd가 날씨를 따라 다시 적으므로 이 값은 들머리에서만 쓰인다.

const WAY := Vector2(0.904, 0.427)  # 바람이 가는 쪽. wind.gdshaderinc의 SW_WAY와 같다
const FORCE := {
	"a": 0.55, "b": 0.66, "c": 0.82,  # 고요한 달밤에서 새벽바람으로
	"d": 1.0, "e": 0.95, "f": 1.1,  # 꽃을 나르는 봄바람
	"g": 0.85, "h": 1.0, "i": 1.4,  # 비를 몰고 오는 바람
	"j": 1.15, "k": 1.3, "l": 1.45,  # 억새를 눕히고 불을 키우는 마른 바람
	"m": 0.9, "n": 1.2, "o": 1.6,
}

const ROOF := 4.2  # 바람에 날리는 것이 들지 않는 기도굴의 반지름(m)


static func dress(mat: ShaderMaterial, map: String) -> void:
	mat.set_shader_parameter("wind", FORCE[map])


## 바람을 타는 재질인가. 땅, 바위, 줄기는 아니다. 풀은 이 값을 안쪽 파일에서 받으므로 글이 아니라 셰이더에 묻는다.
static func moves(mat: ShaderMaterial) -> bool:
	return mat.shader != null and mat.shader.get_shader_uniform_list().any(func(row: Dictionary) -> bool: return row.name == "wind")


## 꽃잎, 가랑잎, 눈이 날아들지 않을 기도굴의 자리. 셰이더의 `roofs`에 넘긴다.
static func roofs(stage: Node) -> PackedVector4Array:
	var out := PackedVector4Array()
	for part: Node3D in stage.get_node(^"Pieces").get_children():
		if part.get_meta("kind", "") == "cave":
			var heart: Vector3 = stage.anchor(part.get_meta("id"))
			out.append(Vector4(heart.x, heart.y + 1.6, heart.z, ROOF))
	out.resize(4)
	return out
