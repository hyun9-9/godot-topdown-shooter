extends SceneTree
## 상·하체 분리 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 뒤로 걸으며 앞을 조준할 때 발이 미끄러지지 않는지, 상체가 조준 자세로 고정되는지,
## 사격 반동이 들어갔다가 돌아오는지 확인한다.

const PlayerScript := preload("res://scripts/player.gd")
const CharacterScript := preload("res://scripts/character_anim.gd")

const DT := 1.0 / 60.0

var fails := 0
var p: PlayerScript
var ch: CharacterScript
var cam: Camera3D
var sk: Skeleton3D
## 모디파이어 적용 직후의 가슴 각도. 모디파이어 결과는 화면에 그린 뒤 되돌려지므로 그 순간에 읽어 둔다.
var mod_pitch := 0.0


func _initialize() -> void:
	_run.call_deferred()


func _aim(offset: Vector3) -> void:
	var pos := cam.unproject_position(p.global_position + offset + Vector3(0, p.aim_height, 0))
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	root.warp_mouse(pos)
	Input.parse_input_event(ev)


func _step(aim: Vector3) -> void:
	_aim(aim)
	await physics_frame
	await process_frame


func _check(name: String, ok: bool, detail: String = "") -> void:
	if not ok:
		fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])


func _bone_world(bone: String) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_" + bone)).origin


## 걷는 동안 땅을 딛고 있는 발이 지면 위에서 움직이는 평균 속도(m/s)와,
## 골반 기준 오른손 평균 높이(m)를 잰다.
func _walk_and_measure(action: String, frames: int) -> Dictionary:
	p.global_position = Vector3(0, 0.05, 2)
	p.velocity = Vector3.ZERO
	for i in 40:
		await _step(Vector3(0, 0, -4))
	Input.action_press(action)
	for i in 50:
		await _step(Vector3(0, 0, -4))
	var prev := {}
	var slide_sum := 0.0
	var slide_n := 0
	var hand_sum := 0.0
	var foot_lo := Vector3(99, 99, 99)
	var foot_hi := Vector3(-99, -99, -99)
	for i in frames:
		await _step(Vector3(0, 0, -4))
		var feet := {"L": _bone_world("LeftToeBase"), "R": _bone_world("RightToeBase")}
		var planted: String = "L" if feet["L"].y < feet["R"].y else "R"
		# 반대쪽 발보다 충분히 낮을 때만 "딛고 있는 발"로 본다 (발이 교차하는 순간은 제외)
		if absf(feet["L"].y - feet["R"].y) > 0.03 and prev.has(planted):
			var d: Vector3 = feet[planted] - prev[planted]
			slide_sum += Vector2(d.x, d.z).length() / DT
			slide_n += 1
		prev = feet
		# 골반 기준 오른손 높이: 골반의 위아래 움직임을 빼고 상체 자세만 본다
		var hand_y: float = _bone_world("RightHand").y - _bone_world("Hips").y
		hand_sum += hand_y
		var local_foot: Vector3 = p.global_transform.affine_inverse() * feet["L"]
		foot_lo = foot_lo.min(local_foot)
		foot_hi = foot_hi.max(local_foot)
	Input.action_release(action)
	var swing := foot_hi - foot_lo
	return {"slide": slide_sum / maxi(slide_n, 1), "hand_avg": hand_sum / frames, "swing": Vector2(swing.x, swing.z).length(), "speed": p.get_horizontal_speed()}


