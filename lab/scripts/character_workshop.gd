extends "res://scripts/workshop_view.gd"

const Asset := preload("res://scripts/workshop_asset.gd")
const Draft := preload("res://scripts/workshop_draft.gd")
const ScoutMap := preload("res://scenes/codex_scout.tscn")

var front: Image
var side: Image
var front_file := ""
var side_file := ""
var body := Asset.SCOUT
var body_bytes := PackedByteArray()
var playable := true
var helmet := 0
var pack := 0
var preview: Node3D
var picker := FileDialog.new()
var picking := ""
var crop_dialog := ConfirmationDialog.new()
var crop := preload("res://scripts/workshop_crop.gd").new()
var pending_file := ""
var reference := TextureRect.new()
var engine := preload("res://scripts/workshop_hunyuan.gd").new()
var exporter := FileDialog.new()


func _ready() -> void:
	super()
	add_child(engine)
	engine.progress.connect(set_status)
	engine.finished.connect(_hunyuan_finished)
	hunyuan_requested.connect(_hunyuan)
	rig_requested.connect(_rig_body)
	add_child(exporter)
	exporter.access = FileDialog.ACCESS_FILESYSTEM
	exporter.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	exporter.add_filter("*.glb", "GLB model")
	exporter.title = "Export mesh"
	exporter.file_selected.connect(_export_glb)
	export_requested.connect(func():
		exporter.current_file = "character.glb"
		exporter.popup_centered_ratio(0.7))
	preview_frame.add_child(reference)
	reference.position = Vector2(14, 14)
	reference.size = Vector2(110, 122)
	reference.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	reference.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	reference.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(picker)
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.file_selected.connect(_picked)
	add_child(crop_dialog)
	crop_dialog.ok_button_text = "Use image region"
	crop_dialog.add_child(crop)
	crop.mouse_default_cursor_shape = Control.CURSOR_CROSS
	crop.custom_minimum_size = Vector2(480, 280)
	crop_dialog.confirmed.connect(_accept_crop)
	file_requested.connect(_pick)
	generate_requested.connect(_generate)
	gear_requested.connect(_equip)
	save_requested.connect(_save)
	back_requested.connect(_back)
	name_field.placeholder_text = "Character name"
	_show_body()


func _pick(kind: String) -> void:
	if kind == "clear_side":
		side = null
		side_file = ""
		set_inputs(front_file, side_file)
		return
	picking = kind
	picker.clear_filters()
	if kind == "body":
		picker.title = "Open a self-contained GLB"
		picker.add_filter("*.glb", "GLB model")
		picker.add_filter("*", "All files")
	else:
		picker.title = "Open %s drawing" % kind
		picker.add_filter("*.png,*.jpg,*.jpeg,*.webp", "Character drawing")
	picker.popup_centered_ratio(0.74)


func _picked(path: String) -> void:
	if picking == "body":
		var bytes := Asset.read_glb(path)
		var model := Asset.packed_model(bytes)
		if not model:
			set_status("Could not read an embedded GLB (maximum 64 MB).")
			return
		_stop_generation()
		body_bytes = bytes
		body = model
		playable = Asset.compatible(body)
		helmet = 0
		pack = 0
		set_gear(helmet, pack)
		_show_body()
		set_status("Rig compatible. Choose gear and save." if playable else "Static preview. An upright tactical T-pose can be prepared for gameplay.")
		return
	var drawing := Image.load_from_file(path)
	if not drawing or drawing.is_empty():
		set_status("The image could not be opened.")
		return
	pending_file = path.get_file()
	crop.display(drawing)
	crop_dialog.title = "Drag around the %s figure, or use the whole image" % picking
	crop_dialog.popup_centered_ratio(0.74)


func _accept_crop() -> void:
	var drawing := crop.source.get_region(crop.selected_region())
	if picking == "front":
		_stop_generation()
		front = drawing
		front_file = pending_file
		reference.texture = ImageTexture.create_from_image(drawing)
	else:
		side = drawing
		side_file = pending_file
	set_inputs(front_file, side_file)
	set_status("Drawing loaded. Generate a new mesh with Hunyuan3D or fit the Scout template.")


func _generate() -> void:
	if not front:
		set_status("Choose a cropped front image first.")
		return
	_stop_generation()
	var result := Draft.generate(front, side)
	if result.has("error"):
		set_status(result.error)
		return
	var model := Asset.packed_model(result.bytes)
	if not model or not Asset.compatible(model):
		set_status("Draft could not be bound to the gameplay skeleton.")
		return
	body_bytes = result.bytes
	body = model
	playable = true
	_show_body()
	set_status("Rigged draft ready. Rotate it, switch gear, then save a character.")


func _hunyuan() -> void:
	if engine.pid > 0:
		_stop_generation()
		set_status("Generation cancelled.")
		return
	var error := engine.start(front)
	if not error.is_empty():
		set_status(error)
		return
	hunyuan_button.text = "Cancel generation"


