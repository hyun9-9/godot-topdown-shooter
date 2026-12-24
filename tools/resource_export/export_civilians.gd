extends SceneTree
## 원본 인체와 장비는 lab에서, 공통 착장과 체형 규칙은 game에서 가져온다.
## godot --headless --path lab --script "$PWD/tools/resource_export/export_civilians.gd"
## 마지막에 -- --check 를 붙이면 파일을 쓰지 않고 검사한다.

const ROOT := "res://assets/character/"
const SOURCE := "res://assets/mixamo/x_bot.fbx"
const SEXES := ["male", "female"]
const GAME_RULES := {
	"body_fit.gd": "scripts/body_fit.gd",
	"civilian_style.gd": "scripts/civilian_style.gd",
	"garment.gdshader": "shaders/garment.gdshader",
}
var _check := OS.get_cmdline_user_args().has("--check")
var target := ProjectSettings.globalize_path("res://../game/").simplify_path()
var _shapes := {}
var _fit: GDScript


func _initialize() -> void:
	if not FileAccess.file_exists(SOURCE) or not FileAccess.file_exists(target.path_join("project.godot")):
		printerr("Run from the repository with --path lab")
		quit(1)
		return
	quit(0 if _export() else 1)


func _export() -> bool:
	for file in GAME_RULES:
		if not _sync(target.path_join("src/character/" + file), ProjectSettings.globalize_path("res://" + GAME_RULES[file])):
			return false
	_fit = load(target.path_join("src/character/body_fit.gd"))
	if not _fit:
		return false
	if not _skeleton(ROOT + "skeleton.scn") or not _copy(ROOT + "skeleton.scn"):
		return false
	if not _copy("res://tools/soldier_pose.gd", "src/character/soldier_pose.gd"):
		return false
	if not _copy("res://shaders/character_layer.gdshader", "src/character/character_layer.gdshader"):
		return false
	for sex in SEXES:
		for suffix in [".res", "_albedo.res"]:
			if not _copy(ROOT + "body/" + sex + suffix):
				return false
		_bake(ROOT + "body/" + sex + ".res")
	var catalog := Resource.new()
	var folder := ROOT + "clothing/"
	var slots: Array = _read(folder + "slots.json")["slots"]
	var items := {}
	for id in DirAccess.get_directories_at(folder):
		var base := folder + id + "/"
		var entry := _read(base + "item.json")
		if entry.is_empty() or entry.get("name") != id:
			printerr("Invalid item definition ", id)
			return false
		for sex in SEXES:
			for field in ["mesh", "mask"]:
				if not _copy(base + entry[field][sex]):
					return false
			if not _fit.fixed(entry.slot):
				_bake(base + entry.mesh[sex])
		for field in ["albedo", "thumbnail"]:
			if entry.has(field) and not _copy(base + entry[field]):
				return false
		items[id] = entry
	# JSON의 항목과 부위 정의를 묶어 내보낸 게임에서도 폴더 검색 없이 쓴다.
	catalog.set_meta("items", items)
	catalog.set_meta("slots", slots)
	var fits := Resource.new()
	fits.set_meta("shapes", _shapes)
	print("Prepared %d body and garment shapes" % _shapes.size())
	if _check:
		var saved_fits := load(ROOT + "fits.res")
		var saved_catalog := load(ROOT + "catalog.tres")
		if not saved_fits or saved_fits.get_meta("shapes") != _shapes:
			printerr("Stale body or clothing shapes")
			return false
		if not saved_catalog or saved_catalog.get_meta("items") != items or saved_catalog.get_meta("slots") != slots:
			printerr("Stale wardrobe catalog")
			return false
	else:
		if ResourceSaver.save(fits, ROOT + "fits.res", ResourceSaver.FLAG_COMPRESS) != OK:
			return false
		if ResourceSaver.save(catalog, ROOT + "catalog.tres") != OK:
			return false
	if not _copy(ROOT + "fits.res") or not _copy(ROOT + "catalog.tres"):
		return false
	for id in DirAccess.get_directories_at(target.path_join("assets/character/clothing")):
		if not items.has(id):
			printerr("Unregistered game item, add its definition and sources to lab: ", id)
			return false
	print("Exported %d clothing items and %d slots" % [items.size(), slots.size()])
	print("Civilian sync: ", "CHECK PASS" if _check else "OK")
	return true


func _bake(path: String) -> void:
	var mesh := load(path) as ArrayMesh
	for build in _fit.BUILDS:
		if build != "normal":
			_shapes[path + ":" + build] = _fit.sculpt(mesh, build)


func _read(path: String) -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


func _copy(source: String, destination := "") -> bool:
	var out := target.path_join(destination if destination else source.trim_prefix("res://"))
	return _sync(ProjectSettings.globalize_path(source), out)


func _sync(source: String, out: String) -> bool:
	if not FileAccess.file_exists(source):
		printerr("Missing source ", source)
		return false
	if FileAccess.file_exists(out) and FileAccess.get_sha256(source) == FileAccess.get_sha256(out):
		return true
	if _check:
		printerr("Out of sync: ", source, " -> ", out)
		return false
	if DirAccess.make_dir_recursive_absolute(out.get_base_dir()) != OK:
		return false
	if DirAccess.copy_absolute(source, out) != OK:
		printerr("Cannot copy ", source)
		return false
	return true


func _skeleton(path: String) -> bool:
	var model := (load(SOURCE) as PackedScene).instantiate()
	var source: Skeleton3D = model.get_node("Skeleton3D")
	var rig := Skeleton3D.new()
	rig.name = "Skeleton3D"
	rig.motion_scale = source.motion_scale
	for i in source.get_bone_count():
		rig.add_bone(source.get_bone_name(i))
		rig.set_bone_parent(i, source.get_bone_parent(i))
		rig.set_bone_rest(i, source.get_bone_rest(i))
	rig.reset_bone_poses()
	if _check or FileAccess.file_exists(path):
		var saved := load(path) as PackedScene if FileAccess.file_exists(path) else null
		var other := saved.instantiate() as Skeleton3D if saved else null
		var same := other != null and other.get_bone_count() == rig.get_bone_count() and \
				is_equal_approx(other.motion_scale, rig.motion_scale) and other.transform == rig.transform
		for i in rig.get_bone_count():
			same = same and other.get_bone_name(i) == rig.get_bone_name(i) and \
					other.get_bone_parent(i) == rig.get_bone_parent(i) and \
					other.get_bone_rest(i).is_equal_approx(rig.get_bone_rest(i)) and \
					other.get_bone_pose(i).is_equal_approx(rig.get_bone_pose(i))
		if other:
			other.free()
		if same or _check:
			model.free()
			rig.free()
			if not same:
				printerr("Stale skeleton")
			return same
	print("Skeleton bones ", rig.get_bone_count())
	var packed := PackedScene.new()
	var ok := packed.pack(rig) == OK and ResourceSaver.save(packed, path) == OK
	model.free()
	rig.free()
	return ok
