extends SceneTree
## 플레이어 없이 실험실에서 공용 장면, 일곱 시점과 회수반 착장 비교를 검사한다.

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("parking_assets_test: ", message)


func _run() -> void:
	var path := "res://scenes/parking_preview.tscn"
	if change_scene_to_file(path) != OK:
		printerr("parking_assets_test: cannot open ", path)
		quit(1)
		return
	await scene_changed
	var lot := current_scene.get_node("Courtyard")
	_check(lot.get_node("Start").position == Vector3(0, 0, 13), "wrong spawn")
	_check(lot.get_node("Door103").position.is_equal_approx(Vector3(0, 0, -12.6)), "wrong goal")
	_check(lot.find_children("*", "CollisionObject3D").is_empty(), "game physics in the art resource")
	_check_lighting(lot)
	var kinds := {}
	var obstacles := lot.get_node("Obstacles")
	for item: Marker3D in obstacles.get_children():
		var kind: String = item.get_meta("kind")
		var dims: Vector3 = item.get_meta("size")
		kinds[kind] = kinds.get(kind, 0) + 1
		_check(dims.is_finite() and minf(minf(dims.x, dims.y), dims.z) > 0.0, str(item.name))
	var expected := {"car": 12, "boundary": 4, "shop": 6, "bin": 3, "wall": 4}
	for key in expected:
		var count: int = expected[key]
		_check(kinds.get(key, 0) == count, "wrong count for " + key)
	var art := lot.get_node("Visuals")
	var poster := false
	var surfaces := 0
	for child in art.get_children():
		if not child is MeshInstance3D:
			continue
		_check(child.mesh != null, "empty mesh")
		for i in child.mesh.get_surface_count():
			var mat: Material = child.mesh.surface_get_material(i)
			_check(mat != null, "missing material")
			if mat is StandardMaterial3D and mat.albedo_texture:
				poster = mat.albedo_texture.get_size().is_equal_approx(Vector2(768, 512))
			surfaces += 1
	_check(poster and surfaces > 0, "missing fruit poster or surfaces")
	var camera := root.get_camera_3d()
	var seen := []
	for index in [2, 3, 4, 5, 6, 7, 8, 1]:
		var key := InputEventKey.new()
		key.pressed = true
		key.keycode = KEY_1 + index - 1
		root.push_input(key)
		await process_frame
		if index == 8:
			_check(camera.global_transform == seen.back() and is_equal_approx(camera.size, 2.8), "lost comparison angle or zoom")
		else:
			_check(not camera.global_transform in seen, "duplicate camera view")
			seen.append(camera.global_transform)
		_check(camera.projection == (Camera3D.PROJECTION_ORTHOGONAL if index in [1, 6, 7, 8] else Camera3D.PROJECTION_PERSPECTIVE), "wrong projection")
		_check(current_scene.samples.visible == (index == 6), "wrong model visibility")
		_check(current_scene.crew.visible == (index in [7, 8]), "wrong crew visibility")
		if index == 6:
			_check(current_scene.samples.get_child_count() == 4, "missing motion sample")
			var light: SpotLight3D = current_scene.samples.get_child(2).get_node("SearchLight")
			_check(light.is_visible_in_tree() and light.shadow_enabled and light.rotation.x < 0.0, "patrol flashlight")
		if index == 7:
			camera.size = 2.8
			key = InputEventKey.new()
			key.keycode = KEY_E
			key.pressed = true
			root.push_input(key)
			await process_frame
		if index in [7, 8]:
			var folder := "salvage_light" if index == 7 else "salvage"
			_check(current_scene.crew.get_child_count() == 6, "missing crew")
			for model in current_scene.crew.get_children():
				_check(model.scene_file_path.contains("/" + folder + "/"), "wrong outfit")
				_check(is_equal_approx(model.rotation_degrees.y, 45.0), "wrong rotation")
	print("parking_assets_test: ", "PASS" if not failures else "FAIL", " / ", obstacles.get_child_count(), " markers, ", surfaces, " surfaces, ", seen.size(), " views")
	quit(1 if failures else 0)


## 공용 장면에 밤 조명이 함께 저장되고 차가운 주광과 따뜻한 국소광이 구분되는지 확인한다.
func _check_lighting(lot: Node3D) -> void:
	var moon: DirectionalLight3D = lot.get_node("Sun")
	_check(moon.shadow_enabled and moon.light_color.b > moon.light_color.r, "cool directional shadow")
	var lamps := lot.find_children("*", "OmniLight3D", true, false)
	_check(lamps.size() == 5, "expected three street lights, gate and door")
	for lamp: OmniLight3D in lamps:
		_check(lamp.light_color.r > lamp.light_color.b and lamp.light_energy > 0, "warm lamp " + lamp.name)
		_check(lamp.omni_range > lamp.position.y and not lamp.shadow_enabled, "local light reaches the road " + lamp.name)
	for i in 3:
		var post: Node3D = lot.get_node("Obstacles/Lamp%d" % i)
		var lamp: OmniLight3D = lot.get_node("StreetLight%d" % (i + 1))
		_check(lamp.position.distance_to(Vector3(post.position.x + 0.93, 4.78, post.position.z)) < 0.02, "offset from post %d" % i)
