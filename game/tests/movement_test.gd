extends SceneTree
## 이동 검사: 시작 장면을 열고 실제 키와 마우스 이벤트를 넣어 인물, 카메라, 연습장이 약속대로 움직이는지 본다.
## 실행 (저장소 루트에서): godot --headless --path game --fixed-fps 60 --script res://tests/movement_test.gd
## 물리 틱을 세면서 조작하므로 결과는 실행 속도와 무관하다. --fixed-fps 60은 실제 시간을 기다리지 않게 할 뿐이다.
## 종료 코드: 통과 0, 실패 1

const Character := preload("res://src/character/character.gd")
const QuarterCamera := preload("res://src/player/quarter_camera.gd")
const CHARACTER_SCENE := preload("res://src/character/character.tscn")

const SCREEN := Vector2(1600, 900)
const KEYS: Array[Key] = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_ALT, KEY_CTRL]
const COMPASS: Array[Vector3] = [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]
## 경계 안쪽 면까지의 거리 (m)
const YARD_HALF := 15.0

var _player: Character
var _camera: QuarterCamera
var _failures := 0
var _errors := ErrorLog.new()


## 게임이나 이 검사에서 난 스크립트 오류를 놓치지 않으려고 센다
class ErrorLog extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			count += 1


func _initialize() -> void:
	OS.add_logger(_errors)
	# 헤드리스 창은 64x64라서 화면 좌표를 재려면 실제 크기로 키워야 한다. 첫 프레임 전에 바꾸면 되돌아간다
	await process_frame
	root.size = Vector2i(SCREEN)
	for scenario: Callable in [
		_spawns_ready_to_play, _walks_by_screen_direction, _diagonal_is_not_faster, _runs_while_shift_is_held,
		_crouch_lowers_body_and_beats_run, _faces_mouse_while_aiming, _free_look_release, _tap_and_interact,
		_sprint_and_brake, _low_passage_needs_crouch, _walls_stop_the_character,
		_camera_follows_at_fixed_angle, _characters_are_independent, _wandering_is_reproducible,
	]:
		var before := _failures
		await _restart()
		await scenario.call()
		print("movement_test: %s %s" % ["ok  " if _failures == before else "FAIL", scenario.get_method()])
	# 마지막 이동 입력을 해제하고, 장면이 참조한 리소스가 정리되는 프레임까지 검사한다.
	_hold([])
	_aim(false)
	unload_current_scene()
	# --fixed-fps에서는 빈 장면의 물리 틱 여러 개가 실제 오디오 믹싱 한 번보다 짧다.
	# 마지막 날숨의 페이드아웃과 참조 해제가 처리될 동안 메인 루프도 계속 돌린다.
	var deadline := Time.get_ticks_msec()+150
	while Time.get_ticks_msec()<deadline:
		OS.delay_msec(4)
		await process_frame
	OS.remove_logger(_errors)
	print("movement_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d checks)" % _failures))
	quit(0 if _failures == 0 else 1)


## 스크립트 오류가 나면 기다리던 흐름이 끊겨 영영 끝나지 않으므로 여기서 바로 끝낸다
func _physics_process(_delta: float) -> bool:
	if _errors.count > 0:
		printerr("movement_test: FAIL: errors were logged, see above")
		quit(1)
	return false


func _spawns_ready_to_play() -> void:
	_check(_player.character_id != &"", "the character has an ID")
	_check(_player.is_on_floor(), "the character stands on the ground")
	_check(_player.state == Character.State.IDLE, "the character starts idle")
	_near(_player.height, _player.stand_height, 0.001, "height at spawn")
	_check(_camera.is_current(), "the quarter camera is the active camera")
	_check(root.get_visible_rect().size == SCREEN, "the screen is %s, got %s" % [SCREEN, root.get_visible_rect().size])


func _walks_by_screen_direction() -> void:
	for case: Array in [[KEY_W, Vector2.UP], [KEY_S, Vector2.DOWN], [KEY_A, Vector2.LEFT], [KEY_D, Vector2.RIGHT]]:
		await _restart()
		# 커서를 엉뚱한 위치에 둬도 걸음과 몸 모두 화면 기준으로 키를 따른다.
		_point(SCREEN * Vector2(0.8, 0.75))
		await _ticks(20)
		var key: Key = case[0]
		var start := _player.global_position
		_hold([key])
		await _ticks(30)
		_near(await _measure_speed(), _player.walk_speed, 0.01, "walk speed with " + OS.get_keycode_string(key))
		_check(_player.state == Character.State.WALK, "state is WALK while walking")
		_check(-_player.global_basis.z.dot(_player.velocity.normalized()) > 0.999, "body faces travel")
		var facing := _player.global_basis.z
		_hold([])
		_point(SCREEN * Vector2(0.12, 0.3))
		await _ticks(30)
		_check(_player.global_basis.z.is_equal_approx(facing), "idle ignores cursor")
		var moved := _camera.unproject_position(_player.global_position) - _camera.unproject_position(start)
		_check(moved.normalized().dot(case[1]) > 0.999, "%s moves %s on screen, got %s" % [OS.get_keycode_string(key), case[1], moved])


