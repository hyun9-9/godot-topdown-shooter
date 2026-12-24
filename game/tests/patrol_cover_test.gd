extends SceneTree
## 실제 순찰 경로의 동쪽 담장, 중앙 승합차에서 플레이어와 순찰병 양쪽 시야를 확인한다.

const Patrol := preload("res://src/patrol/patrol.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("patrol_cover_test: ", message)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	if change_scene_to_file("res://src/main.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var player = current_scene.get_node("LocalPlayer").character
	var patrol: Patrol = current_scene.map.patrol
	var east := patrol.guards[1]
	var model := east.get_node("Trooper")
	var hud := current_scene.get_node("AlertHud")
	player.global_position = Vector3(8.65, 0, -6.5)
	Input.action_press("crouch")
	await _ticks(136)
	_check(player.crouched and east.covered and east.exposure == 0.0, "crouched beside the wall")
	_check(patrol.level() == Patrol.Level.COVER and not patrol.detected, "safe start")
	_check(not model.visible and hud.threats.is_empty(), "wall hides guard and direction")
	Input.action_release("crouch")
	await _ticks(51)
	_check(not player.crouched and east.exposure > 0.0 and east.exposure < 1.0, "partial exposure above wall")
	_check(model.visible and not hud.threats.is_empty() and east.gauge > 0.35, "visible suspect")
	Input.action_press("crouch")
	await _ticks(36)
	_check(east.covered and not model.visible and hud.threats.is_empty(), "the wall hides the model again")
	_check(patrol.level() == Patrol.Level.COVER and east.gauge > 0.0, "cover during suspicion")
	await _ticks(220)
	_check(east.gauge == 0.0 and not patrol.detected, "cooldown")
	Input.action_release("crouch")
	current_scene.restart()
	player.global_position = Vector3(-6, 0, 5.98)
	await _ticks(325)
	var center := patrol.guards[0]
	_check(center.covered and not center.get_node("Trooper").visible, "van blocks both ways")
	_check(hud.threats.all(func(threat: Dictionary) -> bool: return threat.at != center.global_position), "no direction through the van")
	print("patrol_cover_test: ", "FAIL" if failures else "PASS")
	quit(1 if failures else 0)
