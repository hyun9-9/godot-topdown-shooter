extends "res://tests/move_test.gd"
## charkit 캐릭터(Claude Trooper) 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 다른 비율의 캐릭터를 입혀도 게임 규칙(속도)은 그대로이고, 메시가 뼈를 따라가고, 발이 땅에 닿고
## 미끄러지지 않고, 소총이 총알이 나가는 자리에 있고, 두 손이 소총에 붙어 있는지 확인한다.
## 기존 캐릭터와 공용 모션을 건드리지 않았는지도 본다.

## 실행 인수 맨 뒤에 -- --light 를 붙이면 경량형으로 같은 동작과 등판 이음새를 검사한다.
const ORIGINAL := "res://scenes/claude_trooper.tscn"
const LIGHT := "res://scenes/claude_trooper_light.tscn"

var body: MeshInstance3D
var vertices: PackedVector3Array
var bone_ids: PackedInt32Array
var bone_weights: PackedFloat32Array
## 모디파이어가 끝난 순간의 손 위치 (화면에 그려지는 자세). 그린 뒤에는 뼈가 모션 자세로 되돌아가서 그때 읽어 둔다
var left_hand := Vector3.ZERO
var right_hand := Vector3.ZERO


## 꼭짓점 하나가 지금 자세에서 있는 곳 (그래픽 카드가 하는 스킨 계산을 그대로 따라 한다)
func _skinned(index: int) -> Vector3:
	var result := Vector3.ZERO
	for k in 4:
		var weight := bone_weights[index * 4 + k]
		if weight > 0.0:
			var bind := bone_ids[index * 4 + k]
			var bone := sk.find_bone(body.skin.get_bind_name(bind))
			result += weight * (sk.get_bone_global_pose(bone) * body.skin.get_bind_pose(bind) * vertices[index])
	return sk.global_transform * result


func _extreme(highest: bool) -> int:
	var selected := 0
	var best := _skinned(0).y
	for i in vertices.size():
		var y := _skinned(i).y
		if (y > best) == highest and y != best:
			selected = i
			best = y
	return selected


## 땅을 딛고 있는 발이 지면 위에서 움직이는 평균 속도 (m/s). move_test.gd의 _measure_slide와 같은 방법이되,
## "딛고 있다"고 보는 높이(기본 3cm)를 다리 길이에 비례해 줄인다. 다리가 짧으면 발을 드는 높이도 낮아서,
## 같은 3cm를 쓰면 발을 떼고 딛는 순간까지 "딛고 있다"로 세어 버린다.
func _measure_planted(frames: int, band: float) -> float:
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
			if a.y < lowest + band and b.y < lowest + band and b.y < other.y:
				total += Vector2(b.x - a.x, b.z - a.z).length() / DT
				n += 1
	return total / maxi(n, 1)


func _record_hands() -> void:
	left_hand = _bone_world("LeftHand")
	right_hand = _bone_world("RightHand")


## UV 경계에서 나뉜 점은 위치와 뼈 가중치가 모두 같아야 움직일 때도 같은 점이다.
## 배낭을 뺀 몸의 모든 모서리에 면이 둘씩 붙어 있는지 본다.
func _check_closed_body(indices: PackedInt32Array) -> void:
	var points := {}
	var ids := PackedInt32Array()
	for i in vertices.size():
		var key := [vertices[i], bone_ids.slice(i * 4, i * 4 + 4), bone_weights.slice(i * 4, i * 4 + 4)]
		if not points.has(key):
			points[key] = points.size()
		ids.append(points[key])
	var edges := {}
	for i in range(0, indices.size(), 3):
		for j in 3:
			var a := ids[indices[i + j]]
			var b := ids[indices[i + (j + 1) % 3]]
			var edge := Vector2i(mini(a, b), maxi(a, b))
			edges[edge] = edges.get(edge, 0) + 1
	var unmatched := edges.size() - edges.values().count(2)
	_check("sealed body without backpack", unmatched == 0 and not edges.is_empty(),
		"%d unmatched edges of %d" % [unmatched, edges.size()])


