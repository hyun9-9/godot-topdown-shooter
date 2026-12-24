extends SceneTree
## 순찰 검사: 실제 주차장과 물리에서 순찰 이동, 시야와 엄폐, 발각과 회복, 도착 결과, R과 F6, 화면 표시를 본다.
## 실행 (저장소 루트에서): godot --headless --path game --fixed-fps 60 --script res://tests/patrol_test.gd
## 종료 코드: 통과 0, 실패 1

const Character := preload("res://src/character/character.gd")
const Guard := preload("res://src/patrol/guard.gd")
const GuardScene := preload("res://src/patrol/guard.tscn")
const Patrol := preload("res://src/patrol/patrol.gd")
const Sight := preload("res://src/patrol/sight.gd")

const START := Vector3(0, 0, 13)
const DOOR := Vector3(0, 0, -12.6)
const NORTH := 0.0
const WEST := 90.0
const SOUTH := 180.0
const EAST := -90.0
## 순찰 한 바퀴보다 긴 시간 (틱)
const FULL_ROUND := 60 * 60

var _player: Character
var _patrol: Patrol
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
		_threat_shows_up_soon, _guards_walk_stop_and_look, _low_wall_hides_a_crouch, _van_hides_more_than_a_sedan, _angle_and_distance_matter,
		_running_and_crouching_change_the_pace, _detection_builds_up_and_recovers, _loses_track_without_seeing_through,
		_suspicion_fades, _guards_think_separately, _guards_do_not_block, _unseen_arrival, _seen_arrival,
		_restart_clears_everything, _round_trip_starts_fresh, _sight_view_is_separate, _hud_stays_clear,
	]:
		var before := _failures
		await _restart()
		await scenario.call()
		print("patrol_test: %s %s" % ["ok  " if _failures == before else "FAIL", scenario.get_method()])
	print("patrol_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d checks)" % _failures))
	quit(0 if _failures == 0 else 1)


## 스크립트 오류가 나면 기다리던 흐름이 끊기므로 바로 끝낸다
func _physics_process(_delta: float) -> bool:
	if _errors.count > 0:
		printerr("patrol_test: FAIL: errors were logged, see above")
		quit(1)
	return false


func _threat_shows_up_soon() -> void:
	# 출발점에서 가만히 있어도 순찰병의 온몸이 곧 화면에 들어온다
	var camera: Camera3D = current_scene.get_node("QuarterCamera")
	var screen := Rect2(Vector2.ZERO, root.size)
	var waited := 0
	while waited < 600 and not _patrol.guards.any(func(guard: Guard) -> bool:
			return screen.has_point(camera.unproject_position(guard.global_position)) \
					and screen.has_point(camera.unproject_position(guard.global_position + Vector3.UP * 1.8))):
		await physics_frame
		waited += 1
	_check(waited < 600, "a guard is on screen within 10 s, waited %d ticks" % waited)
	print("patrol_test: a guard is on screen after %.1f s" % (waited / 60.0))


func _guards_walk_stop_and_look() -> void:
	_check(_patrol.guards.size() == 2, "two guards")
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	var space := _patrol.get_world_3d().direct_space_state
	var visited := [{}, {}]
	var looked := [0, 0]
	var turned_while_walking := 0.0
	var fastest := 0.0
	for tick in FULL_ROUND:
		var before: Array = _patrol.guards.map(func(guard: Guard) -> Transform3D: return guard.global_transform)
		await physics_frame
		for i in 2:
			var guard := _patrol.guards[i]
			var moved := guard.global_position.distance_to(before[i].origin)
			var turned: float = guard.global_basis.z.angle_to(before[i].basis.z)
			fastest = maxf(fastest, moved * 60.0)
			if moved > 0.001:
				turned_while_walking = maxf(turned_while_walking, turned)
			elif turned < 0.0001:
				looked[i] += 1
			for point: Dictionary in guard.route:
				if guard.position.distance_to(Vector3(point.at.x, 0, point.at.y)) < 0.05:
					visited[i][point.at] = true
			if tick % 3 == 0:
				query.transform = Transform3D(Basis.IDENTITY, guard.global_position + Vector3.UP * 0.9)
				var hits := space.intersect_shape(query)
				_check(hits.is_empty(), "%s walks into an obstacle at %s" % [guard.name, guard.global_position])
			_check(guard.global_position.distance_to(START) > Sight.RANGE, "%s cannot see the start" % guard.name)
	for i in 2:
		var points := {}
		for point: Dictionary in _patrol.guards[i].route:
			points[point.at] = true
		_check(visited[i].size() == points.size(), "%s visits every point" % _patrol.guards[i].name)
		_check(looked[i] > 120, "%s stops to look, got %d ticks" % [_patrol.guards[i].name, looked[i]])
	_check(turned_while_walking < 0.02, "turns before walking on, got %.3f rad" % turned_while_walking)
	_check(fastest < Guard.WALK_SPEED + 0.05, "walks at a steady pace, got %.2f m/s" % fastest)
	_check(is_zero_approx(_patrol.danger()) and not _patrol.detected, "waiting at the start is safe")


