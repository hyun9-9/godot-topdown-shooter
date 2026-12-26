extends Node3D
## 대피 경로의 위치는 세계 시각에서 구한다. 불러와도 같은 경로에서 걷기를 이어간다.
const Rig := preload("res://src/character/civilian_model.tscn")
const Model := preload("res://src/character/civilian_model.gd")
const District := preload("res://src/neighborhood/district.gd")
const Route := preload("res://src/neighborhood/stair_path.gd")
const DOWN := Vector3(-2.71, 0, 0)
const UP := Vector3(-5.11, 0, 0)
const DUCK := 0.62
## 폭행을 당하거나 본 뒤 몸을 숨기는 시간(초).
const FRIGHT := 6.0
const SHIRTS := ["358d88", "b26155", "5673a5", "84619c"]
var sheltering := false
var leaving := false
var person_id := 0
var trauma := preload("res://src/combat/trauma.gd").new()
var fear := 0.0
var _seat := Vector3.ZERO
var _facing := 1.2
var _crouch := 0.0
var _fallen := false
var _model: Model


func settle(at: Vector3, owner_id: int) -> void:
	person_id = owner_id
	_seat = at
	position = at
	rotation.y = _facing
	var sex := "female" if owner_id % 2 == 1 else "male"
	_dress(sex, "normal", Color(SHIRTS[(owner_id - 1) % SHIRTS.size()]))


## 2층 방문객. 구역 인물이 아니므로 sync 대신 wait_at_table로 갱신한다.
func meet(at: Vector3, female: bool) -> void:
	position = at
	_facing = 2.10
	rotation.y = _facing
	_dress("female" if female else "male", "slim", Color("3d6899"))


func _dress(sex: String, build: String, tint: Color) -> void:
	_model = Rig.instantiate()
	add_child(_model)
	_model.set_appearance(sex, build)
	# 인물별 재질에만 적용한다. 플레이어와 공용 의상은 그대로 둔다.
	var top: MeshInstance3D = _model.wardrobe.parts.top
	top.material_override.set_shader_parameter("tint", tint)


func can_talk() -> bool:
	return not trauma.down() and fear <= 0.0


## 맞은 사람은 이미 쓰러졌어도 부상이 쌓인다. 목격자는 겁만 먹는다.
func assaulted(who: Node3D, direct: bool, power := 0.0, lethal := false) -> void:
	fear = FRIGHT
	if not direct:
		return
	var gap := global_position - who.global_position
	gap.y = 0.0
	var away := (global_basis.inverse() * gap).normalized() if gap.length_squared() > 0.0001 else Vector3.BACK
	trauma.hit(false, power, lethal)
	_model.flinch(away, 1.0)
	if trauma.down() and not _fallen:
		_fall(trauma.fall_direction)


func _fall(direction: Vector3) -> void:
	_fallen = true
	_crouch = 0.0
	_model.fall(direction)


## 자세는 부상 상태를 따른다. 공포는 의식이 있을 때만 줄어 깨어난 뒤에도 잠시 숨는다.
func _recover(delta: float) -> void:
	trauma.tick(delta)
	if trauma.down():
		return
	if _fallen:
		_fallen = false
		_model.stand_up()
	fear = move_toward(fear, 0.0, delta)


## 세계 시각은 이미 delta만큼 흘렀으니 도착도 그만큼 미뤄 경로 위 위치를 붙든다.
## 깨어나는 순간의 delta도 누워 있던 시간이므로 _recover보다 먼저 부른다.
func _hold_route(world: District, kin: Dictionary, delta: float) -> void:
	if trauma.down() and (world.family_moving(kin) or world.family_progress(kin) < 0.0):
		kin.arrival += delta


func _rest(alarm: bool) -> Vector3:
	return _seat + Vector3.BACK * (DUCK if alarm else 0.2 if sheltering else 0.0)