func _run() -> void:
	# 0) 선택 화면에 등록돼 있다
	var scene_path := LIGHT if OS.get_cmdline_user_args().has("--light") else ORIGINAL
	var select: Node = load("res://scenes/character_select.tscn").instantiate()
	var names: PackedStringArray = select.character_names
	var listed := -1
	for i in select.game_scenes.size():
		if select.game_scenes[i].resource_path == scene_path:
			listed = i
	_check("listed on the select screen", listed >= 0 and names.size() == select.game_scenes.size(),
		"entry %d of %d: %s" % [listed + 1, names.size(), names[listed] if listed >= 0 else "-"])
	select.free()

	var main: Node = load(scene_path).instantiate()
	await process_frame
	root.add_child(main)
	p = main.get_node("Player")
	p.crouch_toggle = false  # 기존 검사는 누르고 있는 동안만 앉는 방식으로 돌린다 (전환식은 move_test에서 따로 검사)
	ch = p.get_node("Character")
	ch.lower_delay = 1e6  # 기존 검사는 총을 겨눈 자세로 돌린다 (내리는 자세는 carry_test에서 따로 검사)
	w = p.get_node("Weapon")
	cam = main.get_node("CameraRig/Camera3D")
	sk = ch.get_node("Model/Skeleton3D")
	await _steps(30)

	# 1) 외형이 바뀌었고 기존 외형은 숨겨졌다
	body = sk.get_node_or_null("CharkitBody")
	var others_hidden := true
	for child in sk.get_children():
		if child is MeshInstance3D and child != body and child.visible:
			others_hidden = false
	_check("body swapped", body != null and body.skin != null and body.get_node(body.skeleton) == sk and others_hidden,
		"%d triangles, %d skin bones" % [body.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3, body.skin.get_bind_count()])
	var arrays := body.mesh.surface_get_arrays(0)
	vertices = arrays[Mesh.ARRAY_VERTEX]
	bone_ids = arrays[Mesh.ARRAY_BONES]
	bone_weights = arrays[Mesh.ARRAY_WEIGHTS]
	if scene_path == LIGHT:
		_check_closed_body(arrays[Mesh.ARRAY_INDEX])

	# 2) 공용 모션 묶음은 그대로다 (복사본만 고쳤다)
	var shared: AnimationLibrary = load("res://assets/anim/rifle_locomotion.res")
	var shared_scale := Vector3.ZERO
	var own_scale := Vector3.ZERO
	var own: Animation = ch.get_node("AnimationPlayer").get_animation("idle_aiming")
	for pair in [[shared.get_animation("idle_aiming"), true], [own, false]]:
		var animation: Animation = pair[0]
		for track in animation.get_track_count():
			if animation.track_get_type(track) == Animation.TYPE_SCALE_3D and str(animation.track_get_path(track)).ends_with("mixamorig_LeftUpLeg"):
				if pair[1]:
					shared_scale = animation.track_get_key_value(track, 0)
				else:
					own_scale = animation.track_get_key_value(track, 0)
	var rig: Dictionary = body.mesh.get_meta("charkit_rig")
	_check("shared motions untouched", is_equal_approx(shared_scale.x, 0.70) and is_equal_approx(own_scale.x, rig["bone_scale"]["LeftUpLeg"]),
		"shared leg scale %.2f, this character %.3f" % [shared_scale.x, own_scale.x])

	# 3) 서 있을 때: 발이 땅에 닿고 키가 설계대로다
	await _reset()
	var top := _extreme(true)
	var bottom := _extreme(false)
	var height := _skinned(top).y - _skinned(bottom).y
	var gap := _skinned(bottom).y - p.global_position.y
	var designed: float = body.mesh.get_meta("charkit_height")
	_check("stands on the ground", absf(gap) < 0.05 and absf(height - designed) < 0.12,
		"lowest point %.3fm above the ground, height %.2fm (designed %.2fm)" % [gap, height, designed])

	# 4) 소총이 총알이 나가는 자리에 있고, 두 손이 소총에 붙어 있다
	var hands: Node = sk.get_node("CharkitRifleHands")
	hands.modification_processed.connect(_record_hands)
	await _steps(20)
	var rifle: Node3D = ch.rifle
	var level := rifle.position   # 소총 원점 (캐릭터 기준)
	# 조준이 아래를 향하면 소총 중심이 손(회전 중심)보다 내려가므로, 손잡이(오른손 자리)로 높이를 본다
	var grip_height := (ch.global_transform.affine_inverse() * right_hand).y + 0.03
	_check("rifle on the firing line", absf(level.x - w.position.x) < 0.02 and absf(grip_height - w.position.y) < 0.03,
		"rifle x %.3f (weapon %.3f), grip height %.3f (weapon %.3f)" % [level.x, w.position.x, grip_height, w.position.y])
	var grip: Vector3 = hands.left_grip
	var left_gap := (rifle.global_transform * grip).distance_to(left_hand)
	var right_local := rifle.global_transform.affine_inverse() * right_hand
	_check("hands on the rifle", left_gap < 0.02 and right_local.distance_to(-ch.rifle_offset) < 0.02,
		"left hand %.3fm from its grip, right hand at %s (grip %s)" % [left_gap, right_local.snapped(Vector3.ONE * 0.001), -ch.rifle_offset])

	# 5) 게임 규칙은 그대로: 상태별 속도가 같고, 발이 미끄러지지 않는다.
	# 다리가 짧은 만큼 같은 모션을 더 빨리 돌리므로(기존의 0.70 ÷ 보폭 배율 배), 모션에 원래 들어 있는
	# 발 움직임도 그만큼 빨라진다. 그래서 기준(move_test.gd의 0.3 / 0.6 / 0.8 m/s)과 딛는 높이를 같은 비율로 맞춘다.
	var faster: float = 0.70 / rig["stride_scale"]
	var band := 0.03 / faster
	var cases := [
		["walk", 3.0, "WALK", [], false, "move_back", 0.3],
		["run", 5.2, "RUN", ["run"], false, "move_back", 0.6],
		["sprint", 7.0, "SPRINT", [], true, "move_forward", 0.8],
		["crouch walk", 2.0, "CROUCH WALK", ["crouch"], false, "move_back", 0.3],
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
		# 걸음 주기의 정수 배만큼만 잰다. 어중간하게 끊으면 재기 시작한 순간의 발 위치에 따라 값이 흔들린다
		var window := int(round(maxf(floorf(2.0 * ch.cadence), 1.0) * 60.0 / maxf(ch.cadence, 0.1)))
		var slide: float = await _measure_planted(window, band)
		var limit: float = c[6] * faster
		_check(c[0], absf(speed - c[1]) < 0.05 and state == c[2] and slide < limit,
			"speed %.2f m/s, state %s, planted foot %.2f m/s (limit %.2f), time scale x%.2f" % [speed, state, slide, limit, ch.time_scale])

	# 6) 메시가 뼈를 따라간다: 걷는 동안 머리 꼭대기는 머리 뼈에, 발바닥은 발 뼈에 붙어 움직인다
	await _reset()
	top = _extreme(true)
	bottom = _extreme(false)
	var foot_bone := body.skin.get_bind_name(bone_ids[bottom * 4]).trim_prefix("mixamorig_")
	Input.action_press("move_back")
	await _steps(40)
	var head_lo := 99.0
	var head_hi := -99.0
	var foot_lo := 99.0
	var foot_hi := -99.0
	var swing_lo := 99.0
	var swing_hi := -99.0
	for i in 90:
		await _step()
		var head_gap := _skinned(top).distance_to(_bone_world("Head"))
		head_lo = minf(head_lo, head_gap)
		head_hi = maxf(head_hi, head_gap)
		var sole := _skinned(bottom)
		var foot_gap := sole.distance_to(_bone_world(foot_bone))
		foot_lo = minf(foot_lo, foot_gap)
		foot_hi = maxf(foot_hi, foot_gap)
		var local: Vector3 = p.global_transform.affine_inverse() * sole
		swing_lo = minf(swing_lo, local.z)
		swing_hi = maxf(swing_hi, local.z)
	Input.action_release("move_back")
	_check("mesh follows bones", head_hi - head_lo < 0.01 and foot_hi - foot_lo < 0.01 and swing_hi - swing_lo > 0.25,
		"head drift %.3fm, sole drift %.3fm from the %s bone, foot swings %.2fm with the stride" % [head_hi - head_lo, foot_hi - foot_lo, foot_bone, swing_hi - swing_lo])

	# 7) 앉으면 외형이 낮아지고, 소총도 앉은 조준 높이로 내려간다
	await _reset()
	var stand_top := _skinned(top).y
	Input.action_press("crouch")
	await _steps(60)
	var crouch_top := _skinned(top).y
	grip_height = (ch.global_transform.affine_inverse() * right_hand).y + 0.03
	_check("crouch lowers the model", stand_top - crouch_top > 0.2 and absf(grip_height - w.position.y) < 0.04,
		"top %.2fm -> %.2fm, grip height %.3f (weapon %.3f)" % [stand_top, crouch_top, grip_height, w.position.y])
	Input.action_release("crouch")

	# 8) 재장전 중에는 손을 놓아준다 (모션대로 움직인다)
	await _reset()
	w.ammo = 3
	Input.action_press("reload")
	await _steps(3)
	Input.action_release("reload")
	await _steps(30)
	var released := (rifle.global_transform * grip).distance_to(left_hand)
	_check("reload frees the hands", ch.is_action_playing("Reload") and released > 0.05, "left hand %.2fm from its grip during reload" % released)

	# 9) 배낭을 떼었다 붙일 수 있다 (B 키와 같은 동작)
	var look: Node = p.get_node("CharkitAppearance")
	var pack: int = (body.mesh as ArrayMesh).surface_find_by_name("backpack")
	look.set_part_visible("backpack", false)
	var off: bool = body.get_surface_override_material(pack) != null and not look.is_part_visible("backpack")
	look.set_part_visible("backpack", true)
	_check("backpack detaches", pack > 0 and off and body.get_surface_override_material(pack) == null and look.is_part_visible("backpack"),
		"surface %d of %d" % [pack, body.mesh.get_surface_count()])

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
