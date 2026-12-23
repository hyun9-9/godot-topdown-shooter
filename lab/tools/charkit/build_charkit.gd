extends SceneTree
## charkit.py가 만든 데이터(tools/charkit/out/<이름>/)를 게임용 파일로 바꾼다.
## 실행: godot --headless --path . --script res://tools/charkit/build_charkit.gd -- claude_trooper
## (charkit.py를 다시 돌렸거나 out/<이름>/albedo.png를 손으로 고쳤을 때 다시 돌린다)
##
## 만드는 것
##   res://assets/character/<이름>/body.res   스킨 메시 + 재질 + 텍스처(안에 들어 있음) + 뼈대 비율(메타데이터)
##   res://scenes/<이름>.tscn                 main.tscn을 상속하고 Player 아래에 외형 노드를 붙인 씬 (없을 때만 만든다)
## 기존 캐릭터의 파일(character.tscn, rifle_locomotion.res 등)은 건드리지 않는다.

const OUT := "res://tools/charkit/out/"
const SCENE_TEMPLATE := """[gd_scene format=3]

[ext_resource type="PackedScene" path="res://scenes/main.tscn" id="1"]
[ext_resource type="Script" path="res://scripts/charkit_character.gd" id="2"]
[ext_resource type="ArrayMesh" path="res://assets/character/%s/body.res" id="3"]

[node name="%s" instance=ExtResource("1")]

[node name="CharkitAppearance" type="Node" parent="Player"]
script = ExtResource("2")
body = ExtResource("3")
"""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("캐릭터 이름을 적어 주세요: ... --script res://tools/charkit/build_charkit.gd -- claude_trooper")
		quit(1)
		return
	var label := args[0]
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUT + label + "/mesh.json"))
	var count: int = meta["vertex_count"]
	var triangles: int = meta["triangle_count"]

	# mesh.bin: 위치 f32x3, 법선 f32x3, 접선 f32x4, UV f32x2, 뼈 i32x4, 가중치 f32x4, 삼각형 i32x3 순서로 붙어 있다
	# (접선은 노멀맵을 구울 때 쓴 값 그대로다. Godot이 다시 계산하게 두면 노멀맵과 어긋난다)
	if not str(meta.get("layout", "")).contains("tangents"):
		push_error("mesh.bin이 예전 형식입니다. python tools/charkit/charkit.py %s 를 다시 돌려 주세요" % label)
		quit(1)
		return
	var data := FileAccess.get_file_as_bytes(OUT + label + "/mesh.bin")
	var offset := 0
	var positions := data.slice(offset, offset + count * 12).to_float32_array()
	offset += count * 12
	var normals := data.slice(offset, offset + count * 12).to_float32_array()
	offset += count * 12
	var tangents := data.slice(offset, offset + count * 16).to_float32_array()
	offset += count * 16
	var uvs := data.slice(offset, offset + count * 8).to_float32_array()
	offset += count * 8
	var bones := data.slice(offset, offset + count * 16).to_int32_array()
	offset += count * 16
	var weights := data.slice(offset, offset + count * 16).to_float32_array()
	offset += count * 16
	var indices := data.slice(offset, offset + triangles * 12).to_int32_array()
	assert(offset + triangles * 12 == data.size(), "mesh.bin 크기가 mesh.json과 맞지 않습니다")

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
	# Godot은 시계 방향 삼각형을 앞면으로 본다 (파일은 반시계 방향)
	for t in triangles:
		var keep := indices[t * 3 + 1]
		indices[t * 3 + 1] = indices[t * 3 + 2]
		indices[t * 3 + 2] = keep

	# 부품(몸, 배낭 ...)마다 표면을 하나씩 만든다. 꼭짓점은 같이 쓰고 삼각형만 나눈다.
	# 표면 이름이 부품 이름이라, 게임 안에서 이름으로 부품을 숨길 수 있다 (scripts/charkit_character.gd)
	var parts: Array = meta.get("parts", [{"name": "body", "first": 0, "count": triangles}])
	var mesh := ArrayMesh.new()
	for part in parts:
		if int(part["count"]) == 0:
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertex_array
		arrays[Mesh.ARRAY_NORMAL] = normal_array
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uv_array
		arrays[Mesh.ARRAY_BONES] = bones          # 뼈 번호는 meta["bones"] 목록에서의 순서 (Skin의 바인드 순서와 같다)
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		arrays[Mesh.ARRAY_INDEX] = indices.slice(int(part["first"]) * 3, (int(part["first"]) + int(part["count"])) * 3)
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_name(mesh.get_surface_count() - 1, part["name"])

	var image := Image.load_from_file(ProjectSettings.globalize_path(OUT + label + "/albedo.png"))
	image.convert(Image.FORMAT_RGB8)
	image.generate_mipmaps()               # 멀리서 볼 때 자글거리지 않게
	var material := StandardMaterial3D.new()
	material.albedo_texture = ImageTexture.create_from_image(image)
	material.roughness = 0.82
	material.metallic_specular = 0.25
	# 노멀맵: 줄이기 전 메시의 굴곡 (주머니, 끈, 헬멧 모서리). 색이 아니라 방향 값이라 선형으로 읽는다
	var normal_path := ProjectSettings.globalize_path(OUT + label + "/normal.png")
	if FileAccess.file_exists(normal_path):
		var normal_image := Image.load_from_file(normal_path)
		normal_image.convert(Image.FORMAT_RGB8)
		normal_image.generate_mipmaps(true)    # 줄인 단계마다 길이를 다시 1로 맞춘다
		material.normal_enabled = true
		material.normal_texture = ImageTexture.create_from_image(normal_image)
	# 거칠기 맵: 밝은 천은 거칠게, 어두운 장비는 조금 매끈하게
	var rough_path := ProjectSettings.globalize_path(OUT + label + "/roughness.png")
	if FileAccess.file_exists(rough_path):
		var rough_image := Image.load_from_file(rough_path)
		rough_image.convert(Image.FORMAT_L8)
		rough_image.generate_mipmaps()
		material.roughness = 1.0
		material.roughness_texture = ImageTexture.create_from_image(rough_image)
		material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	for surface in mesh.get_surface_count():
		mesh.surface_set_material(surface, material)

	# 뼈대 비율과 스킨 뼈 목록은 메시에 메타데이터로 붙여 둔다. scripts/charkit_character.gd가 읽는다
	mesh.set_meta("charkit_bones", PackedStringArray(meta["bones"]))
	mesh.set_meta("charkit_rig", meta["rig"])
	mesh.set_meta("charkit_height", meta["height"])

	var folder := "res://assets/character/" + label
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var err := ResourceSaver.save(mesh, folder + "/body.res", ResourceSaver.FLAG_COMPRESS)
	print("saved %s/body.res  꼭짓점 %d, 삼각형 %d, 텍스처 %dx%d  err=%d" % [folder, count, triangles, image.get_width(), image.get_height(), err])

	var scene_path := "res://scenes/%s.tscn" % label
	if FileAccess.file_exists(scene_path):
		print("%s 는 이미 있어서 그대로 둡니다" % scene_path)
	else:
		var file := FileAccess.open(scene_path, FileAccess.WRITE)
		file.store_string(SCENE_TEMPLATE % [label, label.to_pascal_case()])
		file.close()
		print("saved ", scene_path)
	quit(0 if err == OK else 1)
