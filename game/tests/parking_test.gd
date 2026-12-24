extends SceneTree
## 주차장 검사: 표식과 충돌의 일치, 직통과 우회 이동, 도착, 다시 시작, 맵 왕복과 외형 유지를 본다.
## 실행 (저장소 루트에서): godot --headless --path game --fixed-fps 60 --script res://tests/parking_test.gd
## 종료 코드: 통과 0, 실패 1

const Character := preload("res://src/character/character.gd")
const QuarterCamera := preload("res://src/player/quarter_camera.gd")

const START := Vector3(0, 0, 13)
const DOOR := Vector3(0, 0, -12.6)
const LIMIT := Vector2(19, 17)
const RADIUS := 0.3

var _player: Character
var _camera: QuarterCamera
var _hud: CanvasLayer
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
		_opens_in_the_parking_lot, _every_marker_has_one_body, _cars_stop_the_character, _only_the_south_gate_opens,
		_direct_route_arrives, _detours_arrive, _restart_allows_another_try, _keys_follow_the_screen,
		_round_trip_keeps_the_character, _hud_stays_clear,
	]:
		var before := _failures
		await _restart()
		await scenario.call()
		print("parking_test: %s %s" % ["ok  " if _failures == before else "FAIL", scenario.get_method()])
	print("parking_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d checks)" % _failures))
	quit(0 if _failures == 0 else 1)


## 스크립트 오류가 나면 기다리던 흐름이 끊기므로 바로 끝낸다
func _physics_process(_delta: float) -> bool:
	if _errors.count > 0:
		printerr("parking_test: FAIL: errors were logged, see above")
		quit(1)
	return false


func _opens_in_the_parking_lot() -> void:
	_check(current_scene.has_node("ParkingLot") and not current_scene.has_node("TrainingYard"), "only the parking lot is open")
	_check(_flat(_player.global_position).distance_to(START) < 0.01, "starts at the start marker")
	_check(_player.is_on_floor() and absf(_player.global_position.y) < 0.02, "stands on the ground")
	_check_view(26.0, -50.0, 18.0)
	_check(_hud.visible and _title() == "103동 입구" and _distance() == "26 m", "shows the entrance and 26 m, got %s" % _distance())
	# 한 걸음 앞이 화면에서 놓이는 쪽과 화살표가 같아야 한다
	var ahead := _camera.unproject_position(START + START.direction_to(DOOR)) - _camera.unproject_position(START)
	_check(rad_to_deg(absf(ahead.angle_to(_hud.direction))) < 5.0, "the arrow points at the entrance on screen")


func _every_marker_has_one_body() -> void:
	var lot := current_scene.get_node("ParkingLot")
	var markers := lot.get_node("Courtyard/Obstacles").get_children()
	_check(not markers.is_empty(), "there are obstacles")
	for marker: Marker3D in markers:
		var bodies := marker.find_children("*", "StaticBody3D", true, false)
		_check(bodies.size() == 1, "%s has exactly one body" % marker.name)
		if bodies.size() != 1:
			continue
		var body: StaticBody3D = bodies[0]
		var shape: CollisionShape3D = body.get_node("Shape")
		_check(body.collision_layer == 1, "%s is on the world layer" % marker.name)
		_check(shape.shape is BoxShape3D and shape.shape.size.is_equal_approx(marker.get_meta("size")), "%s size" % marker.name)
		_check(shape.global_transform.is_equal_approx(marker.global_transform), "%s position and rotation" % marker.name)
	var all := lot.get_node("Courtyard").find_children("*", "StaticBody3D", true, false)
	_check(all.size() == markers.size() and lot.get_node("Ground") is StaticBody3D, "one body per marker plus the ground, got %d" % all.size())


func _cars_stop_the_character() -> void:
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT]:
		var car := _car_near(side * 5.8 + Vector3.BACK * 7.5)
		_check(car != null, "a car is parked toward %s" % side)
		if car == null:
			continue
		var size: Vector3 = car.get_meta("size")
		var half := absf(car.global_basis.x.x) * size.x * 0.5 + absf(car.global_basis.z.x) * size.z * 0.5
		_put(Vector3(0, 0, car.global_position.z))
		_player.move_direction = side
		_player.wants_run = true
		await _ticks(120)
		var reached := _player.global_position.dot(side)
		_check(absf(reached - (absf(car.global_position.x) - half - RADIUS)) < 0.2, "stops at the car toward %s, got %.2f" % [side, reached])
		_check(_player.state == Character.State.IDLE, "stops running against the car")


