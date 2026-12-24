extends SceneTree
## The generated PackedScene is self-contained so both projects can load it independently.
const OUTPUT := "res://assets/parking/courtyard.scn"
var lot := Node3D.new()
var materials := {}
var font := SystemFont.new()


func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("layout.json")))
	var data := FileAccess.open(folder.path_join("mesh.bin"), FileAccess.READ)
	lot.name = "Courtyard"
	var art := _child(lot, Node3D.new(), "Visuals")
	var obstacles := _child(lot, Node3D.new(), "Obstacles")
	_child(lot, Marker3D.new(), "Start").position = _vec(info.start)
	_child(lot, Marker3D.new(), "Door103").position = _vec(info.goal)
	for item in info.obstacles:
		var marker := _child(obstacles, Marker3D.new(), item.id)
		marker.position = _vec(item.position)
		marker.rotation_degrees.y = item.yaw
		marker.set_meta("size", _vec(item.size))
		marker.set_meta("kind", item.kind)
	_lighting()
	var poster := Image.load_from_file(folder.path_join("jeju.png"))
	poster.resize(768, 512, Image.INTERPOLATE_LANCZOS)
	poster.generate_mipmaps()
	var print_mat := StandardMaterial3D.new()
	print_mat.albedo_texture = ImageTexture.create_from_image(poster)
	materials.poster = print_mat
	for part in info.surfaces:
		var node := art.get_node_or_null(NodePath(part.group)) as MeshInstance3D
		if not node:
			node = _child(art, MeshInstance3D.new(), part.group)
			node.mesh = ArrayMesh.new()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
			var size := int(part.count) * (16 if k == Mesh.ARRAY_COLOR else (8 if k == Mesh.ARRAY_TEX_UV else 12))
			var bytes := data.get_buffer(size)
			assert(bytes.size() == size)
			match k:
				Mesh.ARRAY_COLOR: arrays[k] = bytes.to_color_array()
				Mesh.ARRAY_TEX_UV: arrays[k] = bytes.to_vector2_array()
				_: arrays[k] = bytes.to_vector3_array()
		var mesh := node.mesh as ArrayMesh
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count()-1, _material(part.mat))
	assert(data.get_position() == data.get_length())
	font.font_names = PackedStringArray(["Noto Sans CJK KR", "Malgun Gothic", "Apple SD Gothic Neo", "Noto Sans CJK JP"])
	font.font_weight = 800
	var signs := _child(art, Node3D.new(), "Signage")
	for entry in info.labels:
		var label := Label3D.new()
		_child(signs, label, "Sign%d" % signs.get_child_count())
		label.text = entry.text
		label.position = _vec(entry.position)
		label.rotation_degrees = Vector3(-90 if entry.floor else 0, entry.yaw, 0)
		label.font = font
		label.font_size = 96
		label.pixel_size = entry.size / 96.0
		label.outline_size = 0
		label.modulate = Color(entry.color)
		label.shaded = true
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	var scene := PackedScene.new()
	var result := scene.pack(lot)
	if result == OK:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT.get_base_dir()))
		result = ResourceSaver.save(scene, OUTPUT, ResourceSaver.FLAG_COMPRESS)
	print("Parking bake ", error_string(result), " · ", info.surfaces.size(), " surfaces, ", obstacles.get_child_count(), " obstacles")
	lot.free()
	quit(0 if result == OK else 1)