func _low_wall_hides_a_crouch() -> void:
	# 동쪽 가운데 담장(높이 1.22m) 바로 뒤
	var guard := _post(Vector2(7.5, 0), EAST)
	await _stand_at(Vector3(12.85, 0, 0), false)
	_check(guard.exposure > 0.2 and guard.exposure < 0.8, "standing shows the upper body, got %.2f" % guard.exposure)
	await _stand_at(Vector3(12.85, 0, 0), true)
	_check(is_zero_approx(guard.exposure) and guard.covered, "crouching close to the wall hides, got %.2f" % guard.exposure)
	_check(_patrol.level() == Patrol.Level.COVER and _threat(guard) < 0, "cover leaves the screen empty")
	await _stand_at(Vector3(15.6, 0, 0), true)
	_check(guard.exposure > 0.0, "crouching away from the wall shows the head")
	# 담장 끝을 돌아 옆에서 보면 가까이 웅크려도 드러난다
	guard = _post(Vector2(13.2, -2.3), SOUTH)
	await _stand_at(Vector3(12.85, 0, 1.0), true)
	_check(guard.exposure > 0.9, "the wall does not hide from its side, got %.2f" % guard.exposure)


func _van_hides_more_than_a_sedan() -> void:
	# 서쪽 배송 밴(1.96m)과 동쪽 승용차(1.47m)의 뒤
	var guard := _post(Vector2(-6, 1), SOUTH)
	await _stand_at(Vector3(-6, 0, 5.98), false)
	_check(is_zero_approx(guard.exposure) and guard.covered, "a van hides someone standing, got %.2f" % guard.exposure)
	guard = _post(Vector2(5.8, -1), NORTH)
	await _stand_at(Vector3(5.8, 0, -5.98), false)
	_check(guard.exposure > 0.0 and guard.exposure < 0.5, "a sedan shows the head, got %.2f" % guard.exposure)
	await _stand_at(Vector3(5.8, 0, -5.98), true)
	_check(is_zero_approx(guard.exposure), "a sedan hides a crouch, got %.2f" % guard.exposure)


func _angle_and_distance_matter() -> void:
	var guard := _post(Vector2(0, 0), SOUTH)
	await _stand_at(Vector3(0, 0, 6), false)
	_check(is_equal_approx(guard.exposure, 1.0), "sees the whole body ahead")
	await _stand_at(Vector3(0, 0, -5), false)
	_check(is_zero_approx(guard.exposure) and not guard.covered, "does not see behind")
	await _stand_at(Vector3(0, 0, Sight.RANGE + 0.5), false)
	_check(is_zero_approx(guard.exposure), "does not see beyond the range")
	for side: float in [-1.0, 1.0]:
		for turn: float in [50.0, 60.0]:
			await _stand_at(Vector3(0, 0, 2.5).rotated(Vector3.UP, deg_to_rad(turn * side)), false)
			_check((guard.exposure > 0.0) == (turn < 55.0), "%.0f degrees to the side" % (turn * side))
	await _stand_at(Vector3(0, 0, -0.9), false)
	_check(guard.exposure > 0.0, "notices someone right behind")
	var near := await _gain(guard, Vector3(0, 0, 3))
	var far := await _gain(guard, Vector3(0, 0, 9))
	_check(far > 0.0 and near > far * 1.8, "closer is noticed sooner, %.2f and %.2f" % [near, far])


func _running_and_crouching_change_the_pace() -> void:
	var guard := _post(Vector2(0, -3), SOUTH)
	var gains := {}
	for pace: String in ["crouch", "walk", "run"]:
		await _stand_at(Vector3(0, 0, 3), pace == "crouch")
		_player.wants_run = pace == "run"
		# 제자리에서 비교할 수 있게 좌우로 오간다
		guard.gauge = 0.0
		for i in 24:
			_player.move_direction = Vector3.RIGHT if i % 12 < 6 else Vector3.LEFT
			await physics_frame
		gains[pace] = guard.gauge
	_check(gains.crouch < gains.walk and gains.walk < gains.run, "crouch < walk < run, got %s" % gains)


