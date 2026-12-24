extends "res://tests/walkthrough_test.gd"
## 현관을 지나는 지도에서 F8 수색 연습을 시작한다. 병사와 계단은 같은 좌표계를 써야 한다.
const Guard := preload("res://src/patrol/guard.gd")


func run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	scene = current_scene
	house = scene.building
	eye = scene.get_node("QuarterCamera")
	hero = house.resident
	scene.get_node("LocalPlayer").set_physics_process(false)
	key(KEY_F8)
	last = hero.position
	for i in 80:
		await frame()
		if house.sweep.patrol != null and house.sweep.patrol.guards[0].state == Guard.State.ALERT:
			break
	verify(house.level == 3 and house.sweep.patrol != null, "raid on 3F")
	var scout := house.sweep.patrol.guards[0]
	print(
		"stairs witness ",
		scout.position,
		" -> ",
		hero.position,
		" state ",
		scout.state,
		" exposure ",
		scout.exposure
	)
	verify(scout.exposure > 0.0 and scout.state == Guard.State.ALERT, "witnessed hero")
	await stairs(false)
	print("after descent ", house.sweep.trail.order, " hp ", hero.health.current)
	verify(house.sweep.trail.order.get("to") == 2, "pursuit down the stairs")
	for i in 420:
		if house.sweep.current_floor == 2:
			break
		await frame()
	verify(house.sweep.patrol != null and house.sweep.current_floor == 2, "pursuit reaches 2F")
	verify(is_instance_valid(scout) and scout == house.sweep.patrol.guards[0], "same guard after descent")
	print("raid_walk_test: ", ticks, " ticks peak ", peak, " ", "PASS" if failed == 0 else "FAIL")
	quit(0 if failed == 0 else 1)
