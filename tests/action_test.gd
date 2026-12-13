extends "res://tests/move_test.gd"
## 동작 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 재장전 모션(상체만), 슬라이드 모션, 낮은 장애물 넘기, 낮은 엄폐물 너머 사격을 확인한다.


func _hips_height() -> float:
	return _bone_world("Hips").y - p.global_position.y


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
	await _steps(30)
	_check("input actions", InputMap.has_action("vault"))

	# 1) 재장전: 걸으면서 재장전하면 상체는 재장전 모션, 다리는 계속 걷는다
	await _reset()
	Input.action_press("fire")
	await _steps(8)
	Input.action_release("fire")
	Input.action_press("move_back")
	await _steps(40)
	var aim_hand := _bone_world("RightHand").y - _bone_world("Hips").y
	Input.action_press("reload")
	await _steps(2)
	Input.action_release("reload")
	var active_start := ch.is_action_playing("Reload")
	var hand_diff := 0.0
	var foot_lo := 99.0
	var foot_hi := -99.0
	for i in 70:
		await _step()
		hand_diff = maxf(hand_diff, absf(_bone_world("RightHand").y - _bone_world("Hips").y - aim_hand))
		var f: Vector3 = p.global_transform.affine_inverse() * _bone_world("LeftToeBase")
		foot_lo = minf(foot_lo, f.z)
		foot_hi = maxf(foot_hi, f.z)
	var speed_during := p.get_horizontal_speed()
	await _steps(50)
	_check("reload motion", active_start and hand_diff > 0.05 and foot_hi - foot_lo > 0.3 and absf(speed_during - 3.0) < 0.05 and not ch.is_action_playing("Reload") and w.ammo == 20,
		"upper body moved %.2fm from aim pose, legs swing %.2fm at %.2f m/s, ammo %d, finished %s" % [hand_diff, foot_hi - foot_lo, speed_during, w.ammo, not ch.is_action_playing("Reload")])

	# 2) 슬라이드: 모션이 재생되고 몸이 낮아지며, 커서가 어디에 있든 진행 방향을 본다
	await _reset()
	Input.action_press("run")
	Input.action_press("move_right")
	await _steps(60)
	var stand_hips := _hips_height()
	Input.action_press("slide")
	await _steps(3)
	var slide_active := ch.is_action_playing("Slide")
	var low_hips := 99.0
	for i in 30:
		await _step()
		low_hips = minf(low_hips, _hips_height())
	var facing := -p.global_basis.z
	Input.action_release("slide")
	Input.action_release("move_right")
	Input.action_release("run")
	await _steps(60)
	_check("slide motion", slide_active and low_hips < stand_hips * 0.6 and facing.x > 0.95 and not ch.is_action_playing("Slide") and _hips_height() > stand_hips - 0.1,
		"hips %.2fm -> %.2fm, faces slide direction %s, stands up after (hips %.2fm)" % [stand_hips, low_hips, facing.x > 0.95, _hips_height()])

	# 3) 넘기: 낮은 벽(0.9m) 앞에서 Space → 두 손을 짚고 넘어 벽 건너편에 착지
	await _reset()
	p.global_position = Vector3(-2.5, 0.05, 3.6)
	await _steps(20)
	Input.action_press("move_back")  # 화면 아래쪽(+Z) = 벽 쪽
	await _steps(3)
	Input.action_press("vault")
	await _steps(2)
	Input.action_release("vault")
	var started := p.is_vaulting
	var vault_anim := ch.is_action_playing("Vault")
	var hips_peak := 0.0
	var shots_before := w.shots_fired
	Input.action_press("fire")
	var frames := 0
	var shots_during := 0
	while p.is_vaulting and frames < 200:
		await _step()
		hips_peak = maxf(hips_peak, _bone_world("Hips").y)  # 바닥에서 잰 높이 (모션 + 몸을 띄운 만큼)
		frames += 1
		if p.is_vaulting:  # 착지한 프레임부터는 다시 쏠 수 있다
			shots_during = w.shots_fired - shots_before
	Input.action_release("fire")
	var landed := p.global_position
	await _steps(3)
	var speed_after := p.get_horizontal_speed()
	Input.action_release("move_back")
	await _steps(30)
	_check("vault over low wall", started and vault_anim and absf(frames * DT - p.vault_time) < 0.05 and landed.z > 4.7 + 0.35 and absf(landed.x + 2.5) < 0.05 and absf(landed.y) < 0.06 and hips_peak > 1.05 and shots_during == 0 and absf(speed_after - 3.0) < 0.2,
		"landed at z=%.2f (wall back face 4.70), hips rose to %.2fm (wall top 0.90m), took %.2fs, shots while vaulting %d, speed after %.2f m/s" % [landed.z, hips_peak, frames * DT, shots_during, speed_after])

	# 3-2) 자동 넘기: 달리다가 낮은 벽에 정면으로 부딪히면 Space 없이 넘는다. 걸어서 부딪히면 넘지 않는다
	await _reset()
	p.global_position = Vector3(-2.5, 0.05, 1.0)
	await _steps(20)
	Input.action_press("run")
	Input.action_press("move_back")
	var auto_started := false
	for i in 90:
		await _step()
		if p.is_vaulting:
			auto_started = true
			break
	while p.is_vaulting:
		await _step()
	var auto_landed := p.global_position
	Input.action_release("run")
	Input.action_release("move_back")
	await _reset()
	p.global_position = Vector3(-2.5, 0.05, 2.5)
	await _steps(20)
	Input.action_press("move_back")
	var walk_vault := false
	for i in 90:
		await _step()
		walk_vault = walk_vault or p.is_vaulting
	var walk_stopped := p.global_position.z
	Input.action_release("move_back")
	_check("auto vault when running", auto_started and auto_landed.z > 5.0 and not walk_vault and walk_stopped < 4.3,
		"running: vaulted %s, landed z=%.2f. walking: vaulted %s, stopped at z=%.2f (wall front face 4.30)" % [auto_started, auto_landed.z, walk_vault, walk_stopped])

	# 4) 넘을 수 없는 경우: 높은 상자(1.4m), 아무것도 없는 곳
	await _reset()
	p.global_position = Vector3(4, 0.05, -1.8)
	await _steps(20)
	Input.action_press("move_forward")
	await _steps(10)
	Input.action_press("vault")
	await _steps(2)
	Input.action_release("vault")
	var crate_vault := p.is_vaulting
	Input.action_release("move_forward")
	await _reset()
	Input.action_press("move_right")
	Input.action_press("vault")
	await _steps(2)
	Input.action_release("vault")
	var open_vault := p.is_vaulting
	Input.action_release("move_right")
	_check("no vault over tall crate or open floor", not crate_vault and not open_vault, "crate %s, open floor %s" % [crate_vault, open_vault])

	# 5) 낮은 벽(0.9m)은 서서 쏘면 넘어가고, 앉아서 쏘면 벽에 막힌다
	await _reset()
	p.global_position = Vector3(-2.5, 0.05, 3.3)
	# 엄폐 너머에 실제 수직 표면을 놓는다. 빈 바닥을 가리키면 탄도가 아래로 향한다.
	var cover_target: Node3D = main.get_node("Targets/Target4")
	cover_target.global_position = Vector3(-2.5, 0, 7.3)
	var beyond := Vector3(0, 0.48, 4)
	await _steps(40, beyond)
	Input.action_press("fire")
	await _steps(3, beyond)
	Input.action_release("fire")
	await _steps(5, beyond)
	var standing_hit: String = w.last_hit_collider.name if w.last_hit_collider else "nothing"
	Input.action_press("crouch")
	await _steps(30, beyond)
	Input.action_press("fire")
	await _steps(3, beyond)
	Input.action_release("fire")
	await _steps(5, beyond)
	var crouch_hit: String = w.last_hit_collider.name if w.last_hit_collider else "nothing"
	Input.action_release("crouch")
	_check("low wall is cover", standing_hit == "Target4" and crouch_hit == "LowWall1", "standing shot hits %s, crouched shot hits %s" % [standing_hit, crouch_hit])

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)

