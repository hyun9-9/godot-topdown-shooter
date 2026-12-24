extends SceneTree
## 같은 승합차 뒤의 보행과 탁 트인 곳의 전력질주·뒤쪽 접근을 비교한다. 60Hz 물리 기준.

const Character := preload("res://src/character/character.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Patrol := preload("res://src/patrol/patrol.gd")

var _person: Character
var _patrol: Patrol
var _guard: Guard
var _steps: Array[float] = []
var _warnings := 0
var _shots := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("hearing_test: ", label)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	var player := current_scene.get_node("LocalPlayer")
	player.set_physics_process(false)
	_person = player.character
	_patrol = current_scene.map.patrol
	_guard = _patrol.guards[0]
	_person.footstep.connect(func(_at: Vector3, radius: float) -> void: _steps.append(radius))
	_patrol.warned.connect(func(_at: Vector3) -> void: _warnings += 1)
	current_scene.map.bullets.fired.connect(func(_at: Vector3, _dir: Vector3, _who: Node3D) -> void: _shots += 1)
	var muted := AudioServer.is_bus_mute(0)
	AudioServer.set_bus_mute(0, true)
	await _moving_patrol()
	await _range_and_cover()
	await _sprint()
	await _behind_van()
	await _open_lane()
	await _wall_and_reset()
	AudioServer.set_bus_mute(0, muted)
	print("hearing_test: ", "PASS" if not _failures else "FAIL")
	quit(1 if _failures else 0)


## 원래 경로를 걷는 중앙 병사가 승합차 건너에 왔을 때 차 사이로 달린다.
func _moving_patrol() -> void:
	_person.position = Vector3(-7.1, 0, 5.98)
	for i in 1200:
		await physics_frame
		if _guard.position.x < -5.6:
			break
	_check(_guard.covered and not _patrol.detected, "van conceals approach on normal route")
	_person.move_direction = Vector3.RIGHT
	_person.wants_run = true
	await _ticks(25)
	_person.move_direction = Vector3.ZERO
	_check(_guard.state == Guard.State.LISTEN, "moving patrol heard running")
	await _ticks(45)
	_check(is_zero_approx(_guard.speed) and _guard.state == Guard.State.LISTEN, "stopped in lane")
	var stopped := _guard.position
	await _ticks(250)
	_check(_guard.state == Guard.State.PATROL and _guard.position.x < stopped.x - 1.0, "continues original route")
	_check(not _patrol.detected and _warnings == 0 and _shots == 0, "van still conceals actor")
	print("hearing_test: patrol stopped at ", stopped, " and resumed at ", _guard.position)


## 경로를 고정해서 오직 발소리로만 돌아보는지 본다. 두 번째 순찰병은 원래 경로를 쓴다.
func _place(post: Vector2, at: Vector3) -> void:
	_guard.route = [{"at": post, "looks": [0.0]}]
	_guard.head_start = 0.0
	_person.move_direction = Vector3.ZERO
	_person.wants_run = false
	_person.wants_sprint = false
	_person.wants_crouch = false
	current_scene.restart()
	_person.global_position = at
	_steps.clear()
	_shots = 0
	_warnings = 0
	await _ticks(5)
	_check(_steps.is_empty(), "placing the character is silent")


func _range_and_cover() -> void:
	# 열린 차로에서 등 뒤의 한 걸음을 재현한다. 근접 시야 1.2m 바깥에서만 비교한다.
	for radius in [Character.CROUCH_RADIUS, Character.WALK_RADIUS, Character.RUN_RADIUS, Character.SPRINT_RADIUS]:
		for offset in [-0.05, 0.05]:
			await _place(Vector2.ZERO, Vector3(0, 0, radius + offset))
			_person.footstep.emit(_person.position, radius)
			await _ticks(2)
			_check((_guard.state == Guard.State.LISTEN) == (offset < 0.0), "open range %.2f %.2f" % [radius, offset])
	# 승합차 너머 5.6m는 열린 길의 달리기 반경 안이지만 차폐를 적용한 5.2m보다 멀다.
	await _place(Vector2(-6, 0.38), Vector3(-6, 0, 5.98))
	_person.footstep.emit(_person.position, Character.RUN_RADIUS)
	await _ticks(2)
	_check(_guard.covered and _guard.state == Guard.State.PATROL, "van muffles a distant run")
	await _place(Vector2.ZERO, Vector3(0, 0, 4))
	_patrol.watch(null)
	_person.footstep.emit(_person.position, Character.RUN_RADIUS)
	_patrol.watch(_person)
	await _ticks(2)
	_check(_guard.state == Guard.State.PATROL, "unwatched steps do not replay")


## 같은 길에서만 비교한다. 일반 달리기 반경 밖에서 병사가 전력질주 발소리에 반응한다.
func _sprint() -> void:
	for sprint in [false, true]:
		await _place(Vector2.ZERO, Vector3(-1.2, 0, 9.0))
		_person.move_direction = Vector3.RIGHT
		_person.wants_run = not sprint
		_person.wants_sprint = sprint
		await _ticks(32)
		_check(not _steps.is_empty(), "moving in open lane")
		_check(_steps.has(Character.SPRINT_RADIUS) == sprint, "sprint footstep at speed")
		_check((_guard.state == Guard.State.LISTEN) == sprint, "only sprint audible at nine metres")
		_check(not _patrol.detected and not _shots, "sound alone does not start a fight")


func _behind_van() -> void:
	for gait in ["crouch", "walk", "run"]:
		await _place(Vector2(-6, 1.4), Vector3(-7.1, 0, 5.98))
		_person.wants_run = gait == "run"
		_person.wants_crouch = gait == "crouch"
		_person.move_direction = Vector3.RIGHT
		await _ticks(29)
		_person.move_direction = Vector3.ZERO
		await _ticks(18)
		print("hearing_test: van ", gait, " ", _steps, " ", Guard.State.find_key(_guard.state))
		_check(not _steps.is_empty(), gait + " has actual steps")
		var voice: AudioStreamPlayer3D = current_scene.map.footsteps.get_child(0)
		var expected_db := -9.0 if gait == "run" else (-21.0 if gait == "crouch" else -13.0)
		_check(voice.stream != null and voice.volume_db == expected_db, gait + " uses its own gain")
		var light: SpotLight3D = _guard.get_node("SearchLight")
		_check(light.is_visible_in_tree() and light.shadow_enabled, "hidden soldier still casts occluded light")
		_check(_guard.covered and not _guard.is_seen() and _patrol.threats().is_empty(), "van hides soldier and HUD")
		_check(_guard.gauge == 0.0 and not _patrol.detected and _guard.last_seen == Vector3.ZERO, "no sight from noise")
		_check(_warnings == 0 and _shots == 0 and not _guard.marksman.is_busy(), "no warning or shot")
		_check(_patrol.guards[1].state == Guard.State.PATROL, "distant guard unaffected")
		if gait != "run":
			_check(_guard.state == Guard.State.PATROL and not _guard.last_heard.is_finite(), "quiet behind van")
			continue
		_check(_guard.state == Guard.State.LISTEN and _guard.last_heard.is_finite(), "heard run through cover")
		var remembered := _guard.last_heard
		_person.wants_run = false
		_person.wants_crouch = true
		_person.move_direction = Vector3.LEFT
		await _ticks(55)
		_person.move_direction = Vector3.ZERO
		_check(_guard.last_heard == remembered and _guard.last_seen == Vector3.ZERO, "no tracking silent retreat")
		_check((-_guard.global_basis.z).dot(Vector3.BACK) > 0.65, "turned to sound")
		await _ticks(220)
		_check(_guard.state == Guard.State.PATROL and not _guard.last_heard.is_finite(), "resumed post")
		_check(not _patrol.detected and _shots == 0 and _warnings == 0, "remained hidden")


func _open_lane() -> void:
	await _place(Vector2.ZERO, Vector3(0, 0, 6))
	_person.move_direction = Vector3.RIGHT
	_person.wants_run = true
	await _ticks(22)
	_person.move_direction = Vector3.ZERO
	_check(_guard.state == Guard.State.LISTEN and _guard.gauge == 0.0, "heard behind back before seeing")
	await _ticks(180)
	_check(_patrol.detected and _guard.exposure > 0.0 and _warnings == 1, "warning after direct sight")
	_check(not _guard.last_heard.is_finite(), "sight supersedes sound")
	var seen := _guard.last_seen
	_person.footstep.emit(Vector3(0, 0, -3), 8.0)
	_check(_guard.state == Guard.State.ALERT and _guard.last_seen == seen, "sound cannot interrupt pursuit")


func _wall_and_reset() -> void:
	await _place(Vector2(-6, 1.4), Vector3(-6, 0, 5.98))
	_person.wants_run = true
	_person.move_direction = Vector3.FORWARD
	await _ticks(30)
	_steps.clear()
	await _ticks(60)
	_check(_steps.is_empty(), "pressing against van is silent")
	_person.move_direction = Vector3.ZERO
	_person.footstep.emit(_person.position, 8.0)
	await _ticks(2)
	_check(_guard.state == Guard.State.LISTEN, "listening before reset")
	current_scene.restart()
	await _ticks(2)
	_check(not _guard.last_heard.is_finite() and _guard.state == Guard.State.PATROL, "reset hearing")
	for voice: AudioStreamPlayer3D in current_scene.map.footsteps.get_children():
		_check(not voice.playing, "reset stopped footsteps")
	current_scene.enter_map(&"TrainingYard")
	await _ticks(2)
	current_scene.enter_map(&"ParkingLot")
	await _ticks(2)
	_patrol = current_scene.map.patrol
	_patrol.watch(_person)
	_patrol.watch(_person)
	_check(_person.footstep.get_connections().size() == 3, "one AI and one audio connection plus test observer")
	_person.health.safe = true
	_steps.clear()
	_person.move_direction = Vector3.FORWARD
	await _ticks(30)
	_check(_steps.is_empty(), "no steps after arrival")
	current_scene.restart()
	_person.health.apply(200.0, Vector3.BACK)
	await _ticks(30)
	_check(_steps.is_empty(), "no steps when down")
