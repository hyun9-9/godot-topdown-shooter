extends SceneTree
## 실험실의 폐공단 회수반 고정 착장 6종에서 경량형을 만들어 두 프로젝트에 배포한다.
## godot --headless --path lab --script "$PWD/tools/resource_export/export_salvage.gd" [-- --check]

const ORIGINAL := "res://assets/character/salvage/"
const LIGHT := "res://assets/character/salvage_light/"
const MOTION := "res://scripts/salvage_motion.gd"
const STEP := 0.0005
enum Part { COAT, ARM, LEG, HEAD, HOOD }

var check := OS.get_cmdline_user_args().has("--check")
var game := ProjectSettings.globalize_path("res://../game").simplify_path()
var shoulder: Vector3
var wrist: Vector3
var knee: Vector3
var ankle: Vector3
var failed := false


func _initialize() -> void:
	if not FileAccess.file_exists(MOTION) or not FileAccess.file_exists(game.path_join("project.godot")):
		printerr("Run from the repository with --path lab")
		quit(1)
		return
	var manifest := {}
	if not check:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(LIGHT))
		DirAccess.make_dir_recursive_absolute(_target(""))
	for sex in ["male", "female"]:
		var face: String = "assets/character/body/" + sex + "_albedo.res"
		_verify_pair("res://" + face, game.path_join(face))
		for role in ["cap", "hood", "shell"]:
			var file: String = role + "_" + sex + ".scn"
			var source := ORIGINAL + file
			var result := LIGHT + file
			if not check and not _build(source, result):
				printerr("Cannot build ", result)
				quit(1)
				return
			manifest[source] = FileAccess.get_sha256(source)
			manifest[result] = FileAccess.get_sha256(result)
			_sync(result, file)
	_sync(LIGHT + "carton.tscn", "carton.tscn")
	_sync(MOTION, "motion.gd")
	_sync(MOTION + ".uid", "motion.gd.uid")
	var record := LIGHT + "source.json"
	if check:
		if not FileAccess.file_exists(record) or JSON.parse_string(FileAccess.get_file_as_string(record)) != manifest:
			printerr("Salvage model changed. Regenerate the light outfits.")
			failed = true
	elif not failed:
		var out := FileAccess.open(record, FileAccess.WRITE)
		if out == null or not out.store_string(JSON.stringify(manifest, "\t") + "\n"):
			failed = true
	print("Salvage sync: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _target(file: String) -> String:
	return game.path_join(LIGHT.trim_prefix("res://")) + file


func _verify_pair(source: String, target: String) -> void:
	if not FileAccess.file_exists(source) or not FileAccess.file_exists(target) or FileAccess.get_sha256(source) != FileAccess.get_sha256(target):
		printerr("Different or missing asset: ", source, " / ", target)
		failed = true


func _sync(source: String, file: String) -> void:
	var target := _target(file)
	if not check and DirAccess.copy_absolute(ProjectSettings.globalize_path(source), target) != OK:
		printerr("Failed to copy ", source)
		failed = true
	_verify_pair(source, target)


func _build(source: String, result: String) -> bool:
	var rig := (load(source) as PackedScene).instantiate() as Skeleton3D
	var outfit: MeshInstance3D = rig.get_node("Outfit")
	var mesh := outfit.mesh as ArrayMesh
	var light := ArrayMesh.new()
	# Outfit 자세에서 팔은 아래로 벌어져 있다. 좌우 대칭인 뼈의 정지 위치를 사용한다.
	shoulder = rig.get_bone_global_rest(rig.find_bone("LeftArm")).origin
	wrist = rig.get_bone_global_rest(rig.find_bone("LeftHand")).origin
	ankle = rig.get_bone_global_rest(rig.find_bone("LeftFoot")).origin
	knee = rig.get_bone_global_rest(rig.find_bone("LeftLeg")).origin
	var regions: Array[Part] = []
	for i in rig.get_bone_count():
		var name := String(rig.get_bone_name(i))
		if name == "Head":
			regions.append(Part.HOOD if source.get_file().begins_with("hood_") else Part.HEAD)
		elif name.contains("Arm") or name.contains("Hand"):
			regions.append(Part.ARM)
		elif name.ends_with("Leg") or name.ends_with("Foot"):
			regions.append(Part.LEG)
		else:
			regions.append(Part.COAT)
	for surface in mesh.get_surface_count():
		var data := mesh.surface_get_arrays(surface)
		var part := mesh.surface_get_name(surface)
		if part == "face":
			_hide_shoulders(data, rig)
		if part == "clothes" and not _fit(data, regions):
			rig.free()
			return false
		light.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		light.surface_set_name(surface, part)
		light.surface_set_material(surface, mesh.surface_get_material(surface))
	outfit.mesh = light
	rig.scene_file_path = ""
	var packed := PackedScene.new()
	var ok := packed.pack(rig) == OK and ResourceSaver.save(packed, result, ResourceSaver.FLAG_COMPRESS) == OK
	print(source.get_file(), " depth ", snappedf(mesh.get_aabb().size.z, 0.001), " -> ", snappedf(light.get_aabb().size.z, 0.001))
	rig.free()
	return ok


## 원본의 face에는 재킷 속 어깨까지 남아 있다. 목이나 머리에 닿는 삼각형만 그린다.
## 얼굴의 위치와 UV, 가중치는 그대로여서 남녀 모두 기존 표정과 목의 이음새를 유지한다.
func _hide_shoulders(data: Array, rig: Skeleton3D) -> void:
	var head := rig.find_bone("Head")
	var neck := rig.find_bone("Neck")
	var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
	var triangles: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var keep := PackedInt32Array()
	for first in range(0, triangles.size(), 3):
		for j in 3:
			var joint := bones[triangles[first + j] * 4]
			if joint == head or joint == neck:
				keep.append_array(triangles.slice(first, first + 3))
				break
	data[Mesh.ARRAY_INDEX] = keep


func _fit(data: Array, regions: Array[Part]) -> bool:
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var tangents: PackedFloat32Array = data[Mesh.ARRAY_TANGENT] if data[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
	# 원본 내보내기는 가장 큰 가중치부터 네 개를 저장한다. 같은 위치의 모서리는 함께 움직인다.
	for i in vertices.size():
		var part := regions[bones[i * 4]]
		if part == Part.HEAD:
			continue
		var p := vertices[i]
		var j := Basis(_slope(p, Vector3.RIGHT, part), _slope(p, Vector3.UP, part), _slope(p, Vector3.BACK, part))
		if j.determinant() <= 0.0:
			printerr("Inverted deformation at ", p)
			return false
		vertices[i] = _shape(p, part)
		var normal := (j.inverse().transposed() * normals[i]).normalized()
		normals[i] = normal
		if not tangents.is_empty():
			var t := j * Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])
			t = (t - normal * normal.dot(t)).normalized()
			for axis in 3:
				tangents[i * 4 + axis] = t[axis]
	data[Mesh.ARRAY_VERTEX] = vertices
	data[Mesh.ARRAY_NORMAL] = normals
	if not tangents.is_empty():
		data[Mesh.ARRAY_TANGENT] = tangents
	return true


