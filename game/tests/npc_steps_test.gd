extends "res://tests/walkthrough_test.gd"
const Sweep := preload("res://src/neighborhood/sweep.gd")


func run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	scene = current_scene
	house = scene.building
	hero = house.resident
	eye = scene.get_node("QuarterCamera")
	scene.practice("family")
	verify(house.level == 3, "family practice starts at 301")
	scene.get_node("LocalPlayer").set_physics_process(false)
	scene.map.patrol.watch(null)
	house.show_floor(3, Vector3(-3.98, 0, 1.25))
	hero.look_direction = Vector3.FORWARD
	var world := house.district
	var family := house._family[0] as Node3D
	var prev := family.position
	var turns := [false, false]
	world.order_evacuation(world.people[0], 1)
	for tick in 1088:
		await physics_frame
		if not is_instance_valid(family):
			verify(false, "family replaced")
			quit(1)
			return
		var p := family.position
		verify(p.distance_to(prev) < 0.097, "relative jumped %s -> %s" % [prev, p])
		prev = p
		if p.z < -22.52 and p.x > -4 and p.x < -3.7:
			if absf(p.y - 4.8) < 0.05:
				turns[0] = true
			if absf(p.y - 1.6) < 0.05:
				turns[1] = true
		if tick == 326:
			house.show_floor(2, Vector3(-3.98, 0, 1.25))
		if tick == 704:
			house.show_floor(1, Vector3(-3.98, 0, 1.25))
	verify(turns == [true, true], "both landings")
	verify(family == house._family[0] and prev.distance_to(House.BASE + house._seat(0)) < 0.08, "resident settles")
	scene.practice("indoor")
	key(KEY_E)
	verify(not house.district.rooms[1].open, "stay hidden during raid")
	world = house.district
	var squad := house.sweep
	for tick in 1250:
		await physics_frame
		if squad.patrol and squad.patrol.guards[0].stair_walking:
			break
	if squad.patrol == null or squad.patrol.guards.size() != 2:
		verify(false, "two guards expected")
		quit(1)
		return
	var lead := squad.patrol.guards[0]
	var cover := squad.patrol.guards[1]
	var ammo := lead.marksman.gun.ammo
	var saw_turn := false
	var saved := false
	prev = lead.position
	for tick in 510:
		await physics_frame
		var pos := lead.position
		verify(pos.distance_to(prev) < 0.082, "scout jumped %s -> %s" % [prev, pos])
		prev = pos
		if not saved and pos.y > 0.55:
			var packet := squad.snapshot(world)
			verify(packet.has("crossing") and Sweep.valid(packet, world), "valid on stairs")
			var invalid := packet.duplicate(true)
			invalid.crossing.to = 5
			verify(not Sweep.valid(invalid, world), "reject skipped storey")
			var other := cover.position
			house.save_path = "user://test_climb.save"
			house._save()
			if not house.read_slot():
				verify(false, "disk save on stairs")
				quit(1)
				return
			house._apply_slot()
			world = house.district
			lead = squad.patrol.guards[0]
			cover = squad.patrol.guards[1]
			verify(
				lead.position.distance_to(pos) < 0.003 and cover.position.distance_to(other) < 0.003, "exact reload"
			)
			saved = true
		if pos.z < -22.50 and absf(pos.y - 1.6) < 0.01 and absf(pos.x + 4.0) < 0.24:
			saw_turn = true
		if squad.current_floor == 2:
			break
	verify(saw_turn and saved, "patrol uses both ramps")
	verify(
		squad.current_floor == 2 and lead == squad.patrol.guards[0] and cover == squad.patrol.guards[1], "same pair"
	)
	verify(
		not lead.stair_walking and lead.marksman.gun.ammo == ammo and is_equal_approx(cover.position.y, 3.20),
		"arrival"
	)
	verify(Sweep.valid(squad.snapshot(world), world), "valid after climb")
	var reached := [2]
	for i in 3900:
		await physics_frame
		if not is_instance_valid(lead) or not is_instance_valid(cover):
			verify(false, "replaced on way to roof")
			break
		if squad.current_floor != reached.back():
			reached.append(squad.current_floor)
			if squad.current_floor == 6:
				break
	verify(reached == [2, 3, 4, 5, 6], "regular rounds reach every level")
	print("npc_steps_test ", "PASS" if failed == 0 else "FAIL")
	quit(0 if failed == 0 else 1)
