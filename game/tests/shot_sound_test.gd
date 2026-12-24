extends SceneTree
const Patrol := preload("res://src/patrol/patrol.gd")
## 총성의 청자 위치와 방향, 스치는 총알의 판정, 소리 겹침과 정리를 검사한다. 실제로 어떻게 들리는지는 PC에서 확인한다.
## 실행 (저장소 루트에서): godot --headless --path game --fixed-fps 60 --script res://tests/shot_sound_test.gd
## 종료 코드: 통과 0, 실패 1

const Character := preload("res://src/character/character.gd")
## 한 틱에 1m를 난다
const SPEED := 60.0
## 귀에서 80cm 옆을 지나는 총알의 출발점
const BESIDE := Vector3(0.8, 1.6, 5)

var _actor: Character
var _lot: Node3D
var _fx: Node3D
## 스친 거리와 맞은 종류
var _passes: Array[float] = []
var _points: Array[Vector3] = []
var _struck: Array[String] = []
## 짧은 스침음이 이미 끝난 경우에도 실제 생성한 횟수를 센다.
var _started := {}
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
	_run.call_deferred()


## 스크립트 오류가 나면 기다리던 흐름이 끊기므로 바로 끝낸다
func _physics_process(_delta: float) -> bool:
	if _errors.count > 0:
		printerr("shot_sound_test: FAIL: errors were logged, see above")
		quit(1)
	return false


func _run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	var player := current_scene.get_node("LocalPlayer")
	player.set_physics_process(false)
	_actor = player.character
	_open_lot()
	await _dodged_burst()
	_warning_sound()
	_remove_guards()
	await _single_shots()
	await _cover()
	await _reset_in_flight()
	await _listener()
	_voices()
	await _without_listener()
	await _map_change()
	current_scene.restart()
	print("shot_sound_test: ", "PASS" if _failures == 0 else "FAIL (%d checks)" % _failures)
	quit(0 if _failures == 0 else 1)


## shot_alignment_test와 같은 회피. 점사 두 발이 스치고 몸에는 맞지 않는다
func _dodged_burst() -> void:
	# 정지한 표적을 겨누는 기존 전투 검사는 적대 순찰로 진행한다.
	_lot.patrol.orders = Patrol.Orders.ATTACK
	current_scene.restart()
	_clear_log()
	await physics_frame
	_actor.look_direction = Vector3.FORWARD
	_actor.move_direction = Vector3.FORWARD
	_actor.wants_run = true
	for tick in 290:
		if tick == 89:
			_actor.move_direction = Vector3.ZERO
		if tick == 205:
			_actor.move_direction = Vector3.LEFT
		await physics_frame
	_check(_started.get("combat/pass", 0) == 2 and _started.get("combat/shot", 0) == 2, "점사 두 발과 스침음 두 개")
	_check(not _started.has("combat/report"), "비교용 잔향 총성이 겹치지 않음")
	_check(_passes.size() == 2, "회피한 점사는 두 번 스침: %s" % [_passes])
	for distance in _passes:
		_check(distance > 0.3 and distance < 1.1, "스친 거리 %.2f" % distance)
	_check(not "flesh" in _struck, "회피 중 직격 없음")
	print("shot_sound_test: dodged burst passes at ", _passes)
	_actor.move_direction = Vector3.ZERO
	_actor.wants_run = false


func _warning_sound() -> void:
	var guard: Node3D = _lot.patrol.guards[0]
	_check(_started.get("combat/raise", 0) == 1, "회피하는 동안 경고 장비음은 한 번")
	_fx.reset()
	guard.warned.emit(guard.global_position)
	_check(_playing("combat/raise").size() == 1, "경고하면 장비음 한 번")


