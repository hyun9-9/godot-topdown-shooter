extends "res://tests/movement_test.gd"
## 실제 입력, 인물 이동과 호흡, 저장을 같은 장면에서 검사한다.
## godot --headless --path game --fixed-fps 60 --script res://tests/stamina_test.gd

var _pulses: Array[bool] = []
var _last_sound := {}


func _initialize() -> void:
	OS.add_logger(_errors)
	await process_frame
	root.size = Vector2i(SCREEN)
	await _restart()
	_camera.set_view(0, -35.0, 8.0)
	_put(Vector3(-11, 0, -9))
	var voice = current_scene.get_node("LocalPlayer").breathing
	voice.pulse.connect(_on_pulse)
	await _blocked_and_quiet()
	await _run_cost()
	await _winded()
	await _survival()
	await _save_and_return()
	_hold([])
	print("stamina_test: ", "PASS" if _failures == 0 else "FAIL")
	quit(int(_failures != 0))


func _on_pulse(inhaling: bool) -> void:
	_pulses.append(inhaling)
	var voice = current_scene.get_node("LocalPlayer").breathing
	var speaker: AudioStreamPlayer = voice._inhale_player if inhaling else voice._exhale_player
	_check(speaker.bus == &"SFX", "breath follows SFX settings")
	var path: String = speaker.stream.resource_path
	_check(path != _last_sound.get(inhaling, ""), "no immediate repeat")
	_last_sound[inhaling] = path
	_check(path.contains("/%s/" % _player.get_node("Model").current_sex), "correct breath bank")
	var target := 0.0 if inhaling else 0.42
	_near(_player.breath_phase, target, 0.025, "sound at start of respiratory phase")
	_near(_player.get_node("Model").breath_phase, _player.breath_phase, 0.001, "chest and audio share phase")


func _blocked_and_quiet() -> void:
	_hold([KEY_ALT])
	await _ticks(70)
	_aim(true)
	_hold([KEY_D, KEY_ALT])
	await _ticks(40)
	_aim(false)
	_hold([KEY_CTRL, KEY_ALT, KEY_D])
	await _ticks(40)
	_near(_player.stamina, 1.0, 0.001, "idle, aiming and crouching are free")
	_check(_pulses.is_empty(), "no panting while walking")
	_put(Vector3(14.4, 0.0, -9))
	_hold([KEY_D, KEY_ALT])
	await _ticks(36)
	_check(_player.velocity.length() < 0.01, "against wall")
	var blocked := _player.stamina
	await _ticks(80)
	_check(_player.stamina >= blocked, "no cost pushing on wall")
	_hold([])
	_player.restore_stamina()
	await _ticks(5)


func _run_cost() -> void:
	_put(Vector3(-10, 0, -9))
	_hold([KEY_D, KEY_SHIFT])
	await _ticks(40)
	var before := _player.stamina
	await _ticks(120)
	_near(before - _player.stamina, 0.07, 0.001, "Shift consumes 3.5% per second at full pace")
	_check(_player.recovery_wait() > 0.79, "no regeneration during run")
	_check(not _player.sprinting, "running is distinct from sprinting")
	_hold([])
	await _ticks(24)
	_player.restore_stamina()
	_pulses.clear()


