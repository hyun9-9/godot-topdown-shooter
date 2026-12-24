extends SceneTree
## 회수반 검사: 실제 주차장에서 여섯 명의 배치, 역할별 동작, 장애물과 서로의 간격, 가림, 중립, R과 F6을 본다.
## 실행 (저장소 루트에서): godot --headless --path game --fixed-fps 60 --script res://tests/salvage_crew_test.gd
## 종료 코드: 통과 0, 실패 1

const Character := preload("res://src/character/character.gd")
const Crew := preload("res://src/salvage/crew.gd")
const Patrol := preload("res://src/patrol/patrol.gd")
const Worker := preload("res://src/salvage/worker.gd")

const OUTFITS := ["cap_female", "cap_male", "hood_female", "hood_male", "shell_female", "shell_male"]
## 가장 긴 동선 한 바퀴보다 긴 시간 (틱)
const FULL_ROUND := 45 * 60
## 두 사람의 중심이 이보다 가까우면 겹쳐 보인다 (m)
const CLEARANCE := 0.9

var _player: Character
var _patrol: Patrol
var _crew: Crew
var _failures := 0
var _errors := ErrorLog.new()


class ErrorLog extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			count += 1


func _initialize() -> void:
	OS.add_logger(_errors)
	await process_frame
	root.size = Vector2i(1600, 900)
	for scenario: Callable in [
		_six_people_are_placed, _seen_on_the_first_screen, _everyone_keeps_working, _routes_stay_apart,
		_cover_hides_them, _neutral_and_out_of_the_way, _restart_returns_them, _only_in_the_parking_lot,
	]:
		var before := _failures
		await _restart()
		await scenario.call()
		print("salvage_crew_test: %s %s" % ["ok  " if _failures == before else "FAIL", scenario.get_method()])
	print("salvage_crew_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d checks)" % _failures))
	quit(0 if _failures == 0 else 1)


## 스크립트 오류가 나면 기다리던 흐름이 끊기므로 바로 끝낸다
func _physics_process(_delta: float) -> bool:
	if _errors.count > 0:
		printerr("salvage_crew_test: FAIL: errors were logged, see above")
		quit(1)
	return false


func _six_people_are_placed() -> void:
	var outfits := _crew.workers.map(func(worker: Worker) -> String: return worker.outfit.resource_path.get_file().get_basename())
	outfits.sort()
	_check(outfits == OUTFITS, "one man and one woman for each role, got %s" % [outfits])
	_check(_patrol.guards.size() == 2, "the two guards remain")
	_check(get_nodes_in_group("characters") == [_player], "the crew are not playable characters")
	for worker in _crew.workers:
		_check(worker.global_position.is_equal_approx(_at(worker.route[0])), "%s starts at its first stop" % worker.name)
		# 선 자세의 실제 크기. 발바닥은 바닥에, 키는 민간인과 비슷해야 한다
		var skin: MeshInstance3D = _rig(worker).get_node("Outfit")
		var box := skin.global_transform * skin.get_aabb()
		_check(absf(box.position.y) < 0.02, "%s stands on the ground, got %.3f" % [worker.name, box.position.y])
		var pavement := 0.018 if worker.position.x < -12.565 else 0.0
		_check(absf(box.position.y - pavement) < 0.001, "%s rests on the visible ground" % worker.name)
		_check(absf(box.end.y - _player.stand_height) < 0.08, "%s is as tall as a civilian, got %.2f" % [worker.name, box.end.y])
		# 원본의 +Z가 가는 쪽(-Z)을 본다
		_check(_rig(worker).global_basis.z.normalized().dot(-worker.global_basis.z) > 0.99, "%s faces forward" % worker.name)


func _seen_on_the_first_screen() -> void:
	var camera: Camera3D = current_scene.get_node("QuarterCamera")
	# 위쪽 안내와 아래쪽 조작 설명을 뺀 부분
	var clear := Rect2(0, 100, 1600, 720)
	var seen := _crew.workers.filter(func(worker: Worker) -> bool:
		return worker.get_node("Model").is_visible_in_tree() \
				and clear.has_point(camera.unproject_position(worker.global_position)) \
				and clear.has_point(camera.unproject_position(worker.global_position + Vector3.UP * 1.8)))
	_check(not seen.is_empty(), "someone is fully on the first screen")
	print("salvage_crew_test: first screen shows %s" % ", ".join(seen.map(func(worker: Worker) -> String: return worker.name)))


