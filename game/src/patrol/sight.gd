extends RefCounted
## 순찰병 눈에서 인물이 얼마나 보이고 얼마나 빨리 알아채는지 계산한다. 상태는 갖지 않는다.

const WORLD_LAYER := 1
## Trooper의 고글 높이. 걸음에 따른 머리 흔들림은 시야에 섞지 않는다.
const EYE_HEIGHT := 1.51
const RANGE := 11.0
const HALF_ANGLE := deg_to_rad(55.0)
## 이 안에서는 뒤에 있어도 기척을 느낀다. 막힌 벽 너머는 느끼지 못한다 (m)
const TOUCH := 1.2
## 온몸이 보이게 걸어서 가까이 있을 때 1초에 차는 위험도
const BASE_RATE := 1.3

## 지금 키에 대한 비율. 웅크리면 표본도 함께 낮아진다
const HEIGHTS: Array[float] = [0.2, 0.5, 0.75, 0.93]
## 정강이·허리·어깨·머리 단면의 반폭 (m). 머리 높이에서 어깨 폭까지 보이면 안 된다.
const WIDTHS: Array[float] = [0.13, 0.15, 0.18, 0.09]


## 몸의 표본 가운데 세계 충돌에 가려지지 않은 비율 (0~1)
static func exposure(space: PhysicsDirectSpaceState3D, eye: Vector3, feet: Vector3, height: float) -> float:
	return shown(visible_rows(space, eye, feet, height))


static func shown(rows: Array[PackedVector3Array]) -> float:
	var seen := 0
	for row in rows:
		seen += row.size()
	return float(seen) / (HEIGHTS.size() * 3)


## HEIGHTS의 각 단면에서 가려지지 않은 표본의 위치. 다 가려진 단면은 비어 있다
static func visible_rows(space: PhysicsDirectSpaceState3D, eye: Vector3, feet: Vector3, height: float) -> Array[PackedVector3Array]:
	var side := ((feet - eye) * Vector3(1, 0, 1)).normalized().cross(Vector3.UP)
	var rows: Array[PackedVector3Array] = []
	for i in HEIGHTS.size():
		var row := PackedVector3Array()
		var center := feet + Vector3.UP * height * HEIGHTS[i]
		for offset in range(-1, 2):
			var point := center + side * WIDTHS[i] * offset
			if is_clear(space, eye, point):
				row.append(point)
		rows.append(row)
	return rows


static func is_clear(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, WORLD_LAYER)).is_empty()


## 거리와 각도만 본다. 차폐는 exposure가 판정한다
static func in_view(forward: Vector3, offset: Vector3) -> bool:
	var flat := offset * Vector3(1, 0, 1)
	return flat.length() <= TOUCH or flat.length() <= RANGE and forward.angle_to(flat) <= HALF_ANGLE


## 1초에 차는 위험도. 멀거나 조금 보이거나 웅크리면 느리고, 달리면 빠르다
static func rate(seen: float, distance: float, crouched: bool, running: bool) -> float:
	var value := BASE_RATE * seen * lerpf(1.0, 0.2, clampf(inverse_lerp(2.0, RANGE, distance), 0.0, 1.0))
	if crouched:
		return value * 0.6
	return value * 1.6 if running else value
