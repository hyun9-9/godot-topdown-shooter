extends SceneTree
## 두 착장의 뼈대와 스킨, 부위별 두께, 고정 착장 속 어깨 가림을 비교한다.

const Motion := preload("res://scripts/salvage_motion.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("salvage_light_test: ", label)


func _run() -> void:
	for role in ["cap", "hood", "shell"]:
		for sex in ["male", "female"]:
			var key: String = role + "_" + sex
			var original: Skeleton3D = load("res://assets/character/salvage/" + key + ".scn").instantiate()
			var light: Skeleton3D = load("res://assets/character/salvage_light/" + key + ".scn").instantiate()
			root.add_child(original)
			root.add_child(light)
			_compare(key, original, light)
			original.free()
			light.free()
	print("salvage_light_test: ", "FAIL" if failures else "PASS", " / 6 outfits")
	quit(1 if failures else 0)


func _compare(key: String, old: Skeleton3D, new: Skeleton3D) -> void:
	var a: MeshInstance3D = old.get_node("Outfit")
	var b: MeshInstance3D = new.get_node("Outfit")
	_check(old.transform == new.transform and new.get_bone_count() == 50 and b.skin.get_bind_count() == 50, key + " rig")
	for i in 50:
		_check(old.get_bone_name(i) == new.get_bone_name(i) and old.get_bone_parent(i) == new.get_bone_parent(i)
				and old.get_bone_rest(i) == new.get_bone_rest(i) and a.skin.get_bind_bone(i) == b.skin.get_bind_bone(i)
				and a.skin.get_bind_pose(i) == b.skin.get_bind_pose(i), key + " bone " + str(i))
	var before := a.mesh.get_aabb()
	var after := b.mesh.get_aabb()
	_check(before.size.y == after.size.y and is_zero_approx(after.position.y + new.position.y), key + " height or sole")
	_check(after.size.z < before.size.z * 0.93 and after.size.z > before.size.z * 0.75, key + " depth")
	print(key, " depth (mm) ", roundi(before.size.z * 1000), " -> ", roundi(after.size.z * 1000))
	_check(a.mesh.get_surface_count() == b.mesh.get_surface_count(), key + " surface count")
	for i in a.mesh.get_surface_count():
		var part: String = a.mesh.surface_get_name(i)
		var src := a.mesh.surface_get_arrays(i)
		var dst := b.mesh.surface_get_arrays(i)
		_check(b.mesh.surface_get_name(i) == part, key + " material order")
		for field in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
			_check(src[field] == dst[field], key + " skin/color/UV " + part)
		if part == "face":
			_check(src[Mesh.ARRAY_VERTEX] == dst[Mesh.ARRAY_VERTEX], key + " face")
			_check(b.mesh.surface_get_material(i).albedo_texture == a.mesh.surface_get_material(i).albedo_texture, key + " face texture")
			_check(_collar_ok(dst, new), key + " exposed shoulder")
		else:
			_check(src[Mesh.ARRAY_INDEX] == dst[Mesh.ARRAY_INDEX], key + " topology")
			if part == "clothes":
				_geometry(key, src, dst)
			else:
				_check(src[Mesh.ARRAY_VERTEX] == dst[Mesh.ARRAY_VERTEX], key + " lens")
	var baseline := Motion.new(old)
	var walking := Motion.new(new)
	baseline.reset(0.0)
	walking.reset(0.0)
	for frame in 90:
		var reach := smoothstep(50.0, 90.0, frame)
		baseline.animate(1.0 / 60.0, 1.25 * (1.0 - reach), reach, 0.0)
		walking.animate(1.0 / 60.0, 1.25 * (1.0 - reach), reach, 0.0)
		for joint in ["LeftFoot", "RightHand", "Head"]:
			var bone := old.find_bone(joint)
			_check(old.get_bone_global_pose(bone).is_equal_approx(new.get_bone_global_pose(bone)), key + " motion " + joint)


func _collar_ok(data: Array, rig: Skeleton3D) -> bool:
	var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var visible := [rig.find_bone("Head"), rig.find_bone("Neck")]
	if indices.size() < 1000:
		return false
	for i in range(0, indices.size(), 3):
		if bones[indices[i] * 4] not in visible and bones[indices[i+1] * 4] not in visible and bones[indices[i+2] * 4] not in visible:
			return false
	return true


func _geometry(key: String, src: Array, dst: Array) -> void:
	var a: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
	var b: PackedVector3Array = dst[Mesh.ARRAY_VERTEX]
	var seams := {}
	var upper := 0
	var lower := 0
	var split := 0
	for i in a.size():
		if not b[i].is_finite() or seams.get(a[i], b[i]) != b[i]:
			split += 1
		seams[a[i]] = b[i]
		if a[i].distance_to(b[i]) > 0.01:
			if a[i].y > 0.8:
				upper += 1
			if a[i].y < 0.52:
				lower += 1
	_check(split == 0 and upper > 1000 and lower > 1000, "%s: %d splits, upper %d, lower %d" % [key, split, upper, lower])
	var flipped := 0
	var tri: PackedInt32Array = dst[Mesh.ARRAY_INDEX]
	for i in range(0, tri.size(), 3):
		var u := tri[i]
		var v := tri[i+1]
		var w := tri[i+2]
		var first := (a[v] - a[u]).cross(a[w] - a[u])
		var now := (b[v] - b[u]).cross(b[w] - b[u])
		if first.length_squared() > 1.0e-16 and first.dot(now) <= 0.0:
			flipped += 1
	_check(flipped == 0, "%s: %d folded triangles" % [key, flipped])
