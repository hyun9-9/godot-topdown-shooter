extends SceneTree
## 기존 실험실 무기에서 표현 리소스만 분리한다. 실험실 입력, 전역 오디오, 명중 코드는 이관하지 않는다.
## godot --headless --path lab --script "$PWD/tools/resource_export/export_combat.gd" [-- --check]

const BASE := "res://assets/combat/"
const PACK := "res://assets/audio/pack/"
const COUNTS := {"combat/shot": 4, "combat/casing": 4,
	"combat/report": 4, "combat/pass": 2, "combat/brass": 3, "combat/raise": 2,
	"weapon/mag_in": 3, "weapon/mag_out": 3,
	"weapon/charge": 3, "character_hit/body": 4, "surface/metal/impact": 5, "surface/concrete/impact": 5,
	"surface/concrete/walk": 5, "surface/concrete/run": 5}
const SOURCES := ["player", "casing", "impact", "magazine"]
const SCENES := ["muzzle", "casing", "impact", "magazine"]
var game := ProjectSettings.globalize_path("res://../game/").simplify_path()
var check := OS.get_cmdline_user_args().has("--check")
var failed := false


func _initialize() -> void:
	if not FileAccess.file_exists("res://scenes/player.tscn") or not FileAccess.file_exists(game.path_join("project.godot")):
		printerr("Use --path lab in the shared repository")
		quit(1)
		return
	var stamps := {}
	if not check:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BASE))
	for i in SOURCES.size():
		var source: String = "res://scenes/" + SOURCES[i] + ".tscn"
		var path: String = BASE + SCENES[i] + ".scn"
		if not check:
			_bake(source, path)
		stamps[source] = FileAccess.get_sha256(source)
		stamps[path] = FileAccess.get_sha256(path)
		_transfer(path)
	var record := BASE + "source.json"
	if check:
		if not FileAccess.file_exists(record) or JSON.parse_string(FileAccess.get_file_as_string(record)) != stamps:
			failed = true
			printerr("Rebuild combat assets after changing their sources")
	elif not failed:
		var file := FileAccess.open(record, FileAccess.WRITE)
		if not file or not file.store_string(JSON.stringify(stamps, "\t") + "\n"):
			failed = true
	for item in ["shot_fx.gd", "shot_fx.gd.uid", "tracer.gdshader", "tracer.gdshader.uid"]:
		_transfer(BASE + item)
	# 새 장비의 메시·연출은 본편 쪽이 원본이다. 실험실에 독립된 사본을 둔다.
	for local: String in ["character/held.gd", "combat/blast.gd", "combat/contacts.gd"]:
		for ext in ["", ".uid"]:
			var source := game.path_join("src/" + local + ext)
			var target: String = ProjectSettings.globalize_path(BASE + local.get_file() + ext)
			if not check and DirAccess.copy_absolute(source,target) != OK:
				failed = true
			if not FileAccess.file_exists(source) or FileAccess.get_sha256(source) != FileAccess.get_sha256(target):
				failed = true
				printerr("Combat preview mismatch ", local)
	for name: String in COUNTS:
		for n in range(1, COUNTS[name] + 1):
			var sound := PACK + name + "/%02d.wav" % n
			_transfer(sound)
			_transfer(sound + ".import")
	print("Combat sync: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _transfer(source: String) -> void:
	var target := game.path_join(source.trim_prefix("res://"))
	if not check:
		DirAccess.make_dir_recursive_absolute(target.get_base_dir())
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(source), target) != OK:
			failed = true
	if not FileAccess.file_exists(source) or not FileAccess.file_exists(target) or FileAccess.get_sha256(source) != FileAccess.get_sha256(target):
		printerr("Combat asset mismatch ", source)
		failed = true


func _bake(source: String, path: String) -> void:
	var model := (load(source) as PackedScene).instantiate()
	if model.has_node("Weapon/Muzzle"):
		var tip := model.get_node("Weapon/Muzzle")
		tip.get_parent().remove_child(tip)
		model.free()
		model = tip
		tip.position = Vector3.ZERO
		for part in tip.find_children("*", "", true, false):
			part.owner = tip
		var smoke: CPUParticles3D = tip.get_node("Smoke")
		smoke.one_shot = true
		smoke.explosiveness = 0.95
		smoke.lifetime = 0.32
		smoke.amount = 6
		smoke.scale_amount_max = 1.05
		smoke.mesh.material.albedo_color.a = 0.2
		tip.get_node("Flash").show()
		tip.get_node("Flash/Light").omni_range = 2.8
	elif model is RigidBody3D:
		# 시야와 탄 충돌 검사에 탄피가 끼어들지 않는다.
		model.collision_layer = 0
		model.collision_mask = 1
		model.continuous_cd = true
	model.set_script(null)
	model.scene_file_path = ""
	var packed := PackedScene.new()
	if packed.pack(model) != OK or ResourceSaver.save(packed, path, ResourceSaver.FLAG_COMPRESS) != OK:
		failed = true
		printerr("Cannot bake ", path)
	model.free()