func _single_shots() -> void:
	await _stand()
	_shoot(BESIDE)
	await _ticks(3)
	_check(_passes.is_empty(), "아직 앞에 있는 총알은 무음")
	await _ticks(7)
	_check(_passes.size() == 1 and absf(_passes[0] - 0.8) < 0.02, "옆을 지나면 한 번: %s" % [_passes])
	_check(_points.size() == 1 and _points[0].distance_to(Vector3(0.8, 1.6, 0)) < 0.05, "가장 가까운 지점: %s" % [_points])
	_check(_started.get("combat/pass", 0) == 1, "스치는 소리 한 개")
	await _ticks(70)
	_check(_passes.size() == 1 and _lot._incoming.is_empty(), "사거리 끝까지 날아도 한 번이고 기록이 남지 않음")

	await _stand()
	_shoot(Vector3(2.0, 1.6, 5))
	await _ticks(10)
	_check(_passes.is_empty(), "2m 옆은 무음")

	await _stand()
	_shoot(Vector3(0.8, 1.6, -1))
	await _ticks(10)
	_check(_passes.is_empty(), "뒤에서 출발해 멀어지는 총알은 무음")

	await _stand()
	_lot.bullets.fire(_actor, BESIDE, BESIDE, Vector3.FORWARD, SPEED, 0.0)
	await _ticks(10)
	_check(_passes.is_empty(), "자기가 쏜 총알은 무음")

	await _stand()
	_shoot(Vector3(0, 1.2, 5))
	await _ticks(10)
	_check(_passes.is_empty() and not _started.has("combat/pass") and _struck == ["flesh"], "직격은 스치는 소리 없음: %s" % [_struck])

	# 충돌을 끄면 총알이 귀 한가운데를 지난다
	await _stand()
	_actor.collision_layer = 0
	_shoot(_lot.ear_position() + Vector3(0, 0, 5))
	await _ticks(10)
	_check(_passes.size() == 1 and _passes[0] < 0.01, "거리 0: %s" % [_passes])
	_actor.collision_layer = Character.CHARACTER_LAYER


func _cover() -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.8, 0.8, 0.3)
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.add_child(shape)
	_lot.add_child(wall)
	for behind: bool in [false, true]:
		wall.global_position = Vector3(0.8, 1.6, -0.6 if behind else 2.0)
		await _stand()
		_shoot(BESIDE)
		await _ticks(10)
		_check(_struck == ["concrete"], "엄폐물에 탄착: %s" % [_struck])
		_check(_passes.size() == (1 if behind else 0), "엄폐물이 %s: %s" % ["뒤면 스침" if behind else "앞이면 무음", _passes])
	wall.free()


func _reset_in_flight() -> void:
	await _stand()
	_shoot(BESIDE)
	await _ticks(3)
	_check(not _lot._incoming.is_empty(), "날아오는 탄의 기록 생성")
	_lot.bullets.reset()
	_check(_lot._incoming.is_empty(), "도착해서 비행만 멈춰도 기록 정리")
	_shoot(BESIDE)
	await _ticks(3)
	current_scene.restart()
	_check(_fx.get_child_count() == 0 and _lot._incoming.is_empty(), "다시 시작하면 소리와 기록 정리")
	await _ticks(10)
	_check(_passes.is_empty(), "치운 총알은 스치지 않음")


func _listener() -> void:
	await _stand()
	var listener: AudioListener3D = _lot.get_node("Listener")
	var camera := root.get_camera_3d()
	_check(listener.is_current(), "인물의 귀로 듣는 중")
	for look: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK]:
		_actor.look_direction = look
		await _ticks(30)
		_check(listener.global_position.distance_to(_lot.ear_position()) < 0.001, "귀 위치")
		var right := listener.global_basis.x
		_check(absf(right.y) < 0.001 and right.dot(camera.global_basis.x) > 0.999, "화면 오른쪽이 오른쪽")
		_check(listener.global_basis.y.is_equal_approx(Vector3.UP), "수평 유지")
	_actor.global_position.y += 1.0
	await _ticks(3)
	_check(listener.global_position.distance_to(_lot.ear_position()) < 0.001 and listener.global_position.y > 2.0, "공중에서도 따라감")
	await _stand()
	_actor.take_hit(500.0, Vector3.FORWARD, _actor.global_position + Vector3.UP)
	await _ticks(5)
	_check(listener.global_position.y < 0.6, "쓰러지면 바닥 가까이에서 들음")
	current_scene.restart()
	_check(listener.global_position.distance_to(_lot.ear_position()) < 0.001 and listener.global_position.y > 1.0, "다시 시작하면 즉시 출발점")