func _diagonal_is_not_faster() -> void:
	_hold([KEY_W, KEY_D])
	await _ticks(30)
	_near(await _measure_speed(), _player.walk_speed, 0.01, "diagonal walk speed")
	_hold([KEY_W, KEY_D, KEY_SHIFT])
	await _ticks(30)
	_near(await _measure_speed(), _player.run_speed, 0.01, "diagonal run speed")
	_hold([KEY_W, KEY_S])
	await _ticks(30)
	_near(await _measure_speed(), 0.0, 0.001, "speed with opposite keys")


func _runs_while_shift_is_held() -> void:
	var keys := _keys_toward(Vector3.FORWARD)
	_hold(keys + [KEY_SHIFT])
	await _ticks(30)
	_near(await _measure_speed(), _player.run_speed, 0.01, "run speed")
	_check(_player.state == Character.State.RUN, "state is RUN while Shift is held")
	_hold(keys)
	await _ticks(20)
	_near(await _measure_speed(), _player.walk_speed, 0.01, "speed after releasing Shift")
	_check(_player.state == Character.State.WALK, "state is WALK after releasing Shift")
	_hold([KEY_SHIFT])
	await _ticks(20)
	_near(await _measure_speed(), 0.0, 0.001, "speed with Shift alone")
	_check(_player.state == Character.State.IDLE, "state is IDLE with Shift alone")


func _crouch_lowers_body_and_beats_run() -> void:
	var keys := _keys_toward(Vector3.FORWARD)
	_check_body(_player.stand_height, "standing")
	_hold([KEY_CTRL])
	await _ticks(15)
	_check_body(_player.crouch_height, "crouched")
	_check(_player.state == Character.State.CROUCH, "state is CROUCH while Ctrl is held")
	_hold(keys + [KEY_CTRL, KEY_SHIFT])
	await _ticks(20)
	_near(await _measure_speed(), _player.crouch_speed, 0.01, "speed with Shift and Ctrl")
	_check(_player.state == Character.State.CROUCH, "crouch has priority over run")
	_check_body(_player.crouch_height, "crouch-walking")
	_hold(keys + [KEY_SHIFT])
	await _ticks(30)
	_near(await _measure_speed(), _player.run_speed, 0.01, "speed after releasing Ctrl")
	_check_body(_player.stand_height, "standing again")


func _faces_mouse_while_aiming() -> void:
	# 우클릭 중에만 지면에 투영한 커서를 바라본다. 정지와 옆걸음 모두 여덟 방향으로 확인한다.
	for keys: Array in [[], [KEY_D]]:
		for i in 8:
			await _restart()
			var cursor := SCREEN * 0.5 + Vector2.from_angle(TAU * i / 8.0) * 320.0
			_point(cursor)
			_aim(true)
			_hold(keys)
			await _ticks(40)
			var feet := _camera.unproject_position(_player.global_position)
			var ahead := _camera.unproject_position(_player.global_position - _player.global_basis.z)
			var error := rad_to_deg(absf((ahead - feet).angle_to(cursor - feet)))
			_check(error < 1.0, "faces the cursor at %s with keys %s, off by %.2f degrees" % [cursor, keys, error])
	_hold([])
	await _ticks(60)
	var yaw := _player.rotation.y
	_point(_camera.unproject_position(_player.global_position))
	await _ticks(20)
	_near(_player.rotation.y, yaw, 0.001, "yaw with the cursor on the character")


