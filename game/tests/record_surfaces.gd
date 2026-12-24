extends "res://tests/walkthrough_test.gd"
## 주차장 남쪽 화단, 현관, 101호 수색을 실제 게임 믹스로 녹화한다.
var previous := &""
var materials := {}
var emitted := 0


func frame() -> void:
	await super()
	var step: Node = scene.map.footsteps
	if step.steps != emitted and step.last_material != &"":
		emitted = step.steps
		if previous != step.last_material:
			previous = step.last_material
			materials[previous] = true
			print("cue %.2fs " % (ticks / 60.0), previous, " ", hero.position)


func hold(n: int) -> void:
	for i in n:
		await frame()


func practice(mode: String) -> void:
	scene.practice(mode)
	scene.map.patrol.watch(null)
	scene.map.footsteps.reset()
	previous = &""
	emitted = 0
	last = hero.position
	hero.look_direction = Vector3.FORWARD


func run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	scene = current_scene
	house = scene.building
	eye = scene.get_node("QuarterCamera")
	hero = house.resident
	scene.get_node("LocalPlayer").set_physics_process(false)
	root.msaa_3d = Viewport.MSAA_DISABLED
	practice("surfaces")
	await hold(35)
	await walk(Vector3(14.55, 0, 13.85), false)
	await walk(Vector3(14.55, 0, 11.82), false)
	await walk(Vector3(7.7, 0, 11.82))
	await hold(15)
	practice("walk")
	await hold(16)
	await walk(Vector3(0, 0, -13.23), false)
	key(KEY_E)
	await hold(40)
	await walk(Vector3(0, 0, -16.18), false)
	key(KEY_E)
	await hold(32)
	await walk(Vector3(0, 0, -17.48), false)
	await walk(Vector3(2.47, 0, -17.59), false)
	hero.look_direction = Vector3.FORWARD
	key(KEY_E)
	await hold(36)
	await walk(Vector3(2.47, 0, -20.34), false)
	await walk(Vector3(5.52, 0, -20.31), false)
	await walk(Vector3(5.54, 0, -20.59), false)
	key(KEY_E)
	await hold(72)
	print("audio ", scene.sound.counts, " surfaces ", materials)
	verify(materials.size() == 6, "all six floor materials")
	verify(scene.sound.counts.get(&"door/open", 0) == 2, "lobby and apartment opened")
	verify(scene.sound.counts.get(&"items/search", 0) >= 1, "cupboard")
	print("record_surfaces ", ticks, " ", failed)
	paused = true
	for player in root.find_children("*", "AudioStreamPlayer3D", true, false):
		player.stop()
	for player in root.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	for i in 5:
		await process_frame
	quit(0 if failed == 0 else 1)
