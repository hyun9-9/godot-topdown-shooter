extends SceneTree
## 이동 상태 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 걷기/달리기/전술 질주/앉아 걷기의 속도와 발 미끄러짐, 슬라이드, 스태미나, 앉았을 때 사격을 확인한다.

const PlayerScript := preload("res://scripts/player.gd")
const CharacterScript := preload("res://scripts/character_anim.gd")
const WeaponScript := preload("res://scripts/weapon.gd")

const DT := 1.0 / 60.0
const AIM := Vector3(0, 0, -4)

var fails := 0
var p: PlayerScript
var ch: CharacterScript
var w: WeaponScript
var cam: Camera3D
var sk: Skeleton3D


func _initialize() -> void:
	_run.call_deferred()


func _step(aim: Vector3 = AIM) -> void:
	var pos := cam.unproject_position(p.global_position + aim + Vector3(0, p.current_aim_height, 0))
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	root.warp_mouse(pos)
	Input.parse_input_event(ev)
	await physics_frame
	await process_frame


func _steps(n: int, aim: Vector3 = AIM) -> void:
	for i in n:
		await _step(aim)


func _check(name: String, ok: bool, detail: String = "") -> void:
	if not ok:
		fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])


func _bone_world(bone: String) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_" + bone)).origin


func _reset() -> void:
	# 정해 둔 이동 경로에 순찰 중인 캐릭터가 끼어들지 않도록 F3 연습 상태로 측정한다.
	var squad := p.get_node_or_null("../Salvage")
	if squad:
		squad.set_practice(true)
	for a in ["move_forward", "move_back", "move_left", "move_right", "run", "crouch", "slide", "fire"]:
		Input.action_release(a)
	p.global_position = Vector3(0, 0.05, 2)
	p.velocity = Vector3.ZERO
	p.stamina = 1.0
	await _steps(40)


## W를 짧게 두 번 눌러 달리기를 건다 (두 번째는 누른 채로 둔다)
func _double_tap_forward() -> void:
	Input.action_press("move_forward")
	await _steps(2)
	Input.action_release("move_forward")
	await _steps(2)
	Input.action_press("move_forward")


## W 두 번으로 달리기를 걸고 Shift를 눌러 전술 질주로 올린다
func _double_tap_run() -> void:
	await _double_tap_forward()
	Input.action_press("run")


