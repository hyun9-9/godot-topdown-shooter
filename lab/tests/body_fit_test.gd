extends SceneTree
## godot --headless --path lab --fixed-fps 60 --script res://tests/body_fit_test.gd
const Assembly := preload("res://scripts/character_assembly.gd")
const Fit := preload("res://scripts/body_fit.gd")
const Style := preload("res://scripts/civilian_style.gd")
const Profile := preload("res://tools/bodykit/limb_profile.gd")
const Pose := preload("res://tools/soldier_pose.gd")
var failures := 0
var count := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _open(sex: String) -> Assembly:
	var scene := load("res://scenes/base_" + sex + ".tscn") as PackedScene
	var map := scene.instantiate()
	var player := map.get_node("Player")
	map.remove_child(player)
	map.free()
	root.add_child(player)
	player.set_physics_process(false)
	player.get_node("Weapon").set_physics_process(false)
	return player.get_node("Assembly")


func _run() -> void:
	Assembly.remember = false
	for sex in ["male", "female"]:
		var a := _open(sex)
		var rig := a.skeleton
		var original := a.body.mesh
		var panel := get_first_node_in_group("outfit_panel")
		_check(rig.get_bone_count() == 65 and a.build == "normal", sex + " default")
		_check(not a.set_build("unknown") and a.build == "normal", "invalid build rejected")
		for build in Fit.BUILDS:
			panel._build_buttons[build].pressed.emit()
			_check(a.build == build and a.skeleton == rig and panel._build_buttons[build].button_pressed, "switch " + build)
			_check(a.body.mesh == Fit.fit(original, build, "body"), "body " + build)
			for outfit in ["basic", "trooper"]:
				_check(a.wear_set(outfit), outfit)
				if sex == "female" and outfit == "basic":
					_check_wrist(a.worn.top.mesh.mesh, a.worn.gloves.mesh.mesh)
				if outfit == "basic" and build == "normal":
					_check_soles(a.worn.shoes.mesh.mesh)
				if outfit == "basic" and build in ["chubby", "heavy"]:
					_check_profile(a.worn.top.mesh.mesh, a.worn.bottom.mesh.mesh, build)
				for slot in a.worn:
					var part: Dictionary = a.worn[slot]
					var node: MeshInstance3D = part.mesh
					var source: ArrayMesh = part.original
					_check(node.mesh == Fit.fit(source, build, slot) and node.get_node(node.skeleton) == rig,
							"%s %s %s" % [sex, build, slot])
					if slot == "bottom" and outfit == "basic":
						var thigh := _width(a.body.mesh, 0.17)
						var pants := _width(node.mesh, 0.17)
						_check(pants > thigh and pants < thigh + 0.03, "%s %s thigh clearance" % [sex, build])
						if build == "normal":
							_check(absf(thigh - 0.160) < 0.004 and absf(pants - 0.175) < 0.004, sex + " normal thigh width")
						var ratio := _width(node.mesh, 0.42) / _width(node.mesh, 0.31)
						print(sex, " ", build, " calf/knee ", snappedf(ratio, 0.001))
						_check(ratio > 0.74 and ratio < 1.25, "no sharp bulge at knee")
					count += 1
			_check(a.wear_set("armored") and a.worn.size() == 6 and not a.hair.visible, "armored")
			_check(a.wear_set("civilian") and a.hair.visible and a.worn.size() == 3, "civilian")
			var shirt: MeshInstance3D = a.worn.top.mesh
			var tint: Color = shirt.material_override.get_shader_parameter("tint")
			_check(tint.is_equal_approx(Color(Style.TINT.basic_shirt)), "civilian shirt color")
			var short_hem := shirt.mesh
			a.wear("cargo_trousers")
			_check(shirt.mesh != short_hem and shirt.mesh.get_aabb().position.y < 0.76, "cargo hem")
			a.wear("basic_pants")
			a.wear("belt")
			_check(shirt.mesh == short_hem and is_zero_approx(shirt.material_override.get_shader_parameter("ease")), "belt clearance")
			a.set_build("normal")
			_check(a.worn.has("belt") and a.body.mesh == original, "retain items and restore normal")
		a.reset_outfit()
		_check(a.worn.is_empty() and not a.hair.visible, "base preset restored")
		a.get_parent().free()
		await process_frame
	_check(count == 130, "expected 130 parts")
	_save_roundtrip()
	await process_frame
	print("body_fit_test: %s (%d parts, %d failures)" % ["PASS" if failures == 0 else "FAIL", count, failures])
	quit(0 if failures == 0 else 1)


