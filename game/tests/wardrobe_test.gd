extends SceneTree
## 실제 시작 장면, 원본 스킨 바인드와 13개 파츠의 호환성을 확인한다.
## godot --headless --path game --fixed-fps 60 --script res://tests/wardrobe_test.gd

const Pose := preload("res://src/character/soldier_pose.gd")
const Model := preload("res://src/character/civilian_model.gd")
const Wardrobe := preload("res://src/character/wardrobe.gd")

var _failed := 0
var _count := 0
var _combinations := 0
var _reference: Skeleton3D
var _bind: Array[Transform3D]


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		quit(1)
		return
	await scene_changed
	var model: Model = current_scene.get_node("Characters/Civilian01/Model")
	var gear := model.wardrobe
	var rig := model.skeleton
	_reference = Model.Rig.instantiate()
	_bind = Pose.global_transforms(_reference)
	_check(rig.get_bone_count() == 65 and gear.items.size() == 13, "expected skeleton and catalog")
	var second := Model.new()
	root.add_child(second)
	var original := second.wardrobe.body.mesh
	var original_mask: Texture2D = second.wardrobe.body.material_override.get_shader_parameter("mask_a")
	_check(gear.body.material_override.get_shader_parameter("mask_a") == original_mask, "shared mask")
	_check(Wardrobe.Fit._shapes.size() == 72, "precomputed body and garment variants")
	for sex in Model.SEXES:
		for build in Model.BUILDS:
			model.set_appearance(sex, build)
			_check(gear.wear_set("basic"), "basic")
			_part(gear.body, Wardrobe.BASE + "body/" + sex + ".res", build)
			_parts(gear, sex, build, 4)
			_check(gear.hair.visible, "hair is visible before helmet")
			_check(gear.wear_set("trooper"), "trooper")
			_parts(gear, sex, build, 9)
			_check(not gear.hair.visible, "helmet hides hair")
			_check(gear.take_off("vest") and not gear.worn.has("pouches"), "pouches require vest")
			_check(not gear.wear("pouches") and gear.parts.pouches.mesh == null, "reject orphan pouches")
			_check(gear.wear("carrier_vest") and gear.wear("pouches"), "attach vest and pouches")
			_check(gear.wear("basic_shirt") and gear.worn.size() == 9, "replace jacket independently")
			_check(gear.take_off("head") and gear.hair.visible, "remove helmet")
			_check(not gear.wear("invalid") and not gear.wear_set("invalid"), "reject missing item")
			_mix_items(gear)
			model.animate(Vector3.FORWARD * 1.2, false, 1.0, 0.1)
			model._apply(1.0)
			_check(model.skeleton == rig, "same rig between changes")
			for i in rig.get_bone_count():
				var name := rig.get_bone_name(i).trim_prefix(Pose.PREFIX)
				var scale: float = Pose.BONE_SCALE.get(name, 1.0)
				_check(rig.get_bone_parent(i) == _reference.get_bone_parent(i) and
						rig.get_bone_rest(i).is_equal_approx(_reference.get_bone_rest(i)), "rest " + name)
				_check(rig.get_bone_pose_scale(i).is_equal_approx(Vector3.ONE * scale), "scale " + name)
				if name != "Hips":
					_check(rig.get_bone_pose_position(i).is_equal_approx(rig.get_bone_rest(i).origin), "joint length " + name)
			await process_frame
	_check(_count == 130, "ten appearances times thirteen items")
	_check(_combinations == 40, "ten appearances times four shirt and pants pairs")
	_check(second.wardrobe.worn == Wardrobe.CIVILIAN and second.wardrobe.body.mesh == original and
			original_mask == second.wardrobe.body.material_override.get_shader_parameter("mask_a"), "independent outfit")
	_key(KEY_F4)
	_check(gear.worn.has("vest") and gear.worn.top == "basic_shirt", "armored preset")
	var saved := gear.worn.duplicate()
	_key(KEY_F2)
	_key(KEY_F3)
	_check(gear.worn == saved, "preserve equipment on sex and build change")
	_key(KEY_TAB)
	var panel: Control = current_scene.get_node("Controls/WardrobePanel")
	_check(panel.is_visible_in_tree(), "open panel")
	var vest_button := panel.find_child("vest", true, false) as Button
	var pouch_button := panel.find_child("pouches", true, false) as Button
	vest_button.pressed.emit()
	_check(not gear.worn.has("vest") and not gear.worn.has("pouches") and pouch_button.disabled, "dependent buttons")
	vest_button.pressed.emit()
	_check(not pouch_button.disabled, "restore vest")
	_key(KEY_ESCAPE)
	_check(not panel.visible, "close panel")
	_reference.free()
	print("wardrobe_test: %s (%d item checks, %d outfit pairs, %d failures)" % [
			"PASS" if not _failed else "FAIL", _count, _combinations, _failed])
	quit(0 if not _failed else 1)