func duck_amount() -> float:
	return _crouch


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
	_hold_route(world, kin, delta)
	_recover(delta)
	sheltering = alarm or fear > 0.0
	leaving = world.family_moving(kin)
	var route := world.family_progress(kin)
	if _fallen:
		position = before
	elif leaving:
		position = _path(_seat if route < 1.0 else UP, DOWN, fposmod(route, 1.0))
	elif route < 0.0:
		# 걷는 중의 공포는 목적지를 바꾸지 않는다. 바꾸면 경로 위 위치가 튄다.
		position = _path(UP, _rest(alarm), 1.0 + route)
	else:
		var resting := _rest(alarm)
		position = position.move_toward(resting, 2.0 * delta) if delta > 0 and not trauma.down() else resting
	_animate_step(before, route, delta)


## 출발층 복도부터 계단참을 거쳐 대피층 좌석까지 끊김 없이 진행한다.
func walk_home(world: District, alarm: bool, delta: float, base: Vector3, lane: float = 0.0) -> void:
	var kin: Dictionary = world.people[person_id - 1]
	var before := position
	_hold_route(world, kin, delta)
	_recover(delta)
	sheltering = alarm or fear > 0.0
	leaving = world.family_moving(kin)
	var progress := world.family_progress(kin)
	var center := base + Vector3.UP * (world.family_floor(kin) - 1) * 3.20
	var start := Vector3(Route.UP_X + lane, 0, 0.85)
	if _fallen:
		position = before
	elif leaving:
		var points := PackedVector3Array([center + start])
		if progress < 1.0:
			points = PackedVector3Array(
				[center + _seat, center + Vector3(_seat.x, 0, 2.04), center + Vector3(Route.DOWN_X + lane, 0, 2.04)]
			)
		points.append_array(Route.flight(center, false, lane))
		position = Route.sample(points, fposmod(progress, 1.0) * Route.length_of(points))
	elif progress < 0.0:
		position = center + _path(start, _rest(alarm), 1.0 + progress)
	else:
		var resting := center + _rest(alarm)
		position = position.move_toward(resting, delta * 2.0) if delta > 0.0 and not trauma.down() else resting
	_animate_step(before, progress, delta)


## 구역 시각 없이 탁자 곁에서 기다린다. 겁이 나면 그 자리에서 몸을 낮춘다.
## 외부 가족은 권역의 기록을 따른다. 모델의 자동 회복으로 기록을 덮어쓰지 않는다.
func sync_contact(state:Array,delta:float)->void:
	if state[1]<trauma.hp and trauma.hp<100.0 and not _fallen:
		_model.flinch(Vector3.BACK,1.0)
	trauma.hp=state[1]
	trauma.remaining=state[2]
	trauma.fall_direction=state[3]
	if _fallen and not trauma.down():
		_fallen=false
		_model.stand_up()
	fear=move_toward(fear,0.0,delta)
	sheltering=fear>0
	_animate_step(position,0.0,delta)


func wait_at_table(delta: float) -> void:
	_recover(delta)
	sheltering = fear > 0.0
	_animate_step(position, 0.0, delta)


func _animate_step(before: Vector3, progress: float, delta: float) -> void:
	if trauma.down():
		# 쓰러진 채 불러왔다면 제자리를 잡은 첫 호출에서 눕힌다.
		if not _fallen:
			_fall(trauma.fall_direction)
			_model.animate(Vector3.ZERO, false, 0.0, 1.0)
			reset_physics_interpolation()
		if delta > 0.0:
			_model.animate(Vector3.ZERO, false, 0.0, delta)
		return
	if delta <= 0.0 or before.distance_to(position) > 0.5:
		reset_physics_interpolation()
		return
	var step := position - before
	if step.length_squared() > 0.000001:
		rotation.y = rotate_toward(rotation.y, atan2(-step.x, -step.z), delta * 9)
	else:
		rotation.y = rotate_toward(rotation.y, _facing, delta * 4)
	_crouch = move_toward(_crouch, 1.0 if sheltering and not leaving and progress >= 0.0 else 0.0, delta * 3.5)
	_model.animate(global_basis.inverse() * step / delta, false, _crouch, delta)
