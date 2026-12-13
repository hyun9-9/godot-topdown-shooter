extends "res://tests/shoot_test.gd"
## 8단계 2차 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 드럼통과 방호벽이 총에 맞으면 밀리고 쓰러지는지, 울타리는 맞은 널빤지만 부서지는지,
## 몸으로 밀 수 있는지, F9 리셋이 되돌리는지, 발소리가 걸음에 맞춰 나는지 확인한다.


func _tilt(body: Node3D) -> float:
	return rad_to_deg(body.global_basis.y.angle_to(Vector3.UP))


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	await process_frame
	root.add_child(main)
	var p: PlayerScript = main.get_node("Player")
	var w: WeaponScript = p.get_node("Weapon")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	var props := main.get_node("Props")
	var drum: RigidBody3D = props.get_node("Drum1")
	var barrier: RigidBody3D = props.get_node("Barrier1")
	var fence: Node3D = props.get_node("Fence1")
	await _frames(60)
	_check("props placed", props.get_child_count() == 8 and fence.planks_standing() == 8 and _tilt(drum) < 2.0 and _tilt(barrier) < 2.0,
		"%d props, %d planks, drum at height %.2fm" % [props.get_child_count(), fence.planks_standing(), drum.global_position.y])

	# 1) 드럼통: 연사하면 밀리거나 넘어간다
	p.global_position = Vector3(10, 0.05, -2.5)
	await _frames(90)
	var start := drum.global_position
	_mouse(cam.unproject_position(start))
	await _frames(40)
	Input.action_press("fire")
	await _frames(36)
	Input.action_release("fire")
	await _frames(90)
	_check("drum reacts to bullets", start.distance_to(drum.global_position) > 0.08 or _tilt(drum) > 8.0,
		"moved %.2fm, tilted %.0f deg" % [start.distance_to(drum.global_position), _tilt(drum)])

	# 2) 방호벽: 쏘면 쓰러진다
	p.global_position = Vector3(5.5, 0.05, -6.0)
	await _frames(90)
	_mouse(cam.unproject_position(barrier.global_position + Vector3(0, 0.2, 0)))
	await _frames(40)
	Input.action_press("fire")
	await _frames(30)
	Input.action_release("fire")
	await _frames(120)
	_check("barrier falls over", _tilt(barrier) > 45.0, "tilted %.0f deg" % _tilt(barrier))

	# 3) 울타리: 한 발 → 맞은 널빤지 한 장만 조각난다
	p.global_position = Vector3(-10.15, 0.05, -5.5)
	await _frames(90)
	_mouse(cam.unproject_position(fence.global_position + Vector3(-0.15, 0.7, 0)))
	await _frames(40)
	var shots := w.shots_fired
	Input.action_press("fire")
	await _frames(2)
	Input.action_release("fire")
	await _frames(30)
	var wood := get_nodes_in_group("debris_wood").size()
	_check("one plank breaks", w.shots_fired - shots == 1 and fence.planks_standing() == 7 and wood == 3,
		"%d shot, %d planks standing, %d pieces on the ground" % [w.shots_fired - shots, fence.planks_standing(), wood])

	# 4) F9: 소품이 처음 자리로 돌아오고 조각이 치워진다
	main.get_node("HUD").reset_all()
	await _frames(30)
	_check("reset restores props", start.distance_to(drum.global_position) < 0.03 and _tilt(drum) < 2.0 and _tilt(barrier) < 2.0
		and fence.planks_standing() == 8 and get_nodes_in_group("debris").size() == 0,
		"drum %.2fm from its place, barrier tilt %.0f deg, %d planks, %d debris" % [start.distance_to(drum.global_position), _tilt(barrier), fence.planks_standing(), get_nodes_in_group("debris").size()])

	# 5) 발소리: 걷는 동안 걸음 주기에 맞춰 나고, 서 있으면 안 난다
	var feet: Node = p.get_node("Footsteps")
	_mouse(cam.unproject_position(p.global_position + Vector3(0, 0, -4)))
	await _frames(30)
	var before: int = feet.steps
	Input.action_press("move_back")
	await _frames(150)
	var cadence: float = p.get_node("Character").cadence
	Input.action_release("move_back")
	var walked: int = feet.steps - before
	await _frames(60)
	var idle: int = feet.steps - before - walked
	_check("footsteps follow the stride", absf(walked - cadence * 2.0 * 2.5) < 2.5 and walked >= 6 and idle <= 1,
		"%d steps in 2.5s at %.2f cycles/s, %d while standing" % [walked, cadence, idle])
	# 장비 소리는 달릴 때만 난다
	var quiet: int = feet.rattles
	Input.action_press("run")
	Input.action_press("move_forward")
	await _frames(120)
	Input.action_release("move_forward")
	Input.action_release("run")
	await _frames(30)
	_check("gear rattles only when running", quiet == 0 and feet.rattles >= 4, "%d while walking, %d in 2s of running" % [quiet, feet.rattles])

	# 6) 몸으로 밀기: 드럼통 쪽으로 걸어가면 밀려난다
	p.global_position = Vector3(10, 0.05, -4.2)
	await _frames(60)
	Input.action_press("move_forward")
	await _frames(120)
	Input.action_release("move_forward")
	await _frames(30)
	_check("player pushes the drum", start.z - drum.global_position.z > 0.3 and p.global_position.z < -5.0,
		"drum pushed %.2fm, player at z %.2f" % [start.z - drum.global_position.z, p.global_position.z])

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
