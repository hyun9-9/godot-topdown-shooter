extends SceneTree

const Asset := preload("res://scripts/workshop_asset.gd")
const Draft := preload("res://scripts/workshop_draft.gd")
const Workshop := preload("res://scenes/character_workshop.tscn")
const Selection := preload("res://scenes/character_select.tscn")
var errors := 0


func _initialize() -> void:
	_run.call_deferred()


func check(caption: String, condition: bool) -> void:
	print("PASS " if condition else "FAIL ", caption)
	if not condition:
		errors += 1


func drawing(width: int, color: Color) -> Image:
	var image := Image.create_empty(128, 160, false, Image.FORMAT_RGBA8)
	image.fill(Color("f6f6f6"))
	image.fill_rect(Rect2i(51, 8, 26, 27), color.lightened(0.3))
	image.fill_rect(Rect2i(64 - width / 2, 35, width, 65), color)
	image.fill_rect(Rect2i(44, 98, 15, 56), color.darkened(0.3))
	image.fill_rect(Rect2i(69, 98, 15, 56), color.darkened(0.3))
	return image


func chest_bounds(bytes: PackedByteArray) -> AABB:
	var packed := Asset.packed_model(bytes)
	var node := packed.instantiate()
	var mesh := node.find_child("Scout_Jacket", true, false) as MeshInstance3D
	var box := mesh.mesh.get_aabb()
	node.free()
	return box


