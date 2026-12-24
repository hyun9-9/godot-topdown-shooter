extends SceneTree
## 실제 인물과 두 병사를 사용한다. 키를 누른 뒤 접촉 전에 돌아서거나 숨을 수 있다.
const Guard := preload("res://src/patrol/guard.gd")
const Block := preload("res://src/neighborhood/block.gd")
var errors := 0
var w: Block
var shots := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, why: String) -> void:
	if not ok:
		printerr("shove_test: FAIL ", why)
		errors += 1


func start() -> void:
	change_scene_to_file("res://tests/squad_fixture.tscn")
	await scene_changed
	w = current_scene
	w.get_node("Player").set_physics_process(false)
	w.resident.look_direction = Vector3.FORWARD
	shots = 0
	w.sweep.bullets.fired.connect(func(_a, _b, _c): shots += 1)
	for i in 80:
		await physics_frame
		if w.sweep.patrol.guards[0].state == Guard.State.ALERT:
			break


func press() -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	w._unhandled_key_input(key)


func run() -> void:
	await start()
	var g := w.sweep.patrol.guards[0]
	var before := g.position
	var work: float = w.district.life.fatigue
	press()
	check(w.district.life.fatigue > work + 0.04, "stamina cost")
	for i in 6:
		await physics_frame
	check(g.stumble == 0.0, "windup")
	for i in 23:
		await physics_frame
	check(g.stumble > 0.0 and g.position.z < before.z - 0.4, "stagger and separation")
	check(g.position.z > -1.3, "stairs block recoil")
	var after: float = w.district.life.fatigue
	press()
	check(w.district.life.fatigue == after, "no chain pushes")
	check(shots == 0 and w.resident.health.current == 100.0, "preempted hit")
	print("shove_test: gap +%.2f m" % (before.z - g.position.z))
	for i in 45:
		await physics_frame
	check(g.stumble == 0.0, "recovery")
	await start()
	g = w.sweep.patrol.guards[0]
	press()
	w.resident.rotation.y = PI
	w.resident.look_direction = Vector3.BACK
	for i in 17:
		await physics_frame
	check(g.stumble == 0.0, "cannot push backward")
	await start()
	g = w.sweep.patrol.guards[0]
	press()
	w.show_floor(2, Block.SPAWN)
	check(w.sweep.shove._pending == 0.0 and w.sweep.shove.cooldown > 0.0, "no cross-floor shove")
	await start()
	g = w.sweep.patrol.guards[0]
	w.sweep.patrol.checkpoint.enabled = true
	w.sweep.patrol.checkpoint.begin(w.resident)
	press()
	check(w.sweep.shove.cooldown == 0.0, "no shove during inspection")
	w.sweep.patrol.checkpoint.reset()
	w.sweep.patrol.checkpoint.enabled = false
	press()
	w.resident.position = Vector3(2.48, 0, -0.24)
	g.position = Vector3(2.48, 0, 0.93)
	w.resident.rotation.y = PI
	w.resident.look_direction = Vector3.BACK
	for i in 14:
		await physics_frame
	check(g.stumble == 0.0, "closed door blocks contact")
	await relay()
	print("shove_test: ", "PASS" if errors == 0 else "FAIL")
	quit(0 if errors == 0 else 1)


func relay() -> void:
	change_scene_to_file("res://tests/squad_fixture.tscn")
	await scene_changed
	w = current_scene
	w.get_node("Player").set_physics_process(false)
	w.district.clock += 4.6
	w.show_floor(3, Vector3(3.5, 0, 2.05))
	var patrol := w.sweep.patrol
	var caller := patrol.guards[0]
	var mate := patrol.guards[1]
	check(mate.position.distance_to(caller.position) > 0.77, "no overlap when the landing is blocked")
	check(patrol.add_cover(3) == mate and patrol.guards.size() == 2, "cover is unique")
	caller.position = Vector3(1.0, 0, 2.05)
	caller.rotation.y = -PI / 2.0
	mate.position = Vector3(-4.6, 0, 2.7)
	mate.rotation.y = PI / 2.0
	# 고개를 돌리지 못하도록 후위 대원만 고정하고, 실제 보고를 받는 순간을 관찰한다.
	mate.set_physics_process(false)
	for i in 100:
		await physics_frame
		if patrol._relayed:
			break
	check(
		(
			patrol._relayed
			and mate.state == Guard.State.SEARCH
			and mate.last_seen == Vector3.ZERO
			and mate.exposure == 0.0
		),
		"relay requires own sight"
	)
	var place := mate._room_check
	check(place.is_finite() and place.distance_to(caller.last_seen) > 0.8, "different search point")
	w.resident.position.x += 1.1
	for i in 7:
		await physics_frame
	check(mate._room_check == place and not mate.marksman.is_busy(), "only one report")
