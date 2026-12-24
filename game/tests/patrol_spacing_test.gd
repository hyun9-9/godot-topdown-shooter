extends SceneTree
## Godot 4.7.2 · --headless --path game --fixed-fps 60 --script res://tests/patrol_spacing_test.gd
## 실제 주차장 중앙 차로에 정지 작업자와 임시 벽을 놓아 평시 통행을 확인한다.

const Guard := preload("res://src/patrol/guard.gd")
const Walkways := preload("res://src/patrol/walkways.gd")
const CLEAR := Walkways.BODY_RADIUS * 2.0
var guard: Guard
var other: Guard
var worker: Node3D
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	guard = current_scene.map.patrol.get_node("Center")
	other = current_scene.map.patrol.get_node("East")
	worker = current_scene.map.crew.workers[0]
	worker.set_physics_process(false)
	await physics_frame
	# 실제 순찰 경로 위 1.5m 앞에 작업자를 세운다. 지나간 후에는 정해진 지점으로 돌아온다.
	var first := await _worker_in_lane()
	current_scene.restart()
	var second := await _worker_in_lane()
	_check(first.size() == second.size(), "same path length on restart")
	for i in mini(first.size(), second.size()):
		if not first[i].is_equal_approx(second[i]):
			_check(false, "different route on restart at tick %d" % i)
			break
	await _crossing()
	await _head_on()
	await _one_side()
	await _blocked_lane()
	print("patrol_spacing_test: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _worker_in_lane() -> PackedVector3Array:
	current_scene.restart()
	var goal := Vector3(3.0, 0.0, 2.1)
	var at := guard.position + guard.position.direction_to(goal) * 1.5
	worker.position = at
	var path := PackedVector3Array()
	var gap := INF
	var nearest := INF
	var previous := guard.position
	var safe := true
	for i in 420:
		await physics_frame
		var pos := guard.position
		path.append(pos)
		gap = minf(gap, pos.distance_to(at))
		nearest = minf(nearest, pos.distance_to(goal))
		safe = safe and _valid_step(guard, previous)
		previous = pos
	print("worker gap %.3f m, waypoint error %.3f m" % [gap, nearest])
	_check(gap >= CLEAR - 0.001, "passes the worker without overlap")
	_check(safe and worker.position.is_equal_approx(at), "no wall crossing, jumps or pushing")
	_check(nearest < 0.02, "resumes route")
	return path


func _patrol(who: Guard, from: float, to: float) -> void:
	who.route = [{"at": Vector2(0, from)}, {"at": Vector2(0, to), "looks": [0.0], "hold": 8.0}]
	who.head_start = 0.0
	who.reset()


## 작업자가 차로를 가로지른다. 멈춰서 양보한 뒤 원래 경로로 복귀해야 한다.
func _crossing() -> void:
	current_scene.restart()
	_patrol(guard, -6, 0)
	var gap := INF
	var lateral := 0.0
	for i in 420:
		worker.position = Vector3(minf(-2.25 + 0.95 * i / 60.0, 2.4), 0, -3)
		await physics_frame
		gap = minf(gap, guard.position.distance_to(worker.position))
		lateral = maxf(lateral, absf(guard.position.x))
	print("crossing gap %.3f m, lateral %.3f m" % [gap, lateral])
	_check(gap >= CLEAR - 0.001 and lateral < 0.3, "yields instead of following across")
	_check(guard.position.z > -0.05, "resumes after crossing")


func _head_on() -> void:
	current_scene.restart()
	_patrol(guard, -6, 0)
	_patrol(other, 0, -6)
	var nearest := INF
	var safe := true
	for i in 450:
		var a := guard.position
		var b := other.position
		await physics_frame
		safe = safe and _valid_step(guard, a) and _valid_step(other, b)
		nearest = minf(nearest, guard.position.distance_to(other.position))
	print("head-on gap %.3f m, end %s / %s" % [nearest, guard.position, other.position])
	_check(safe and nearest >= CLEAR - 0.001, "head-on clearance")
	_check(guard.position.z > -0.05 and other.position.z < -5.95, "head-on guards both pass")


func _wall(x: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 2.0, 9.0)
	shape.shape = box
	body.add_child(shape)
	body.position = Vector3(x, 1.0, -3.0)
	current_scene.map.add_child(body)
	return body


func _single_lane() -> void:
	current_scene.restart()
	other.set_physics_process(false)
	other.position = Vector3(10.7, 0, 0.5)
	_patrol(guard, -6, 0)
	worker.position = Vector3(0, 0, -3)


func _one_side() -> void:
	for side: float in [-1.0, 1.0]:
		_single_lane()
		var wall := _wall(0.85 * side)
		var safe := true
		var gap := INF
		for i in 420:
			var before := guard.position
			await physics_frame
			gap = minf(gap, guard.position.distance_to(worker.position))
			safe = safe and _valid_step(guard, before) and guard.position.x * side < 0.45
		_check(guard.position.z > -0.05 and safe and gap >= CLEAR - 0.001, "takes the open side of the lane")
		wall.queue_free()
		await physics_frame


func _blocked_lane() -> void:
	_single_lane()
	var walls := [_wall(0.85), _wall(-0.85)]
	var nearest := INF
	var safe := true
	var parked := Vector3.ZERO
	for i in 240:
		var before := guard.position
		await physics_frame
		nearest = minf(nearest, guard.position.distance_to(worker.position))
		safe = safe and _valid_step(guard, before)
		if i == 180:
			parked = guard.position
	print("blocked gap %.3f m, stop %s, drift %.3f m" % [nearest, guard.position, guard.position.distance_to(parked)])
	_check(guard.position.z > -5.5 and guard.position.z < -3.6 and nearest >= CLEAR - 0.001, "wait before obstruction")
	_check(guard.position.distance_to(parked) < 0.03, "no oscillation while waiting")
	worker.position = Vector3(5, 0, 10)
	for i in 275:
		var before := guard.position
		await physics_frame
		safe = safe and _valid_step(guard, before)
	_check(guard.position.z > -0.05 and safe, "resumes once the lane opens")
	for wall in walls:
		wall.queue_free()
	await physics_frame


func _valid_step(who: Guard, previous: Vector3) -> bool:
	return who.state == Guard.State.PATROL and previous.distance_to(who.position) <= Guard.WALK_SPEED / 60.0 + 0.001 \
			and who.walkways.can_walk(who.get_world_3d().direct_space_state, previous, who.position)


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("patrol_spacing_test: ", message)
		failed = true