func _slope(p: Vector3, axis: Vector3, part: Part) -> Vector3:
	var offset := axis * STEP
	return (_shape(p + offset, part) - _shape(p - offset, part)) / (2.0 * STEP)


func _shape(p: Vector3, part: Part) -> Vector3:
	var side := signf(p.x)
	var local := Vector3(absf(p.x), p.y, p.z)
	if part == Part.HOOD:
		# 어깨끈이 안으로 옮겨지는 만큼 후드 아래 접힌 가장자리만 좁힌다.
		var edge := smoothstep(0.11, 0.20, local.x) * (1.0 - smoothstep(1.27, 1.40, p.y))
		return Vector3(p.x * (1.0 - 0.082 * edge), p.y, p.z)
	if part == Part.ARM:
		# 어깨에서 손목으로 이어지는 축에 수직인 방향으로 소매를 좁힌다. 장갑은 그대로 둔다.
		var axis := wrist - shoulder
		var along := (local - shoulder).dot(axis) / axis.length_squared()
		var center := shoulder + axis * along
		var sleeve := 1.0 - smoothstep(0.72, 1.0, along)
		local = local.lerp(center, 0.21 * sleeve)
		local.x -= 0.022 * (1.0 - smoothstep(0.0, 0.62, along))
		return Vector3(side * local.x, local.y, local.z)
	# 겉옷과 배낭에 같은 변형을 적용해 벨트와 가방끈이 떨어지지 않게 한다.
	var collar := smoothstep(1.10, 1.28, p.y)
	var coat := Vector3(p.x * lerpf(0.86, 1.0, collar), p.y, p.z * lerpf(0.83, 1.0, collar))
	if part == Part.COAT:
		return coat
	# 다리는 안쪽 솔기와 허리에서 몸통에 이어 붙이고 밑창과 발목의 접점을 보존한다.
	var level := clampf(inverse_lerp(ankle.y, knee.y, p.y), 0.0, 1.0)
	var center := ankle.lerp(knee, level)
	var taper := smoothstep(0.12, 0.23, p.y)
	var leg := Vector3(
		lerpf(p.x, side * center.x, 0.22 * taper * smoothstep(0.0, 0.07, local.x)),
		p.y, lerpf(p.z, center.z, 0.19 * taper))
	return leg.lerp(coat, smoothstep(0.46, 0.61, p.y))
