extends Node3D
## 대피 경로의 위치는 세계 시각에서 구한다. 불러와도 같은 경로에서 걷기를 이어간다.
const Rig := preload("res://src/character/civilian_model.tscn")
const Model := preload("res://src/character/civilian_model.gd")
const District := preload("res://src/neighborhood/district.gd")
const Route := preload("res://src/neighborhood/stair_path.gd")
const DOWN := Vector3(-2.71, 0, 0)
const UP := Vector3(-5.11, 0, 0)
const DUCK := 0.62
const SHIRTS := ["358d88", "b26155", "5673a5", "84619c"]
var sheltering := false
var leaving := false
var person_id := 0
var _seat := Vector3.ZERO
var _crouch := 0.0
var _model: Model


func settle(at: Vector3, owner_id: int) -> void:
	person_id = owner_id
	_seat = at
	position = at
	rotation.y = 1.2
	_model = Rig.instantiate()
	add_child(_model)
	_model.set_appearance("female" if owner_id % 2 == 1 else "male", "normal")
	# 인물별 재질에만 적용한다. 플레이어와 공용 의상은 그대로 둔다.
	var top: MeshInstance3D = _model.wardrobe.parts.top
	top.material_override.set_shader_parameter("tint", Color(SHIRTS[(owner_id - 1) % SHIRTS.size()]))


## 첫 구간은 대기석에서, 중간 층은 올라가는 계단에서 시작해 내려가는 계단까지 걷는다.
func _path(start: Vector3, goal: Vector3, ratio: float) -> Vector3:
	var corner_a := Vector3(start.x, 0, 2.04)
	var corner_b := Vector3(goal.x, 0, 2.04)
	var first := start.distance_to(corner_a)
	var second := corner_a.distance_to(corner_b)
	var length := first + second + corner_b.distance_to(goal)
	var s := clampf(ratio, 0, 1) * length
	if s <= first:
		return start.move_toward(corner_a, s)
	if s <= first + second:
		return corner_a.move_toward(corner_b, s - first)
	return corner_b.move_toward(goal, s - first - second)


func sync(world: District, alarm: bool, delta: float) -> void:
	var kin: Dictionary = world.people[person_id - 1]
	var before := position
	sheltering = alarm
	leaving = world.family_moving(kin)
	var route := world.family_progress(kin)
	var resting := _seat + Vector3.BACK * (DUCK if sheltering else 0.0)
	if leaving:
		position = _path(_seat if route < 1.0 else UP, DOWN, fposmod(route, 1.0))
	elif route < 0.0:
		position = _path(UP, resting, 1.0 + route)
	else:
		position = position.move_toward(resting, 2.0 * delta) if delta > 0 else resting
	_animate_step(before, route, delta)


## 출발층 복도부터 계단참을 거쳐 대피층 좌석까지 끊김 없이 진행한다.
func walk_home(world: District, alarm: bool, delta: float, base: Vector3, lane: float = 0.0) -> void:
	var kin: Dictionary = world.people[person_id - 1]
	var before := position
	sheltering = alarm
	leaving = world.family_moving(kin)
	var progress := world.family_progress(kin)
	var center := base + Vector3.UP * (world.family_floor(kin) - 1) * 3.20
	var resting := _seat + Vector3.BACK * (DUCK if sheltering else 0.0)
	var start := Vector3(Route.UP_X + lane, 0, 0.85)
	if leaving:
		var points := PackedVector3Array([center + start])
		if progress < 1.0:
			points = PackedVector3Array(
				[center + _seat, center + Vector3(_seat.x, 0, 2.04), center + Vector3(Route.DOWN_X + lane, 0, 2.04)]
			)
		points.append_array(Route.flight(center, false, lane))
		position = Route.sample(points, fposmod(progress, 1.0) * Route.length_of(points))
	elif progress < 0.0:
		position = center + _path(start, resting, 1.0 + progress)
	else:
		position = position.move_toward(center + resting, delta * 2.0) if delta > 0.0 else center + resting
	_animate_step(before, progress, delta)


func _animate_step(before: Vector3, progress: float, delta: float) -> void:
	if delta <= 0.0 or before.distance_to(position) > 0.5:
		reset_physics_interpolation()
		return
	var step := position - before
	if step.length_squared() > 0.000001:
		rotation.y = rotate_toward(rotation.y, atan2(-step.x, -step.z), delta * 9)
	else:
		rotation.y = rotate_toward(rotation.y, 1.2, delta * 4)
	_crouch = move_toward(_crouch, 1.0 if sheltering and not leaving and progress >= 0.0 else 0.0, delta * 3.5)
	_model.animate(global_basis.inverse() * step / delta, false, _crouch, delta)
