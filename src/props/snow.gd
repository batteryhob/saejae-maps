extends "res://src/props/kickrock.gd"
## 눈더미. 5스테이지 전투터마다 하나다. 차면 눈덩이가 몸이 향한 쪽으로 곧게 굴러가며 커진다. 멀리 선 표적일수록 더 비껴 서도 맞는다.
## 바닥과 장애물을 검사하는 거리, 기절과 재사용은 기존 발차기 규칙을 따른다. 수치는 [가설]이다.


func spread(along: float) -> float:
	return HALF_WIDTH + along * 0.3


func _size() -> Vector2:
	return Vector2(0.7, 0.6)