func _everyone_keeps_working() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	var space := _crew.get_world_3d().direct_space_state
	var logs := {}
	for worker in _crew.workers:
		logs[worker] = {"stops": {}, "tasks": {}, "top": 0.0, "walk": 0, "reach": 0.0, "head": 0.0, "stride": 0.0, "carried": 0, "gap": 0.0}
	for tick in FULL_ROUND:
		var before := _crew.workers.map(func(worker: Worker) -> Vector3: return worker.global_position)
		await physics_frame
		for i in 6:
			var worker := _crew.workers[i]
			if worker.position.x > -12.32:
				_check(is_zero_approx(worker.get_node("Model").position.y), "%s back on asphalt" % worker.name)
			var log: Dictionary = logs[worker]
			var moved := worker.global_position.distance_to(before[i])
			log.top = maxf(log.top, moved * 60.0)
			log.tasks[worker.task] = true
			for stop: Dictionary in worker.route:
				if worker.task == stop.task and worker.global_position.is_equal_approx(_at(stop)):
					log.stops[stop.at] = true
			var hands := (_bone(worker, "LeftHand") + _bone(worker, "RightHand")) * 0.5
			if worker.task == Worker.Task.WALK:
				if moved > 0.001:
					log.walk += 1
					log.stride = maxf(log.stride, absf(_bone(worker, "LeftFoot").z - _bone(worker, "RightFoot").z))
			else:
				_check(moved < 0.001, "%s stands still at work" % worker.name)
				log.reach = maxf(log.reach, -hands.z)
				log.head = maxf(log.head, absf(_facing(worker, "Head")))
			var box: Node3D = worker.get_node("Model/Load")
			_check(box.visible == worker.carrying, "%s shows the box only while carrying" % worker.name)
			if worker.carrying:
				log.carried += 1
				log.gap = maxf(log.gap, (worker.global_transform.affine_inverse() * box.global_position).distance_to(hands))
			if tick % 3 == 0:
				query.transform = Transform3D(Basis.IDENTITY, worker.global_position + Vector3.UP * 0.9)
				_check(space.intersect_shape(query).is_empty(), "%s walks into an obstacle at %s" % [worker.name, worker.global_position])
	var speeds := {}
	for worker in _crew.workers:
		var log: Dictionary = logs[worker]
		speeds[worker.walk_speed] = true
		_check(log.stops.size() == worker.route.size(), "%s works at every stop, got %d" % [worker.name, log.stops.size()])
		_check(log.top > worker.walk_speed * 0.9 and log.top < worker.walk_speed + 0.05, "%s walks at its own pace, got %.2f" % [worker.name, log.top])
		_check(log.walk > 300 and log.stride > 0.2, "%s takes real steps, got %d ticks and %.2f m" % [worker.name, log.walk, log.stride])
		match str(worker.name).trim_suffix("Female").trim_suffix("Male"):
			"Scout":
				_check(log.head > 0.45, "%s looks around, got %.2f rad" % [worker.name, log.head])
				_check(log.tasks.keys().all(func(task: Worker.Task) -> bool: return task in [Worker.Task.WALK, Worker.Task.LOOK]), "%s only searches" % worker.name)
			"Retriever":
				_check(log.tasks.has(Worker.Task.WORK) and log.reach > 0.4, "%s reaches for things, got %.2f m" % [worker.name, log.reach])
			"Carrier":
				_check(log.carried > 300 and log.gap < 0.3, "%s carries a box in both hands, got %d ticks and %.2f m" % [worker.name, log.carried, log.gap])
		_check(log.carried == 0 or str(worker.name).begins_with("Carrier"), "only carriers hold boxes")
	_check(speeds.size() == 6, "everyone has a different pace")


## 시각과 상관없이 겹치지 않도록 실제 위치가 아니라 동선 전체의 간격을 본다. 순찰병은 발각 뒤에도 경로 위에 머문다
func _routes_stay_apart() -> void:
	var paths := {}
	for worker in _crew.workers:
		paths[worker.name] = worker.route
	for guard in _patrol.guards:
		paths[guard.name] = guard.route
	var names := paths.keys()
	for i in names.size():
		for j in range(i + 1, names.size()):
			var gap := INF
			for a in paths[names[i]].size():
				for b in paths[names[j]].size():
					var points := Geometry2D.get_closest_points_between_segments(
							paths[names[i]][a].at, paths[names[i]][(a + 1) % paths[names[i]].size()].at,
							paths[names[j]][b].at, paths[names[j]][(b + 1) % paths[names[j]].size()].at)
					gap = minf(gap, points[0].distance_to(points[1]))
			_check(gap >= CLEARANCE, "%s and %s keep apart, got %.2f m" % [names[i], names[j], gap])


func _cover_hides_them() -> void:
	# 배송 밴(1.96m) 북쪽에 서면 그 남쪽에서 일하는 회수원이 가려지고, 남쪽으로 나오면 보인다
	var retriever := _worker("RetrieverMale")
	await _put(Vector3(-6, 0, 2.9))
	_check(not retriever.get_node("Model").is_visible_in_tree(), "the van hides the retriever")
	await _put(Vector3(-6, 0, 12.5))
	_check(retriever.get_node("Model").is_visible_in_tree(), "the retriever shows in the open")
	# 상자를 든 채 가려지면 상자도 남지 않는다
	var carrier := _worker("CarrierMale")
	for i in 600:
		if carrier.carrying and carrier.speed > 0.5:
			break
		await physics_frame
	await _put(Vector3(14, 0, -6))
	_check(carrier.carrying and carrier.get_node("Model/Load").is_visible_in_tree(), "the box shows with the carrier")
	await _put(Vector3(15, 0, 9))
	_check(carrier.carrying and not carrier.get_node("Model/Load").is_visible_in_tree(), "the box hides with the carrier")
	# 1.22m 담장: 서면 보이고 바로 뒤에 웅크리면 가려진다
	var scout := _worker("ScoutMale")
	_crew.reset()
	for i in 600:
		if scout.global_position.is_equal_approx(_at(scout.route[1])):
			break
		await physics_frame
	await _put(Vector3(9.6, 0, 7.4))
	var standing: bool = scout.get_node("Model").is_visible_in_tree()
	_player.wants_crouch = true
	await _ticks(30)
	_check(standing and not scout.get_node("Model").is_visible_in_tree(), "a low wall hides the scout from a crouch only")


