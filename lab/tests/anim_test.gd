extends SceneTree
## 애니메이션 테스트 (창 크기가 필요하므로 --headless 없이 실행).
## 몸이 향한 방향 기준으로 이동 방향이 블렌드 스페이스에 맞게 들어가는지,
## 모션이 제자리걸음으로 반복되는지 확인한다.

const PlayerScript := preload("res://scripts/player.gd")
const CharacterScript := preload("res://scripts/character_anim.gd")

var fails := 0
var p: PlayerScript
var ch: CharacterScript
var cam: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _aim(offset: Vector3) -> void:
	# 조준점은 커서 아래에 보이는 표면이므로, 바라볼 방향의 바닥 지점에 커서를 둔다
	var pos := cam.unproject_position(p.global_position + offset)
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	root.warp_mouse(pos)
	Input.parse_input_event(ev)


func _check(name: String, ok: bool, detail: String = "") -> void:
	if not ok:
		fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])


func _angle_diff(a: float, b: float) -> float:
	return absf(wrapf(a - b, -180.0, 180.0))


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.get_node("Salvage").set_practice(true)
	p = main.get_node("Player")
	ch = p.get_node("Character")
	ch.lower_delay = 1e6  # 기존 검사는 총을 겨눈 자세로 돌린다 (내리는 자세는 carry_test에서 따로 검사)
	cam = main.get_node("CameraRig/Camera3D")
	var sk: Skeleton3D = ch.get_node("Model/Skeleton3D")
	var ap: AnimationPlayer = ch.get_node("AnimationPlayer")
	await _frames(30)

	# 이동 모션 34개는 반복, 동작 모션 4개(reload, slide, vault, throw)는 한 번만 재생
	var anims := ap.get_animation_list()
	var looping := 0
	for a in anims:
		if ap.get_animation(a).loop_mode == Animation.LOOP_LINEAR:
			looping += 1
	_check("library", anims.size() == 38 and looping == 34, "%d animations, %d looping" % [anims.size(), looping])

	# 정지 상태
	_check("idle", ch.blend_speed < 0.05 and is_equal_approx(ch.tree.get("parameters/TimeScale/scale"), 1.0),
		"speed=%.2f scale=%.2f" % [ch.blend_speed, ch.tree.get("parameters/TimeScale/scale")])

	# 바라보는 방향 × 이동 키 → 기대하는 블렌드 방향(도)
	var cases := [
		["face up", Vector3(0, 0, -4), ["move_forward"], 0.0],
		["face up", Vector3(0, 0, -4), ["move_right"], 90.0],
		["face up", Vector3(0, 0, -4), ["move_back"], 180.0],
		["face up", Vector3(0, 0, -4), ["move_left"], -90.0],
		["face up", Vector3(0, 0, -4), ["move_forward", "move_right"], 45.0],
		["face right", Vector3(4, 0, 0), ["move_right"], 0.0],
		["face right", Vector3(4, 0, 0), ["move_forward"], -90.0],
		["face right", Vector3(4, 0, 0), ["move_back"], 90.0],
		["face right", Vector3(4, 0, 0), ["move_left"], 180.0],
	]
	for c in cases:
		p.global_position = Vector3(0, 0.05, 0)
		p.velocity = Vector3.ZERO
		for i in 45:
			_aim(c[1])
			await physics_frame
		for a in c[2]:
			Input.action_press(a)
		for i in 60:
			_aim(c[1])
			await physics_frame
		var pos: Vector2 = ch.tree.get("parameters/Standing/blend_position")
		var scale: float = ch.tree.get("parameters/TimeScale/scale")
		_check("%s + %s" % [c[0], "+".join(c[2])],
			_angle_diff(pos.x, c[3]) < 3.0 and absf(pos.y - 3.0) < 0.05 and absf(scale - 3.0 / ch.standing_rows[0].y) < 0.02,
			"direction=%.1f (expect %.0f) speed=%.2f scale=%.2f" % [pos.x, c[3], pos.y, scale])
		for a in c[2]:
			Input.action_release(a)
		await _frames(20)

	# 제자리걸음: 3초 걷는 동안 골반이 몸 중심에서 벗어나지 않아야 하고, 발은 계속 움직여야 한다
	p.global_position = Vector3(0, 0.05, 0)
	Input.action_press("move_back")
	var hips := sk.find_bone("mixamorig_Hips")
	var foot := sk.find_bone("mixamorig_LeftFoot")
	var max_off := 0.0
	var foot_min := 99.0
	var foot_max := -99.0
	for i in 180:
		_aim(Vector3(0, 0, -4))
		await physics_frame
		await process_frame
		var h := sk.get_bone_global_pose(hips).origin
		max_off = maxf(max_off, Vector2(h.x, h.z).length())
		var f := sk.get_bone_global_pose(foot).origin
		foot_min = minf(foot_min, f.z)
		foot_max = maxf(foot_max, f.z)
	Input.action_release("move_back")
	_check("in place", max_off < 0.35, "hips max offset=%.2fm" % max_off)
	_check("legs moving", foot_max - foot_min > 0.3, "foot swing=%.2fm" % (foot_max - foot_min))

	# 달리기: 달리기 행(5.2)으로 올라가고, 재생 배율은 달리기 모션의 원래 속도 기준
	Input.action_press("move_forward")
	Input.action_press("run")
	for i in 90:
		_aim(Vector3(0, 0, -4))
		await physics_frame
	var rp: Vector2 = ch.tree.get("parameters/Standing/blend_position")
	var run_scale: float = ch.tree.get("parameters/TimeScale/scale")
	_check("run row", absf(rp.y - 5.2) < 0.01 and absf(run_scale - 5.2 / ch.standing_rows[1].y) < 0.02,
		"speed=%.2f y=%.2f scale=%.2f" % [ch.blend_speed, rp.y, run_scale])
	Input.action_release("move_forward")
	Input.action_release("run")

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