func _run() -> void:
	var operator := Asset.packed_model(Asset.read_glb("res://assets/character/hunyuan_operator/operator.glb"))
	check("delivered operator imports with the gameplay skeleton", operator != null and Asset.compatible(operator))
	if operator:
		var specimen := operator.instantiate()
		var body := specimen.find_child("GeneratedBody", true, false) as MeshInstance3D
		check("operator helmet and backpack are separate meshes", specimen.find_child("Scout_Helmet", true, false) is MeshInstance3D and specimen.find_child("Scout_Pack", true, false) is MeshInstance3D)
		var painted := false
		if body and body.mesh:
			var material := body.mesh.surface_get_material(0) as BaseMaterial3D
			painted = material != null and material.albedo_texture != null and (body.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV) != 0
		check("operator draws the baked drawing texture", painted)
		var triangles := 0
		for part: MeshInstance3D in specimen.find_children("*", "MeshInstance3D", true, false):
			for surface in part.mesh.get_surface_count():
				triangles += (part.mesh as ArrayMesh).surface_get_array_index_len(surface) / 3
		check("assembled operator stays within 10000 triangles", triangles > 0 and triangles <= 10000)
		specimen.free()
	var blank := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	check("blank front rejected", Draft.generate(blank).has("error"))
	var slim := drawing(28, Color("478bc0"))
	var wide := drawing(62, Color("aa7855"))
	var first := Draft.generate(slim)
	var second := Draft.generate(wide)
	var side := Draft.generate(wide, slim)
	if not first.has("bytes") or not second.has("bytes") or not side.has("bytes"):
		print("Generation failed: ", first.get("error"), second.get("error"), side.get("error"))
		quit(1)
		return
	var a := chest_bounds(first.bytes)
	var b := chest_bounds(second.bytes)
	var c := chest_bounds(side.bytes)
	check("front silhouette changes actual chest width", b.size.x > a.size.x + 0.005)
	check("side silhouette changes actual chest depth", absf(c.size.z - b.size.z) > 0.005)
	check("blank side rejected", Draft.generate(wide, blank).has("error"))
	var ui := Workshop.instantiate()
	root.add_child(ui)
	current_scene = ui
	await process_frame
	ui.hunyuan_requested.emit()
	check("Hunyuan requires a front drawing", ui.engine.pid <= 0 and "front drawing" in ui._status)
	# The first 2mv export contained positions but no normals or material.
	var raw_shape := Asset.read_glb("res://tools/bodykit/src/male/shape.glb")
	ui.engine.finished.emit(raw_shape, "Shape ready.")
	var raw_part := ui.preview.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	check("raw 2mv shape receives shaded preview normals", (raw_part.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_NORMAL) != 0 and raw_part.material_override is StandardMaterial3D and raw_part.material_override.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL)
	var static_bytes := Asset.read_glb("res://assets/character/tactical_modules.glb")
	ui.engine.finished.emit(static_bytes, "Test shape ready.")
	check("raw shape enables rigging and export", not ui.playable and ui.rig_button.visible and ui.export_button.visible)
	var export_path := "user://workshop-test-%d.glb" % Time.get_ticks_usec()
	ui._export_glb(export_path)
	check("export preserves complete source GLB", FileAccess.get_file_as_bytes(export_path) == static_bytes)
	DirAccess.remove_absolute(export_path)
	ui.engine.finished.emit(PackedByteArray(), "Engine unavailable")
	check("failed generation preserves the previous shape", ui.body_bytes == static_bytes and ui._status == "Engine unavailable")
	ui.picking = "body"
	ui._picked("res://assets/character/tactical_modules.glb")
	check("unrigged GLB previews without enabling deployment", not ui.playable and ui.save_button.disabled)
	ui._picked("res://assets/character/codex_scout/scout.glb")
	check("existing compatible GLB reopens", ui.playable and not ui.save_button.disabled)
	ui.front = wide
	ui.side = slim
	ui.generate_requested.emit()
	check("generated body accepted by gameplay rig", ui.playable and not ui.body_bytes.is_empty())
	ui.gear_requested.emit(1, 2)
	var rig: Skeleton3D = ui.preview.get_node("Player/Character/Model/Skeleton3D")
	check("field helmet replaces original", rig.get_node("Helmet").visible and not rig.get_node("Scout_Helmet").visible)
	check("both backpacks removed independently", not rig.get_node("Backpack").visible and not rig.get_node("Scout_Pack").visible)
	ui.gear_requested.emit(2, 0)
	rig = ui.preview.get_node("Player/Character/Model/Skeleton3D")
	check("original backpack can be restored alone", rig.get_node("Scout_Pack").visible and not rig.get_node("Helmet").visible and not rig.get_node("Scout_Helmet").visible)
	ui.gear_requested.emit(1, 2)
	# A unique test slot is removed on normal completion.
	var label := "Workshop test " + str(Time.get_ticks_usec())
	ui.name_field.text = label
	ui.save_button.pressed.emit()
	await scene_changed
	var menu := current_scene
	var found := -1
	for i in menu.slots.size():
		if menu.slots[i].name == label:
			found = i
	check("saved slot in start menu", found >= 0)
	if found < 0:
		quit(1)
		return
	var path: String = menu.slots[found].path
	menu._choose_slot(found)
	check("persisted body reloads from disk", menu.custom_body != null and FileAccess.file_exists(path + "/body.glb"))
	menu.get_node("%Deploy").pressed.emit()
	await scene_changed
	var player := current_scene.get_node("Player") as CharacterBody3D
	var skeleton := player.get_node("Character/Model/Skeleton3D")
	check("deployed appearance matches preview", skeleton.get_node("Helmet").visible and not skeleton.get_node("Scout_Pack").visible)
	player.global_position = Vector3(-2.5, 0.05, 2.25)
	for i in 15:
		await physics_frame
	Input.action_press("move_back")
	for i in 26:
		await physics_frame
	check("saved character walks", player.velocity.z > 2.5)
	Input.action_press("vault")
	for i in 3:
		await physics_frame
	Input.action_release("vault")
	check("vault animation active", player.get_node("Character").is_action_playing("Vault"))
	for i in 70:
		await physics_frame
	Input.action_release("move_back")
	check("saved character lands beyond wall", player.global_position.z > 5.0)
	for file in ["slot.json", "body.glb"]:
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
	print("Workshop errors: ", errors)
	quit(1 if errors else 0)
