extends "res://tests/move_test.gd"
## 파츠 착장 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## Blender 착장에서 내보낸 파츠 10개가 남녀 몸에 입혀지는지, 하나씩 입고 벗을 수 있는지, 몸의 마스크가 따라 바뀌는지 확인한다.

const Assembly := preload("res://scripts/character_assembly.gd")
const SLOTS := ["bottom", "top", "sleeves", "gloves", "shoes", "belt", "vest", "pouches", "back", "head"]


func _masked(texture: Texture2D) -> int:
	if texture == null:
		return 0
	var data := texture.get_image().get_data()
	var count := 0
	for i in range(0, data.size(), 16):
		count += int(data[i] > 127)
	return count


func _run() -> void:
	var items := Assembly.available_items()
	var slots := {}
	for entry in items:
		slots[entry["slot"]] = entry["item"]
	_check("ten parts available", SLOTS.all(func(slot: String) -> bool: return slots.has(slot)), "%d items: %s" % [items.size(), slots.values()])

	for sex in ["male", "female"]:
		var main: Node = load("res://scenes/trooper_%s.tscn" % sex).instantiate()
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

		# 1) 정의대로 열 파츠를 모두 입고 있다
		var triangles := 0
		var skinned := true
		for slot in assembly.worn:
			var part: MeshInstance3D = assembly.worn[slot]["mesh"]
			var arrays := part.mesh.surface_get_arrays(0)
			triangles += arrays[Mesh.ARRAY_INDEX].size() / 3
			skinned = skinned and part.skin != null and part.get_parent() == sk and arrays[Mesh.ARRAY_TEX_UV2].size() == arrays[Mesh.ARRAY_VERTEX].size()
		_check(sex + ": wears all ten parts", assembly.worn.size() == 10 and skinned and SLOTS.all(func(slot: String) -> bool: return assembly.worn.has(slot)),
			"%d parts, %d triangles" % [assembly.worn.size(), triangles])
		var full := _masked(assembly.body_mask)
		_check(sex + ": body is masked under the outfit", full > 4000 and assembly.body.material_override.get_shader_parameter(&"mask_a") == assembly.body_mask,
			"%d of %d sampled mask cells" % [full, 512 * 512 / 16])

		# 2) 하나 벗으면 그 메시가 없어지고 그 아래의 살이 다시 보인다. 다시 입으면 돌아온다
		assembly.take_off("bottom")
		await process_frame
		var without := _masked(assembly.body_mask)
		_check(sex + ": taking off the trousers", not assembly.worn.has("bottom") and not sk.has_node("Bottom") and without < full - 1500,
			"mask cells %d -> %d" % [full, without])
		var back_on := assembly.wear(slots["bottom"])
		await process_frame
		_check(sex + ": putting them back on", back_on and assembly.worn.has("bottom") and sk.has_node("Bottom") and _masked(assembly.body_mask) == full)

		# 3) 전부 벗으면 맨몸이고 마스크가 없다. 없는 파츠는 거절한다
		for slot in SLOTS:
			assembly.take_off(slot)
		await process_frame
		var meshes := 0
		for child in sk.get_children():
			meshes += int(child is MeshInstance3D and child.visible)
		_check(sex + ": everything off", assembly.worn.is_empty() and meshes == 1 and assembly.body_mask == null
			and assembly.body.material_override.get_shader_parameter(&"mask_a") == null, "%d visible meshes" % meshes)

		# 4) 착장 창: F2로 열리고 체크 상자가 입은 상태를 따라간다
		var panel: Node = null
		for child in assembly.get_children():
			if child.has_method("is_open"):
				panel = child
		var key := InputEventKey.new()
		key.keycode = KEY_F2
		key.pressed = true
		Input.parse_input_event(key)
		await _steps(3)
		var opened: bool = panel != null and panel.is_open()
		if panel:
			panel._toggle(true, "head")
			await process_frame
		_check(sex + ": outfit panel", opened and assembly.worn.has("head") and assembly.worn.size() == 1)

		# 5) 다 입은 채로 움직여도 게임 규칙은 그대로다 (걷는 속도)
		for slot in SLOTS:
			assembly.wear(slots[slot])
		await _reset()
		Input.action_press("move_back")
		await _steps(60)
		_check(sex + ": walks dressed", absf(p.velocity.length() - 3.0) < 0.2 and assembly.worn.size() == 10, "%.2f m/s" % p.velocity.length())
		Input.action_release("move_back")
		main.queue_free()
		await process_frame

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
