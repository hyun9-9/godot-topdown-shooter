extends "res://tests/move_test.gd"
## 파츠 착장 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 부위(슬롯)마다 여러 파츠 중 하나를 입는지 확인한다: Blender 착장(trooper 세트 9개)과 자동 생성 옷(basic 세트 4개).
## 남녀 몸에 입혀지는지, 갈아입기, 조끼와 파우치의 관계, 세트, 착장 창, 저장과 복원, 몸의 마스크.

const Assembly := preload("res://scripts/character_assembly.gd")
const SLOTS := ["bottom", "top", "gloves", "shoes", "belt", "vest", "pouches", "back", "head"]
const TROOPER := {"bottom": "cargo_trousers", "top": "uniform_jacket", "gloves": "gloves", "shoes": "boots", "belt": "belt",
	"vest": "carrier_vest", "pouches": "pouches", "back": "pack", "head": "helmet"}


func _masked(texture: Texture2D) -> int:
	if texture == null:
		return 0
	var data := texture.get_image().get_data()
	var count := 0
	for i in range(0, data.size(), 16):
		count += int(data[i] > 127)
	return count


func _open(sex: String) -> Assembly:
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
	return p.get_node("Assembly")


func _close() -> void:
	p.get_parent().queue_free()
	await process_frame
	await process_frame