func _mix_items(gear: Wardrobe) -> void:
	# 피부를 가리는 마스크가 바지에도 적용되면 UV 경계 아래로 구멍이 난다.
	_check(gear.wear("basic_pants") and gear.wear("basic_shirt") and gear.wear("belt"), "belt over shirt")
	var shirt: ArrayMesh = gear.parts.top.mesh
	_check(is_zero_approx(gear.parts.top.material_override.get_shader_parameter("ease")), "belt stays visible")
	_check(gear.take_off("belt") and gear.parts.top.material_override.get_shader_parameter("ease") > 0.0,
			"restore shirt room after removing belt")
	for bottom in ["basic_pants", "cargo_trousers"]:
		_check(gear.wear(bottom), bottom)
		var pants: ArrayMesh = gear.parts.bottom.mesh
		for top in ["basic_shirt", "uniform_jacket"]:
			_check(gear.wear(top) and gear.parts.bottom.mesh == pants, top + " with " + bottom)
			var material: ShaderMaterial = gear.parts.bottom.material_override
			_check(material.shader == Wardrobe.Garment and not material.shader.code.contains("discard"),
					"trousers cannot discard pixels from a body mask")
			_check(gear.body.material_override.get_shader_parameter("mask_a") != null, "skin mask")
			if top == "basic_shirt" and bottom == "cargo_trousers":
				_check(gear.parts.top.mesh.get_aabb().position.y < pants.get_aabb().end.y - 0.01,
						"shirt hem reaches cargo waistband")
			_combinations += 1
	_check(gear.wear("basic_shirt") and gear.wear("basic_pants") and gear.parts.top.mesh == shirt,
			"restore original shirt after switching back to basic pants")


func _parts(outfit: Wardrobe, sex: String, build: String, count: int) -> void:
	_check(outfit.worn.size() == count, build + " slot count")
	var mask: Texture2D = outfit.body.material_override.get_shader_parameter("mask_a")
	_check(mask != null and mask.get_width() == 512, "body mask")
	for slot in outfit.worn:
		var id: String = outfit.worn[slot]
		_part(outfit.parts[slot], Wardrobe.BASE + "clothing/" + id + "/" + outfit.items[id].mesh[sex], build)
		_count += 1


func _part(part: MeshInstance3D, path: String, build: String) -> void:
	var original := load(path) as ArrayMesh
	var a := original.surface_get_arrays(0)
	var b := part.mesh.surface_get_arrays(0)
	if build == "normal":
		_check(part.mesh == original, path + " original mesh")
	elif part.mesh != original:
		var key := path + ":" + build
		_check(Wardrobe.Fit._shapes.has(key) and Wardrobe.Fit._shapes[key] == Wardrobe.Fit.sculpt(original, build),
				key + " saved shape matches current profile")
	var names: PackedStringArray = original.get_meta("bones")
	_check(part.skin.get_bind_count() == names.size(), path + " bind count")
	for i in names.size():
		var name := Pose.PREFIX + names[i]
		var index := _reference.find_bone(name)
		_check(index >= 0 and part.skin.get_bind_name(i) == name and
				part.skin.get_bind_pose(i).is_equal_approx(_bind[index].affine_inverse()), path + " " + name)
	for key in [Mesh.ARRAY_INDEX, Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		_check(a[key] == b[key], "%s stream %d" % [path, key])


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		root.push_input(event)


func _check(passed: bool, message: String) -> void:
	if not passed:
		_failed += 1
		if _failed <= 12:
			printerr("wardrobe_test: FAIL " + message)