func _only_the_south_gate_opens() -> void:
	# 출발점에서 남쪽 세 방향만 외곽 시가지로 이어진다. 나머지 45개 경로는 계속 막힌다.
	for at: Vector3 in [START, Vector3(-11, 0, 13), Vector3(11, 0, 13), Vector3(-11, 0, -11), Vector3(11, 0, -11), DOOR]:
		for i in 8:
			_put(at)
			_player.move_direction = Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
			_player.wants_run = true
			await _ticks(150)
			var end := _player.global_position
			if at == START and i in [3,4,5]:
				_check(end.z>17 and end.z<26 and absf(end.x)<8 and absf(end.y)<0.02,"walks through south gate %s" % end)
				continue
			_check(absf(end.x) < LIMIT.x and absf(end.z) < LIMIT.y and absf(end.y) < 0.02, "stays inside from %s, got %s" % [at, end])


func _direct_route_arrives() -> void:
	await _follow([DOOR])
	_check(current_scene.arrived and _title() == "103동 도착", "the direct route arrives")


func _detours_arrive() -> void:
	for x: float in [-11.0, 11.0]:
		await _restart()
		await _follow([Vector3(x, 0, 13), Vector3(x, 0, -11)])
		_check(not current_scene.arrived, "has not arrived in the middle of the detour x=%d" % x)
		await _follow([Vector3(0, 0, -11), DOOR])
		_check(current_scene.arrived and _title() == "103동 도착", "the detour x=%d arrives" % x)


func _restart_allows_another_try() -> void:
	_put(DOOR + Vector3.BACK * 1.6)
	await _ticks(3)
	_check(not current_scene.arrived, "1.6 m away is not an arrival")
	await _follow([DOOR])
	_check(current_scene.arrived and not _hud.get_node("Objective/Arrow").visible, "arrives")
	# 도착해도 멈추지 않는다
	_player.move_direction = Vector3.BACK
	_player.wants_run = true
	await _ticks(60)
	_check(_player.global_position.z > DOOR.z + 3.0 and not current_scene.arrived and _title() == "103동 입구", "keeps moving after the arrival")
	_key(KEY_R)
	_check(_player.global_position.is_equal_approx(START) and _player.velocity.is_zero_approx(), "R returns to the start at rest")
	_check(not current_scene.arrived and _title() == "103동 입구" and _distance() == "26 m", "R clears the arrival")
	await _follow([DOOR])
	_check(current_scene.arrived, "arrives again after R")


func _keys_follow_the_screen() -> void:
	current_scene.get_node("LocalPlayer").set_physics_process(true)
	var before := _camera.unproject_position(_player.global_position)
	Input.action_press("move_forward")
	await _ticks(20)
	Input.action_release("move_forward")
	var moved := _camera.unproject_position(START) - _camera.unproject_position(_player.global_position)
	_check(moved.normalized().dot(Vector2.DOWN) > 0.99, "W walks up the screen from %s, got %s" % [before, -moved])


func _round_trip_keeps_the_character() -> void:
	var model := _player.get_node("Model")
	for code: Key in [KEY_F2, KEY_F3, KEY_F4]:
		_key(code)
	model.wardrobe.take_off("head")
	var worn: Dictionary = model.wardrobe.worn.duplicate()
	var body: Mesh = model.wardrobe.body.mesh
	await _ticks(2)
	var nodes := get_node_count()
	for trip in 3:
		_player.move_direction = Vector3.FORWARD
		await _ticks(20)
		_key(KEY_F6)
		_check(current_scene.has_node("TrainingYard") and not current_scene.has_node("ParkingLot"), "F6 opens the training yard")
		_check(not _hud.visible, "the entrance is not shown in the training yard")
		_check(_flat(_player.global_position).is_zero_approx(), "starts at the middle of the training yard")
		_check_view(45.0, -48.0, 13.0)
		await _ticks(30)
		_check(_player.is_on_floor() and _player.global_position.z < -0.5, "walks in the training yard")
		_key(KEY_R)
		_check(_flat(_player.global_position).is_zero_approx() and current_scene.has_node("TrainingYard"), "R stays in the training yard")
		_key(KEY_F6)
		_check(current_scene.has_node("ParkingLot") and not current_scene.has_node("TrainingYard"), "F6 returns to the parking lot")
		_check(_player.global_position.is_equal_approx(START) and _hud.visible and not current_scene.arrived, "a new try begins")
		_check_view(26.0, -50.0, 18.0)
		_check(current_scene.get_node("LocalPlayer").character == _player and _player.character_id == &"civilian_01", "same character")
		_check(model.current_sex == "female" and model.current_build == "muscular", "same appearance")
		_check(model.wardrobe.worn == worn and model.wardrobe.body.mesh == body, "same equipment")
		await _ticks(5)
		_check(_player.is_on_floor(), "stands in the parking lot again")
	await process_frame
	_check(get_node_count() == nodes, "closed maps are freed, %d nodes became %d" % [nodes, get_node_count()])