func _detection_builds_up_and_recovers() -> void:
	var guard := _post(Vector2(0, -3), SOUTH)
	_put(Vector3(0, 0, 3))
	await _ticks(6)
	_check(guard.state == Guard.State.PATROL and guard.gauge > 0.0 and guard.gauge < 0.3, "is not spotted at once")
	_check(_patrol.level() == Patrol.Level.WATCHED and _threat(guard) == Patrol.Threat.WATCHED, "the screen warns first")
	var states := [guard.state]
	for i in 180:
		await physics_frame
		if guard.state != states[-1]:
			states.append(guard.state)
		# 정지한 채로 검문이 끝나기 전에 발각 직후부터 옆으로 걷는다.
		if guard.state == Guard.State.ALERT:
			break
	_check(states == [Guard.State.PATROL, Guard.State.SUSPECT, Guard.State.ALERT], "patrol, suspicion, alert, got %s" % [states])
	_check(_patrol.detected and _threat(guard) in [Patrol.Threat.ALERT, Patrol.Threat.AIMING], "the screen shows the detection")
	# 옆으로 걸으면 제자리에서 돌며 바라본다
	_player.move_direction = Vector3.RIGHT
	await _ticks(60)
	_player.move_direction = Vector3.ZERO
	await _ticks(20)
	_check((-guard.global_basis.z).angle_to(_player.global_position - guard.global_position) < 0.1, "keeps facing the player")
	_check(_flat(guard.global_position).distance_to(Vector3(0, 0, -3)) < 0.01, "does not chase")
	_put(Vector3(-6, 0, 5.98))
	var seen: Vector3 = guard.last_seen
	await _wait_for(guard, Guard.State.SEARCH, 90)
	_check(_patrol.level() == Patrol.Level.SEARCH and _threat(guard) < 0, "the direction goes away with the sight")
	_check(guard.last_seen.distance_to(seen) < 0.2, "remembers only where the player was seen")
	await _wait_for(guard, Guard.State.PATROL, 300)
	await _ticks(300)
	_check(is_zero_approx(guard.gauge), "the danger drains away")
	_check((-guard.global_basis.z).angle_to(Vector3.BACK) < 0.05, "goes back to its post")
	_check(_patrol.detected, "still remembers the detection")


func _loses_track_without_seeing_through() -> void:
	# 밴 뒤에서 움직여도 바라보는 쪽이 따라오지 않고 순찰병의 방향도 알 수 없다
	var guard := _post(Vector2(-6, 1), SOUTH)
	guard.state = Guard.State.ALERT
	guard.gauge = 1.0
	guard.last_seen = Vector3(-9.5, 0, 5)
	_put(Vector3(-7.3, 0, 5.98))
	_player.move_direction = Vector3.RIGHT
	await _ticks(30)
	_check(is_zero_approx(guard.exposure) and guard.last_seen == Vector3(-9.5, 0, 5), "the van keeps the position secret")
	_check((-guard.global_basis.z).angle_to(Vector3(-3.5, 0, 4)) < 0.1, "looks at the last seen place")
	_check(_threat(guard) < 0, "the screen does not point at a hidden guard")


func _suspicion_fades() -> void:
	var guard := _post(Vector2(0, -3), SOUTH)
	_put(Vector3(0, 0, 3))
	await _wait_for(guard, Guard.State.SUSPECT, 120)
	_put(Vector3(-6, 0, 5.98))
	await _wait_for(guard, Guard.State.PATROL, 300)
	_check(not _patrol.detected, "suspicion alone is not a detection")


func _guards_think_separately() -> void:
	var first := _post(Vector2(0, -3), SOUTH)
	var second := _add_post(Vector2(0, -8), NORTH)
	_put(Vector3(0, 0, 3))
	await _wait_for(first, Guard.State.ALERT, 200)
	_check(second.state == Guard.State.PATROL and is_zero_approx(second.gauge), "the other guard knows nothing")
	_check(_patrol.level() == Patrol.Level.ALERT, "the most urgent guard decides the screen")


func _guards_do_not_block() -> void:
	var guard := _post(Vector2(0, 5), NORTH)
	_player.move_direction = Vector3.FORWARD
	_player.wants_run = true
	await _ticks(150)
	_check(_player.global_position.z < 3.0, "walks past a guard, got %s" % _player.global_position)
	_check(guard.global_position.is_equal_approx(Vector3(0, 0, 5)), "the guard is not pushed")