## 가슴이 뒤로 젖혀진 각도(도). 몸 기준으로 Spine2 → Head 방향이 수직에서 뒤로 기운 정도.
func _chest_pitch() -> float:
	var v: Vector3 = p.global_transform.basis.inverse() * (_bone_world("Head") - _bone_world("Spine2"))
	return rad_to_deg(atan2(v.z, v.y))


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.get_node("Salvage").set_practice(true)
	p = main.get_node("Player")
	ch = p.get_node("Character")
	ch.lower_delay = 1e6  # 기존 검사는 총을 겨눈 자세로 돌린다 (내리는 자세는 carry_test에서 따로 검사)
	cam = main.get_node("CameraRig/Camera3D")
	sk = ch.get_node("Model/Skeleton3D")
	for i in 30:
		await _step(Vector3(0, 0, -4))

	# 1) 발 미끄러짐: 앞을 조준한 채 뒤, 앞, 옆으로 걷기
	for c in [["move_back", "backward"], ["move_forward", "forward"], ["move_right", "strafe right"], ["move_left", "strafe left"]]:
		var m: Dictionary = await _walk_and_measure(c[0], 180)
		_check("no foot slide, " + c[1], m.slide < 0.3 and m.swing > 0.3,
			"planted foot %.2f m/s at body speed %.2f m/s, leg swing %.2fm, cadence %.1f cycles/s" % [m.slide, m.speed, m.swing, ch.cadence])

	# 비교: 재생 배율 보정을 끄면(모션 속도 = 이동 속도라고 가정) 미끄러짐이 커져야 한다
	var saved := ch.standing_rows
	var wrong := ch.standing_rows.duplicate()
	wrong[0] = Vector3(wrong[0].x, 3.0, wrong[0].z)
	ch.standing_rows = wrong
	var off: Dictionary = await _walk_and_measure("move_back", 180)
	ch.standing_rows = saved
	_check("slide appears without time scale", off.slide > 0.8, "planted foot %.2f m/s" % off.slide)

	# 2) 상체 레이어: 기본값(0)에서는 걷기 모션 그대로이고, 1로 올리면 상체만 조준 자세로 바뀐다
	_check("upper body layer default", is_zero_approx(ch.upper_body_blend), "upper_body_blend=%.1f" % ch.upper_body_blend)
	var loose: Dictionary = await _walk_and_measure("move_back", 120)
	ch.upper_body_blend = 1.0
	var forced: Dictionary = await _walk_and_measure("move_back", 120)
	ch.upper_body_blend = 0.0
	_check("upper body layer works", absf(forced.hand_avg - loose.hand_avg) > 0.01 and forced.swing > 0.3,
		"hand height above hips %.3fm -> %.3fm, legs still swing %.2fm" % [loose.hand_avg, forced.hand_avg, forced.swing])

	# 3) 반동: 쏘면 가슴이 뒤로 젖혀지고 소총이 밀렸다가 돌아온다
	for i in 40:
		await _step(Vector3(0, 0, -4))
	var recoil = sk.get_node("RecoilModifier")
	recoil.modification_processed.connect(func() -> void: mod_pitch = _chest_pitch())
	# 같은 프레임에서 (모디파이어 적용 직후 각도 - 되돌려진 뒤의 각도) = 반동으로 젖혀진 각도
	var rifle_rest := -99.0
	for i in 130:  # 정지 모션 한 사이클(2.1초) 동안 소총 막대의 평소 위치
		await _step(Vector3(0, 0, -4))
		rifle_rest = maxf(rifle_rest, ch.rifle.position.z)
	var idle_delta := absf(mod_pitch - _chest_pitch())
	Input.action_press("fire")
	var peak := 0.0
	var pitch_max := -99.0
	var rifle_max := -99.0
	for i in 30:
		await _step(Vector3(0, 0, -4))
		peak = maxf(peak, recoil.amount)
		pitch_max = maxf(pitch_max, mod_pitch - _chest_pitch())
		rifle_max = maxf(rifle_max, ch.rifle.position.z)
	Input.action_release("fire")
	_check("recoil kicks", idle_delta < 0.05 and peak > 0.5 and pitch_max > 1.0 and rifle_max - rifle_rest > 0.01,
		"amount peak %.2f, chest back %.1f deg, rifle back %.3fm" % [peak, pitch_max, rifle_max - rifle_rest])
	for i in 60:
		await _step(Vector3(0, 0, -4))
	var after := absf(mod_pitch - _chest_pitch())
	_check("recoil recovers", recoil.amount < 0.01 and after < 0.05, "amount %.3f, chest %.2f deg from rest" % [recoil.amount, after])

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
