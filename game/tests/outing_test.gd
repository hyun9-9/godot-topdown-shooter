extends SceneTree
## 현관을 나갔다 같은 주민으로 귀가한다. 외부에서 사망한 뒤 다른 주민으로 유품을 회수한다.
const Block := preload("res://src/neighborhood/block.gd")
const Market := preload("res://src/neighborhood/market.gd")
const District := preload("res://src/neighborhood/district.gd")
var failures := 0
var slot := "user://test_outing_%d.save" % OS.get_process_id()


func _initialize() -> void:
	run.call_deferred()


func check(test: bool, why: String) -> void:
	if not test:
		failures += 1
		printerr("outing_test: FAIL ", why)


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.physical_keycode = code
	event.keycode = code
	current_scene._unhandled_key_input(event)


func exit_building() -> void:
	current_scene.building.entrance.set_open(true)
	current_scene.building.resident.position = Vector3(0, 0, -13)
	await physics_frame
	await physics_frame
	# 검문과 사격은 다른 검사에서 검증한다. 상가의 물자와 저장을 격리한다.
	current_scene.map.patrol.watch(null)
	current_scene.get_node("LocalPlayer").set_physics_process(false)


func run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	var home: Block = current_scene.building
	home.show_floor(1, Block.SPAWN)
	home.save_path = slot
	var world := home.district
	world.people[0].alive = true
	world.family_note()
	world.search(1)
	world.organize()
	world.rooms[1].open = true
	home.resident.health.current = 76.0
	home.resident.limp = 0.64
	home.resident.limp_side = -1.0
	home.resident.get_node("Model").set_appearance("female", "slim")
	home.resident.get_node("Model").wardrobe.wear_set("armored")
	var outfit: Dictionary = home.appearance()
	await exit_building()
	var actor = current_scene.get_node("LocalPlayer").character
	var shops: Market = current_scene.first_stores
	check(
		world == current_scene.building.district and actor.health.current == 76.0 and actor.limp > 0.5,
		"same person"
	)
	check(actor.get_node("Model").wardrobe.worn == outfit.worn, "equipment")
	actor.position = current_scene.map.door.position
	await physics_frame
	await physics_frame
	check(not current_scene.arrived and not actor.health.safe, "no invulnerability at entrance")
	key(KEY_R)
	key(KEY_F6)
	check(actor.health.current == 76.0 and current_scene.map.has_node("Courtyard"), "no reset exploit")
	actor.position = Market.STALLS[0].at + Vector3.RIGHT
	key(KEY_E)
	actor.position = Vector3.ZERO
	await physics_frame
	await physics_frame
	check(shops.searching == -1 and world.life.water == 1, "walk away cancels")
	actor.position = Market.STALLS[0].at + Vector3.RIGHT
	key(KEY_E)
	actor.health.apply(6, Vector3.FORWARD)
	await physics_frame
	await physics_frame
	check(shops.searching == -1 and world.life.bleeding, "hit cancels")
	key(KEY_3)
	check(not world.life.bleeding and world.life.bandage == 0, "bandage outdoors")
	for i in Market.STALLS.size():
		actor.position = Market.STALLS[i].at + Vector3.RIGHT
		key(KEY_E)
		for tick in 105:
			await physics_frame
		check(world.stocks[i] > world.clock and not shops.displays[i].visible, "cooldown %d" % i)
		key(KEY_E)
		check(shops.searching == -1, "no double search")
	check(world.life.water == 3 and world.life.bandage == 2 and world.life.food == 2, "three stores")
	print("outing_test: food ", world.life.food, " water ", world.life.water, " bandages ", world.life.bandage)
	var time := world.clock
	actor.position = Vector3(0, 0, -15.42)
	await physics_frame
	await physics_frame
	check(current_scene.building == home and current_scene.building.inside, "same building")
	check(home.district == world and home.save_path == slot and world.clock >= time, "home time")
	check(home.resident.health.current == 70.0 and home.appearance().worn == outfit.worn, "home health")
	check(world.party.active and world.rooms[1].open and world.rooms[1].taken, "resident group and door")
	key(KEY_K)
	key(KEY_L)
	check(home.district.stocks == world.stocks and home.district != world, "cooldown persists")
	world = home.district
	var broken := world.snapshot()
	broken.stocks[0] = -1.0
	check(not world.restore(broken), "bad cooldown")
	await exit_building()
	actor = current_scene.get_node("LocalPlayer").character
	shops = current_scene.first_stores
	check(not shops.displays[1].visible, "no reset on reentry")
	var place := Vector3(-13.6, 0, 1.5)
	actor.position = place
	actor.health.apply(200.0, Vector3.RIGHT)
	check(world.life.dead and world.bodies[0].level == 0 and world.bodies[0].food == 2, "outdoor items remain")
	key(KEY_2)
	await physics_frame
	check(world.life.id == 2 and world.party.active and world.life.food == 0 and home.level == 2, "new resident")
	key(KEY_K)
	key(KEY_L)
	check(
		home.district.life.id == 2 and home.district != world and home.district.bodies[0].pos == place,
		"outdoor corpse saved"
	)
	world = home.district
	home.show_floor(1, Block.EXIT)
	await exit_building()
	actor = current_scene.get_node("LocalPlayer").character
	actor.position = place
	key(KEY_E)
	key(KEY_E)
	check(world.life.food == 2 and world.bodies[0].food == 0, "recover once")
	world.advance(301.0, true, false)
	current_scene.first_stores.refresh()
	check(current_scene.first_stores.displays[0].visible, "timed restock")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))
	print("outing_test: ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
