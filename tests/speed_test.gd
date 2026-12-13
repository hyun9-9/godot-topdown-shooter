extends SceneTree

const PlayerScript := preload("res://scripts/player.gd")
## headless 자동 테스트: 입력을 눌러 속도가 3.0 / 5.2 m/s에 도달하는지 확인

func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var p: PlayerScript = main.get_node("Player")
	await _frames(2)
	# 과녁이나 상자에 걸리지 않는 자리에서 시작한다
	p.global_position = Vector3(0, 0.05, 2)
	await _frames(30)
	print("actions ok: ", InputMap.has_action("move_forward"), InputMap.has_action("run"))
	print("idle on_floor=", p.is_on_floor(), " y=", snappedf(p.global_position.y, 0.001))

	Input.action_press("move_forward")
	await _frames(90)
	print("WALK fwd   speed=", snappedf(p.get_horizontal_speed(), 0.001))
	Input.action_press("move_right")
	await _frames(60)
	print("WALK diag  speed=", snappedf(p.get_horizontal_speed(), 0.001))
	Input.action_release("move_right")
	Input.action_press("run")
	await _frames(90)
	print("RUN fwd    speed=", snappedf(p.get_horizontal_speed(), 0.001), " running=", p.is_running)
	Input.action_release("run")
	Input.action_release("move_forward")
	await _frames(60)
	print("STOP       speed=", snappedf(p.get_horizontal_speed(), 0.001))
	print("pos=", p.global_position, " aim=", p.aim_point, " yaw=", snappedf(rad_to_deg(p.rotation.y), 0.1))
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	print("cam pitch=", snappedf(rad_to_deg(cam.global_rotation.x), 0.1))
	quit()
