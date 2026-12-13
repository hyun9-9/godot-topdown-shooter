extends "res://tests/move_test.gd"
## 디버그 화면 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 패널 구성, 블렌드 스페이스 점 위치, F1 튜닝, F9 리셋, Tab 카메라 전환, UI 위 클릭 시 사격 차단을 확인한다.


func _tap(action: String) -> void:
	Input.action_press(action)
	await _steps(2)
	Input.action_release(action)
	await _steps(2)


func _mouse_to(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	root.warp_mouse(pos)
	Input.parse_input_event(ev)


## 마우스 휠을 pos 위치에서 count칸 굴린다
func _wheel(button: MouseButton, count: int, pos: Vector2) -> void:
	_mouse_to(pos)
	for i in count:
		for pressed in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = button
			ev.pressed = pressed
			ev.position = pos
			ev.global_position = pos
			Input.parse_input_event(ev)
		await process_frame


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	p.crouch_toggle = false  # 기존 검사는 누르고 있는 동안만 앉는 방식으로 돌린다 (전환식은 move_test에서 따로 검사)
	ch = p.get_node("Character")
	ch.lower_delay = 1e6  # 기존 검사는 총을 겨눈 자세로 돌린다 (내리는 자세는 carry_test에서 따로 검사)
	w = p.get_node("Weapon")
	cam = main.get_node("CameraRig/Camera3D")
	sk = ch.get_node("Model/Skeleton3D")
	var hud = main.get_node("HUD")
	var rig = main.get_node("CameraRig")
	await _steps(30)

	# 1) 패널 구성
	var text: String = hud.live_label.text
	var has_all := true
	for word in ["LIVE INPUT", "Speed", "Direction", "Cadence", "Posture", "Sprint", "Range", "Camera"]:
		has_all = has_all and text.contains(word)
	_check("live input panel", has_all and hud.get_node("BlendPanel") != null and hud.get_node("BottomBar/Stamina") != null and not hud.tuning.visible)
	_check("blend space clips", hud.standing_view.space.get_blend_point_count() == 32 and hud.crouch_view.space.get_blend_point_count() == 14,
		"standing %d, crouch %d" % [hud.standing_view.space.get_blend_point_count(), hud.crouch_view.space.get_blend_point_count()])

	# 2) 블렌드 스페이스의 현재 점: 뒤로 달리면 가로는 양 끝(±180°), 세로는 달리기 행(5.2)
	await _reset()
	Input.action_press("run")
	Input.action_press("move_back")
	await _steps(70)
	var view = hud.standing_view
	var dot: Vector2 = view.to_view(view.input.clamp(view.space.min_space, view.space.max_space))
	var row_y: float = view.to_view(Vector2(0, 5.2)).y
	var edge := minf(absf(dot.x - view.to_view(Vector2(-180, 0)).x), absf(dot.x - view.to_view(Vector2(180, 0)).x))
	_check("blend dot follows input", absf(dot.y - row_y) < 1.5 and edge < 4.0 and view.weight > 0.99,
		"input (%.0f deg, %.2f m/s), dot %.0f px from the 5.2 row, %.0f px from the +-180 edge" % [view.input.x, view.input.y, absf(dot.y - row_y), edge])
	Input.action_release("run")
	Input.action_release("move_back")
	Input.action_press("crouch")
	await _steps(40)
	_check("crouch view takes over", hud.crouch_view.weight > 0.99 and hud.standing_view.weight < 0.01, "crouch weight %.2f" % hud.crouch_view.weight)
	Input.action_release("crouch")

	# 3) 스태미나 바
	await _reset()
	p.stamina = 0.4
	await _steps(2)
	_check("stamina bar", absf(hud.stamina_bar.value - p.stamina) < 0.01, "bar %.2f, stamina %.2f" % [hud.stamina_bar.value, p.stamina])

	# 4) F1 튜닝: 걷기 속도를 4.5로 올리면 실제 속도가 바뀐다
	await _reset()
	await _tap("debug_tuning")
	var opened: bool = hud.tuning.visible
	hud.tuning.set_value("walk_speed", 4.5)
	Input.action_press("move_back")
	await _steps(60)
	var tuned_speed := p.get_horizontal_speed()
	Input.action_release("move_back")
	_check("F1 tuning", opened and is_equal_approx(p.walk_speed, 4.5) and absf(tuned_speed - 4.5) < 0.05, "walk_speed %.1f, moving at %.2f m/s" % [p.walk_speed, tuned_speed])

	# 5) 패널 위에 마우스가 있으면 클릭해도 쏘지 않는다
	await _steps(20)
	var rect: Rect2 = hud.tuning.get_global_rect()
	var shots := w.shots_fired
	for i in 6:
		_mouse_to(rect.get_center())
		await physics_frame
		await process_frame
	Input.action_press("fire")
	for i in 20:
		_mouse_to(rect.get_center())
		await physics_frame
		await process_frame
	Input.action_release("fire")
	var blocked := w.shots_fired - shots
	await _tap("debug_tuning")
	var closed: bool = not hud.tuning.visible
	shots = w.shots_fired
	Input.action_press("fire")
	for i in 20:
		_mouse_to(rect.get_center())
		await physics_frame
		await process_frame
	Input.action_release("fire")
	_check("no shots through the panel", blocked == 0 and closed and w.shots_fired - shots >= 3, "panel open %d shots, panel closed %d shots" % [blocked, w.shots_fired - shots])

	# 6) Tab 카메라 전환: TACTICAL → TOP → CLOSE → TACTICAL
	var names := [rig.get_preset_name()]
	var pitches := [snappedf(-rad_to_deg(cam.rotation.x), 1.0)]
	for i in 3:
		await _tap("camera_switch")
		await _steps(90)
		names.append(rig.get_preset_name())
		pitches.append(snappedf(-rad_to_deg(cam.rotation.x), 1.0))
	_check("Tab camera", names == ["TACTICAL", "TOP", "CLOSE", "TACTICAL"] and pitches == [65.0, 88.0, 45.0, 65.0], "%s pitch %s" % [names, pitches])

	# 6-2) 마우스 휠: 위로 굴리면 당겨지고 아래로 굴리면 밀린다. 범위를 넘지 않고, 튜닝 패널 위에서는 움직이지 않는다
	var open_field := Vector2(root.size) * 0.5
	var base_distance: float = rig.get_current_distance()
	await _wheel(MOUSE_BUTTON_WHEEL_UP, 3, open_field)
	await _steps(90)
	var pulled: float = rig.get_current_distance()
	await _wheel(MOUSE_BUTTON_WHEEL_UP, 30, open_field)
	await _steps(90)
	var closest: float = rig.get_current_distance()
	await _wheel(MOUSE_BUTTON_WHEEL_DOWN, 60, open_field)
	await _steps(90)
	var farthest: float = rig.get_current_distance()
	await _tap("debug_tuning")
	await _steps(10)
	await _wheel(MOUSE_BUTTON_WHEEL_UP, 5, hud.tuning.get_global_rect().get_center())
	await _steps(60)
	var over_panel: float = rig.get_current_distance()
	await _tap("debug_tuning")
	_check("wheel zoom", absf(base_distance - 16.0) < 0.05 and absf(pulled - 11.66) < 0.05 and absf(closest - 7.2) < 0.05 and absf(farthest - 22.4) < 0.05 and absf(over_panel - farthest) < 0.05,
		"%.1fm -> %.2fm after 3 notches, closest %.1fm, farthest %.1fm, over the tuning panel %.1fm" % [base_distance, pulled, closest, farthest, over_panel])

	# 7) F9 리셋: 튜닝 값, 위치, 탄약, 기록, 과녁, 카메라가 처음으로 돌아간다
	var t = main.get_node("Targets/Target1")
	t.take_hit(Vector3.ZERO)
	await _tap("camera_switch")
	Input.action_press("move_right")
	await _steps(40)
	Input.action_release("move_right")
	var moved := p.global_position.distance_to(Vector3(0, 0.05, 0)) > 1.0
	await _tap("debug_reset")
	await _steps(10)
	_check("F9 reset", moved and is_equal_approx(p.walk_speed, 3.0) and p.global_position.distance_to(Vector3(0, 0.05, 0)) < 0.1 and w.ammo == 20 and w.reserve_ammo == 120 and w.shots_fired == 0 and t.hits == 0 and rig.get_preset_name() == "TACTICAL",
		"walk_speed %.1f, position %s, ammo %d/%d, range %d/%d, target %d, camera %s" % [p.walk_speed, p.global_position.snappedf(0.01), w.ammo, w.reserve_ammo, w.shots_hit, w.shots_fired, t.hits, rig.get_preset_name()])

	await _steps(90)
	_check("F9 resets wheel zoom", absf(rig.get_current_distance() - 16.0) < 0.05, "%.1fm" % rig.get_current_distance())

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
