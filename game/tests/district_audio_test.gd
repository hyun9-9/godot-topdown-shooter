extends "res://tests/walkthrough_test.gd"
## 귀에 들리는 소리, AI의 소음과 실제 발밑을 함께 확인한다.
const Surface := preload("res://src/audio/surface.gd")
var bus: Node
var foot: Node
var planned := 0


func wait_ticks(n: int) -> void:
	for i in n:
		await physics_frame


func check_floor(at: Vector3, expected: StringName) -> void:
	var material := Surface.at(hero.get_world_3d().direct_space_state, at)
	verify(material == expected, "%s expected on %s, got %s" % [expected, at, material])
	foot.play_step(at, hero.WALK_RADIUS)
	verify(foot.last_material == expected, "step uses finish")
	var clip: AudioStreamRandomizer = foot._walk[material]
	verify(clip.streams_count == (4 if expected == &"gravel" else 5), "number of walk variations")
	verify(foot._run[material].streams_count == 5, "number of running variations")
	verify(clip.get_stream(0).resource_path.ends_with("%s/walk/01.wav" % expected), "original WAV path")


func run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	scene = current_scene
	house = scene.building
	hero = house.resident
	eye = scene.get_node("QuarterCamera")
	bus = scene.sound
	foot = scene.map.footsteps
	scene.get_node("LocalPlayer").set_physics_process(false)
	scene.practice("surfaces")
	scene.map.patrol.watch(null)
	await wait_ticks(6)
	verify(bus.bed.zone == &"outdoor", "outdoor ambience")
	for event in bus.all_events():
		verify(bus.variation_count(event) > 0, "missing pack event %s" % event)
	check_floor(Vector3(4, 0, 13.85), &"concrete")
	check_floor(Vector3(6, 0, 13.85), &"gravel")
	check_floor(Vector3(10, 0, 13.85), &"sand")
	check_floor(Vector3(13, 0, 13.85), &"grass")
	check_floor(Vector3(-9.76, 0, -1), &"metal")
	hero.disturbance.connect(func(_at: Vector3, _radius: float) -> void: planned += 1)
	scene.practice("walk")
	await wait_ticks(4)
	last = hero.position
	await walk(Vector3(0, 0, -13.25), false)
	var before: int = foot.steps
	key(KEY_E)
	await wait_ticks(8)
	verify(
		planned == 1 and before == foot.steps and bus.counts.get(&"door/open", 0) == 1,
		"door noise without fake step"
	)
	await walk(Vector3(0, 0, -15.60), false)
	verify(foot.last_material == &"metal" and bus.bed.zone == &"indoor", "metal mat at lobby")
	key(KEY_E)
	await wait_ticks(10)
	verify(bus.counts.get(&"door/close", 0) == 1, "closing sound")
	house.show_floor(3, Vector3(2.47, 0, 1.36))
	await wait_ticks(6)
	var base := house.landing.global_position
	check_floor(base + Vector3(2.47, 0, 1.36), &"concrete")
	check_floor(base + Vector3(2.47, 0, -1.25), &"wood")
	house.sweep._impact(house.landing.door.global_position, Vector3.BACK, "concrete", house.landing.door)
	verify(bus.counts.get(&"surface/wood/impact", 0) == 1, "door impact material")
	var kin_before: int = bus.walkers.count
	house.district.order_evacuation(house.district.people[0], 1)
	await wait_ticks(116)
	verify(bus.walkers.count > kin_before, "moving NPC emits steps")
	house.show_floor(6, Vector3(2.47, 0, 1.36))
	await wait_ticks(66)
	verify(bus.bed.zone == &"roof" and bus.bed._gains.z > 0.96, "roof wind")
	check_floor(house.landing.global_position + Vector3(2.47, 0, -1.25), &"concrete")
	key(KEY_F10)
	await wait_ticks(5)
	verify(bus.is_bgm_playing(), "optional music")
	key(KEY_F10)
	await wait_ticks(50)
	verify(bus.current_bgm == "", "music off")
	scene.restart()
	await wait_ticks(5)
	verify(bus.bed.zone == &"outdoor", "back outside")
	# 재시작 직후 같은 자리에서 장비의 유무만 바꾼다.
	var gear = hero.get_node("Model").wardrobe
	var clinks: int = bus.counts.get(&"movement/gear", 0)
	foot.play_step(hero.global_position, hero.RUN_RADIUS)
	verify(bus.counts.get(&"movement/gear", 0) == clinks, "no gear sound in civilian clothes")
	verify(gear.wear("carrier_vest"), "wear carrier")
	foot.play_step(hero.global_position, hero.WALK_RADIUS)
	verify(bus.counts.get(&"movement/gear", 0) == clinks, "walking does not rattle")
	foot.play_step(hero.global_position, hero.RUN_RADIUS)
	verify(bus.counts.get(&"movement/gear", 0) == clinks + 1, "running with gear")
	hero.health.safe = false
	hero.health.apply(120.0, Vector3.FORWARD)
	await wait_ticks(5)
	verify(bus.counts.get(&"surface/concrete/land", 0) == 0, "body has yet to hit the ground")
	await wait_ticks(48)
	verify(bus.counts.get(&"surface/concrete/land", 0) == 1, "single contact after a fall")
	# 날숨을 재생하는 도중 바로 종료해도 믹서가 음원을 놓을 시간이 있어야 한다.
	scene.restart()
	await wait_ticks(3)
	var listener := scene.get_node("LocalPlayer")
	verify(bus.get_index() < listener.get_index(), "audio manager exits after the breathing player")
	listener.breathing.tick(1.0, 0.35, "male", true)
	listener.breathing.tick(1.0, 0.43, "male", true)
	verify(listener.breathing._exhale_player.playing, "exhale active on exit")
	print("district_audio_test ", bus.counts, " ", "PASS" if failed == 0 else "FAIL")
	quit(0 if failed == 0 else 1)