func _hud_stays_clear() -> void:
	var controls: CanvasLayer = current_scene.get_node("Controls")
	var panel: Control = _hud.get_node("Objective")
	var strip: Control = _hud.get_node("RouteStrip")
	var help: Control = controls.get_node("Help")
	var wardrobe: Control = controls.get_node("WardrobePanel")
	_check(not help.is_visible_in_tree() and not panel.is_visible_in_tree(), "the help and the entrance are hidden at first")
	_key(KEY_F1)
	_check(help.is_visible_in_tree() and panel.is_visible_in_tree(), "F1 shows both")
	for width: int in [480, 900, 1600]:
		root.size.x = width
		_key(KEY_TAB)
		await process_frame
		await process_frame
		_check(wardrobe.is_visible_in_tree() and not panel.get_global_rect().intersects(wardrobe.get_global_rect()),
				"the equipment panel does not cover the entrance at %d px" % width)
		_check(panel.get_global_rect().end.x <= width, "the entrance stays on screen at %d px" % width)
		var rect := strip.get_global_rect()
		_check(rect.end.x <= width and not rect.intersects(wardrobe.get_global_rect()) and not rect.intersects(panel.get_global_rect()),
				"the strip fits above the entrance and clear of the wardrobe at %d px" % width)
		_key(KEY_TAB)
	_key(KEY_F1)
	await process_frame
	_check(not help.is_visible_in_tree() and not panel.is_visible_in_tree(), "F1 hides both again")
	_key(KEY_F6)
	_check(current_scene.has_node("TrainingYard") and not help.is_visible_in_tree(), "F6 works with the help closed")


## 시작 장면을 새로 연다. 정확한 방향으로 가도록 키 입력 대신 인물의 의도를 직접 채운다
func _restart() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	_player = current_scene.get_node("LocalPlayer").character
	_camera = current_scene.get_node("LocalPlayer").camera
	_hud = current_scene.get_node("ObjectiveHud")
	current_scene.get_node("LocalPlayer").set_physics_process(false)
	await _ticks(5)


## 지점을 차례로 달려간다. 막히면 시간 초과로 실패한다
func _follow(points: Array) -> void:
	_player.wants_run = true
	for point: Vector3 in points:
		var left := 600
		while _flat(point - _player.global_position).length() > 0.15 and left > 0:
			_player.move_direction = _flat(point - _player.global_position).limit_length()
			await physics_frame
			left -= 1
		_check(left > 0, "reaches %s, stuck at %s" % [point, _player.global_position])
	_player.move_direction = Vector3.ZERO
	await _ticks(15)


func _put(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.move_direction = Vector3.ZERO
	_player.reset_physics_interpolation()


func _car_near(at: Vector3) -> Marker3D:
	for marker: Marker3D in current_scene.get_node("ParkingLot/Courtyard/Obstacles").get_children():
		if marker.get_meta("kind") == "car" and _flat(marker.global_position).distance_to(at) < 1.0:
			return marker
	return null


func _check_view(yaw: float, pitch: float, distance: float) -> void:
	var focus := _player.global_position + Vector3.UP * _camera.focus_height
	_check(_camera.rotation_degrees.is_equal_approx(Vector3(pitch, yaw, 0)), "camera angle, got %s" % _camera.rotation_degrees)
	_check(absf(_camera.global_position.distance_to(focus) - distance) < 0.05, "camera distance is %.0f" % distance)


func _title() -> String:
	return _hud.get_node("Objective/Title").text


func _distance() -> String:
	return _hud.get_node("Objective/Distance").text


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
		printerr("parking_test: FAIL: " + what)
