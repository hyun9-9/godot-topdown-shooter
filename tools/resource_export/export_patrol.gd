extends SceneTree
## 실험실 기본 Trooper에 맞춘 보행과 조준, 양손 IK를 미리 계산해 주차장 순찰에 사용한다.
## godot --headless --path lab --script "$PWD/tools/resource_export/export_patrol.gd" [-- --check]

const BASE := "res://assets/patrol/"
const BODY := "res://assets/character/claude_trooper/body.res"
const RIG := "res://assets/character/skeleton.scn"
const SOURCE := "res://scenes/claude_trooper.tscn"
const OUTPUTS := ["skin.res", "rifle.res", "motion.res"]
const INPUTS := [SOURCE, BODY, RIG, "res://assets/anim/rifle_locomotion.res",
		"res://scripts/charkit_character.gd", "res://scripts/charkit_rifle_hands.gd",
		"res://scripts/character_anim.gd", "res://scripts/aim_offset_modifier.gd",
		"res://scenes/player.tscn", "res://scenes/character.tscn", "res://tools/soldier_pose.gd"]
const ARMS := ["LeftArm", "LeftForeArm", "LeftHand", "RightArm", "RightForeArm", "RightHand"]
var check := OS.get_cmdline_user_args().has("--check")
var game := ProjectSettings.globalize_path("res://../game").simplify_path()
var character
var skeleton: Skeleton3D
var player: AnimationPlayer


func _initialize() -> void:
	_export.call_deferred()


