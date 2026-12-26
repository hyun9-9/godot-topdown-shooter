extends "res://tests/checkpoint_test.gd"
## 103동 중앙 차로에서 실제 순찰·장비·입력 경로를 함께 확인한다.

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
	_guard.route = [{"at": Vector2(0, -2), "looks": [180.0]}]
	_patrol.guards[1].route = [{"at": Vector2(11, -9), "looks": [0.0]}]
	AudioServer.set_bus_mute(0, true)
	await _comply()
	await _ignore_weapon()
	await _resist()
	await _conceal()
	await _beside_case()
	print("armed_checkpoint_test: ", "FAIL" if _failed else "PASS")
	quit(int(_failed))


func _press(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _prepare(weapon: String) -> void:
	_restart()
	_actor.position = OPEN
	var kit = current_scene.building.district.kit
	kit.bag = {"pistol":1, "9mm":9, "rifle":1, "pipe":1, "knife":1, "grenade":1}
	kit.loaded.pistol = 3
	kit.equip(weapon)
	current_scene.field.sync_gear()
	current_scene._camera.snap()


func _comply() -> void:
	_prepare("pistol")
	var field = current_scene.field
	var kit = field.kit
	var before: Dictionary = kit.snapshot()
	before.weapon = "fist"
	_press(KEY_I)
	_check(field.panel.active(), "검문 전 가방 열기")
	await _wait(Checkpoint.Phase.DISARM)
	await _ticks(9)
	_check(not field.panel.active() and current_scene._shop_prompt.text.contains("무기"), "가방 닫고 수납 키 표시")
	_check(_order.accepts_stow(_actor) and current_scene._alert_hud._has_order(), "본인에게만 수납 명령")
	_check(not _actor.get_node("Model").hands_up and not _guard.marksman.is_busy(), "무장한 채 항복하거나 조준하지 않음")
	_check(_order.indicator() > 0.0 and _order.indicator() < 1.0, "무기 수납 제한 시간")
	_press(KEY_I)
	_check(not field.panel.active(), "검문 도중 장비 전환 차단")
	field.guns.reload(_actor, kit)
	_check(field.guns.reloads.has(_actor), "진행 중 장전 준비")
	_press(KEY_E)
	await _ticks(2)
	_check(not field.guns.reloads.has(_actor) and field.hand.equipped == "fist", "장전 취소와 모델 갱신")
	_check(_order.phase == Checkpoint.Phase.STOP and not current_scene._shop_prompt.visible, "즉시 정지 명령으로 전환")
	await _wait(Checkpoint.Phase.INSPECT)
	await _ticks(2)
	_check(_actor.get_node("Model").hands_up, "수납 후 양손 들기")
	await _wait(Checkpoint.Phase.CLEARED)
	_check(kit.snapshot() == before and _shots == 0 and _warnings == 1, "통과 시 소지품·장탄·예비탄 보존")
	kit.equip("pipe")
	field.sync_gear()
	await _wait(Checkpoint.Phase.DISARM)
	_check(_warnings == 2 and _shots == 0, "통과 뒤 재무장 목격 시 다시 검문")
	await _ticks(100)
	_check(_order.phase == Checkpoint.Phase.DISARM, "멈춰 선 사람은 수납 시간 보장")
	_press(KEY_E)
	await _wait(Checkpoint.Phase.CLEARED)
	_check(_shots == 0 and kit.weapon == "fist", "늦게 넣어도 통과")


func _ignore_weapon() -> void:
	_prepare("rifle")
	await _wait(Checkpoint.Phase.DISARM)
	await _wait(Checkpoint.Phase.FLED, ceili(Checkpoint.DISARM_TIME * 60) + 3)
	_check(_shots == 0 and _actor.held_weapon == "rifle", "불응해도 강제 압수와 즉시 사격 없음")
	for i in 135:
		if _shots > 0:
			break
		await physics_frame
	_check(_shots > 0 and _warnings == 1, "무장 유지 시 조준 후 발포")
	_prepare("knife")
	await _wait(Checkpoint.Phase.DISARM)
	_actor.move_direction = Vector3.RIGHT
	await _ticks(46)
	_check(current_scene._shop_prompt.text.contains("멈춘"), "이동 중 정지 안내")
	_actor.move_direction = Vector3.LEFT
	await _wait(Checkpoint.Phase.FLED, 46)
	_check(_shots == 0, "계속 이동하면 무기 수납 시간보다 먼저 도주 판정")


func _resist() -> void:
	_prepare("rifle")
	await _wait(Checkpoint.Phase.DISARM)
	current_scene.field.fire()
	await _ticks(3)
	_check(_shots == 0 and _order.phase == Checkpoint.Phase.DISARM, "빈 총의 격발은 실제 공격과 구분")
	_prepare("pistol")
	await _wait(Checkpoint.Phase.DISARM)
	_actor.look_direction = Vector3.RIGHT
	await _ticks(18)
	current_scene.field.fire()
	_press(KEY_E)
	await _ticks(3)
	_check(_shots == 1 and _order.phase == Checkpoint.Phase.FLED, "빗나간 사격과 같은 틱 수납으로 검문 우회 불가")
	_prepare("knife")
	await _wait(Checkpoint.Phase.DISARM)
	current_scene.field.fire()
	await _ticks(5)
	_check(_order.phase == Checkpoint.Phase.FLED, "헛스윙도 불응")
	_prepare("fist")
	await _wait(Checkpoint.Phase.STOP)
	_press(KEY_H)
	await _ticks(3)
	_check(_order.phase == Checkpoint.Phase.FLED, "투척도 불응")


func _conceal() -> void:
	_prepare("fist")
	await _wait(Checkpoint.Phase.INSPECT)
	_check(not _order.accepts_stow(_actor), "가방 속 무기는 검문에 영향 없음")
	current_scene.field.kit.equip("knife")
	current_scene.field.sync_gear()
	await _wait(Checkpoint.Phase.FLED, 4)
	_prepare("pipe")
	await _wait(Checkpoint.Phase.DISARM)
	_actor.position = HIDDEN
	await _ticks(4)
	_press(KEY_E)
	await _ticks(12)
	_check(_order.phase == Checkpoint.Phase.DISARM and _actor.held_weapon == "fist", "엄폐 중에는 수납 여부를 모름")
	await _wait(Checkpoint.Phase.FLED, 30)


func _beside_case() -> void:
	_guard.route = [{"at": Vector2(0, 8), "looks": [180.0]}]
	_prepare("pipe")
	var field = current_scene.field
	_actor.position = field.START + Vector3.LEFT * 0.55
	await _wait(Checkpoint.Phase.DISARM)
	_check(field.nearby(_actor).get("id") == "start", "공구함 상호작용 범위")
	_press(KEY_E)
	await _wait(Checkpoint.Phase.INSPECT)
	_press(KEY_E)
	await _wait(Checkpoint.Phase.CLEARED)
	_check(field.remaining("start") and _actor.held_weapon == "fist", "검문 중 E는 무기만 수납")
	_press(KEY_E)
	await _ticks(2)
	_check(not field.remaining("start"), "검문 후 E로 공구함 열기")
