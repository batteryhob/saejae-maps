extends "res://src/props/splash.gd"
## 낙엽더미. 4스테이지 전투터마다 하나다. 차면 몸이 향한 쪽으로 낙엽이 부채꼴로 흩날려 그 안의 표적을 모두 멈춘다.
## 바닥과 장애물을 검사하는 거리, 기절과 재사용은 기존 발차기 규칙을 따른다. 물보다 가벼워 더 넓게 퍼진다. 수치는 [가설]이다.


func spread(along: float) -> float:
	return 0.9 + along * 0.55


func _size() -> Vector2:
	return Vector2(0.8, 0.4)
