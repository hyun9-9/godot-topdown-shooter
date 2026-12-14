extends "res://tests/move_test.gd"
## 조립식 캐릭터 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 남녀 기본 몸이 뼈대에 붙는지, 땅에 서는지, 뼈를 따라 움직이는지, 마스크가 걸리는지 확인한다.

const Assembly := preload("res://scripts/character_assembly.gd")

var body: MeshInstance3D
var vertices: PackedVector3Array
var bone_ids: PackedInt32Array
var bone_weights: PackedFloat32Array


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
			best = y
			selected = i
	return selected


var left_wrist := Vector3.ZERO
var right_wrist := Vector3.ZERO


## 모디파이어가 끝난 순간의 손목 위치 (그 뒤에는 포즈가 되돌려진다)
func _record_hands() -> void:
	left_wrist = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_LeftHand")).origin
	right_wrist = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_RightHand")).origin


func _run() -> void:
	Assembly.remember = false          # 게임에서 고른 착장이 테스트에 끼어들지 않게
	# 1) 몸 메시: 삼각형 예산 안이고 UV와 뼈 이름을 갖고 있다
	var male: ArrayMesh = load("res://assets/character/body/male.res")
	var female: ArrayMesh = load("res://assets/character/body/female.res")
	for item in [["male", male], ["female", female]]:
		var arrays: Array = item[1].surface_get_arrays(0)
		var triangles: int = arrays[Mesh.ARRAY_INDEX].size() / 3
		_check(item[0] + ": body mesh", triangles <= 6500 and arrays[Mesh.ARRAY_TEX_UV].size() == arrays[Mesh.ARRAY_VERTEX].size()
			and item[1].get_meta("bones").size() == 50 and load("res://assets/character/body/%s_albedo.res" % item[0]) is Texture2D,
			"%d vertices, %d of 6500 triangles" % [arrays[Mesh.ARRAY_VERTEX].size(), triangles])
	_check("presets readable", Assembly.read_preset("res://assets/character/presets/base_male.json").get("body") == "male"
		and Assembly.read_preset("res://assets/character/presets/base_female.json").get("body") == "female"
		and Assembly.read_preset("res://assets/character/presets/missing.json").is_empty())

	for sex in ["male", "female"]:
		var main: Node = load("res://scenes/base_%s.tscn" % sex).instantiate()
		await process_frame
		root.add_child(main)
		p = main.get_node("Player")
		p.crouch_toggle = false
		ch = p.get_node("Character")
		ch.lower_delay = 1e6
		w = p.get_node("Weapon")
		cam = main.get_node("CameraRig/Camera3D")
		sk = ch.get_node("Model/Skeleton3D")
		await _steps(30)
		var assembly: Assembly = p.get_node("Assembly")
		body = assembly.body
		_check(sex + ": body attached", body != null and body.skin != null and body.get_node(body.skeleton) == sk
			and body.mesh == (male if sex == "male" else female))
		var shown := 0
		var total := 0
		for child in sk.get_children():
			if child is MeshInstance3D and child.visible:
				shown += 1
				total += child.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3
		_check(sex + ": only assembled meshes are drawn", shown == 1 and not sk.get_node("Torso").visible and not sk.get_node("Beta_Surface").visible,
			"%d meshes, %d triangles" % [shown, total])
		_check(sex + ": character triangle budget", total <= 12000, "%d of 12000" % total)
		_check(sex + ": rifle kept", ch.rifle.get_node("Visual").mesh != null and ch.rifle.is_visible_in_tree())
		var prop := ch.rifle.get_node("Visual") as MeshInstance3D
		_check(sex + ": shared Slate mesh", prop.mesh == Assembly.SLATE_VISUAL
			and prop.mesh.get_surface_count() == 1 and prop.is_visible_in_tree()
			and prop.mesh.get_faces().size() > 0 and prop.mesh.get_faces().size() <= 4000 * 3)

		# 1-2) 두 손이 총의 잡는 자리에 붙어 있다: 겨눴을 때와 총을 내렸을 때
		var hands: Node = assembly.hands
		_check(sex + ": weapon hands attached", hands != null and hands.get_parent() == sk and ch.rifle_offset.is_equal_approx(-hands.grip("Right").origin),
			"rifle offset %s" % ch.rifle_offset.snapped(Vector3.ONE * 0.001))
		if hands:
			hands.modification_processed.connect(_record_hands)
			await _reset()
			await _steps(20)
			var aimed: float = (ch.rifle.global_transform * hands.grip("Left").origin).distance_to(left_wrist)
			var held: float = (ch.rifle.global_transform * hands.grip("Right").origin).distance_to(right_wrist)
			_check(sex + ": hands on the rifle", aimed < 0.02 and held < 0.02, "left wrist %.3fm, right wrist %.3fm from their grips" % [aimed, held])
			ch.lower_delay = 0.1
			await _steps(90)
			var carried: float = (ch.rifle.global_transform * hands.grip("Left").origin).distance_to(left_wrist)
			_check(sex + ": hands stay on the lowered rifle", ch.lowered > 0.9 and carried < 0.03, "lowered %.2f, left wrist %.3fm from its grip" % [ch.lowered, carried])
			var idle_right: float = (ch.rifle.global_transform * hands.grip("Right").origin).distance_to(right_wrist)
			_check(sex + ": idle costume clearance", not ch.idle_prop_clearance.is_zero_approx()
				and idle_right < 0.03, "right wrist drift %.3fm" % idle_right)
			ch.lower_delay = 1e6
			hands.modification_processed.disconnect(_record_hands)

		# 2) 땅에 서 있고 키가 맞다
		await _reset()
		var arrays := body.mesh.surface_get_arrays(0)
		vertices = arrays[Mesh.ARRAY_VERTEX]
		bone_ids = arrays[Mesh.ARRAY_BONES]
		bone_weights = arrays[Mesh.ARRAY_WEIGHTS]
		var top := _extreme(true)
		var bottom := _extreme(false)
		var lowest := _skinned(bottom).y - p.global_position.y
		var height := _skinned(top).y - _skinned(bottom).y
		_check(sex + ": stands on the ground", absf(lowest) < 0.06 and height > 1.3 and height < 1.7,
			"lowest point %.3fm above the ground, height %.2fm" % [lowest, height])

		# 3) 걷는 동안 머리 꼭대기는 머리 뼈에, 발바닥은 발 뼈에 붙어 움직인다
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
			var foot := _skinned(bottom)
			var foot_gap := foot.distance_to(_bone_world(foot_bone))
			foot_lo = minf(foot_lo, foot_gap)
			foot_hi = maxf(foot_hi, foot_gap)
			var local: Vector3 = p.global_transform.affine_inverse() * foot
			swing_lo = minf(swing_lo, local.z)
			swing_hi = maxf(swing_hi, local.z)
		Input.action_release("move_back")
		_check(sex + ": mesh follows bones", head_hi - head_lo < 0.01 and foot_hi - foot_lo < 0.01 and swing_hi - swing_lo > 0.3,
			"head drift %.3fm, sole drift %.3fm from the %s bone, foot swings %.2fm" % [head_hi - head_lo, foot_hi - foot_lo, foot_bone, swing_hi - swing_lo])

		# 4) 앉으면 같이 낮아진다
		await _reset()
		var stand_top := _skinned(top).y
		Input.action_press("crouch")
		await _steps(40)
		var crouch_top := _skinned(top).y
		Input.action_release("crouch")
		_check(sex + ": crouch lowers the model", stand_top - crouch_top > 0.3, "head %.2fm -> %.2fm" % [stand_top, crouch_top])

		# 5) 마스크: 재질에 걸리고, 걸린 뒤에도 메시는 그대로다 (지우는 것은 셰이더가 픽셀 단위로 한다)
		var material := body.material_override as ShaderMaterial
		var image := Image.load_from_file(ProjectSettings.globalize_path("res://tools/bodykit/out/%s/test_mask_lower.png" % sex))
		var covered := 0
		for y in range(0, image.get_height(), 4):
			for x in range(0, image.get_width(), 4):
				covered += int(image.get_pixel(x, y).r > 0.5)
		var masks: Array[Texture2D] = [ImageTexture.create_from_image(image)]
		Assembly.set_masks(material, masks)
		var set_ok: bool = material.get_shader_parameter(&"mask_a") == masks[0] and material.get_shader_parameter(&"mask_b") == null
		Assembly.set_masks(material, [] as Array[Texture2D])
		_check(sex + ": mask slots", material.shader == Assembly.LAYER_SHADER and set_ok and material.get_shader_parameter(&"mask_a") == null
			and covered > 500, "test mask covers %d of %d sampled cells" % [covered, image.get_height() * image.get_width() / 16])
		main.queue_free()
		await process_frame

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
