extends RefCounted
## U자형 계단(staircase.gd)을 오르내리는 NPC 동선. origin은 항상 출발층 중심.

const UP_X := -5.11  # 왼쪽 레인, 올라갈 때 입구
const DOWN_X := -2.71  # 오른쪽 레인, 내려갈 때 입구
const LANE_MAX := 0.32
const HALL_Z := 0.85  # 계단 앞 복도 지점
const FRONT_Z := -0.10  # 경사와 복도가 만나는 선
const TURN_Z := -2.92  # 참 앞선
const CROSS_Z := -3.57  # 참에서 옆 레인으로 건너는 선
const RISE := 1.60  # 반 층 높이
const EDGE_X := -1.00  # 계단실 오른쪽 벽. 이보다 왼쪽은 트인 계단 앞
const AISLE_Z := 1.75  # 벽가 가구와 열린 문짝을 비켜 걷는 복도 선
const DOOR_X := 2.475
const DOOR_Z := 0.36
const INNER_Z := -1.00  # 집 안에서 문 축에 맞춰 서는 깊이


## 한 층 이동 경로. 내려갈 때 origin은 위층(출발층) 원점이다.
static func flight(origin: Vector3, up: bool, lane: float = 0.0) -> PackedVector3Array:
	var shift := clampf(lane, -LANE_MAX, LANE_MAX)
	var from_x := (UP_X if up else DOWN_X) + shift
	var to_x := (DOWN_X if up else UP_X) + shift
	var half := RISE if up else -RISE
	var path := PackedVector3Array(
		[
			Vector3(from_x, 0.0, HALL_Z),
			Vector3(from_x, 0.0, FRONT_Z),
			Vector3(from_x, half, TURN_Z),
			Vector3(from_x, half, CROSS_Z),
			Vector3(to_x, half, CROSS_Z),
			Vector3(to_x, half, TURN_Z),
			Vector3(to_x, half * 2.0, FRONT_Z),
			Vector3(to_x, half * 2.0, HALL_Z),
		]
	)
	for i in path.size():
		path[i] += origin
	return path


## 복도나 집 안(열린 문 경유)의 at에서 입구까지 간 뒤 flight를 잇는다. at은 origin과 같은 좌표계.
static func approach(origin: Vector3, at: Vector3, up: bool, lane: float = 0.0) -> PackedVector3Array:
	var x := at.x - origin.x
	var z := at.z - origin.z
	var stops := PackedVector3Array()
	if x > EDGE_X and z < DOOR_Z:
		# 집 안: 문에서 옆으로 벗어난 만큼 벽에서 떨어져 문 축에 선 뒤 곧게 나간다
		var inner_z := clampf(z, INNER_Z, maxf(DOOR_Z - absf(x - DOOR_X), INNER_Z))
		stops.append(origin + Vector3(DOOR_X, 0.0, inner_z))
		x = DOOR_X
		z = DOOR_Z
	if x > EDGE_X:
		# 복도: 지나갈 벽이 길수록 벽에서 멀리, 최대 AISLE_Z까지 나와 걷는다
		var walk_z := clampf(z, minf(HALL_Z + x - EDGE_X, AISLE_Z), AISLE_Z)
		stops.append(origin + Vector3(x, 0.0, maxf(z, walk_z)))
		stops.append(origin + Vector3(EDGE_X, 0.0, walk_z))
	stops.append_array(flight(origin, up, lane))

	var path := PackedVector3Array([at])
	for stop in stops:
		if not stop.is_equal_approx(path[path.size() - 1]):  # 겹친 점은 버린다
			path.append(stop)
	return path


## 경로의 3D 길이(m).
static func length_of(path: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


## 시작점에서 distance(m)만큼 간 위치. 양 끝에서 멈추고, 빈 경로는 ZERO.
static func sample(path: PackedVector3Array, distance: float) -> Vector3:
	if path.is_empty():
		return Vector3.ZERO
	var left := maxf(distance, 0.0)
	for i in range(1, path.size()):
		var span := path[i - 1].distance_to(path[i])
		if span > 0.0 and left <= span:  # 길이 0 구간은 건너뛴다
			return path[i - 1].lerp(path[i], left / span)
		left -= span
	return path[path.size() - 1]