func _free_look_release() -> void:
	_hold([KEY_D, KEY_SHIFT])
	_point(SCREEN * Vector2(0.1, 0.5))
	await _ticks(30)
	var heading := _player.velocity.normalized()
	_check(-_player.global_basis.z.dot(heading) > 0.999, "run faces travel with cursor behind")
	_aim(true)
	await _ticks(27)
	_check(_player.global_basis.z.dot(heading) > 0.98, "backpedal toward opposite side of cursor")
	_check(_player.velocity.normalized().dot(heading) > 0.999, "aim does not redirect velocity")
	_near(_player.velocity.length(), _player.walk_speed, 0.01, "aim over Shift")
	_check(_player.get_node("Model").guarding, "hands ready")
	_hold([KEY_D, KEY_ALT])
	await _ticks(25)
	_near(_player.velocity.length(), _player.walk_speed, 0.01, "aim over Alt")
	_aim(false)
	await _ticks(35)
	_check(-_player.global_basis.z.dot(heading) > 0.999, "release faces travel again")
	_check(_player.sprinting, "holding Alt resumes sprint on release")
	_hold([])
	await _ticks(30)
	_aim(true)
	_point(SCREEN * Vector2(0.1, 0.5))
	await _ticks(25)
	var idle := _player.global_basis.z
	_aim(false)
	_point(SCREEN * Vector2(0.9, 0.1))
	await _ticks(20)
	_check(_player.global_basis.z.is_equal_approx(idle), "idle holds last heading on release")
	_check(not _player.get_node("Model").guarding, "hands relaxed")


func _tap_and_interact() -> void:
	var right := _camera.global_basis.x
	_hold([KEY_A])
	await _ticks(24)
	_hold([KEY_D])
	await _ticks(2)
	_hold([])
	await _ticks(25)
	_check(-_player.global_basis.z.dot(right) > 0.999, "short tap completes the turn")
	_hold([KEY_D, KEY_W])
	await _ticks(32)
	var diagonal := _player.global_basis.z
	_hold([KEY_W])
	await _ticks(2)
	_hold([])
	await _ticks(18)
	_check(_player.global_basis.z.is_equal_approx(diagonal), "staggered release retains diagonal")
	var controller := current_scene.get_node("LocalPlayer")
	_point(SCREEN * Vector2(0.90, 0.1))
	_aim(true)
	for tick in 24:
		controller.work_target = _player.global_position - right
		await physics_frame
	_check(_player.global_basis.z.dot(right) > 0.999, "working at rest overrides cursor")
	_aim(false)
	await _ticks(24)
	_check(_player.global_basis.z.dot(right) > 0.999, "finishing a task clears old heading")


func _sprint_and_brake() -> void:
	_point(SCREEN * Vector2(0.04, 0.72))
	_hold([KEY_ALT])
	await _ticks(5)
	_check(_player.state == Character.State.IDLE and not _player.sprinting, "Alt alone stands still")
	_hold([KEY_W, KEY_D, KEY_ALT])
	await _ticks(35)
	_near(_player.velocity.length(), _player.sprint_speed, 0.01, "diagonal sprint")
	_check(_player.sprinting and _player.state == Character.State.RUN, "sprint counts as running")
	var heading := _player.velocity.normalized()
	_check(-_player.global_basis.z.dot(heading) > 0.999, "sprint faces travel")
	_hold([KEY_S, KEY_A, KEY_ALT])
	await _ticks(4)
	_check(_player.velocity.dot(heading) > 0.0 and _player.velocity.length() < _player.sprint_speed, "brakes before reversing")
	await _ticks(52)
	_check(_player.velocity.normalized().dot(heading) < -0.999, "reaccelerates")
	_check(_player.global_basis.z.dot(heading) > 0.999, "faces new direction")
	_hold([KEY_S, KEY_A, KEY_CTRL, KEY_ALT, KEY_SHIFT])
	await _ticks(28)
	_near(_player.velocity.length(), _player.crouch_speed, 0.01, "crouch beats both running speeds")
	_check(not _player.sprinting and _player.state == Character.State.CROUCH, "crouch ends sprint")
	_hold([])
	await _ticks(20)
	_check(_player.state == Character.State.IDLE, "released keys")


func _low_passage_needs_crouch() -> void:
	var passage: Node3D = current_scene.get_node("TrainingYard/Obstacles/LowPassage")
	for direction in COMPASS:
		var keys := _keys_toward(direction)
		var start := passage.global_position - direction * 3.0
		_hold([])
		_put(start)
		await _ticks(20)
		_hold(keys)
		await _ticks(120)
		_check(_progress(start, direction) < 1.7, "standing cannot enter the passage toward %s" % direction)
		_check(_player.state == Character.State.IDLE, "state is IDLE when the passage blocks the way")

		# 한가운데에서 Ctrl을 떼도 일어서지 않고, 빠져나온 다음에 저절로 일어선다
		_hold(keys + [KEY_CTRL])
		await _ticks(90)
		_hold([])
		await _ticks(30)
		_check(absf(_progress(start, direction) - 3.0) < 0.8, "crouching enters the passage toward %s" % direction)
		_check(_player.crouched and _player.state == Character.State.CROUCH, "stays crouched under the roof")
		_check_body(_player.crouch_height, "under the roof")
		_hold(keys)
		await _ticks(20)
		_near(await _measure_speed(10), _player.crouch_speed, 0.01, "speed under the roof without Ctrl")
		await _ticks(120)
		_check(_progress(start, direction) > 4.4, "leaves the passage toward %s" % direction)
		_check(not _player.crouched, "stands up after leaving the passage")
		_check_body(_player.stand_height, "after the passage")


