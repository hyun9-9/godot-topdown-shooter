extends SceneTree
## 같은 노드와 카메라가 현관, 계단, 상가를 끝까지 걸어서 연결하는지 확인한다.
const House := preload("res://src/neighborhood/tenement.gd")
const Arcade := preload("res://src/neighborhood/arcade.gd")
var hero: CharacterBody3D
var house: House
var failed := 0
var peak := 0.0
var last := Vector3.ZERO
var scene: Node
var eye: Camera3D
var ticks := 0


func _initialize() -> void:
	run.call_deferred()


func verify(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
		printerr("walkthrough_test: FAIL ", label, " ", hero.position, " floor ", house.level)


func key(code: Key) -> void:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.pressed = true
	scene._unhandled_key_input(k)


func frame() -> void:
	await physics_frame
	ticks += 1
	var step := hero.position.distance_to(last)
	peak = maxf(peak, step)
	verify(
		scene == current_scene and hero == house.resident and scene.get_node("QuarterCamera") == eye, "same objects"
	)
	verify(step < 0.13, "position jump %.3f" % step)
	last = hero.position


func walk(point: Vector3, run_fast := true) -> void:
	for tick in 340:
		var gap := (point - hero.position) * Vector3(1, 0, 1)
		if gap.length() < 0.10:
			break
		hero.move_direction = gap.limit_length(0.29) / 0.29
		hero.look_direction = gap.normalized()
		hero.wants_run = run_fast and gap.length() > 0.80
		await frame()
	hero.move_direction = Vector3.ZERO
	hero.wants_run = false
	for tick in 6:
		await frame()
	verify(((point - hero.position) * Vector3(1, 0, 1)).length() < 0.16, "blocked toward %s" % point)
	if failed > 1:
		quit(1)
		await process_frame


func stairs(up: bool) -> void:
	var first := -5.11 if up else -2.71
	var second := -2.71 if up else -5.11
	var n := house.level
	await walk(House.BASE + Vector3(first, 0, 1.64))
	await walk(House.BASE + Vector3(first, 0, -3.55))
	var half_height := hero.position.y
	verify(house._cut_level == n, "correct source cutaway")
	verify(absf(half_height - ((n - 1) * 3.20 + (1.60 if up else -1.60))) < 0.10, "on landing")
	await walk(House.BASE + Vector3(second, 0, -3.55))
	verify(house._cut_level == n + (1 if up else -1), "ceiling cut away at turn")
	await walk(House.BASE + Vector3(second, 0, 1.64))
	verify(house.level == n + (1 if up else -1), "adjacent floor")
	verify(absf(hero.position.y - (house.level - 1) * 3.20) < 0.1, "floor elevation")
	print("flight ", n, " -> ", house.level, " landing ", half_height, " at ", hero.position)


func run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	scene = current_scene
	house = scene.building
	eye = scene.get_node("QuarterCamera")
	hero = house.resident
	scene.get_node("LocalPlayer").set_physics_process(false)
	scene.map.patrol.watch(null)
	last = hero.position
	await walk(Vector3(0, 0, -13.1))
	hero.move_direction = Vector3.FORWARD
	for i in 54:
		await frame()
	verify(not house.entered and hero.position.z > -14.35, "closed lobby")
	hero.move_direction = Vector3.ZERO
	var at := hero.position
	key(KEY_E)
	verify(hero.position == at and house.entrance.opened and not house.inside, "E only opens")
	await walk(Vector3(0, 0, -16.20))
	key(KEY_E)
	verify(not house.entrance.opened and house.inside, "shut from inside")
	await walk(Vector3(0, 0, -15.23))
	key(KEY_E)
	verify(house.entrance.opened and house.inside, "reopen from inside")
	await walk(Vector3(0, 0, -16.95))
	verify(house.inside and not hero.health.safe, "walked into lobby")
	await walk(House.BASE + Vector3(-5.11, 0, 1.65))
	await walk(House.BASE + Vector3(-5.11, 0, -1.65), false)
	verify(hero.position.y > 0.62 and hero.position.y < 1.2, "partial flight")
	for i in 26:
		await frame()
	await walk(House.BASE + Vector3(-5.11, 0, 1.65), false)
	verify(house.level == 1 and absf(hero.position.y) < 0.07, "reverse mid slope")
	for i in 5:
		await stairs(true)
	for i in 5:
		await stairs(false)
	await walk(House.BASE + Vector3(0, 0, 1.65))
	await walk(Vector3(0, 0, -11.3))
	verify(not house.inside and house.entered, "walked back outside")
	await walk(Vector3(-12.95, 0, -11.3))
	var arcade: Arcade = scene.first_stores.arcade
	for index in [0, 1, 2]:
		var front := arcade.to_global(Arcade.center(index) + Arcade.DOOR)
		await walk(front + Vector3.RIGHT * 1.05)
		at = hero.position
		key(KEY_E)
		verify(arcade.doors[index].opened and hero.position == at, "open shop %d" % index)
		await walk(front + Vector3.LEFT * 1.71)
		verify(scene.first_stores.indoors(hero.position), "walk into shop")
		var counter := arcade.to_global(Arcade.center(index) + Arcade.COUNTER + Vector3.BACK * 1.12)
		await walk(counter, false)
		key(KEY_E)
		for tick in 35:
			await frame()
		verify(arcade.searching == index and scene._work.visible, "search visible")
		for tick in 62:
			await frame()
		verify(house.district.life.parts == index + 1 and not scene._work.visible, "recovered parts")
		await walk(front + Vector3.LEFT * 1.71, false)
		await walk(front + Vector3.RIGHT * 1.05)
		key(KEY_E)
		verify(not arcade.doors[index].opened, "shut from outside")
		await walk(Vector3(-12.90, 0, front.z))
	print("walkthrough_test: ", ticks, " ticks peak ", peak, " ", "PASS" if failed == 0 else "FAIL")
	quit(0 if failed == 0 else 1)