func _vec(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _child(parent: Node, node: Node3D, title: String) -> Node3D:
	node.name = title
	parent.add_child(node)
	node.owner = lot
	return node


func _material(kind: String) -> Material:
	if materials.has(kind):
		return materials[kind]
	var mat: Material
	if kind in ["asphalt", "paint", "tile"]:
		var shader := Shader.new()
		shader.code = FileAccess.get_file_as_string(get_script().resource_path.get_base_dir().path_join("road.gdshader"))
		var road := ShaderMaterial.new()
		road.shader = shader
		road.set_shader_parameter("mode", ["asphalt", "paint", "tile"].find(kind))
		mat = road
	else:
		var solid := StandardMaterial3D.new()
		solid.vertex_color_use_as_albedo = true
		solid.vertex_color_is_srgb = true
		match kind:
			"metal":
				solid.roughness = 0.43
				solid.metallic = 0.12
			"glass":
				solid.roughness = 0.24
				solid.rim_enabled = true
				solid.rim = 0.32
				solid.rim_tint = 0.55
			"shade":
				solid.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				solid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				solid.render_priority = -4
			_:
				solid.roughness = 0.93
		mat = solid
	materials[kind] = mat
	return mat


func _lighting() -> void:
	var world := WorldEnvironment.new()
	lot.add_child(world)
	world.name = "Afternoon"
	world.owner = lot
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0c1526")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("607eae")
	env.ambient_light_energy = 0.245
	env.ssao_enabled = true
	env.ssao_radius = 1.1
	env.ssao_intensity = 1.55
	world.environment = env
	# 가로등은 그림자 없이 두고 달빛과 순찰병의 손전등으로 차와 사람의 그림자를 만든다.
	var sun := DirectionalLight3D.new()
	_child(lot, sun, "Sun")
	sun.rotation_degrees = Vector3(-49, -52, 0)
	sun.light_energy = 0.115
	sun.light_color = Color("7196db")
	sun.shadow_enabled = true
	sun.shadow_blur = 0.6
	sun.directional_shadow_max_distance = 84
	sun.shadow_bias = 0.027
	sun.shadow_normal_bias = 0.7
	# 가로등은 street.py의 전구 위치, 현관은 blocks.py의 차양 아래에 맞춘다.
	var lamp_mesh := BoxMesh.new()
	lamp_mesh.size = Vector3(0.54, 0.07, 0.28)
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp_mat.albedo_color = Color("ffdca0")
	lamp_mesh.material = lamp_mat
	var spots := {
		"GateLight": Vector3(-2.75, 3.35, 11.0),
		"Door103Light": Vector3(0, 2.78, -13.05),
		"StreetLight1": Vector3(-7.55, 4.78, 8.72),
		"StreetLight2": Vector3(-7.61, 4.78, -6.56),
		"StreetLight3": Vector3(17.73, 4.78, 11.49),
	}
	for title: String in spots:
		var at: Vector3 = spots[title]
		var street := title.begins_with("StreetLight")
		var glow := OmniLight3D.new()
		_child(lot, glow, title)
		glow.position = at
		glow.light_color = Color("ffb45e")
		glow.light_energy = 3.8 if street else 2.35
		glow.light_specular = 0.3
		glow.omni_range = 9.6 if street else 6.8
		glow.omni_attenuation = 1.0
		glow.shadow_enabled = false
		if street:
			var panel := MeshInstance3D.new()
			_child(lot, panel, title + "Panel")
			panel.position = Vector3(at.x, 4.85, at.z)
			panel.mesh = lamp_mesh
			panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 입주민 전용 표지 기둥에 작은 등을 달고 현관 차양의 띠 조명을 켠다.
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("454d56")
	_fixture("GatePost", Vector3(-4.14, 3.18, 11), Vector3(0.085, 1.06, 0.085), steel)
	_fixture("GateArm", Vector3(-3.46, 3.7, 11), Vector3(1.43, 0.085, 0.085), steel)
	_fixture("GateShade", Vector3(-2.75, 3.66, 11), Vector3(0.68, 0.13, 0.38), steel)
	_fixture("GatePanel", Vector3(-2.75, 3.56, 11), lamp_mesh.size, lamp_mat)
	_fixture("DoorStrip", Vector3(0, 3.23, -12.92), Vector3(5.50, 0.056, 0.04), lamp_mat)


func _fixture(title: String, at: Vector3, size: Vector3, mat: Material) -> void:
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	part.mesh = box
	part.position = at
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_child(lot, part, title)