func _walls_stop_the_character() -> void:
	var walls: Array[Array] = []
	for direction in COMPASS:
		walls.append([direction * 12.0, direction, YARD_HALF - 12.0, "boundary"])
	var barrier: Node3D = current_scene.get_node("TrainingYard/Obstacles/BarrierA")
	walls.append([barrier.global_position * Vector3(1, 0, 1) + Vector3.BACK * 2.0, Vector3.FORWARD, 1.8, "barrier"])
	for wall in walls:
		var start: Vector3 = wall[0]
		_hold([])
		_put(start)
		await _ticks(5)
		_hold(_keys_toward(wall[1]) + [KEY_SHIFT])
		await _ticks(90)
		# 몸 중심은 벽 앞에서 반지름(0.3)만큼 떨어져 멈춘다
		_near(_progress(start, wall[1]), wall[2] - 0.3, 0.02, "distance run until the %s toward %s" % [wall[3], wall[1]])
		_check(_player.state == Character.State.IDLE, "stops running against the %s" % wall[3])
		_near(_player.velocity.length(), 0.0, 0.01, "speed against the %s" % wall[3])


func _camera_follows_at_fixed_angle() -> void:
	var angle := _camera.global_basis
	var farthest := 0.0
	var longest_step := 0.0
	for direction: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		_hold(_keys_toward(direction) + [KEY_SHIFT])
		for _i in 80:
			var before := _camera.global_position
			await physics_frame
			longest_step = maxf(longest_step, before.distance_to(_camera.global_position))
			var offset := _camera.unproject_position(_player.global_position + Vector3.UP * 0.9) - SCREEN * 0.5
			farthest = maxf(farthest, offset.length())
	_check(_camera.global_basis.is_equal_approx(angle), "the camera angle never changes")
	_check(farthest > 5.0 and farthest < SCREEN.y * 0.15, "the character stays near the middle, at most %.0f px away" % farthest)
	_check(longest_step <= _player.run_speed / Engine.physics_ticks_per_second * 1.01, "the camera never jumps, longest step %.3f m" % longest_step)
	_hold([])
	await _ticks(90)
	var rest := _camera.unproject_position(_player.global_position + Vector3.UP * 0.9) - SCREEN * 0.5
	_check(rest.length() < 1.0, "the camera settles on the character, off by %s px" % rest)


func _characters_are_independent() -> void:
	var other: Character = CHARACTER_SCENE.instantiate()
	other.character_id = &"civilian_02"
	other.position = Vector3(0.0, 0.0, -3.0)
	_player.get_parent().add_child(other)
	await _ticks(5)
	var ids := {}
	for character: Character in get_nodes_in_group("characters"):
		ids[character.character_id] = true
	_check(ids.size() == get_node_count_in_group("characters"), "every character has its own ID")

	# 키는 조종 중인 인물만 움직이고, 두 인물은 서로 통과하지 못한다
	_hold(_keys_toward(Vector3.FORWARD) + [KEY_CTRL])
	await _ticks(180)
	_check(other.state == Character.State.IDLE and is_equal_approx(other.height, other.stand_height), "keys do not reach the other character")
	_near(other.global_position.z, -3.0, 0.01, "position of the other character after being bumped")
	_near(_player.global_position.z, -2.4, 0.02, "position of the player next to the other character")

	# 다른 인물은 키보드 없이 의도만으로 같은 판정을 받는다
	_hold([])
	await _ticks(30)
	var start := _player.global_position
	other.move_direction = Vector3.FORWARD
	other.wants_run = true
	await _ticks(60)
	_check(other.state == Character.State.RUN and other.global_position.z < -6.0, "the other character runs by its own intent")
	_check(_player.state == Character.State.IDLE and _player.global_position.is_equal_approx(start), "the player is not affected")


