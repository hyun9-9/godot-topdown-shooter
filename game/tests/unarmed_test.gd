extends SceneTree
## 본편 입력부터 타격·목격·기절·사망과 기록 복구까지. 대상은 알려진 빈 자리로만 배치한다.
const Trauma := preload("res://src/combat/trauma.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Worker := preload("res://src/salvage/worker.gd")
const Character := preload("res://src/character/character.gd")
const Tenement := preload("res://src/neighborhood/tenement.gd")
const Checkpoint := preload("res://src/patrol/checkpoint.gd")
const Unarmed := preload("res://src/combat/unarmed.gd")
var errors := 0
var game: Node
var hero: Character
var house: Tenement


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		printerr("FAIL ", label)
		errors += 1


func wait_ticks(n: int) -> void:
	for i in n:
		await physics_frame


func mouse(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = root.get_visible_rect().size * 0.5
	event.global_position = event.position
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func strike() -> void:
	mouse(true)
	mouse(false)
	await wait_ticks(34)


func face(other: Node3D, gap := 0.78) -> void:
	hero.position = other.global_position + Vector3.LEFT * gap
	hero.velocity = Vector3.ZERO
	hero.rotation.y = -PI / 2
	hero.reset_physics_interpolation()
	house.camera.snap()


func recovery() -> void:
	for armor in [false, true]:
		var injury := Trauma.new()
		for n in (3 if armor else 2):
			injury.hit(armor)
			check(not injury.down(), "standing before threshold")
		injury.hit(armor)
		check(injury.down() and not injury.dead(), "knockout first")
		injury.hit(armor)
		check(injury.down() and not injury.dead(), "one low hit is survivable")
		var saved := injury.snapshot()
		var other := Trauma.new()
		check(other.restore(saved) and other.tick(8.1) and not other.down(), "wake after reload")
		check(not other.tick(0.1), "wake once")
		injury.hit(armor)
		check(injury.dead() and not injury.tick(80.0) and injury.dead(), "death permanent")
		var bad := saved.duplicate()
		bad.hp = NAN
		check(not injury.restore(bad) and injury.dead(), "malformed state rejected")


func street() -> void:
	var worker: Worker = game.map.crew.workers[0]
	var guard: Guard = game.map.patrol.guards[0]
	worker.position = Vector3(-9, 0, 13.08)
	face(worker)
	guard.position = worker.position + Vector3.RIGHT * 2.5
	guard.rotation.y = PI * 0.5
	var checkpost: Checkpoint = game.map.patrol.checkpoint
	checkpost.subject = hero
	checkpost.phase = Checkpoint.Phase.CLEARED
	await wait_ticks(2)
	var energy := hero.stamina
	mouse(true)
	await wait_ticks(5)
	check(hero.stamina < energy and worker.trauma.hp == 100, "windup spends energy before impact")
	await wait_ticks(10)
	var hp := worker.trauma.hp
	check(hp < 100 and worker.reaction != Worker.Reaction.NONE, "worker reacts to hit")
	check(guard.state == Guard.State.ALERT and guard.trauma.hp == 100, "witness, not collateral damage")
	check(checkpost.phase == Checkpoint.Phase.FLED, "violence revokes clearance")
	await wait_ticks(26)
	mouse(false)
	check(worker.trauma.hp == hp, "held button never repeats")
	game.restart()
	guard.position = Vector3(-9, 0, 13.08)
	face(guard)
	guard.rotation.y = PI * 0.5
	checkpost.begin(hero)
	await strike()
	check(guard.trauma.hp < 100 and not checkpost.is_active(), "guard can be hit during inspection")
	for n in 3:
		guard.assaulted(hero, true)
	var spot := guard.global_position
	await wait_ticks(38)
	check(guard.trauma.down() and guard.global_position == spot and guard.gauge == 0, "incapacitated guard")
	guard.assaulted(hero, true)
	guard.assaulted(hero, true)
	house.show_floor(1, Vector3(0, 0, 2))
	house._save()
	check(house.read_slot(), "street save")
	house._apply_slot()
	check(guard.trauma.dead() and guard.position.distance_to(spot) < 0.01, "street casualty persists")
	game.restart()
	check(not guard.trauma.down() and worker.trauma.hp == 100, "fresh world")


func home() -> void:
	game.practice("family")
	house.save_path = "user://unarmed_home.save"
	var family: Node3D = house._family.front()
	face(family)
	await wait_ticks(2)
	await strike()
	check(not family.can_talk() and house._near() != "kin", "victim refuses normal talk")
	for n in 2:
		face(family)
		await strike()
	check(family.trauma.down() and house.district.people[0].alive, "family unconscious but alive")
	house._save()
	check(house.read_slot(), "read unconscious save")
	house._apply_slot()
	family = house._family.front()
	check(family.trauma.down() and not family.trauma.dead(), "knockout survives load")
	face(family, 0.61)
	await strike()
	check(not family.trauma.dead(), "no accidental instant kill")
	await strike()
	check(family.trauma.dead() and not house.district.people[0].alive, "two deliberate low strikes")
	check(house._family.is_empty() and "사망" in house.district.family_note(), "survivors and note reflect death")
	house._save()
	check(house.read_slot(), "read family casualty")
	house._apply_slot()
	await wait_ticks(3)
	check(house._family.is_empty() and not house.district.people[0].alive, "no resurrection")
	var world := house.district
	world.die(3, Vector3.ZERO)
	world.rebirth()
	check(not world.people.front().alive and world.people.size() == 2, "new life does not reset victim")
	world.assault_resident(2, false, true)
	check(world.distrusted() and "거부" in world.organize(), "civilian witness")
	world.advance(61, false, false)
	check(not world.distrusted(), "limited social consequence")


func geometry() -> void:
	game.restart()
	game.practice("family")
	var target: Node3D = house._family[0]
	hero.position = house.landing.global_position + Vector3(2.48, 0, -0.24)
	hero.rotation.y = PI
	target.global_position = house.landing.global_position + Vector3(2.48, 0, 0.93)
	var attack := Unarmed.new()
	var people: Array[Node3D] = [target]
	check(attack.request(hero, people) and attack.tick(0.2, hero, people) == null, "closed door")
	check(not game.fight._witness(target, hero, hero.position, false), "door blocks witness")
	# 확실한 사거리 안에 두고 벽만 바꿔서 확인한다.
	hero.position.z += 0.22
	attack.cooldown = 0
	check(attack.request(hero, people) and attack.tick(0.2, hero, people) == null, "blocked at close range")
	house.landing.move_door(true)
	await wait_ticks(2)
	target.global_position = house.landing.global_position + Vector3(2.48, 0, 0.93)
	attack.cooldown = 0
	check(attack.request(hero, people) and attack.tick(0.2, hero, people) == target, "open door allows contact")
	face(target)
	attack.cooldown = 0
	check(attack.request(hero, people), "swing toward target")
	hero.rotation.y += PI
	check(attack.tick(0.2, hero, people) == null, "turn away before contact")
	face(target)
	attack.cooldown = 0
	check(attack.request(hero, people), "swing on same floor")
	target.position.y += 3.2
	check(attack.tick(0.2, hero, people) == null, "no crossing floors")
	attack.cooldown = 0
	hero.stamina = 0.01
	check(not attack.request(hero, people), "too tired")
	hero.restore_stamina()
	game.get_node("Controls")._wardrobe.show()
	# 실내에서는 Controls 전체가 숨겨지므로 주차장으로 돌아가서 검사한다.
	game.restart()
	await strike()
	check(hero.stamina == 1.0, "equipment panel click ignored")
	game.get_node("Controls")._wardrobe.hide()


func visitors() -> void:
	game.restart()
	game.practice("family")
	var world := house.district
	world.advance(world.PERIOD + 1.0, false, false)
	world.rooms[2].open = true
	house.show_floor(2, Vector3(4.6, 0, -1.9))
	var visitor: Node3D = house._visitor
	check(is_instance_valid(visitor), "a visitor arrives")
	if not is_instance_valid(visitor):
		return
	hero.rotation.y = 0
	await wait_ticks(3)
	for i in 3:
		await strike()
	check(visitor.trauma.down() and house._near() != "visitor", "no trading while unconscious")
	house.show_floor(3, Vector3(1.0, 0, 2.0))
	house.show_floor(2, Vector3(4.65, 0, -2.0))
	check(visitor == house._visitor and visitor.trauma.down(), "visitor survives floor change")
	for i in 2:
		await strike()
	check(visitor.trauma.dead() and not world.arrivals.available(world), "visitor cannot trade after death")
	house._save()
	if not house.read_slot():
		check(false, "visitor save valid")
		return
	house._apply_slot()
	await wait_ticks(2)
	check(is_instance_valid(house._visitor) and house._visitor.trauma.dead(), "visitor death restored")


func on_stairs() -> void:
	game.restart()
	game.practice("indoor")
	var world := house.district
	world.rooms[1].open = false
	house.landing.move_door(false)
	house.sweep.refresh_door(false)
	world.advance(19.9, false, false)
	for i in 400:
		await physics_frame
		if house.sweep.patrol != null and house.sweep.patrol.guards[0].position.y > 0.4:
			break
	if house.sweep.patrol == null or not house.sweep.patrol.guards[0].stair_walking:
		check(false, "sweep staircase setup")
		return
	var guard := house.sweep.patrol.guards[0]
	var pos := guard.position
	for n in 4:
		guard.assaulted(hero, true)
	await wait_ticks(32)
	check(guard.trauma.down() and guard.position.distance_to(pos) < 0.01, "no walking while unconscious")
	house._save()
	if not house.read_slot():
		check(false, "stair injury saved")
		return
	house._apply_slot()
	guard = house.sweep.patrol.guards[0]
	check(guard.trauma.down() and guard.position.distance_to(pos) < 0.01, "same stair on reload")
	guard.assaulted(hero, true)
	guard.assaulted(hero, true)
	await wait_ticks(12)
	check(guard.trauma.dead() and guard.position.distance_to(pos) < 0.01, "dead guard stays behind")
	check(not guard.get_node("SearchLight").visible, "no light from fallen guard")


func run() -> void:
	recovery()
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	game = current_scene
	house = game.building
	hero = house.resident
	house.save_path = "user://unarmed_street.save"
	await wait_ticks(4)
	await street()
	await home()
	await geometry()
	await visitors()
	await on_stairs()
	print("unarmed_test ", "PASS" if errors == 0 else "FAIL")
	quit(0 if errors == 0 else 1)