func _run() -> void:
	Assembly.remember = false
	var items := Assembly.available_items()
	var slots: Array = Assembly.slots().map(func(slot: Dictionary) -> String: return slot["id"])
	var sets := Assembly.available_sets()
	_check("slots and parts", slots.size() == 10 and slots.has("face") and not slots.has("sleeves") and items.size() == 13
		and TROOPER.keys().all(func(slot: String) -> bool: return Assembly.read_item(TROOPER[slot]).get("slot") == slot),
		"%d slots, %d parts" % [slots.size(), items.size()])
	_check("several parts per slot", Assembly.items_for("top").size() == 2 and Assembly.items_for("bottom").size() == 2
		and Assembly.items_for("face").is_empty() and items.all(func(entry: Dictionary) -> bool: return Assembly.thumbnail(entry["item"]) != null),
		"top: %s" % [Assembly.items_for("top").map(func(entry: Dictionary) -> String: return entry["item"])])
	_check("sets", sets.size() == 2 and sets.get("trooper", []).size() == 9 and sets.get("basic", []).size() == 4, str(sets.keys()))

	for sex in ["male", "female"]:
		var assembly: Assembly = await _open(sex)

		# 1) 정의대로 아홉 파츠를 모두 입고 있다
		var triangles := 0
		var skinned := true
		for slot in assembly.worn:
			var part: MeshInstance3D = assembly.worn[slot]["mesh"]
			var arrays := part.mesh.surface_get_arrays(0)
			triangles += arrays[Mesh.ARRAY_INDEX].size() / 3
			skinned = skinned and part.skin != null and part.get_parent() == sk and arrays[Mesh.ARRAY_TEX_UV2].size() == arrays[Mesh.ARRAY_VERTEX].size()
		_check(sex + ": wears the nine trooper parts", assembly.worn.size() == 9 and skinned
			and SLOTS.all(func(slot: String) -> bool: return assembly.worn.has(slot) and assembly.worn[slot]["item"] == TROOPER[slot]),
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
		var back_on := assembly.wear("cargo_trousers")
		await process_frame
		_check(sex + ": putting them back on", back_on and assembly.worn.has("bottom") and sk.has_node("Bottom") and _masked(assembly.body_mask) == full)

		# 3) 같은 부위의 다른 파츠로 갈아입는다: 메시는 하나만 남고 색은 파츠의 기본 색
		var swapped := assembly.wear("basic_shirt")
		await process_frame
		var tops := 0
		for child in sk.get_children():
			tops += int(child.name.begins_with("Top") and not child.is_queued_for_deletion())
		var tint: Color = assembly.worn["top"]["mesh"].material_override.get_shader_parameter(&"tint")
		_check(sex + ": swapping the top", swapped and assembly.worn["top"]["item"] == "basic_shirt" and tops == 1 and assembly.worn.size() == 9
			and tint.is_equal_approx(Color("#6a7355")), "%d top meshes, tint %s" % [tops, tint.to_html(false)])

		# 4) 파우치는 조끼에 단다: 조끼를 벗으면 같이 벗고, 조끼 없이는 입지 못한다
		assembly.take_off("vest")
		await process_frame
		var refused := not assembly.wear("pouches")
		var again := assembly.wear("carrier_vest") and assembly.wear("pouches")
		_check(sex + ": pouches need the vest", refused and again and assembly.worn.has("vest") and assembly.worn.has("pouches"))

		# 5) 세트: 한 번에 갈아입는다. 모두 벗으면 맨몸이고 마스크가 없다. 처음 착장으로 되돌린다
		var basic := assembly.wear_set("basic")
		await process_frame
		var basic_items: Array = assembly.worn.values().map(func(entry: Dictionary) -> String: return entry["item"])
		basic_items.sort()
		assembly.strip()
		await process_frame
		await process_frame
		var meshes := 0
		for child in sk.get_children():
			meshes += int(child is MeshInstance3D and child.visible)
		var bare: bool = assembly.worn.is_empty() and meshes == 1 and assembly.body_mask == null and assembly.body.material_override.get_shader_parameter(&"mask_a") == null
		assembly.reset_outfit()
		await process_frame
		_check(sex + ": sets, strip and reset", basic and basic_items == ["basic_boots", "basic_gloves", "basic_pants", "basic_shirt"] and bare
			and assembly.worn.size() == 9 and assembly.worn["top"]["item"] == "uniform_jacket" and not assembly.wear_set("no_such_set"),
			"basic: %s, bare meshes %d" % [basic_items, meshes])

		# 6) 착장 창: F2로 열리고, 부위를 고르면 그 부위의 카드가 나오고, 카드를 누르면 갈아입는다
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
		panel.select_slot("top")
		await process_frame
		var cards: Array = panel.card_items()
		panel.choose("basic_shirt")
		var chosen: bool = assembly.worn["top"]["item"] == "basic_shirt" and panel.slot_text("top").ends_with("Basic shirt")
		panel.choose("")
		var removed: bool = not assembly.worn.has("top") and panel.slot_text("top").ends_with("-")
		panel.select_slot("pouches")
		assembly.take_off("vest")
		panel.choose("pouches")
		var locked: bool = not assembly.worn.has("pouches")
		_check(sex + ": outfit panel", opened and cards == ["", "basic_shirt", "uniform_jacket"] and chosen and removed and locked, "cards %s" % [cards])

		# 7) 다 입은 채로 움직여도 게임 규칙은 그대로다 (걷는 속도)
		assembly.reset_outfit()
		await _reset()
		Input.action_press("move_back")
		await _steps(60)
		_check(sex + ": walks dressed", absf(p.velocity.length() - 3.0) < 0.2 and assembly.worn.size() == 9, "%.2f m/s" % p.velocity.length())
		Input.action_release("move_back")
		await _close()

	# 8) 고른 착장을 기억한다: 갈아입고 닫았다가 다시 열면 그대로다. 전부 벗은 것도 기억한다. Reset은 처음 착장으로
	var kept := FileAccess.get_file_as_string(Assembly.SAVE_PATH) if FileAccess.file_exists(Assembly.SAVE_PATH) else ""
	Assembly.remember = true
	var first: Assembly = await _open("male")
	first.reset_outfit()
	first.wear("basic_shirt")
	first.take_off("vest")
	first.take_off("head")
	await _close()
	var second: Assembly = await _open("male")
	var restored: bool = second.worn.size() == 6 and second.worn["top"]["item"] == "basic_shirt" and not second.worn.has("vest") \
		and not second.worn.has("pouches") and not second.worn.has("head") and second.worn["bottom"]["item"] == "cargo_trousers"
	var other: Assembly = null
	second.strip()
	await _close()
	var third: Assembly = await _open("male")
	var stayed_bare: bool = third.worn.is_empty()
	third.reset_outfit()
	await _close()
	other = await _open("female")
	other.reset_outfit()
	var separate: bool = other.worn.size() == 9
	await _close()
	Assembly.remember = false
	if kept.is_empty():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Assembly.SAVE_PATH))
	else:
		FileAccess.open(Assembly.SAVE_PATH, FileAccess.WRITE).store_string(kept)
	_check("remembers the chosen outfit", restored and stayed_bare and separate, "restored %s, bare %s" % [restored, stayed_bare])

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