func _neutral_and_out_of_the_way() -> void:
	_check(_crew.find_children("*", "CollisionObject3D", true, false).is_empty(), "nothing blocks movement or sight")
	# 바로 옆에 오래 서 있어도 하던 일을 계속하고 아무에게도 알리지 않는다
	var scout := _worker("ScoutMale")
	await _put(Vector3(6, 0, 10.2))
	var stops := {}
	for i in 20 * 60:
		await physics_frame
		stops[scout._stop] = true
	_check(stops.size() == 4, "keeps working beside the player")
	_check(not _patrol.detected and is_zero_approx(_patrol.danger()), "tells the guards nothing")
	# 가는 길에 서 있으면 앞에서 기다렸다가, 비키면 다시 간다
	_crew.reset()
	await _put(Vector3(6.2, 0, 9.1))
	var nearest := INF
	for i in 360:
		await physics_frame
		nearest = minf(nearest, scout.global_position.distance_to(_player.global_position))
	_check(nearest > 0.7 and nearest < 1.0 and is_zero_approx(scout.speed), "waits in front of the player, got %.2f m" % nearest)
	await _put(Vector3(6.2, 0, 12.5))
	await _ticks(180)
	_check(scout.global_position.is_equal_approx(_at(scout.route[1])), "goes on when the way is clear")
	# 일하는 사람 쪽으로 달려가도 막히거나 밀지 않는다
	_crew.reset()
	await _put(Vector3(4.6, 0, 11.5))
	_player.move_direction = Vector3.FORWARD
	_player.wants_run = true
	await _ticks(40)
	_check(_player.global_position.z < 9.1 and scout.global_position.is_equal_approx(_at(scout.route[0])), "neither blocks nor is pushed")


func _restart_returns_them() -> void:
	current_scene.restart()
	var first := _states()
	await _ticks(500)
	_check(_states() != first and _crew.workers.any(func(worker: Worker) -> bool: return worker.carrying), "work goes on before R")
	_key(KEY_R)
	_check(_states() == first, "R returns everyone to the first place and task")
	_check(_crew.workers.all(func(worker: Worker) -> bool: return not worker.get_node("Model/Load").visible), "R clears the boxes")
	await _ticks(500)
	var second := _states()
	_key(KEY_R)
	await _ticks(500)
	_check(_states() == second, "the same routine repeats after R")


func _only_in_the_parking_lot() -> void:
	current_scene.restart()
	var first := _states()
	await _ticks(200)
	var old := _crew
	_key(KEY_F6)
	await _ticks(2)
	await process_frame
	_check(not is_instance_valid(old) and current_scene.find_children("*", "Node3D", true, false).all(
			func(node: Node) -> bool: return not node is Worker), "nobody is in the training yard")
	_key(KEY_R)
	_key(KEY_F6)
	_crew = current_scene.map.crew
	_check(_states() == first, "F6 brings a fresh crew")
	_check(_crew.workers.all(func(worker: Worker) -> bool: return worker.target == _player), "they know who is looking")


## 시작 장면을 새로 연다. 정확한 자리에 세우도록 키 입력은 끈다
func _restart() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	_player = current_scene.get_node("LocalPlayer").character
	_patrol = current_scene.map.patrol
	_crew = current_scene.map.crew
	current_scene.get_node("LocalPlayer").set_physics_process(false)
	await _ticks(5)


func _worker(id: String) -> Worker:
	return _crew.get_node(id)


func _at(stop: Dictionary) -> Vector3:
	return Vector3(stop.at.x, 0, stop.at.y)


func _states() -> Array:
	return _crew.workers.map(func(worker: Worker) -> Array:
		return [worker.global_transform, worker.task, worker.elapsed, worker.speed, worker.carrying])


func _rig(worker: Worker) -> Skeleton3D:
	return worker.get_node("Model").rig


## 회수반 한 명을 기준으로 한 뼈의 위치. 앞이 -Z다
func _bone(worker: Worker, bone: String) -> Vector3:
	var rig := _rig(worker)
	return worker.global_transform.affine_inverse() * rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone)).origin


## 뼈가 몸 앞에서 좌우로 돌아간 각도
func _facing(worker: Worker, bone: String) -> float:
	var rig := _rig(worker)
	var forward := rig.get_bone_global_pose(rig.find_bone(bone)).basis.z
	return atan2(forward.x, forward.z)


func _put(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.move_direction = Vector3.ZERO
	_player.reset_physics_interpolation()
	await _ticks(3)


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		printerr("salvage_crew_test: FAIL: " + what)