## 원래 순찰 두 명을 그대로 두고 출발점에서 때를 기다렸다가 달린다. 세 길 모두 들키지 않을 틈이 있어야 한다
func _unseen_arrival() -> void:
	var tries := {
		"west": [22, [Vector3(-11, 0, 13), Vector3(-11, 0, -11), Vector3(0, 0, -11.3), DOOR]],
		"east": [14, [Vector3(11, 0, 13), Vector3(11, 0, 1.5), Vector3(1.5, 0, 0), DOOR]],
		"centre": [19, [DOOR]],
	}
	for id: String in tries:
		current_scene.restart()
		_player.move_direction = Vector3.ZERO
		await _ticks(tries[id][0] * 60)
		var top: float = await _follow(tries[id][1])
		_check(current_scene.arrived and not _patrol.detected, "arrives by the %s without being detected" % id)
		_check(top < Guard.SUSPECT_AT, "nobody even stops to look at the %s, got %.2f" % [id, top])
		_check(current_scene.arrived_unseen and _hud_text("Title").is_empty(), "quiet arrival")
		_check(_objective_title() == "103동 도착", "the objective still says arrived")


func _seen_arrival() -> void:
	current_scene.restart()
	await _follow([DOOR])
	_check(current_scene.arrived and _patrol.detected, "running straight in is detected")
	_check(not current_scene.arrived_unseen and _hud_text("Title").is_empty(), "no arrival popup during combat")
	_check(_objective_title() == "103동 도착", "the objective still says arrived")


func _restart_clears_everything() -> void:
	current_scene.restart()
	var places := _patrol.guards.map(func(guard: Guard) -> Transform3D: return guard.global_transform)
	var guard := _patrol.guards[0]
	_put(guard.global_position + Vector3.BACK * 3)
	await _wait_for(guard, Guard.State.ALERT, 200)
	_check(_patrol.detected, "detected before R")
	_key(KEY_R)
	_check(not _patrol.detected and not current_scene.arrived_unseen and is_zero_approx(_patrol.danger()), "R clears the record")
	for i in 2:
		var other := _patrol.guards[i]
		_check(other.state == Guard.State.PATROL and other.last_seen == Vector3.ZERO and _threat(other) < 0, "R calms %s" % other.name)
		_check(other.global_transform.is_equal_approx(places[i]), "R returns %s to its first place" % other.name)
	await _ticks(2)
	_check(_hud_text("Title") == "" and current_scene.get_node("AlertHud").threats.is_empty(), "R resets the screen")


func _round_trip_starts_fresh() -> void:
	var worn: Dictionary = _player.get_node("Model").wardrobe.worn.duplicate()
	_put(_patrol.guards[0].global_position + Vector3.BACK * 3)
	await _wait_for(_patrol.guards[0], Guard.State.ALERT, 200)
	var old := _patrol
	_key(KEY_F6)
	await _ticks(2)
	await process_frame
	_check(not is_instance_valid(old) and get_nodes_in_group("characters").size() == 1, "the guards leave with the map")
	_check(not current_scene.get_node("AlertHud").visible, "no patrol screen in the training yard")
	_key(KEY_F7)
	await _ticks(30)
	_key(KEY_F6)
	_patrol = current_scene.map.patrol
	_check(_patrol.guards.size() == 2 and not _patrol.detected and is_zero_approx(_patrol.danger()), "a fresh patrol")
	_check(_patrol.guards.all(func(guard: Guard) -> bool: return guard.target == _player), "the guards watch the same character")
	_check(current_scene.get_node("AlertHud").visible and not current_scene.show_sight, "the screen returns, F7 did nothing")
	_check(_player.get_node("Model").wardrobe.worn == worn, "same equipment")


func _sight_view_is_separate() -> void:
	var fans := _patrol.guards.map(func(guard: Guard) -> MeshInstance3D: return guard.fan)
	_check(fans.all(func(fan: MeshInstance3D) -> bool: return not fan.visible), "hidden at first")
	var gains: Array[float] = []
	for shown in [false, true]:
		if shown:
			_key(KEY_F7)
		_patrol.reset()
		_put(_patrol.guards[0].global_position + Vector3.BACK * 5)
		await _ticks(20)
		gains.append(_patrol.guards[0].gauge)
	_check(gains[0] > 0.0 and is_equal_approx(gains[0], gains[1]), "the view does not change the detection, got %s" % [gains])
	_check(fans.all(func(fan: MeshInstance3D) -> bool: return fan.visible and fan.mesh.get_surface_count() == 2), "F7 shows both")
	# 밴을 마주 보면 부채꼴이 앞면(2.56m 앞)에서 잘린다
	var guard := _post(Vector2(-6, 1), SOUTH)
	guard.fan.set_shown(true)
	await _ticks(3)
	for layer: Dictionary in guard.fan.LAYERS:
		var ahead: float = guard.fan._reach(0.0, layer).length()
		_check(absf(ahead - 2.56) < 0.05, "the van cuts the view, got %.2f" % ahead)
	_key(KEY_F7)
	_check(not guard.fan.visible, "F7 hides it again")