func _export() -> void:
	if not FileAccess.file_exists(SOURCE) or not FileAccess.file_exists(game.path_join("project.godot")):
		printerr("Run from the repository with --path lab")
		quit(1)
		return
	if not check and not _bake():
		printerr("Bake failed")
		quit(1)
		return
	var ok := true
	var manifest := _fingerprints()
	var record := BASE + "source.json"
	if check:
		if JSON.parse_string(FileAccess.get_file_as_string(record)) != manifest:
			printerr("Stale source or baked motion. Rebuild patrol assets.")
			ok = false
	else:
		var out := FileAccess.open(record, FileAccess.WRITE)
		out.store_string(JSON.stringify(manifest, "\t") + "\n")
		out.close()
	for file in [BODY, RIG, BASE + "trooper.tscn", BASE + "trooper.gd", BASE + "trooper.gd.uid",
			BASE + "skin.res", BASE + "rifle.res", BASE + "motion.res", BASE + "search_light.tscn"]:
		var target := game.path_join(file.trim_prefix("res://"))
		if not check:
			DirAccess.make_dir_recursive_absolute(target.get_base_dir())
			if DirAccess.copy_absolute(ProjectSettings.globalize_path(file), target) != OK:
				printerr("Copy failed ", target)
				ok = false
		if not FileAccess.file_exists(target) or FileAccess.get_sha256(file) != FileAccess.get_sha256(target):
			printerr("Different or missing patrol asset ", file)
			ok = false
	print("Patrol sync: ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _fingerprints() -> Dictionary:
	var data := {}
	for file in INPUTS:
		data[file] = FileAccess.get_sha256(file)
	for file in OUTPUTS:
		data[BASE + file] = FileAccess.get_sha256(BASE + file)
	return data


func _bake() -> bool:
	# 원본 캐릭터 조립 코드가 적용된 뒤의 스킨과 애니메이션을 읽는다.
	var scene := (load(SOURCE) as PackedScene).instantiate()
	var actor := scene.get_node("Player")
	scene.remove_child(actor)
	scene.free()
	actor.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(actor)
	character = actor.get_node("Character")
	skeleton = character.get_node("Model/Skeleton3D")
	player = character.get_node("AnimationPlayer")
	character.tree.active = false
	actor.aim_point = actor.get_node("Weapon/Muzzle").global_position + Vector3.FORWARD * 10.0
	var body: MeshInstance3D = skeleton.get_node("CharkitBody")
	var gun: MeshInstance3D = character.get_node("Rifle/Visual")
	var rifle := gun.mesh.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as ArrayMesh
	var motion := AnimationLibrary.new()
	motion.set_meta("walk_speed", character.standing_rows[0].y)
	for alert in [false, true]:
		for moving in [false, true]:
			var clip := _sample("walk_forward" if moving else "idle_aiming", alert)
			var name := "walk" if moving else "idle"
			motion.add_animation(name + ("_aim" if alert else ""), clip)
	var ok := true
	for pair in [[body.skin, "skin.res"], [rifle, "rifle.res"], [motion, "motion.res"]]:
		var error := ResourceSaver.save(pair[0], BASE + pair[1], ResourceSaver.FLAG_COMPRESS)
		if error != OK:
			printerr(pair[1], " ", error_string(error))
			ok = false
	print("Trooper: ", skeleton.get_bone_count(), " bones, ", body.skin.get_bind_count(),
			" binds, ", motion.get_animation_list(), " / ", motion.get_meta("walk_speed"), " m/s")
	actor.free()
	return ok


func _sample(name: String, alert: bool) -> Animation:
	# 자세와 보폭은 실험실 원본 그대로 두고 보정이 필요한 팔 여섯 뼈와 소총만 다시 샘플링한다.
	var clip: Animation = player.get_animation(name).duplicate(true)
	clip.loop_mode = Animation.LOOP_LINEAR
	var ids := PackedInt32Array()
	var tracks := PackedInt32Array()
	for part in ARMS:
		var bone: String = "mixamorig_" + part
		var path := NodePath("Skeleton3D:" + bone)
		var old := clip.find_track(path, Animation.TYPE_ROTATION_3D)
		if old != -1:
			clip.remove_track(old)
		ids.append(skeleton.find_bone(bone))
	for id in ids:
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath("Skeleton3D:" + skeleton.get_bone_name(id)))
		tracks.append(track)
	var pos := clip.add_track(Animation.TYPE_POSITION_3D)
	var rot := clip.add_track(Animation.TYPE_ROTATION_3D)
	clip.track_set_path(pos, ^"Rifle")
	clip.track_set_path(rot, ^"Rifle")
	var hands := skeleton.get_node("CharkitRifleHands")
	hands._process(4.0)
	var grip_shift: Vector3 = hands.stand_shift
	character.lowered = 0.0 if alert else 0.66
	character.aim_offset.lower = character.lowered
	var samples := roundi(clip.length * 30.0)
	player.play(name)
	for frame in range(samples + 1):
		var time := clip.length * frame / samples
		skeleton.reset_bone_poses()
		player.seek(0.0 if frame == samples else time, true)
		character.aim_offset._process_modification()
		character._update_rifle()
		hands.stand_shift = _fit_grip(grip_shift, hands.left_grip)
		hands._written = Vector3.INF
		hands._process_modification()
		for k in ids.size():
			clip.rotation_track_insert_key(tracks[k], time, skeleton.get_bone_pose_rotation(ids[k]))
		clip.position_track_insert_key(pos, time, character.rifle.position)
		clip.rotation_track_insert_key(rot, time, character.rifle.quaternion)
	hands.stand_shift = grip_shift
	return clip


func _fit_grip(shift: Vector3, grip: Vector3) -> Vector3:
	# 보행 중 어깨가 뒤로 빠지면 총을 약간 당긴다. 팔 길이는 바꾸지 않는다.
	var arm: Array[Vector3] = []
	for bone in ["LeftArm", "LeftForeArm", "LeftHand"]:
		var joint := skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_" + bone))
		arm.append(character.model.transform * skeleton.transform * joint.origin)
	var reach := (arm[0].distance_to(arm[1]) + arm[1].distance_to(arm[2])) * 0.991
	var twist := Basis(Vector3.UP, character.rifle.rotation.y)
	var offset: Vector3 = character.rifle.transform * grip + twist * shift - arm[0]
	return shift + twist.inverse() * (offset.limit_length(reach) - offset)
