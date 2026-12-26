extends SceneTree
## tools/bodykit/make_clothing.py가 만든 옷을 Godot 리소스로 바꾼다.
##   godot --headless --path . --script res://tools/bodykit/build_clothing.gd
## 결과: assets/character/clothing/<옷>/item.json, <옷>_m.res, <옷>_f.res, mask_m.res, mask_f.res, albedo.res, thumb.res
## 메시: UV = 옷 텍스처, UV2 = 바로 아래 몸 표면의 UV(마스크를 읽는 자리). 뼈 이름 목록은 메타데이터 "bones".
## 마스크와 텍스처는 PNG 가져오기를 거치지 않고 리소스로 저장한다 (밉맵 없음: 칸이 섞이면 안 된다).

const OUT := "res://tools/bodykit/out/clothing/"
const TARGET := "res://assets/character/clothing/"
const SEXES := {"male": "m", "female": "f"}


func _initialize() -> void:
	var source := ProjectSettings.globalize_path(OUT)
	for item in DirAccess.get_directories_at(source):
		var error := _build(source + item + "/", item)
		if error != OK:
			push_error("%s: %s" % [item, error_string(error)])
			quit(1)
			return
	quit()


func _build(folder: String, item: String) -> Error:
	var target := TARGET + item + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(target))
	var definition := FileAccess.get_file_as_string(folder + "item.json")
	var file := FileAccess.open(target + "item.json", FileAccess.WRITE)
	file.store_string(definition)
	file.close()
	var error := ResourceSaver.save(ImageTexture.create_from_image(Image.load_from_file(folder + "albedo.png")), target + "albedo.res")
	if error != OK:
		return error
	if FileAccess.file_exists(folder + "thumb.png"):
		error = ResourceSaver.save(ImageTexture.create_from_image(Image.load_from_file(folder + "thumb.png")), target + "thumb.res", ResourceSaver.FLAG_COMPRESS)
		if error != OK:
			return error
	for sex in SEXES:
		var code: String = SEXES[sex]
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + sex + ".json"))
		var data := FileAccess.get_file_as_bytes(folder + sex + ".bin")
		var count := int(meta.vertex_count)
		var triangles := int(meta.triangle_count)
		if data.size() != count * (12 + 12 + 8 + 8 + 16 + 16) + triangles * 12:
			return ERR_FILE_CORRUPT
		var at := 0
		var positions := data.slice(at, at + count * 12).to_float32_array()
		at += count * 12
		var normals := data.slice(at, at + count * 12).to_float32_array()
		at += count * 12
		var uvs := data.slice(at, at + count * 8).to_float32_array()
		at += count * 8
		var uv2s := data.slice(at, at + count * 8).to_float32_array()
		at += count * 8
		var bones := data.slice(at, at + count * 16).to_int32_array()
		at += count * 16
		var weights := data.slice(at, at + count * 16).to_float32_array()
		at += count * 16
		var indices := data.slice(at, at + triangles * 12).to_int32_array()
		var vertex_array := PackedVector3Array()
		var normal_array := PackedVector3Array()
		var uv_array := PackedVector2Array()
		var uv2_array := PackedVector2Array()
		vertex_array.resize(count)
		normal_array.resize(count)
		uv_array.resize(count)
		uv2_array.resize(count)
		for i in count:
			vertex_array[i] = Vector3(positions[i * 3], positions[i * 3 + 1], positions[i * 3 + 2])
			normal_array[i] = Vector3(normals[i * 3], normals[i * 3 + 1], normals[i * 3 + 2])
			uv_array[i] = Vector2(uvs[i * 2], uvs[i * 2 + 1])
			uv2_array[i] = Vector2(uv2s[i * 2], uv2s[i * 2 + 1])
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
		arrays[Mesh.ARRAY_TEX_UV2] = uv2_array
		arrays[Mesh.ARRAY_BONES] = bones
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_INDEX] = indices
		preload("res://tools/bodykit/limb_profile.gd").refine(arrays, sex, item, meta.bones)
		if item == "basic_shirt" or (item == "basic_gloves" and sex == "female"):
			preload("res://tools/bodykit/shirt_cuffs.gd").append_to(arrays, sex, meta.bones, item == "basic_gloves")
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.set_meta("bones", PackedStringArray(meta.bones))
		error = ResourceSaver.save(mesh, target + "%s_%s.res" % [item, code])
		if error != OK:
			return error
		# 마스크는 밝기와 알파가 같은 LA8로 저장한다. 조립기가 여러 장을 합칠 때 알파를 쓴다 (Image.blit_rect_mask)
		var grey := Image.load_from_file(folder + "mask_%s.png" % code)
		grey.convert(Image.FORMAT_L8)
		var values := grey.get_data()
		var pairs := PackedByteArray()
		pairs.resize(values.size() * 2)
		for i in values.size():
			pairs[i * 2] = values[i]
			pairs[i * 2 + 1] = values[i]
		var mask := Image.create_from_data(grey.get_width(), grey.get_height(), false, Image.FORMAT_LA8, pairs)
		error = ResourceSaver.save(ImageTexture.create_from_image(mask), target + "mask_%s.res" % code, ResourceSaver.FLAG_COMPRESS)
		if error != OK:
			return error
		print("%s %s -> %s (%d triangles)" % [item, sex, target, arrays[Mesh.ARRAY_INDEX].size() / 3])
	return OK