func _winded() -> void:
	_put(Vector3(-11, 0, -9))
	_hold([KEY_D, KEY_ALT])
	await _ticks(180)
	var hud := current_scene.get_node("CombatHud/Stamina") as Control
	_check(hud.visible, "effort strip visible")
	_check(_player.sprinting and _player.stamina > 0.36 and _player.stamina < 0.49, "three second sprint")
	_hold([KEY_A, KEY_ALT])
	var ticks := 180
	while not _player.exhausted and ticks < 380:
		await physics_frame
		ticks += 1
	print("sprint to exhaustion, 180 degree turn included: ", ticks, " ticks")
	_check(ticks >= 297 and ticks < 355, "about five seconds of actual sprinting")
	_check(not _player.sprinting and _player.state == Character.State.WALK, "exhaustion ends run")
	_check(_player.breath_load > 0.75, "winded")
	var pulses := _pulses.size()
	await _ticks(26)
	_near(_player.velocity.length(), _player.walk_speed, 0.01, "slows to walk")
	_near(_player.stamina, 0.0, 0.002, "brief recovery delay")
	await _ticks(124)
	_hold([KEY_D, KEY_ALT])
	await _ticks(126)
	_check(_player.stamina > 0.35 and _player.stamina < 0.46, "walking regeneration")
	_check(_player.state == Character.State.WALK, "holding sprint does not auto-restart")
	_check(pulses >= 3 and _pulses.size() > pulses, "breathing continues while recovering")
	for i in range(1, _pulses.size()):
		_check(_pulses[i] != _pulses[i-1], "alternating inhale and exhale")
	_hold([])
	await _ticks(6)
	_hold([KEY_D, KEY_ALT])
	await _ticks(36)
	_check(_player.sprinting, "release and press again")
	_hold([])
	await _ticks(550)
	_near(_player.stamina, 1.0, 0.001, "recovers to full")
	_check(not hud.visible and _player.breath_load < 0.14, "returns to quiet rest")


func _survival() -> void:
	_player.get_node("Model").set_appearance("female", "normal")
	var start := _pulses.size()
	for dry in [false, true]:
		_player.restore_stamina()
		_player.thirst = 1.0 if dry else 0.0
		_put(Vector3(-8, 0, -9))
		_hold([KEY_D, KEY_ALT])
		await _ticks(130)
		if dry:
			_check(_player.stamina < 0.53, "thirst limits range")
		else:
			_check(_player.stamina > 0.55, "normal range")
		_hold([])
		await _ticks(35)
	_check(_pulses.size() > start, "female breath bank triggered")
	_player.thirst = 0.0
	for tired in [false, true]:
		_player.restore_stamina()
		_player.fatigue = 1.0 if tired else 0.0
		_player.stamina = 0.25
		await _ticks(122)
		if tired:
			_check(_player.stamina < 0.49, "fatigue slows recovery")
		else:
			_check(_player.stamina > 0.54, "normal recovery")
	_player.health.safe = false
	_player.health.apply(200.0, Vector3.RIGHT, false)
	await _ticks(4)
	_near(_player.breath_load, 0.0, 0.001, "no breathing after death")
	_check(not current_scene.get_node("CombatHud/Stamina").visible, "no effort display when down")
	var voice = current_scene.get_node("LocalPlayer").breathing
	_check(not voice._inhale_player.playing and not voice._exhale_player.playing, "death stops playback")
	current_scene.restart()
	await _ticks(2)
	_near(_player.stamina, 1.0, 0.001, "restart restores stamina")


func _save_and_return() -> void:
	current_scene.enter_map(&"ParkingLot")
	await _ticks(3)
	var home = current_scene.building
	home.show_floor(1, home.SPAWN)
	home.save_path = "user://test_breath_%d.save" % OS.get_process_id()
	home.district.life.thirst = 0.9
	home.district.life.fatigue = 0.8
	await _ticks(3)
	_check(_player.thirst >= 0.9 and _player.fatigue >= 0.8, "resident follows survival meters")
	_player.stamina = 0.18
	_player.exhausted = true
	_player.breath_load = 0.85
	_player.breath_phase = 0.23
	home._save()
	_player.restore_stamina()
	_check(home.read_slot(), "valid slot")
	home._apply_slot()
	_near(_player.stamina, 0.18, 0.001, "save keeps stamina")
	_check(_player.exhausted and _player.breath_load > 0.8, "load keeps exhaustion")
	_near(_player.breath_phase, 0.23, 0.001, "load keeps phase")
	var file := FileAccess.open(home.save_path, FileAccess.READ)
	var data: Dictionary = file.get_var(false)
	file.close()
	data.stamina = NAN
	_check(not home._valid_slot(data), "invalid stamina rejected")
	for key in ["stamina", "exhausted", "breath_load", "breath_phase", "recovery_wait"]:
		data.erase(key)
	_check(home._valid_slot(data), "old slot supported")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(home.save_path))
