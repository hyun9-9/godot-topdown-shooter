extends "res://tests/walkthrough_test.gd"
## 검수 영상용 재연. 마을의 순찰을 끄고 301호, 가족 대피, 수색대 추격 연습을 순서대로 실행한다.
var watch: Node3D


func frame() -> void:
	if is_instance_valid(watch):
		hero.look_direction = ((watch.position - hero.position) * Vector3(1, 0, 1)).normalized()
	await super()
	if ticks % 60 == 0:
		print(
			ticks,
			" hero ",
			hero.position,
			" cut ",
			house._cut_level,
			" npc ",
			watch.position if is_instance_valid(watch) else Vector3.ZERO
		)


func hold(n: int):
	for t in n:
		await frame()


func run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	scene = current_scene
	house = scene.building
	eye = scene.get_node("QuarterCamera")
	hero = house.resident
	scene.practice("family")
	scene.get_node("LocalPlayer").set_physics_process(false)
	scene.map.patrol.watch(null)
	root.msaa_3d = Viewport.MSAA_DISABLED
	hero.look_direction = Vector3.FORWARD
	last = hero.position
	await hold(65)
	key(KEY_E)
	await hold(54)
	await walk(House.BASE + Vector3(1.38, 0, 1.38), false)
	hero.look_direction = Vector3(1.1, 0, -1).normalized()
	await hold(32)
	await walk(House.BASE + Vector3(2.47, 0, 1.4), false)
	hero.look_direction = Vector3.FORWARD
	await hold(15)
	key(KEY_E)
	await hold(18)
	await walk(House.BASE + Vector3(5.56, 0, 1.80))
	watch = house._family[0]
	await hold(21)
	key(KEY_E)
	await hold(38)
	await walk(House.BASE + Vector3(-2.34, 0, 1.3))
	await walk(House.BASE + Vector3(-2.34, 0, -3.51))
	await walk(House.BASE + Vector3(-4.98, 0, -3.51))
	await walk(House.BASE + Vector3(-4.98, 0, 1.7))
	await hold(51)
	print("FAMILY ", house.level, " ", watch.position)
	watch = null
	scene.practice("stairs")
	last = hero.position
	hero.look_direction = Vector3.FORWARD
	await hold(35)
	watch = house.sweep.patrol.guards[0]
	await walk(House.BASE + Vector3(-2.34, 0, -3.51))
	await walk(House.BASE + Vector3(-4.49, 0, -3.51))
	await walk(House.BASE + Vector3(-4.50, 0, 2.2))
	await hold(91)
	print("CHASE ", house.sweep.current_floor, " ", house.sweep.trail.order, " ticks ", ticks, " errors ", failed)
	# MovieWriter는 화면이 진행되는 동안에만 오디오 믹서를 돌린다.
	paused = true
	for audio in root.find_children("*", "AudioStreamPlayer3D", true, false):
		audio.stop()
	for audio in root.find_children("*", "AudioStreamPlayer", true, false):
		audio.stop()
	for i in 5:
		await process_frame
	quit(0 if failed == 0 else 1)
