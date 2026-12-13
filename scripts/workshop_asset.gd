extends RefCounted

const SCOUT := preload("res://assets/character/codex_scout/scout.glb")
const MAX_BYTES := 64 * 1024 * 1024
const LIBRARY := "user://character_workshop"


static func read_glb(path: String) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > MAX_BYTES:
		return PackedByteArray()
	return file.get_buffer(file.get_length())


static func unpack_glb(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 28 or bytes.size() > MAX_BYTES or bytes.decode_u32(0) != 0x46546c67:
		return {}
	var json_size := bytes.decode_u32(12)
	if bytes.decode_u32(4) != 2 or bytes.decode_u32(8) != bytes.size() or bytes.decode_u32(16) != 0x4e4f534a or json_size > bytes.size() - 28:
		return {}
	var document = JSON.parse_string(bytes.slice(20, 20 + json_size).get_string_from_utf8())
	if not document is Dictionary:
		return {}
	for group in ["buffers", "images"]:
		for item in document.get(group, []):
			if not item is Dictionary or (item.has("uri") and not str(item.uri).begins_with("data:")):
				return {}
	var bin_head := 20 + json_size
	if bytes.decode_u32(bin_head + 4) != 0x004e4942 or bytes.decode_u32(bin_head) != bytes.size() - bin_head - 8:
		return {}
	return {"doc": document, "binary": bytes.slice(bin_head + 8)}


static func packed_model(bytes: PackedByteArray) -> PackedScene:
	if unpack_glb(bytes).is_empty():
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(bytes, "", state) != OK:
		return null
	var node := doc.generate_scene(state)
	if not node:
		return null
	# Runtime GLTFDocument can import COLOR_0 without enabling it on the material.
	# glTF vertex colors multiply the material's base color in linear space.
	var colored_materials := {}
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := part.mesh as ArrayMesh
		if not mesh:
			continue
		for surface in mesh.get_surface_count():
			if not (mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR):
				continue
			var material := mesh.surface_get_material(surface) as BaseMaterial3D
			if material and not material.vertex_color_use_as_albedo:
				if not colored_materials.has(material):
					var colored := material.duplicate() as BaseMaterial3D
					colored.vertex_color_use_as_albedo = true
					colored.vertex_color_is_srgb = false
					colored_materials[material] = colored
				mesh.surface_set_material(surface, colored_materials[material])
	var packed := PackedScene.new()
	var result := packed.pack(node)
	node.free()
	return packed if result == OK else null


static func bind_table(node: Node) -> Dictionary:
	var binds := {}
	var parts := node.find_children("*", "MeshInstance3D", true, false)
	for part: MeshInstance3D in parts:
		if part.mesh == null or part.skin == null:
			return {}
		var skeleton := part.get_node_or_null(part.skeleton) as Skeleton3D
		if not skeleton:
			return {}
		for i in part.skin.get_bind_count():
			var label := part.skin.get_bind_name(i)
			if label == &"":
				var index := part.skin.get_bind_bone(i)
				if index < 0 or index >= skeleton.get_bone_count():
					return {}
				label = skeleton.get_bone_name(index)
			var pose := part.skin.get_bind_pose(i)
			if binds.has(label) and not pose.is_equal_approx(binds[label]):
				return {}
			binds[label] = pose
	return binds


static func compatible(model: PackedScene) -> bool:
	var source := model.instantiate()
	var reference := SCOUT.instantiate()
	var binds := bind_table(source)
	var expected := bind_table(reference)
	source.free()
	reference.free()
	if binds.is_empty() or not binds.has(&"mixamorig_Hips"):
		return false
	for label in binds:
		if not expected.has(label) or not (binds[label] as Transform3D).is_equal_approx(expected[label]):
			return false
	return true


static func library() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var dir := DirAccess.open(LIBRARY)
	if not dir:
		return result
	for id in dir.get_directories():
		var path := LIBRARY.path_join(id)
		if not FileAccess.file_exists(path + "/slot.json"):
			continue
		var entry = JSON.parse_string(FileAccess.get_file_as_string(path + "/slot.json"))
		if not entry is Dictionary or not entry.get("name") is String:
			continue
		if not _valid_style(entry.get("helmet")) or not _valid_style(entry.get("pack")):
			continue
		if entry.get("custom", false) and not FileAccess.file_exists(path + "/body.glb"):
			continue
		entry["path"] = path
		result.append(entry)
	result.sort_custom(func(a, b): return str(a.path) > str(b.path))
	return result


static func _valid_style(value: Variant) -> bool:
	return (value is int or value is float) and value == int(value) and value >= 0 and value <= 2


static func save_slot(label: String, bytes: PackedByteArray, helmet: int, pack: int) -> Error:
	label = label.strip_edges()
	if label.is_empty() or label.length() > 48 or not helmet in [0, 1, 2] or not pack in [0, 1, 2]:
		return ERR_INVALID_PARAMETER
	var suffix := Crypto.new().generate_random_bytes(8).hex_encode()
	var path := LIBRARY.path_join("%d-%s" % [int(Time.get_unix_time_from_system() * 1000000), suffix])
	var error := DirAccess.make_dir_recursive_absolute(path)
	if error != OK:
		return error
	if not bytes.is_empty():
		var body := FileAccess.open(path + "/body.glb", FileAccess.WRITE)
		if not body:
			return FileAccess.get_open_error()
		if not body.store_buffer(bytes):
			return ERR_CANT_CREATE
		body.close()
	var entry := {"name": label, "custom": not bytes.is_empty(), "helmet": helmet, "pack": pack}
	var file := FileAccess.open(path + "/slot.tmp", FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	if not file.store_string(JSON.stringify(entry)):
		return ERR_CANT_CREATE
	file.close()
	return DirAccess.rename_absolute(path + "/slot.tmp", path + "/slot.json")


static func slot_model(slot: Dictionary) -> PackedScene:
	if not slot.get("custom", false):
		return SCOUT
	var model := packed_model(read_glb(str(slot.path).path_join("body.glb")))
	return model if model and compatible(model) else null
