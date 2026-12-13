extends SceneTree

const PlayerScript := preload("res://scripts/player.gd")
## 조준 테스트 (창 크기가 필요하므로 --headless 없이 실행): 마우스 이벤트를 주입해 몸이 커서 방향으로 도는지, 장애물에 막히는지 확인

func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _mouse(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	root.warp_mouse(pos)
	Input.parse_input_event(ev)


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var p: PlayerScript = main.get_node("Player")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	await _frames(30)
	var size := Vector2(root.size)
	print("viewport=", size)
	var center := cam.unproject_position(p.global_position + Vector3(0, p.aim_height, 0))
	print("player on screen=", center)
	var cases := {
		"right": Vector2(300, 0), "left": Vector2(-300, 0),
		"up": Vector2(0, -300), "down": Vector2(0, 300),
		"up-right": Vector2(250, -250),
	}
	for name in cases:
		var m: Vector2 = center + cases[name]
		_mouse(m)
		await _frames(60)
		var fwd := -p.global_transform.basis.z
		var to_aim := (p.aim_point - p.global_position)
		to_aim.y = 0
		var err := rad_to_deg(Vector2(fwd.x, fwd.z).angle_to(Vector2(to_aim.x, to_aim.z)))
		var marker: Node3D = p.get_node("AimMarker")
		print("%-9s mouse=%s read=%s aim=%s fwd=%s err=%.2f deg marker_ok=%s" % [name, m, root.get_mouse_position(), p.aim_point.snappedf(0.01), fwd.snappedf(0.01), err, marker.global_position.is_equal_approx(p.aim_point)])

	# 충돌: Crate1 (4, 0.6, -3) 쪽으로 걸어가서 막히는지
	p.global_position = Vector3(4, 0.05, 2)
	await _frames(10)
	Input.action_press("move_forward")
	await _frames(240)
	Input.action_release("move_forward")
	print("blocked by crate: z=", snappedf(p.global_position.z, 0.01), " (crate front face z=-2.4, expect about -2.05)")
	# 카메라 추적
	await _frames(120)
	var rig: Node3D = main.get_node("CameraRig")
	print("camera follow dist=", snappedf(rig.global_position.distance_to(p.global_position), 0.001))
	quit()
