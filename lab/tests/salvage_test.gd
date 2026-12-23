extends SceneTree
## --headless --fixed-fps 60 --script res://tests/salvage_test.gd
const Squad := preload("res://scripts/salvage_squad.gd")
var failures := 0
var squad: Squad
var player: CharacterBody3D


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _key(code: Key) -> void:
	var press := InputEventKey.new()
	press.keycode = code
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(2)
	press = press.duplicate()
	press.pressed = false
	Input.parse_input_event(press)
	await _frames(2)


func _run() -> void:
	var select := preload("res://scenes/character_select.tscn").instantiate()
	var linked := 0
	for game in select.game_scenes:
		var world: Node = game.instantiate()
		if world.get_node_or_null("Salvage") is Squad:
			linked += 1
		world.free()
	_check("all %d selectable scenes share the encounter" % linked, linked == select.game_scenes.size() and linked >= 9)
	select.free()
	var main := preload("res://scenes/base_female.tscn").instantiate()
	root.add_child(main)
	squad = main.get_node("Salvage")
	player = main.get_node("Player")
	await _frames(10)
	_check("six hostiles in addition to four targets", squad.members.size() == 6 and main.get_node("Targets").get_child_count() == 4)
	var expected := ["cap_male", "cap_female", "hood_male", "hood_female", "shell_male", "shell_female"]
	for i in expected.size():
		var npc := squad.members[i]
		var rig := npc.get_node("Model") as Skeleton3D
		var mesh := rig.get_node("Outfit") as MeshInstance3D
		var query := PhysicsRayQueryParameters3D.create(npc.home + Vector3.UP * 2, npc.home, 1)
		var hit := npc.get_world_3d().direct_space_state.intersect_ray(query)
		_check(expected[i] + " model, skin, collision", npc.name == StringName(expected[i])
				and rig.scene_file_path.ends_with(expected[i] + ".scn") and rig.get_bone_count() == 50
				and mesh.skin.get_bind_count() == 50 and mesh.mesh.get_surface_count() == (3 if i >= 4 else 2)
				and npc.visible and npc.hp == 2 + i / 2 and hit.get("collider") == npc)
	await _frames(234)
	var patrols := 0
	for npc in squad.members:
		if npc.position.distance_to(npc.home) > 0.15 and not npc.chasing:
			patrols += 1
	_check("patrol count %d, safe start" % patrols, patrols == 6 and squad.health == 100)
	var first := squad.members[0]
	await _key(KEY_F2)
	var paused_at := first.position
	await _frames(46)
	_check("outfit panel suspends movement", squad.suspended and first.position == paused_at)
	await _key(KEY_F2)
	await _key(KEY_F3)
	_check("practice removes collisions", squad.practice and not first.visible and first.collision_layer == 0)
	await _key(KEY_F3)
	_check("encounter restored", not squad.practice and first.visible and first.collision_layer == 1 and squad.remaining == 6)

	# 벽 반대쪽에서 접촉할 수 없고 막힌 길을 돌아간다.
	for npc in squad.members.slice(1):
		for i in npc.max_hp:
			npc.take_hit(npc.position)
	player.global_position = Vector3(-3.44, 0.03, -2.35)
	first.global_position = Vector3(-4.55, 0, -2.35)
	first.take_hit(first.global_position)
	var side := false
	var through_wall := false
	for i in 300:
		await physics_frame
		if first.position.z > -0.75 or first.position.z < -4.25:
			side = true
		if first.position.x < -4 and squad.health < 100 and not side:
			through_wall = true
		if first.position.x > -3.7:
			break
	_check("detour around LowWall2, end %s" % first.position, side and first.position.x > -3.7 and not through_wall)

	squad.reset()
	player.global_position = first.home + Vector3(0, 0.02, 2.6)
	await _frames(31)
	_check("approach and gait", first.chasing and first.position.distance_to(first.home) > 0.5 and first.motion.stride > 0.3)
	for i in 110:
		if first.windup > 0:
			break
		await physics_frame
	_check("warning precedes contact", first.windup > 0 and squad.health == 100)
	player.global_position = Vector3(0, 0.03, 0)
	await _frames(35)
	_check("moving away cancels damage", squad.health == 100)
	first.global_position = Vector3(0, 0, -0.83)
	await _frames(115)
	_check("contact damage once, HP %d" % squad.health, squad.health == 88)
	for npc in squad.members:
		for i in npc.max_hp:
			npc.take_hit(npc.position)
	await _frames(86)
	_check("clear and fall", squad.remaining == 0 and not first.visible and first.collision_layer == 0)
	Input.action_press("debug_reset")
	await _frames(2)
	Input.action_release("debug_reset")
	_check("F9 resets all six", squad.health == 100 and squad.remaining == 6 and first.hp == first.max_hp
			and first.position == first.home and first.visible and first.collision_layer == 1)
	squad.health = 1
	player.global_position = first.home + Vector3(0, 0.03, 0.83)
	await _frames(44)
	_check("regroup at start", squad.regroup > 0 and player.position.length() < 0.1 and squad.health == 100)
	print("RESULT: %d failures" % failures)
	main.free()
	var audio := root.get_node("AudioManager")
	audio.stop_bgm(0.0)
	audio.stop_ambience(0.0)
	await _frames(45)
	quit(1 if failures else 0)
