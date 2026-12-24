extends SceneTree
## tools/bodykit/sheet_body.py가 만든 몸을 Godot 메시로 바꾼다.
##   godot --headless --path . --script res://tools/bodykit/build_body.gd
## 결과: assets/character/body/<male|female>.res, <male|female>_albedo.res
## 메시에는 재질을 넣지 않는다. 재질(피부색, 마스크)은 scripts/character_assembly.gd가 조립할 때 붙인다.
## 뼈 이름 목록은 메시의 메타데이터 "bones"에 넣는다 (Mixamo 접두사 없이).

const OUT := "res://tools/bodykit/out/"
const TARGETS := {
	"male": "res://assets/character/body/male.res",
	"female": "res://assets/character/body/female.res",
}


func _initialize() -> void:
	for label in TARGETS:
		var error := _build(label, TARGETS[label])
		if error != OK:
			push_error("%s: %s" % [label, error_string(error)])
			quit(1)
			return
	quit()


func _build(label: String, target: String) -> Error:
	var folder := ProjectSettings.globalize_path(OUT + label)
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/mesh.json"))
	var data := FileAccess.get_file_as_bytes(folder + "/mesh.bin")
	var count := int(meta.vertex_count)
	var triangles := int(meta.triangle_count)
	if data.size() != count * (12 + 12 + 8 + 16 + 16) + triangles * 12:
		return ERR_FILE_CORRUPT
	var offset := 0
	var positions := data.slice(offset, offset + count * 12).to_float32_array()
	offset += count * 12
	var normals := data.slice(offset, offset + count * 12).to_float32_array()
	offset += count * 12
	var uvs := data.slice(offset, offset + count * 8).to_float32_array()
	offset += count * 8
	var bones := data.slice(offset, offset + count * 16).to_int32_array()
	offset += count * 16
	var weights := data.slice(offset, offset + count * 16).to_float32_array()
	offset += count * 16
	var indices := data.slice(offset, offset + triangles * 12).to_int32_array()

	var vertex_array := PackedVector3Array()
	var normal_array := PackedVector3Array()
	var uv_array := PackedVector2Array()
	vertex_array.resize(count)
	normal_array.resize(count)
	uv_array.resize(count)
	for i in count:
		vertex_array[i] = Vector3(positions[i * 3], positions[i * 3 + 1], positions[i * 3 + 2])
		normal_array[i] = Vector3(normals[i * 3], normals[i * 3 + 1], normals[i * 3 + 2])
		uv_array[i] = Vector2(uvs[i * 2], uvs[i * 2 + 1])
	# 파일의 삼각형은 바깥에서 볼 때 반시계 방향이다. Godot은 시계 방향이 앞면이라 뒤집는다
	for i in triangles:
		var keep := indices[i * 3 + 1]
		indices[i * 3 + 1] = indices[i * 3 + 2]
		indices[i * 3 + 2] = keep
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertex_array
	arrays[Mesh.ARRAY_NORMAL] = normal_array
	arrays[Mesh.ARRAY_TEX_UV] = uv_array
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	preload("res://tools/bodykit/limb_profile.gd").refine(arrays, label, "body")
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.set_meta("bones", PackedStringArray(meta.bones))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target.get_base_dir()))
	var error := ResourceSaver.save(mesh, target)
	if error != OK:
		return error
	if meta.get("texture") != null:
		# 텍스처는 PNG 가져오기를 거치지 않고 리소스로 저장한다. 가져오기는 알파 0인 칸의 색을 바꿀 수 있는데
		# (fix_alpha_border), 이 텍스처는 알파 0인 칸에 속옷과 눈의 색이 들어 있다.
		var image := Image.load_from_file(folder + "/albedo.png")
		image.generate_mipmaps()
		error = ResourceSaver.save(ImageTexture.create_from_image(image), target.trim_suffix(".res") + "_albedo.res", ResourceSaver.FLAG_COMPRESS)
	print("%s -> %s (%d triangles)" % [label, target, triangles])
	return error
