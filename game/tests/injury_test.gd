extends "res://tests/movement_test.gd"
## 같은 주차장 길에서 부위와 지혈 여부에 따라 속도, 소모, 회복을 비교한다.
## godot --headless --path game --fixed-fps 60 --script res://tests/injury_test.gd

const Market := preload("res://src/neighborhood/market.gd")
const Gun := preload("res://src/combat/firearm.gd")


func _initialize() -> void:
	OS.add_logger(_errors)
	await process_frame
	await _restart()
	current_scene.enter_map(&"ParkingLot")
	current_scene.map.patrol.watch(null)
	_camera.set_view(0, -35.0, 8.0)
	await _ticks(5)
	await _compare()
	await _first_aid()
	await _persist()
	_hold([])
	print("injury_test: ", "PASS" if _failures == 0 else "FAIL")
	quit(int(_failures != 0))


func _tap(code: Key) -> void:
	for press in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = press
		root.push_input(event)


func _hit(leg: bool) -> void:
	var start := _player.position + Vector3(-0.13, 0.39 if leg else 1.2, -2.0)
	current_scene.map.bullets.fire(null, start, start, Vector3.BACK, Gun.BULLET_SPEED, Gun.DAMAGE)
	await _ticks(5)


func _compare() -> void:
	var results := {}
	for mode in ["healthy", "torso", "leg", "treated"]:
		current_scene.restart()
		_put(Vector3(-10, 0, 13.08))
		await _ticks(5)
		if mode != "healthy":
			await _hit(mode != "torso")
			_check(_player.bleeding and _player.pain > 0.2, "impact pain and bleeding")
			if mode == "torso":
				_check(_player.limp == 0.0, "torso does not injure legs")
			else:
				_check(_player.limp > 0.4 and _player.limp_side < 0, "left leg hit")
		if mode == "treated":
			current_scene.building.district.life.bandage = 1
			_tap(KEY_3)
			_check(not _player.bleeding and _player.pain > 0.0 and _player.limp > 0.0, "no instant cure")
		_hold([KEY_D, KEY_ALT])
		await _ticks(120)
		var speed := _player.velocity.length()
		var cost := 1.0 - _player.stamina
		var breath := _player.breath_load
		_hold([])
		await _ticks(48)
		var before := _player.stamina
		await _ticks(60)
		var gain := _player.stamina - before
		results[mode] = {"speed": speed, "cost": cost, "gain": gain, "breath": breath}
		print("injury_test: %s speed %.2f 2s cost %.3f 1s gain %.3f breath %.3f" % [mode, speed, cost, gain, breath])
	_check(results.leg.speed < results.healthy.speed and results.leg.speed > 4, "limp still allows escape")
	_near(results.torso.speed, results.healthy.speed, 0.01, "uninjured legs")
	for mode in ["leg", "torso"]:
		_check(results[mode].cost > results.healthy.cost, "injury costs stamina even at reduced pace")
		_check(results[mode].gain < results.healthy.gain, "injury slows recovery")
		_check(results[mode].breath > results.healthy.breath, "more breath after injury")
	_check(results.treated.cost < results.leg.cost and results.treated.gain > results.leg.gain, "treatment helps")


func _first_aid() -> void:
	current_scene.restart()
	var home = current_scene.building
	var life: Dictionary = home.district.life
	_put(Market.STALLS[1].at + Vector3.RIGHT)
	await _ticks(4)
	_player.take_hit(Gun.DAMAGE, Vector3.LEFT, _player.position + Vector3(0.12, 0.35, 0))
	var pain := _player.pain
	var hp := _player.health.current
	_tap(KEY_3)
	_check(life.bleeding and life.bandage == 0, "empty pack cannot bandage")
	_tap(KEY_E)
	await _ticks(120)
	_check(life.bandage == 2 and not home.entered and home.district.clock == 0, "pharmacy before entry")
	_near(_player.health.current, hp - 1, 0.001, "single bleed tick")
	_check(_player.pain < pain and _player.limp_side > 0, "no pain spike from bleed damage")
	_tap(KEY_3)
	_tap(KEY_3)
	_check(not life.bleeding and not _player.bleeding and life.bandage == 1, "only consume one bandage")
	await _ticks(124)
	_near(_player.health.current, hp - 1, 0.001, "bleed stopped")
	_check(_player.limp > 0 and _player.pain > 0, "gradual recovery")
	await _ticks(315)
	_check(_player.limp == 0 and _player.pain == 0, "rest after bandage")
	_player.take_hit(Gun.DAMAGE, Vector3.RIGHT, _player.position + Vector3.UP)
	await _ticks(34)
	current_scene.restart()
	_check(home._wound == 0.0 and not _player.bleeding and _player.pain == 0, "restart clears wound fraction")


func _persist() -> void:
	var home = current_scene.building
	home.save_path = "user://test_injury_%d.save" % OS.get_process_id()
	_player.take_hit(Gun.DAMAGE, Vector3.LEFT, _player.position + Vector3(0.14, 0.4, 0))
	await _ticks(44)
	var fraction: float = home._wound
	home.show_floor(1, home.SPAWN)
	home.district.search(1)
	await _ticks(5)
	_check(_player.bleeding and home._wound > fraction and fraction > 0.0, "same wound through entrance")
	var pain := _player.pain
	var limp := _player.limp
	home._save()
	_tap(KEY_3)
	_check(not _player.bleeding, "indoor treatment")
	_check(home.read_slot(), "wound slot")
	home._apply_slot()
	_check(_player.bleeding and _player.limp_side > 0, "restored bleeding and injured side")
	_near(_player.pain, pain, 0.001, "restored pain")
	_near(_player.limp, limp, 0.001, "restored limp")
	var file := FileAccess.open(home.save_path, FileAccess.READ)
	var data: Dictionary = file.get_var(false)
	file.close()
	data.pain = NAN
	_check(not home._valid_slot(data), "bad pain value")
	data.erase("pain")
	_check(home._valid_slot(data), "old slot with no pain")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(home.save_path))
	_player.health.apply(200, Vector3.RIGHT, false)
	await _ticks(2)
	_check(not _player.bleeding and _player.limp == 0 and _player.pain == 0, "down")
	_tap(KEY_R)
	await _ticks(3)
	_check(_player.health.is_alive() and not _player.bleeding and _player.pain == 0, "new resident")