func _voices() -> void:
	_fx.reset()
	var before: AudioStream
	for i in 30:
		_fx.fire(Vector3(0, 1.4, 0), Vector3.FORWARD, false)
		var newest: AudioStream = _fx.get_child(-1).stream
		_check(newest != before, "같은 총성을 연달아 쓰지 않음")
		before = newest
	_check(_playing("combat/shot").size() == _fx.REPORT_VOICES, "겹치는 총성 제한")
	# 파일이 하나뿐인 소리도 연달아 낼 수 있다
	var clips: Array[AudioStream] = _fx._sounds["combat/raise"]
	var single: Array[AudioStream] = [clips[0]]
	_fx._sounds["combat/raise"] = single
	for i in 3:
		_fx.raise_rifle(Vector3.ZERO)
	_check(_playing("combat/raise").size() == 3, "파일 하나로 반복 재생")
	_fx._sounds["combat/raise"] = clips
	_fx.reset()


func _without_listener() -> void:
	await _stand()
	_lot.configure_listener(null)
	_shoot(BESIDE)
	await _ticks(10)
	_check(_passes.is_empty() and _started.get("combat/shot", 0) == 1 and not _started.has("combat/pass"), "청자가 없으면 총성만")
	_lot.configure_listener(_actor)


func _map_change() -> void:
	await _stand()
	_shoot(BESIDE)
	await _ticks(2)
	current_scene.enter_map(&"TrainingYard")
	await _ticks(5)
	_check(_passes.is_empty(), "맵을 떠나면 총알도 사라짐")
	current_scene.enter_map(&"ParkingLot")
	_open_lot()
	_remove_guards()
	await _stand()
	_shoot(BESIDE)
	await _ticks(10)
	_check(_lot.get_node("Listener").is_current() and _passes.size() == 1, "돌아온 맵에서도 스침")


func _open_lot() -> void:
	_lot = current_scene.map
	_fx = _lot.get_node("ShotFX")
	_check(_lot.get_node_or_null("Listener") == root.get_audio_listener_3d() and root.get_audio_listener_3d() != null, "맵 진입 직후 청자 연결")
	_fx.child_entered_tree.connect(func(node: Node) -> void:
		if node is AudioStreamPlayer3D:
			var event: String = node.get_meta("event", "")
			_check(node.stream != null and node.stream.resource_path.begins_with("res://assets/audio/pack/" + event + "/"), "효과음 경로 " + event)
			_started[event] = _started.get(event, 0) + 1)
	_lot.passed_by.connect(func(point: Vector3, distance: float) -> void:
		_points.append(point)
		_passes.append(distance))
	_lot.bullets.struck.connect(func(_point: Vector3, _normal: Vector3, kind: String, _victim: Node3D) -> void:
		_struck.append(kind))


func _remove_guards() -> void:
	_lot.clear_shots()
	for guard in _lot.patrol.guards:
		guard.free()
	_lot.patrol.guards.clear()


## 빈 중앙 통로에 새로 세운다
func _stand() -> void:
	_lot.clear_shots()
	_actor.revive()
	_actor.move_direction = Vector3.ZERO
	_actor.global_position = Vector3.ZERO
	_actor.reset_physics_interpolation()
	await _ticks(3)
	_clear_log()


func _clear_log() -> void:
	_started.clear()
	_passes.clear()
	_points.clear()
	_struck.clear()


func _shoot(from: Vector3) -> void:
	_lot.bullets.fire(null, from, from, Vector3.FORWARD, SPEED, 0.0)


func _playing(event: String) -> Array:
	return _fx.get_children().filter(func(node: Node) -> bool: return node.get_meta("event", "") == event)


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		printerr("shot_sound_test: FAIL: ", label)
