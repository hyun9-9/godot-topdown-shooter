extends RefCounted
## 순찰병이 장애물을 돌아가는 길. 격자에서 길을 찾고, 실제로 걸을 직선은 몸 크기의 캡슐로 다시 확인한다.

const WORLD_LAYER := 1
const CELL := 0.3
## 걷는 몸의 반지름과, 격자에서 장애물과 띄우는 거리 (m). 대각선으로 이은 칸 사이에서도 몸이 닿지 않는 여유다
const BODY_RADIUS := 0.34
const CLEARANCE := 0.43
## 이보다 낮은 턱은 넘어 다닌다 (m)
const STEP_HEIGHT := 0.1
## 빈 칸을 찾는 범위 (칸)
const SEARCH_CELLS := 14
const STRIDE := 4

var elevation := 0.0
var _grid := AStarGrid2D.new()
var _body := PhysicsShapeQueryParameters3D.new()


func _init() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = BODY_RADIUS
	capsule.height = 1.6
	_body.shape = capsule
	_body.collision_mask = WORLD_LAYER


## bounds는 걸을 수 있는 땅(X, Z), boxes는 바닥을 뺀 상자 충돌체다. 길은 모두 origin에서 이어진 곳에만 난다
func build(bounds: Rect2, boxes: Array[CollisionShape3D], origin: Vector3) -> void:
	elevation = origin.y
	var first := Vector2i((bounds.position / CELL).ceil())
	_grid.region = Rect2i(first, Vector2i((bounds.end / CELL).floor()) - first + Vector2i.ONE)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for shape in boxes:
		_block(shape)
	_close_islands(_nearest(origin))


## 차 사이처럼 둘러싸여 드나들 수 없는 빈 칸을 막는다. 그 안으로 가거나 거기서 떠나는 길을 찾지 않게 한다
func _close_islands(origin: Vector2i) -> void:
	var reached := {origin: true}
	var open: Array[Vector2i] = [origin]
	while not open.is_empty():
		var cell: Vector2i = open.pop_back()
		for way: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var other := cell + way
			if _grid.is_in_boundsv(other) and not _grid.is_point_solid(other) and not reached.has(other):
				reached[other] = true
				open.append(other)
	var region := _grid.region
	for x in range(region.position.x, region.end.x):
		for z in range(region.position.y, region.end.y):
			if not reached.has(Vector2i(x, z)):
				_grid.set_point_solid(Vector2i(x, z))


func _block(shape: CollisionShape3D) -> void:
	var half: Vector3 = (shape.shape as BoxShape3D).size * 0.5
	var box := (shape.global_transform * AABB(-half, half * 2.0)).grow(CLEARANCE)
	if box.end.y - CLEARANCE < STEP_HEIGHT + elevation or box.position.y + CLEARANCE > elevation + 1.8:
		return
	var inverse := shape.global_transform.affine_inverse()
	for x in range(ceili(box.position.x / CELL), floori(box.end.x / CELL) + 1):
		for z in range(ceili(box.position.z / CELL), floori(box.end.z / CELL) + 1):
			var cell := Vector2i(x, z)
			if not _grid.is_in_boundsv(cell):
				continue
			# 돌려 세운 상자도 모서리까지의 실제 거리로 본다
			var local := inverse * Vector3(x * CELL, shape.global_position.y, z * CELL)
			var gap := Vector2(maxf(absf(local.x) - half.x, 0.0), maxf(absf(local.z) - half.z, 0.0))
			if gap.length() < CLEARANCE:
				_grid.set_point_solid(cell)


## from에서 goal로 갈 때 곧장 걸어갈 다음 지점. 더 가까이 갈 길이 없으면 from을 그대로 돌려준다
func next(space: PhysicsDirectSpaceState3D, from: Vector3, goal: Vector3) -> Vector3:
	goal.y = elevation
	if can_walk(space, from, goal):
		return goal
	var start := _nearest(from)
	if not can_walk(space, from, _place(start)):
		# 격자보다 좁은 차 사이에 들어와 있다. 곧장 나갈 수 있는 가장 가까운 칸부터 벗어난다
		start = _nearest(from, func(cell: Vector2i) -> bool: return can_walk(space, from, _place(cell)))
	var path := _grid.get_id_path(start, _nearest(goal), true)
	# 가까운 칸부터 성큼성큼 짚어 가다가, 막히면 그 사이에서 곧장 닿는 마지막 칸을 고른다
	var best := -1
	while best + STRIDE < path.size() and can_walk(space, from, _place(path[best + STRIDE])):
		best += STRIDE
	while best + 1 < path.size() and can_walk(space, from, _place(path[best + 1])):
		best += 1
	return from if best < 0 else _place(path[best])


## 몸이 어디에도 닿지 않고 곧장 걸어갈 수 있는지
func can_walk(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	_body.transform = Transform3D(Basis.IDENTITY, Vector3(from.x, elevation + STEP_HEIGHT + 0.8, from.z))
	_body.motion = (to - from) * Vector3(1, 0, 1)
	if space.cast_motion(_body)[1] < 1.0:
		return false
	# 이미 겹쳐 있던 물체는 cast_motion이 알려 주지 않는다
	_body.transform.origin += _body.motion
	_body.motion = Vector3.ZERO
	return space.intersect_shape(_body, 1).is_empty()


func _place(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * CELL, elevation, cell.y * CELL)


## 장애물에 붙은 자리는 가장 가까운 빈 칸으로 옮긴다. fits가 있으면 그 조건도 맞아야 한다
func _nearest(at: Vector3, fits := Callable()) -> Vector2i:
	var point := Vector2(at.x, at.z) / CELL
	var last := _grid.region.end - Vector2i.ONE
	var cell := Vector2i(point.round()).clamp(_grid.region.position, last)
	for reach in range(0, SEARCH_CELLS):
		var best := cell
		var distance := INF
		for x in range(-reach, reach + 1):
			for z in range(-reach, reach + 1):
				var other := cell + Vector2i(x, z)
				if maxi(absi(x), absi(z)) != reach or not _grid.is_in_boundsv(other) or _grid.is_point_solid(other):
					continue
				if point.distance_squared_to(Vector2(other)) < distance and (not fits.is_valid() or fits.call(other)):
					best = other
					distance = point.distance_squared_to(Vector2(other))
		if distance < INF:
			return best
	return cell
