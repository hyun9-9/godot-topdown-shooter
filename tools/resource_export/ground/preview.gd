extends SceneTree
## --path lab 또는 --path game. -- --save=절대경로.jpg 가 있으면 한 장으로 저장한다.
const Models: MeshLibrary = preload("res://assets/items/ground.res")
const Icons := preload("res://assets/items/icons.gd")
var font := SystemFont.new()


func _initialize() -> void:
	_show.call_deferred()


func _text(content: String, x: int, y: int, width: int, size: int, color: String) -> void:
	var line := Label.new()
	line.add_theme_font_override("font",font)
	line.add_theme_font_size_override("font_size",size)
	line.add_theme_color_override("font_color",Color(color))
	line.text = content
	line.position = Vector2(x,y)
	line.size.x = width
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(line)


func _show() -> void:
	root.size = Vector2i(1440,1280)
	font.font_names = PackedStringArray(["Noto Sans CJK KR","Malgun Gothic","Apple SD Gothic Neo"])
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = 9.0
	camera.position = Vector3(0,14,10)
	camera.look_at(Vector3.ZERO)
	var sky := Environment.new()
	sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color = Color("e8efff")
	sky.ambient_light_energy = .36
	camera.environment = sky
	RenderingServer.directional_shadow_atlas_set_size(4096, false)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-53,-36,0)
	light.light_energy = .52
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 30
	light.shadow_bias = .12
	light.shadow_normal_bias = .78
	root.add_child(light)
	var base := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("46545b")
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(25,25)
	base.mesh = floor_mesh
	base.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	base.material_override = mat
	root.add_child(base)
	var bar := ColorRect.new()
	bar.color = Color("14222a")
	bar.size = Vector2(1440,68)
	root.add_child(bar)
	_text("백운시    /    바닥에 놓인 물건",0,14,366,23,"f3f1e7")
	_text("물품 70종   ·   미확인 상자 1종    /    종류별로 확대",915,20,536,17,"ecba74")
	for row in Icons.ROWS.size():
		for col in Icons.ROWS[row].size():
			var id: String = Icons.ROWS[row][col]
			if id == "fist":
				_text("장비와 물자",0,123,160,18,"b6dfd9")
				continue
			var part := MeshInstance3D.new()
			part.mesh = Models.get_item_mesh(Models.find_item_by_name(id))
			var dims := part.mesh.get_aabb().size
			var ratio := .594 / part.mesh.get_aabb().get_longest_axis_size()
			part.scale = Vector3.ONE * ratio
			part.rotation.y = -.38
			var center := 129 + row * 150
			var z := ((center - 640) / 160. + dims.y * ratio * .29) / absf(camera.global_basis.y.z)
			part.position = Vector3(col-4,0,z)
			root.add_child(part)
			_text(part.mesh.get_meta("label"),160*col,center+51,160,15,"f7f6ea")
	for i in 4:
		await process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--save="):
			await RenderingServer.frame_post_draw
			var result := root.get_texture().get_image().save_jpg(arg.trim_prefix("--save="),.96)
			quit(int(result != OK))