func _stop_generation() -> void:
	engine.cancel()
	hunyuan_button.text = "Generate with Hunyuan3D"
	rig_button.disabled = false


func _rig_body() -> void:
	if playable or body_bytes.is_empty():
		return
	var error := engine.start(front, body_bytes)
	if not error.is_empty():
		set_status(error)
		return
	rig_button.disabled = true
	hunyuan_button.text = "Cancel processing"


func _hunyuan_finished(bytes: PackedByteArray, message: String) -> void:
	hunyuan_button.text = "Generate with Hunyuan3D"
	rig_button.disabled = false
	if bytes.is_empty():
		set_status(message)
		return
	var model := Asset.packed_model(bytes)
	if not model:
		set_status("Generated GLB could not be opened.")
		return
	body_bytes = bytes
	body = model
	playable = Asset.compatible(body)
	helmet = 0
	pack = 0
	set_gear(helmet, pack)
	_show_body()
	set_status(message + (" Choose gear and save to play." if playable else " Export the GLB or rig an upright tactical T-pose."))


func _export_glb(path: String) -> void:
	if body_bytes.is_empty():
		return
	if path.get_extension().to_lower() != "glb":
		path += ".glb"
	var temporary := path + "." + Crypto.new().generate_random_bytes(5).hex_encode() + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if not file or not file.store_buffer(body_bytes):
		set_status("Could not write the GLB.")
		return
	file.close()
	if DirAccess.rename_absolute(temporary, path) != OK:
		DirAccess.remove_absolute(temporary)
		set_status("Could not replace the destination GLB.")
		return
	set_status("Exported " + path)


func _equip(h: int, b: int) -> void:
	helmet = h
	pack = b
	_show_body()


func _show_body() -> void:
	export_button.visible = not body_bytes.is_empty()
	rig_button.visible = not playable
	if preview:
		preview.free()
	preview = Node3D.new()
	preview_pivot.add_child(preview)
	save_button.disabled = not playable
	_helmet_option.disabled = not playable
	_pack_option.disabled = not playable
	if playable:
		var map := ScoutMap.instantiate()
		var appearance := map.get_node("ScoutAppearance")
		appearance.appearance = body
		appearance.helmet_style = helmet
		appearance.pack_style = pack
		var player := map.get_node("Player")
		player.owner = null
		player.position.y = 0.0
		map.remove_child(player)
		preview.add_child(player)
		player.set_physics_process(false)
		player.set_process_unhandled_input(false)
		player.get_node("Weapon").set_physics_process(false)
		player.get_node("AimMarker").hide()
		player.get_node("AimArrow").hide()
		player.aim_point = Vector3(0, 1.05, -8)
		appearance.owner = null
		map.remove_child(appearance)
		preview.add_child(appearance)
		map.free()
	else:
		var raw := body.instantiate() as Node3D
		preview.add_child(raw)
		raw.rotate_y(PI) # glTF faces +Z; the workshop's front camera is on -Z.
		var bounds := AABB()
		var first := true
		for mesh: MeshInstance3D in raw.find_children("*", "MeshInstance3D", true, false):
			_shade_generated_shape(mesh)
			var box: AABB = preview.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
		var factor := 1.65 / maxf(0.01, bounds.size[bounds.size.max_axis_index()])
		raw.scale *= factor
		raw.position -= Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * factor


func _shade_generated_shape(part: MeshInstance3D) -> void:
	var mesh := part.mesh as ArrayMesh
	if not mesh or part.skin or mesh.get_surface_count() != 1:
		return
	var extras = mesh.get_meta("extras", {})
	if not extras is Dictionary or not str(extras.get("engine", "")).begins_with("Tencent Hunyuan3D"):
		return
	var format := mesh.surface_get_format(0)
	if format & (Mesh.ARRAY_FORMAT_COLOR | Mesh.ARRAY_FORMAT_TEX_UV):
		return
	# Raw workshop shapes have no authored material. Earlier exports omit normals,
	# which makes Godot display them as solid white even with studio lighting.
	if not (format & Mesh.ARRAY_FORMAT_NORMAL):
		var surface := SurfaceTool.new()
		surface.create_from(mesh, 0)
		surface.generate_normals()
		part.mesh = surface.commit()
	var clay := StandardMaterial3D.new()
	clay.albedo_color = Color("929ca5")
	clay.roughness = 0.85
	part.material_override = clay


func _save(label: String) -> void:
	if not playable:
		return
	if label.strip_edges().is_empty():
		set_status("Enter a character name before saving.")
		name_field.grab_focus()
		return
	var error := Asset.save_slot(label, body_bytes, helmet, pack)
	if error != OK:
		set_status("Could not save character: " + error_string(error))
		return
	get_tree().set_meta("workshop_new_slot", true)
	_back()


func _back() -> void:
	get_tree().change_scene_to_file("res://scenes/character_select.tscn")