func _wandering_is_reproducible() -> void:
	var first := await _wander(20)
	await _restart()
	var second := await _wander(20)
	_check(first == second, "the same input gives exactly the same path")


## 정해진 난수로 이리저리 뛰고 웅크리며 부딪힌다. 지나간 자리를 돌려준다
func _wander(changes: int) -> PackedVector3Array:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var path := PackedVector3Array()
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1
	for _i in changes:
		var keys := _keys_toward(Vector3.FORWARD.rotated(Vector3.UP, TAU * random.randi_range(0, 7) / 8.0))
		if random.randf() < 0.6:
			keys.append(KEY_SHIFT)
		if random.randf() < 0.25:
			keys.append(KEY_CTRL)
		_hold(keys)
		_point(SCREEN * Vector2(random.randf(), random.randf()))
		for _tick in 45:
			await physics_frame
			var at := _player.global_position
			path.append(at)
			# 살짝 줄인 몸통이 무엇과도 겹치지 않아야 한다
			var body := CapsuleShape3D.new()
			body.radius = 0.28
			body.height = _player.height - 0.04
			query.shape = body
			query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * _player.height * 0.5)
			var clear := root.world_3d.direct_space_state.intersect_shape(query, 1).is_empty()
			if not clear or absf(at.y) > 0.02 or maxf(absf(at.x), absf(at.z)) > YARD_HALF:
				_check(false, "the character stays on the ground, inside the yard and out of obstacles, got %s" % at)
				return path
	return path


## 시작 장면을 새로 열어 연습장으로 들어가고 인물이 땅에 설 때까지 기다린다
func _restart() -> void:
	_aim(false)
	_hold([])
	_point(SCREEN * Vector2(0.5, 0.2))
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	current_scene.enter_map(&"TrainingYard")
	await physics_frame
	_player = current_scene.get_node("LocalPlayer").character
	_camera = current_scene.get_node("LocalPlayer").camera
	await _ticks(5)


## 물리 틱은 이 신호 다음에 처리된다. 누른 키는 바로 그 틱부터 반영된다
func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


## keys만 누르고 나머지는 뗀다
func _hold(keys: Array) -> void:
	for key in KEYS:
		if (key in keys) == Input.is_physical_key_pressed(key):
			continue
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		if key == KEY_ALT:
			event.location = KEY_LOCATION_LEFT
		event.pressed = key in keys
		event.shift_pressed = KEY_SHIFT in keys
		event.ctrl_pressed = KEY_CTRL in keys
		event.alt_pressed = KEY_ALT in keys
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func _aim(held: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = held
	e.position = root.get_mouse_position()
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_RIGHT if held else 0
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _point(at: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	if DisplayServer.get_name() != "headless":
		root.warp_mouse(at)
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		event.button_mask = MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _put(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	_camera.snap()


## 세계의 direction 쪽으로 가려면 눌러야 할 키 (45도 단위)
func _keys_toward(direction: Vector3) -> Array[Key]:
	var across := direction.dot(_camera.global_basis.x)
	var down := direction.dot(_camera.global_basis.x.cross(Vector3.UP))
	var keys: Array[Key] = []
	if absf(across) > 0.38:
		keys.append(KEY_D if across > 0.0 else KEY_A)
	if absf(down) > 0.38:
		keys.append(KEY_S if down > 0.0 else KEY_W)
	return keys


func _progress(start: Vector3, direction: Vector3) -> float:
	return (_player.global_position - start).dot(direction)


## 실제로 나아간 거리로 잰 속도 (m/s)
func _measure_speed(ticks := 20) -> float:
	var start := _player.global_position
	await _ticks(ticks)
	return start.distance_to(_player.global_position) * Engine.physics_ticks_per_second / ticks


## 키와 충돌체가 함께 바뀌고 발이 땅에 붙어 있는지 본다
func _check_body(height: float, when: String) -> void:
	var shape: CollisionShape3D = _player.get_node("Shape")
	var capsule: CapsuleShape3D = shape.shape
	_near(_player.height, height, 0.001, "height " + when)
	_near(capsule.height, height, 0.001, "collider height " + when)
	_near(shape.position.y - capsule.height * 0.5, 0.0, 0.001, "collider bottom " + when)
	_check(_player.is_on_floor(), "stands on the ground " + when)


func _near(actual: float, expected: float, tolerance: float, what: String) -> void:
	_check(absf(actual - expected) <= tolerance, "%s: expected %.3f, got %.3f" % [what, expected, actual])


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		printerr("movement_test: FAIL: " + what)
