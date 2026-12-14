extends SceneTree
## export_salvage.py의 결과를 캐릭터마다 뼈대 하나, 스킨 메시 하나로 저장한다.
const SOURCE := "res://tools/bodykit/out/salvage/"
const DEST := "res://assets/character/salvage/"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DEST))
	for role in ["cap", "hood", "shell"]:
		for sex in ["male", "female"]:
			if not _build(role + "_" + sex, sex):
				quit(1)
				return
	quit()


func _material(part: String, sex: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.81
	if part == "face":
		mat.albedo_texture = load("res://assets/character/body/%s_albedo.res" % sex)
	else:
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		if part == "lens":
			mat.roughness = 0.21
			mat.albedo_color.a = 0.68
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _build(key: String, sex: String) -> bool:
	var info := JSON.parse_string(FileAccess.get_file_as_string(SOURCE + key + ".json")) as Dictionary
	var file := FileAccess.open(SOURCE + key + ".bin", FileAccess.READ)
	if file == null or info.is_empty():
		push_error("Run export_salvage.py first. Missing " + key)
		return false
	var model := Skeleton3D.new()
	model.name = "Model"
	var skin := Skin.new()
	var heads: Array[Vector3] = []
	for entry in info.joints:
		var index := model.add_bone(entry[0])
		var parent := int(entry[1])
		var head := Vector3(entry[2][0], entry[2][1], entry[2][2])
		heads.append(head)
		model.set_bone_parent(index, parent)
		var offset := head - heads[parent] if parent >= 0 else head
		model.set_bone_rest(index, Transform3D(Basis.IDENTITY, offset))
		skin.add_bind(index, Transform3D(Basis.IDENTITY, -head))
	model.reset_bone_poses()
	var mesh := ArrayMesh.new()
	for part in info.surfaces:
		var count := int(info.surfaces[part][0])
		var indices := int(info.surfaces[part][1])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = file.get_buffer(count * 12).to_vector3_array()
		arrays[Mesh.ARRAY_NORMAL] = file.get_buffer(count * 12).to_vector3_array()
		arrays[Mesh.ARRAY_COLOR] = file.get_buffer(count * 16).to_color_array()
		arrays[Mesh.ARRAY_TEX_UV] = file.get_buffer(count * 8).to_vector2_array()
		arrays[Mesh.ARRAY_BONES] = file.get_buffer(count * 16).to_int32_array()
		arrays[Mesh.ARRAY_WEIGHTS] = file.get_buffer(count * 16).to_float32_array()
		arrays[Mesh.ARRAY_INDEX] = file.get_buffer(indices * 4).to_int32_array()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _material(part, sex))
		mesh.surface_set_name(mesh.get_surface_count() - 1, part)
	var visual := MeshInstance3D.new()
	visual.name = "Outfit"
	visual.skin = skin
	visual.mesh = mesh
	visual.skeleton = NodePath("..")
	model.add_child(visual)
	visual.owner = model
	model.position.y = -mesh.get_aabb().position.y
	var packed := PackedScene.new()
	var ok := file.get_position() == file.get_length() and packed.pack(model) == OK
	if ok:
		ok = ResourceSaver.save(packed, DEST + key + ".scn", ResourceSaver.FLAG_COMPRESS) == OK
	print(key, " ", ok, "  ", mesh.get_aabb())
	model.free()
	return ok