func _hud_stays_clear() -> void:
	var panel: Control = current_scene.get_node("Controls/Help")
	var objective: Control = current_scene.get_node("ObjectiveHud/Objective")
	var wardrobe: Control = current_scene.get_node("Controls/WardrobePanel")
	_key(KEY_F1)
	for width: int in [480, 900, 1600]:
		root.size.x = width
		for open in [false, true]:
			if open:
				_key(KEY_TAB)
			await process_frame
			await process_frame
			var rect := panel.get_global_rect()
			_check(not rect.intersects(objective.get_global_rect()), "does not cover the objective at %d px" % width)
			_check(not open or not rect.intersects(wardrobe.get_global_rect()), "does not cover the equipment at %d px" % width)
			_check(panel.is_visible_in_tree() and rect.position.x >= 0.0 and rect.position.y >= 0.0, "the help is open at %d px" % width)
			_check(rect.end.x <= width and rect.end.y <= root.size.y, "stays on screen at %d px" % width)
		_key(KEY_TAB)


## 시작 장면을 새로 연다. 정확한 방향으로 가도록 키 입력 대신 인물의 의도를 직접 채운다
func _restart() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	_player = current_scene.get_node("LocalPlayer").character
	_patrol = current_scene.map.patrol
	current_scene.get_node("LocalPlayer").set_physics_process(false)
	await _ticks(5)


## 원래 순찰을 치우고 한 자리에서 한쪽만 보는 순찰병을 세운다
func _post(at: Vector2, yaw: float) -> Guard:
	for guard in _patrol.guards:
		guard.free()
	_patrol.guards.clear()
	return _add_post(at, yaw)


func _add_post(at: Vector2, yaw: float) -> Guard:
	var guard: Guard = GuardScene.instantiate()
	guard.route = [{"at": at, "looks": [yaw]}]
	guard.target = _player
	_patrol.add_guard(guard)
	return guard


## 자세가 다 바뀐 다음의 판정만 보도록 순찰 상태는 비워 둔다
func _stand_at(at: Vector3, crouch: bool) -> void:
	_put(at)
	_player.wants_crouch = crouch
	await _ticks(30)
	_patrol.reset()
	await _ticks(3)


## 한 자리에 서 있을 때 0.25초 동안 차는 위험도
func _gain(guard: Guard, at: Vector3) -> float:
	await _stand_at(at, false)
	var before := guard.gauge
	await _ticks(15)
	return guard.gauge - before


func _wait_for(guard: Guard, state: Guard.State, limit: int) -> void:
	while guard.state != state and limit > 0:
		await physics_frame
		limit -= 1
	await _ticks(2)
	_check(guard.state == state, "reaches state %s, got %s" % [Guard.State.find_key(state), Guard.State.find_key(guard.state)])


## 지점을 차례로 달려가고 그동안의 가장 높은 위험도를 돌려준다
func _follow(points: Array) -> float:
	var top := 0.0
	_player.wants_run = true
	for point: Vector3 in points:
		var left := 600
		while _flat(point - _player.global_position).length() > 0.15 and left > 0:
			_player.move_direction = _flat(point - _player.global_position).limit_length()
			await physics_frame
			top = maxf(top, _patrol.danger())
			left -= 1
		_check(left > 0, "reaches %s, stuck at %s" % [point, _player.global_position])
	_player.move_direction = Vector3.ZERO
	await _ticks(5)
	return top


func _put(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.move_direction = Vector3.ZERO
	_player.reset_physics_interpolation()


## 화면이 이 순찰병에 대해 알리는 위험의 종류. 알리지 않으면 -1
func _threat(guard: Guard) -> int:
	for threat: Dictionary in current_scene.get_node("AlertHud").threats:
		if threat.at.is_equal_approx(guard.global_position):
			return threat.kind
	return -1


func _hud_text(part: String) -> String:
	return current_scene.get_node("AlertHud/Result").get_node(part).text


func _objective_title() -> String:
	return current_scene.get_node("ObjectiveHud/Objective/Title").text


func _flat(at: Vector3) -> Vector3:
	return at * Vector3(1, 0, 1)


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
		printerr("patrol_test: FAIL: " + what)
