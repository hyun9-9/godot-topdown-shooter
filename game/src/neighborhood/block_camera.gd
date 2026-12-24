extends "res://src/player/quarter_camera.gd"
## 작은 실내의 화면 끝에는 빈 공간보다 출입구와 도주할 복도가 보이게 한다.
## 가로가 좁은 창에서는 인물 주변에 같은 여백이 남도록 더 바짝 따라간다.


func _goal() -> Vector3:
	var center := super()
	var size := get_viewport().get_visible_rect().size
	var horizontal := clampf(0.52 * size.x / maxf(size.y, 1.0) - 0.21, 0.12, 0.68)
	center.x *= 1.0 - horizontal
	center.z *= 0.42
	return center