## 선 자세로 되돌렸을 때 고무창을 표시하는 UV가 발등까지 오르지 않아야 한다.
func _check_soles(shoes: ArrayMesh) -> void:
	var arrays := shoes.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var names: PackedStringArray = shoes.get_meta("bones")
	var up := Vector2(0, 1).rotated(deg_to_rad(Pose.LEG_SPREAD_DEG))
	for side in [-1, 1]:
		var foot := names.find("LeftFoot" if side > 0 else "RightFoot")
		var low := INF
		var high := -INF
		var upper := INF
		for i in points.size():
			var p := points[i]
			if p.x * side < 0:
				continue
			var y := Vector2(absf(p.x), p.y).dot(up)
			low = minf(low, y)
			if uv[i].x > 0.5:
				high = maxf(high, y)
				_check(bones[4 * i] == foot and is_equal_approx(weights[4 * i], 1.0), "rigid sole")
			else:
				upper = minf(upper, y)
		_check(absf(high - low - 0.020) < 0.002 and absf(upper - high) < 0.001, "level rubber sole")


## 같은 설계 자세에서 배의 돌출과 허리 뒤쪽이 파인 깊이를 잰다.
func _check_profile(shirt: ArrayMesh, pants: ArrayMesh, build: String) -> void:
	var abdomen := -INF
	var lumbar := INF
	var seat := INF
	for p: Vector3 in shirt.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if p.y > 0.82 and p.y < 0.92:
			abdomen = maxf(abdomen, p.z)
			lumbar = minf(lumbar, p.z)
	for p: Vector3 in pants.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if p.y > 0.62 and p.y < 0.74:
			seat = minf(seat, p.z)
	var target := 0.23 if build == "heavy" else 0.20
	_check(absf(abdomen - target) < 0.012, build + " abdomen")
	_check(is_finite(lumbar - seat) and lumbar - seat < 0.080, build + " lumbar profile")


## 손등이 소매를 뚫거나 장갑 엄지 안쪽으로 배경이 보이던 단면을 검사한다.
func _check_wrist(shirt: ArrayMesh, gloves: ArrayMesh) -> void:
	var cuff := shirt.generate_triangle_mesh()
	var lining := gloves.generate_triangle_mesh()
	for side in [-1, 1]:
		var skin := Vector3(side * 0.610, 1.168, -0.084)
		_check(not cuff.intersect_segment(skin + Vector3(0, 0.03, -0.035), skin).is_empty(), "cuff covers wrist")
		var center := Vector3(side * 0.646, 1.135, -0.048)
		for i in 12:
			var angle := TAU * i / 12
			var outside := center + Vector3(0, cos(angle), sin(angle)) * 0.2
			_check(not lining.intersect_segment(outside, center).is_empty(), "glove lining")


## 설계 자세에서 다리 축을 직각으로 자른 단면의 실제 좌우 폭.
func _width(mesh: ArrayMesh, at: float) -> float:
	var arrays := mesh.surface_get_arrays(0)
	var p: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var low := INF
	var high := -INF
	for i in range(0, indices.size(), 3):
		for edge in 3:
			var a := p[indices[i + edge]]
			var b := p[indices[i + (edge + 1) % 3]]
			if a.x < 0.0 or b.x < 0.0:
				continue
			var u := Vector2(a.x, a.y) - Profile.HIP
			var v := Vector2(b.x, b.y) - Profile.HIP
			var s := u.dot(Profile.DOWN)
			var t := v.dot(Profile.DOWN)
			if (s > at) == (t > at):
				continue
			var w := u.lerp(v, inverse_lerp(s, t, at)).dot(Profile.OUT)
			low = minf(low, w)
			high = maxf(high, w)
	return high - low


func _save_roundtrip() -> void:
	# 실행 중인 사용자의 착장 저장소와 분리한 테스트 파일을 쓴다.
	Assembly.save_path = "user://body_fit_test_%d.json" % OS.get_process_id()
	Assembly.remember = true
	var legacy := {"res://assets/character/presets/base_male.json": {"top": "basic_shirt"}}
	var file := FileAccess.open(Assembly.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(legacy))
	file.close()
	var a := _open("male")
	_check(a.worn.size() == 1 and a.build == "normal", "old save")
	a.set_build("slim")
	a.wear_set("armored")
	a.get_parent().free()
	var b := _open("male")
	_check(b.build == "slim" and b.civilian_style and b.worn.size() == 6, "saved build and outfit")
	b.take_off("head")
	_check(b.hair.visible, "hair restored")
	b.get_parent().free()
	var other := _open("female")
	_check(other.build == "normal" and other.worn.is_empty(), "independent profiles")
	other.get_parent().free()
	Assembly.remember = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Assembly.save_path))
	Assembly.save_path = Assembly.SAVE_PATH
