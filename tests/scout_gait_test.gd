extends "res://tests/move_test.gd"

var samples: Array = []


func _capture() -> void:
	samples.append([_bone_world("LeftToeBase"), _bone_world("RightToeBase")])


func _slip() -> float:
	var distance := 0.0
	var count := 0
	for side in 2:
		var low := INF
		for pair in samples:
			low = minf(low, pair[side].y)
		for i in range(1, samples.size()):
			var a: Vector3 = samples[i-1][side]
			var b: Vector3 = samples[i][side]
			if maxf(a.y,b.y) < low + 0.03 and b.y < samples[i][1-side].y:
				distance += Vector2(a.x-b.x, a.z-b.z).length()
				count += 1
	return distance / (maxi(1,count) * DT)


func _run() -> void:
	await process_frame
	var main := preload("res://scenes/codex_scout.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	p.crouch_toggle = false  # 기존 검사는 누르고 있는 동안만 앉는 방식으로 돌린다 (전환식은 move_test에서 따로 검사)
	ch = p.get_node("Character")
	ch.lower_delay = 1e6  # 기존 검사는 총을 겨눈 자세로 돌린다 (내리는 자세는 carry_test에서 따로 검사)
	w = p.get_node("Weapon")
	cam = main.get_node("CameraRig/Camera3D")
	sk = ch.get_node("Model/Skeleton3D")
	var modifier := sk.get_children().filter(func(node): return node is SkeletonModifier3D).back() as SkeletonModifier3D
	modifier.modification_processed.connect(_capture)
	for action in ["walk","run","crouch"]:
		await _reset()
		p.global_position = Vector3(12,0.05,-10)
		if action != "walk":
			Input.action_press(action)
		Input.action_press("move_back")
		await _steps(70)
		samples.clear()
		await _steps(120)
		var slip := _slip()
		print(action, " speed=", p.get_horizontal_speed(), " slip=", slip, " frames=", samples.size())
		_check(action, samples.size() >= 110 and absf(p.get_horizontal_speed() - {"walk": 3.0, "run": 5.2, "crouch": 2.0}[action]) < 0.05 and slip < 0.15)
	quit(1 if fails else 0)
