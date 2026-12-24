extends SceneTree
## 103동 실제 순찰과 중앙 차로의 초소로 검문, 도주, 시야 단절과 재시작을 검사한다. 60Hz 기준.

const Character := preload("res://src/character/character.gd")
const Checkpoint := preload("res://src/patrol/checkpoint.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Patrol := preload("res://src/patrol/patrol.gd")
const OPEN := Vector3(0, 0, 4)
const HIDDEN := Vector3(-6, 0, 5.98)

var _actor: Character
var _patrol: Patrol
var _order: Checkpoint
var _guard: Guard
var _warnings := 0
var _shots := 0
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	var player := current_scene.get_node("LocalPlayer")
	player.set_physics_process(false)
	_actor = player.character
	_patrol = current_scene.map.patrol
	_order = _patrol.checkpoint
	_guard = _patrol.guards[0]
	_patrol.warned.connect(func(_at: Vector3) -> void: _warnings += 1)
	current_scene.map.bullets.fired.connect(func(_at: Vector3, _dir: Vector3, _who: Node3D) -> void: _shots += 1)
	AudioServer.set_bus_mute(0, true)
	await _walk_through()
	await _break_away()
	await _two_guards()
	await _within_reach()
	await _ignore_order()
	await _lose_sight()
	await _reset_cases()
	print("checkpoint_test: ", "FAIL" if _failed else "PASS")
	quit(int(_failed))


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("checkpoint_test: ", message, " / ", Checkpoint.Phase.find_key(_order.phase))
		_failed = true


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _wait(phase: Checkpoint.Phase, limit := 200) -> void:
	for tick in limit:
		if _order.phase == phase:
			return
		await physics_frame
	_check(_order.phase == phase, "기다린 단계 " + Checkpoint.Phase.find_key(phase))


func _restart() -> void:
	_actor.move_direction = Vector3.ZERO
	_actor.look_direction = Vector3.FORWARD
	_actor.wants_run = false
	_actor.wants_crouch = false
	current_scene.restart()
	_warnings = 0
	_shots = 0
	_check(_order.phase == Checkpoint.Phase.IDLE and not _patrol.detected, "R로 검문과 발각 초기화")
	_check(not _actor.get_node("Model").hands_up and not current_scene.get_node("AlertHud/Marks").visible, "R로 동작과 표시 초기화")


func _stop_on_command() -> void:
	_restart()
	_actor.move_direction = Vector3.FORWARD
	_actor.wants_run = true
	await _wait(Checkpoint.Phase.STOP)
	_check(_warnings == 1 and _patrol.detected and _order.subject == _actor, "직접 목격 뒤 경고 한 번")
	_check(current_scene.get_node("AlertHud")._has_order(), "손바닥 표시")
	await _ticks(19)
	_actor.move_direction = Vector3.ZERO
	await _wait(Checkpoint.Phase.INSPECT, 40)
	_check(_actor.get_node("Model").hands_up, "감속 후 양손 들기")


func _walk_through() -> void:
	await _stop_on_command()
	var gap := _guard.position.distance_to(_actor.position)
	for tick in 280:
		if _order.phase != Checkpoint.Phase.INSPECT:
			break
		_check(not _guard.marksman.is_busy(), "접근·확인 중 조준 금지")
		await physics_frame
	_check(_order.is_cleared(_actor) and is_equal_approx(_order.progress, 1.0), "검문 완료")
	_check(_guard.position.distance_to(_actor.position) < gap - 0.65 and _guard.state == Guard.State.RETURN, "다가와서 확인 후 복귀")
	_check(_patrol.detected and not _actor.health.safe and not current_scene.arrived, "통과 후에도 발각 기록과 피해 가능성 유지")
	_check(_patrol.threats().is_empty() and not _actor.get_node("Model").hands_up, "통과하면 위협 해제")
	_check(current_scene.get_node("AlertHud")._has_order(), "통과 직후 표시")
	_actor.move_direction = Vector3.FORWARD
	await _ticks(85)
	_check(not current_scene.get_node("AlertHud")._has_order(), "통과 표시 자동 종료")
	for i in 180:
		if current_scene.arrived:
			break
		await physics_frame
	_check(current_scene.arrived and not current_scene.arrived_unseen, "검문 통과 뒤 발각 후 도착")
	_check(_shots == 0 and _warnings == 1 and _actor.health.current == 100.0, "현관까지 피해나 재검문 없음")
	await _ticks(2)
	_check(_order.is_cleared(_actor) and not _order.is_active() and not _actor.health.safe, "현관 앞에서 통과 기록과 피격 가능 상태 유지")
	print("checkpoint_test: 103동 도착 HP ", _actor.health.current, " 경고 ", _warnings, " 발사 ", _shots)


func _break_away() -> void:
	await _stop_on_command()
	await _ticks(68)
	_check(_order.progress > 0.0, "확인 도중 이탈 시험")
	_actor.move_direction = Vector3.LEFT
	await _wait(Checkpoint.Phase.FLED, 18)
	_check(not _actor.get_node("Model").hands_up and _shots == 0, "이탈 즉시 팔 내리고 조준 유예")
	await _ticks(30)
	_actor.move_direction = Vector3.ZERO
	var aiming := 0
	for i in 140:
		if _shots > 0:
			break
		if _guard.marksman.is_busy():
			aiming += 1
		await physics_frame
	_check(_warnings == 1 and _shots > 0 and aiming >= 30, "다시 멈춰도 재검문 없이 조준 뒤 발사")
	print("checkpoint_test: 도주 후 첫 발까지 조준 ", aiming, "틱")


func _two_guards() -> void:
	for guard in _patrol.guards:
		var x := -1.2 if guard == _guard else 1.2
		guard.route = [{"at": Vector2(x, -2), "looks": [180.0]}]
		guard.head_start = 0.0
	_restart()
	_actor.position = OPEN
	await _wait(Checkpoint.Phase.INSPECT)
	_check(_patrol.guards.all(func(g: Guard) -> bool: return g.state == Guard.State.ALERT), "두 병사 모두 목격")
	_actor.look_direction = Vector3.RIGHT
	_actor.wants_crouch = true
	await _ticks(50)
	_check(_warnings == 1 and absf(_order.progress - 0.5) < 0.04, "둘이 봐도 경고와 진행은 한 번")
	_actor.wants_crouch = false
	_actor.position.x += 0.08
	await _wait(Checkpoint.Phase.CLEARED, 65)
	_actor.move_direction = Vector3.FORWARD
	_actor.wants_run = true
	await _ticks(105)
	_check(_shots == 0 and _warnings == 1 and _actor.health.current == 100.0, "두 병사 사이로 뛰어도 공격 없음")
	_check(_patrol.guards.all(func(g: Guard) -> bool: return g.is_calm() and not g.last_heard.is_finite()), "통과한 사람의 발소리에 반응하지 않음")
	_actor.health.apply(5.0, Vector3.LEFT)
	_check(_actor.health.current == 95.0, "검문 통과는 무적이 아님")


func _within_reach() -> void:
	# 1m 거리에서 정지했을 때는 총몸으로도 치지 않는다. 다른 병사는 등 뒤에 있어 직접 보지 못한다.
	_guard.route = [{"at": Vector2(0, 3), "looks": [180.0]}]
	var other := _patrol.guards[1]
	other.route = [{"at": Vector2(0, -2), "looks": [0.0]}]
	_restart()
	_actor.position = OPEN
	await _wait(Checkpoint.Phase.INSPECT)
	_check(other.gauge == 0.0 and other.last_seen == Vector3.ZERO and other.state == Guard.State.PATROL, "동료는 직접 봐야 참여")
	await _wait(Checkpoint.Phase.CLEARED)
	_check(_actor.health.current == 100.0 and _shots == 0 and _warnings == 1, "근접 검문 중 타격·사격 없음")


func _ignore_order() -> void:
	_patrol.guards[1].route = [{"at": Vector2(11, -9), "looks": [0.0]}]
	_guard.route = [{"at": Vector2(0, -3), "looks": [180.0]}]
	_restart()
	_actor.position = OPEN
	await _wait(Checkpoint.Phase.STOP)
	_actor.move_direction = Vector3.RIGHT
	await _ticks(50)
	_check(_order.phase == Checkpoint.Phase.STOP and _shots == 0, "멈출 시간 보장")
	_actor.move_direction = Vector3.LEFT
	await _wait(Checkpoint.Phase.FLED, 42)
	_check(_warnings == 1 and _shots == 0, "방향을 바꿔도 유예가 늘어나지 않음")


func _lose_sight() -> void:
	_restart()
	_actor.position = OPEN
	await _wait(Checkpoint.Phase.INSPECT)
	await _ticks(65)
	_actor.position = HIDDEN
	await _ticks(12)
	_check(_guard.covered and _patrol.threats().is_empty() and is_zero_approx(_order.progress), "차 뒤에서 검문 진행과 방향 표시 취소")
	_actor.position = OPEN
	await _ticks(40)
	_check(_order.phase == Checkpoint.Phase.INSPECT and _order.progress < 0.45, "잠깐 가려지면 확인을 다시 시작")
	var seen := _guard.last_seen
	_actor.position = HIDDEN
	await _ticks(55)
	_check(_order.phase == Checkpoint.Phase.FLED and _guard.state == Guard.State.SEARCH, "시야 단절 후 수색")
	_check(_guard.last_seen == seen and _shots == 0 and _guard.exposure == 0.0, "가려진 동안 마지막 목격 유지")
	_actor.position = OPEN
	await _ticks(12)
	_check(_guard.state == Guard.State.ALERT and _warnings == 1 and _order.phase == Checkpoint.Phase.FLED, "수색 중 다시 발견해도 정지 명령 반복 금지")
	_actor.position = HIDDEN
	await _wait(Checkpoint.Phase.IDLE, 520)
	_actor.position = OPEN
	await _wait(Checkpoint.Phase.STOP)
	_check(_warnings == 2, "수색 종료 후 새 사건")


func _reset_cases() -> void:
	await _wait(Checkpoint.Phase.INSPECT)
	_patrol.watch(null)
	await _ticks(2)
	_check(_order.subject == null and not _actor.get_node("Model").hands_up, "관찰 해제")
	_patrol.watch(_actor)
	await _wait(Checkpoint.Phase.INSPECT)
	_actor.health.apply(110.0, Vector3.LEFT)
	await _ticks(2)
	_check(_order.subject == null and not _actor.get_node("Model").hands_up, "쓰러지면 해제")
	_restart()
	_actor.position = OPEN
	await _wait(Checkpoint.Phase.INSPECT)
	current_scene.enter_map(&"TrainingYard")
	await _ticks(3)
	_check(not _actor.get_node("Model").hands_up and not current_scene.get_node("AlertHud").visible, "F6로 자세·표시 초기화")
	current_scene.enter_map(&"ParkingLot")
	await _ticks(3)
	_check(current_scene.map.patrol.checkpoint.subject == null and not current_scene.map.patrol.detected, "맵 복귀 시 새 순찰")
