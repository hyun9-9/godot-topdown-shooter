extends "res://tests/move_test.gd"
## 조준 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 우클릭 조준(카메라 확대, 화살표, 속도 제한)과 상체가 몸통보다 먼저 도는 조준 오프셋을 확인한다.

## 조준 오프셋 모디파이어가 적용된 순간의 어깨선 방향(몸 기준 각도, 도)
var mod_shoulder_yaw := 0.0


func _shoulder_yaw() -> float:
	var v: Vector3 = p.global_transform.basis.inverse() * (_bone_world("RightShoulder") - _bone_world("LeftShoulder"))
	return rad_to_deg(atan2(-v.z, v.x))


func _yaw_to(point: Vector3) -> float:
	var d := point - p.global_position
	return atan2(-d.x, -d.z)


func _angle_between(a: float, b: float) -> float:
	return absf(rad_to_deg(wrapf(a - b, -PI, PI)))


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	ch = p.get_node("Character")
	ch.lower_delay = 1e6  # 기존 검사는 총을 겨눈 자세로 돌린다 (내리는 자세는 carry_test에서 따로 검사)
	w = p.get_node("Weapon")
	cam = main.get_node("CameraRig/Camera3D")
	sk = ch.get_node("Model/Skeleton3D")
	var rig = main.get_node("CameraRig")
	var arrow: Node3D = p.get_node("AimArrow")
	await _steps(30)
	ch.aim_offset.modification_processed.connect(func() -> void: mod_shoulder_yaw = _shoulder_yaw())
	_check("input actions", InputMap.has_action("aim"))

	# 1) 우클릭 조준: 카메라가 조금 당겨지고, 화면 중심이 조준 방향 앞쪽으로 나가며, 화살표가 조준 방향을 가리킨다
	await _reset()
	var right := Vector3(4, -p.current_aim_height, 0)
	await _steps(60, right)
	var far: float = rig.get_current_distance()
	var hidden := not arrow.visible
	var centered := absf(rig.global_position.x - p.global_position.x) < 0.05
	Input.action_press("aim")
	await _steps(120, right)
	var near: float = rig.get_current_distance()
	var ahead: float = rig.global_position.x - p.global_position.x
	var side: float = absf(rig.global_position.z - p.global_position.z)
	var arrow_dir := -arrow.global_basis.z
	_check("RMB aim", hidden and centered and p.is_aiming and arrow.visible and absf(near / far - rig.aim_zoom) < 0.02 and arrow_dir.x > 0.99 and ahead > 1.5 and ahead <= rig.aim_lookahead_max + 0.01 and side < 0.1,
		"camera distance %.1fm -> %.1fm, view centre %.1fm ahead of the player toward the aim (settled), arrow pointing %s" % [far, near, ahead, arrow_dir.snappedf(0.01)])

	# 2) 조준 중에는 Shift를 눌러도 걷는 속도
	Input.action_press("run")
	Input.action_press("move_back")
	await _steps(60, right)
	_check("aiming caps speed", absf(p.get_horizontal_speed() - 3.0) < 0.05 and not p.is_running, "speed %.2f m/s with Shift held" % p.get_horizontal_speed())
	Input.action_release("aim")
	await _steps(60, right)
	_check("release aim", not p.is_aiming and not arrow.visible and absf(rig.get_current_distance() - far) < 0.3 and absf(p.get_horizontal_speed() - 5.2) < 0.05 and rig.global_position.distance_to(p.global_position) < 1.0,
		"camera %.1fm, view centre back within %.1fm of the player, speed %.2f m/s" % [rig.get_current_distance(), rig.global_position.distance_to(p.global_position), p.get_horizontal_speed()])
	Input.action_release("run")
	Input.action_release("move_back")

	# 3) 상체가 먼저 돈다: 위를 보다가 커서를 오른쪽으로 옮기면, 0.1초 뒤 총은 이미 커서를 향하고 몸통은 아직 덜 돌았다
	await _reset()
	await _steps(90, Vector3(0, 0, -4))
	var rest_shoulder := mod_shoulder_yaw
	await _steps(6, right)
	var aim_yaw := _yaw_to(p.aim_point)
	var body_err := _angle_between(p.rotation.y, aim_yaw)
	var gun_err := _angle_between(ch.rifle.global_rotation.y, aim_yaw)
	var muzzle_err := _angle_between(w.global_rotation.y, aim_yaw)
	var shoulders_turned := absf(mod_shoulder_yaw - rest_shoulder)
	_check("upper body leads", body_err > 25.0 and gun_err < 10.0 and muzzle_err < 1.0 and shoulders_turned > 25.0,
		"0.1s after the flick: body still %.0f deg off, rifle %.0f deg off, muzzle %.1f deg off, shoulders twisted %.0f deg" % [body_err, gun_err, muzzle_err, shoulders_turned])
	await _steps(90, right)
	_check("body catches up", _angle_between(p.rotation.y, _yaw_to(p.aim_point)) < 1.0 and absf(rad_to_deg(p.aim_twist)) < 1.0 and absf(mod_shoulder_yaw - rest_shoulder) < 6.0,
		"body %.1f deg off, twist %.1f deg" % [_angle_between(p.rotation.y, _yaw_to(p.aim_point)), rad_to_deg(p.aim_twist)])

	# 4) 몸통이 돌기 전에 쏴도 커서 위치의 과녁에 맞는다
	await _reset()
	p.global_position = Vector3(0, 0.05, 0)
	await _steps(90, Vector3(0, 0, 4))
	var t: Node3D = main.get_node("Targets/Target3")
	var to_target := t.global_position - p.global_position
	var hits_before: int = t.hits
	await _steps(5, to_target)
	var body_off := _angle_between(p.rotation.y, _yaw_to(p.aim_point))
	Input.action_press("fire")
	await _steps(2, to_target)
	Input.action_release("fire")
	await _steps(4, to_target)
	_check("flick shot hits", t.hits - hits_before == 1 and body_off > 20.0, "target hits %d, body was still %.0f deg off when firing" % [t.hits - hits_before, body_off])

	# 5) 정반대로 돌리면 비틀림은 한계(80°)에서 멈추고, 몸통이 따라오면 풀린다
	await _reset()
	await _steps(90, Vector3(0, 0, -4))
	await _steps(4, Vector3(0.3, 0, 4))
	var max_twist := absf(rad_to_deg(p.aim_twist))
	await _steps(120, Vector3(0.3, 0, 4))
	_check("twist limit", absf(max_twist - 80.0) < 0.5 and absf(rad_to_deg(p.aim_twist)) < 1.0, "twist %.0f deg right after turning around, %.1f deg after 2s" % [max_twist, rad_to_deg(p.aim_twist)])

	# 6) 슬라이드 중에는 비틀지 않는다
	await _reset()
	Input.action_press("run")
	Input.action_press("move_right")
	await _steps(60, Vector3(0, 0, -4))
	Input.action_press("slide")
	await _steps(20, Vector3(0, 0, -4))
	_check("no twist while sliding", p.is_sliding and is_zero_approx(p.aim_twist), "twist %.1f deg" % rad_to_deg(p.aim_twist))
	for a in ["run", "move_right", "slide"]:
		Input.action_release(a)

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)