## 땅을 딛고 있는 발이 지면 위에서 움직이는 평균 속도 (m/s).
## 발끝이 가장 낮았던 높이에서 3cm 안에 있고 반대쪽 발보다 낮을 때만 "딛고 있다"고 본다.
func _measure_slide(frames: int) -> float:
	var samples := []
	for i in frames:
		await _step()
		samples.append([_bone_world("LeftToeBase"), _bone_world("RightToeBase")])
	var total := 0.0
	var n := 0
	for foot in 2:
		var lowest := 99.0
		for sample in samples:
			lowest = minf(lowest, sample[foot].y)
		for i in range(1, samples.size()):
			var a: Vector3 = samples[i - 1][foot]
			var b: Vector3 = samples[i][foot]
			var other: Vector3 = samples[i][1 - foot]
			if a.y < lowest + 0.03 and b.y < lowest + 0.03 and b.y < other.y:
				total += Vector2(b.x - a.x, b.z - a.z).length() / DT
				n += 1
	return total / maxi(n, 1)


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
	_check("input actions", InputMap.has_action("crouch") and InputMap.has_action("slide") and InputMap.has_action("zoom_in") and InputMap.has_action("zoom_out"))

	# 1) 상태별 속도, 블렌드 행, 발 미끄러짐 (앞을 조준한 채 뒤로 이동. 질주만 앞으로)
	var cases := [
		["walk", 3.0, "WALK", [], false, "move_back"],
		["run", 5.2, "RUN", ["run"], false, "move_back"],
		["sprint", 7.0, "SPRINT", [], true, "move_forward"],
		["crouch walk", 2.0, "CROUCH WALK", ["crouch"], false, "move_back"],
	]
	for c in cases:
		await _reset()
		for a in c[3]:
			Input.action_press(a)
		if c[4]:
			await _double_tap_run()
		Input.action_press(c[5])
		await _steps(70)
		var speed := p.get_horizontal_speed()
		var state := p.get_state_name()
		var slide: float = await _measure_slide(120)
		# 빠른 모션일수록 모션 자체에 들어 있는 발 움직임이 커서 기준을 넉넉하게 둔다
		var limit := 0.3
		if c[1] > 6.0:
			limit = 0.8
		elif c[1] > 4.0:
			limit = 0.6
		_check(c[0], absf(speed - c[1]) < 0.05 and state == c[2] and slide < limit,
			"speed %.2f m/s, state %s, planted foot %.2f m/s, cadence %.1f cycles/s, blend y %.2f, posture %.0f%%" % [
				speed, state, slide, ch.cadence, ch.blend_speed, p.posture * 100.0])

	# 2) 전술 질주: Shift만 누르면 달리기에 머문다 (W 두 번으로 건 달리기 위에서만 질주가 된다)
	await _reset()
	Input.action_press("run")
	Input.action_press("move_forward")
	await _steps(90)
	_check("single shift stays run", absf(p.get_horizontal_speed() - 5.2) < 0.05 and not p.is_sprinting, "speed %.2f" % p.get_horizontal_speed())

	# 2-2) W 두 번 = 달리기. 다른 이동 키로 바꿔 눌러도 이어지고, 모두 놓으면 풀린다
	await _reset()
	await _double_tap_forward()
	await _steps(70)
	var tap_speed := p.get_horizontal_speed()
	var tap_state := p.get_state_name()
	Input.action_press("move_right")
	Input.action_release("move_forward")
	await _steps(60)
	var kept_speed := p.get_horizontal_speed()
	Input.action_release("move_right")
	await _steps(30)
	Input.action_press("move_forward")
	await _steps(60)
	_check("double tap W runs", absf(tap_speed - 5.2) < 0.05 and tap_state == "RUN" and absf(kept_speed - 5.2) < 0.05 and absf(p.get_horizontal_speed() - 3.0) < 0.05,
		"%.2f m/s (%s), %.2f after switching to D, %.2f after stopping and pressing W once" % [tap_speed, tap_state, kept_speed, p.get_horizontal_speed()])

	# 2-3) 거기에 Shift = 전술 질주. Shift를 놓으면 달리기로 돌아온다
	await _reset()
	await _double_tap_forward()
	await _steps(30)
	Input.action_press("run")
	await _steps(70)
	var boosted := p.get_horizontal_speed()
	var boosted_state := p.get_state_name()
	Input.action_release("run")
	await _steps(70)
	_check("shift on top sprints", absf(boosted - 7.0) < 0.05 and boosted_state == "SPRINT" and absf(p.get_horizontal_speed() - 5.2) < 0.05,
		"%.2f m/s (%s) with Shift, %.2f after releasing it" % [boosted, boosted_state, p.get_horizontal_speed()])

	# 3) 스태미나: 질주하면 줄고, 바닥나면 달리기로 떨어지고, 쉬면 다시 찬다
	await _reset()
	p.stamina = 0.1
	await _double_tap_run()
	Input.action_press("move_forward")
	await _steps(15)
	var sprinting_first := p.is_sprinting
	await _steps(90)
	_check("stamina runs out", sprinting_first and not p.is_sprinting and p.stamina < 0.3 and absf(p.get_horizontal_speed() - 5.2) < 0.1,
		"stamina %.0f%%, speed %.2f" % [p.stamina * 100.0, p.get_horizontal_speed()])
	Input.action_release("run")
	Input.action_release("move_forward")
	var before := p.stamina
	await _steps(120)
	_check("stamina recovers", p.stamina > before + 0.2, "%.0f%% -> %.0f%%" % [before * 100.0, p.stamina * 100.0])

	# 4) 슬라이드: 달리는 중 C → 3.9 m/s에서 시작해 줄어들고, 방향은 못 바꾸며, 끝나면 풀린다
	await _reset()
	Input.action_press("run")
	Input.action_press("move_right")
	await _steps(60)
	Input.action_press("slide")
	await _steps(2)
	var start_speed := p.get_horizontal_speed()
	var started := p.is_sliding
	Input.action_release("move_right")
	Input.action_press("move_forward")  # 방향을 바꾸려 해도 그대로 미끄러져야 한다
	await _steps(30)
	var mid_speed := p.get_horizontal_speed()
	var mid_dir := Vector3(p.velocity.x, 0, p.velocity.z).normalized()
	var mid_posture := p.posture
	Input.action_release("slide")
	Input.action_release("move_forward")
	Input.action_release("run")
	await _steps(60)
	_check("slide", started and absf(start_speed - 3.9) < 0.15 and mid_speed < start_speed and mid_speed > 1.5 and mid_dir.x > 0.99 and mid_posture > 0.9 and not p.is_sliding,
		"start %.2f m/s -> %.2f m/s after 0.5s, direction kept %s, posture %.0f%%, ended %s" % [start_speed, mid_speed, mid_dir.x > 0.99, mid_posture * 100.0, not p.is_sliding])

	# 걷는 속도에서는 C를 눌러도 슬라이드가 걸리지 않고, Ctrl은 앉기다
	await _reset()
	Input.action_press("move_right")
	await _steps(40)
	Input.action_press("slide")
	await _steps(10)
	var slid_at_walk := p.is_sliding or p.is_crouching
	Input.action_release("slide")
	Input.action_press("crouch")
	await _steps(30)
	_check("crouch instead of slide when walking", not slid_at_walk and p.is_crouching and not p.is_sliding and absf(p.get_horizontal_speed() - 2.0) < 0.05, "speed %.2f" % p.get_horizontal_speed())

	# 4-2) Ctrl 전환식 앉기: 한 번 누르면 앉고(키를 놓아도 유지), 한 번 더 누르면 일어선다. W 두 번이면 일어나 달린다
	await _reset()
	p.crouch_toggle = true
	Input.action_press("crouch")
	await _steps(3)
	Input.action_release("crouch")
	await _steps(40)
	var stays_down := p.is_crouching and p.posture > 0.99
	Input.action_press("crouch")
	await _steps(3)
	Input.action_release("crouch")
	await _steps(40)
	var back_up := not p.is_crouching and p.posture < 0.01
	Input.action_press("crouch")
	await _steps(3)
	Input.action_release("crouch")
	await _steps(20)
	await _double_tap_forward()
	await _steps(70)
	_check("ctrl toggles crouch", stays_down and back_up and not p.is_crouching and absf(p.get_horizontal_speed() - 5.2) < 0.05,
		"crouched after one tap %s, stood up after the second %s, double tap W from crouch -> %.2f m/s" % [stays_down, back_up, p.get_horizontal_speed()])
	Input.action_release("move_forward")
	await _steps(5)
	p.crouch_toggle = false

	# 5) 앉아서 쏴도 커서 위치의 과녁에 맞는다 (총구와 조준 평면이 같이 내려간다)
	await _reset()
	Input.action_press("crouch")
	var t: Node3D = main.get_node("Targets/Target1")
	var to_target := t.global_position - p.global_position
	await _steps(40, to_target)
	var hands := _bone_world("RightHand").y - p.global_position.y
	var hits_before: int = t.hits
	Input.action_press("fire")
	await _steps(13, to_target)
	Input.action_release("fire")
	await _steps(5, to_target)
	_check("crouched shooting", t.hits - hits_before == 3 and absf(w.global_position.y - p.global_position.y - p.crouch_aim_height) < 0.01,
		"hits %d/3, muzzle height %.2fm, right hand height %.2fm" % [t.hits - hits_before, w.global_position.y - p.global_position.y, hands])
	Input.action_release("crouch")
	await _steps(30)
	_check("stands back up", p.posture < 0.01 and absf(w.global_position.y - p.global_position.y - p.aim_height) < 0.01, "posture %.0f%%" % (p.posture * 100.0))

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
