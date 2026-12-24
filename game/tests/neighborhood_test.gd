extends SceneTree
## 103동 현관, 계단, 세대 안과 옥상을 한 인물로 이동한다. 별도 임시 슬롯만 쓴다.
## godot --headless --path game --fixed-fps 60 --script res://tests/neighborhood_test.gd

const Block := preload("res://src/neighborhood/tenement.gd")
const District := preload("res://src/neighborhood/district.gd")
const DOOR := Vector3(2.48, 0, 1.08)
const HALL := Vector3(2.48, 0, -1.42)
const NOTE := Vector3(3.45, 0, -1.62)
const FOOD := Vector3(5.9, 0, -1.5)
const UP := Vector3(-5.11, 0, 0.6)
const DOWN := Vector3(-2.71, 0, 0.6)
var _failed := 0
var _block: Block
var _ticks := 0


func _initialize() -> void:
	_play.call_deferred()


func _physics_process(_delta: float) -> bool:
	_ticks += 1
	if _ticks > 16500:
		printerr("neighborhood_test: FAIL watchdog")
		quit(1)
	return false


func _check(value: bool, why: String) -> void:
	if not value:
		printerr("neighborhood_test: FAIL ", why)
		_failed += 1


func _key(code: Key) -> void:
	var press := InputEventKey.new()
	press.pressed = true
	press.physical_keycode = code
	press.keycode = code
	current_scene._unhandled_key_input(press)


func _walk(to: Vector3) -> void:
	var actor := _block.resident
	to += Block.BASE
	for step in 330:
		var gap := (to - actor.position) * Vector3(1, 0, 1)
		if gap.length() < 0.085:
			break
		actor.move_direction = gap.limit_length(0.32) / 0.32
		await physics_frame
	actor.move_direction = Vector3.ZERO
	for tick in 7:
		await physics_frame
	_check(
		((to - actor.position) * Vector3(1, 0, 1)).length() < 0.15,
		"blocked toward %s at %s, floor %s" % [to, actor.position, _block.level]
	)


func _climb(up: bool) -> void:
	var a := UP.x if up else DOWN.x
	var b := DOWN.x if up else UP.x
	var n := _block.level
	await _walk(Vector3(a, 0, 1.67))
	await _walk(Vector3(a, 0, -3.58))
	await _walk(Vector3(b, 0, -3.58))
	await _walk(Vector3(b, 0, 1.67))
	_check(_block.level == n + (1 if up else -1), "stairs")


func _use_at(pos: Vector3, prompt: String) -> void:
	await _walk(pos)
	_check(_block._near() == prompt, "expected %s at %s got %s" % [prompt, pos, _block._near()])
	_key(KEY_E)
	await physics_frame


func _play() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	var actor = current_scene.get_node("LocalPlayer").character
	_key(KEY_E)
	await physics_frame
	_check(not current_scene.arrived, "cannot enter from the parking barrier")
	actor.health.current = 66.0
	actor.get_node("Model").set_appearance("female", "slim")
	actor.get_node("Model").wardrobe.wear_set("armored")
	var worn: Dictionary = actor.get_node("Model").wardrobe.worn.duplicate()
	actor.position = current_scene.map.door.global_position
	for i in 4:
		await physics_frame
	_check(current_scene.arrived, "reach the door")
	_block = current_scene.building
	current_scene.map.patrol.watch(null)
	current_scene.get_node("LocalPlayer").set_physics_process(false)
	_key(KEY_E)
	_check(_block.entrance.opened and not _block.entered, "open without walking")
	await _walk(Vector3(0, 0, 1.85))
	_check(_block.entered and _block.resident == actor, "same actor")
	_block.save_path = "user://test_103_%d_%d.save" % [OS.get_process_id(), Time.get_ticks_usec()]
	var world := _block.district
	world.people[0].alive = true
	_check(
		_block.resident.health.current == 66.0 and _block.resident.get_node("Model").current_build == "slim",
		"entry carries health and appearance"
	)
	_check(_block.resident.get_node("Model").wardrobe.worn == worn, "retain equipped armor")
	_key(KEY_F1)
	await process_frame
	_check(_block._expanded, "guide")
	_key(KEY_F1)
	await _climb(true)
	await _climb(true)
	_check(_block.level == 3, "reach 301")
	await _walk(DOOR)
	_block.resident.move_direction = Vector3.FORWARD
	for i in 35:
		await physics_frame
	_block.resident.move_direction = Vector3.ZERO
	_check(_block._local().z > 0.69, "closed door stops the player")
	await _use_at(DOOR, "door")
	await _walk(HALL)
	await _use_at(NOTE, "note")
	_check(world.life.known, "learn about family")
	await _use_at(FOOD, "search")
	_key(KEY_E)
	_check(world.life.food == 1 and world.life.bandage == 1 and world.rooms[3].taken, "shelf empties once")
	await _walk(HALL)
	_block.resident.pain = 0.85
	_block.resident.limp = 0.60
	await _use_at(Vector3(1.52, 0, -2.2), "sleep")
	_check(_block.resident.pain == 0 and _block.resident.limp == 0, "sleep advances injury recovery")
	_check(world.clock > 60.0 and _block.resident.health.current == 81.0, "sleep costs time and heals")
	_key(KEY_1)
	_key(KEY_2)
	_check(world.life.food == 0 and world.life.water == 0 and world.life.thirst < 0.01, "supplies")
	await _walk(HALL)
	await _walk(DOOR)
	await _use_at(Vector3(5.8, 0, 2.1), "kin")
	_check(world.people[0].shelter == 1, "family goes downstairs")
	await _climb(false)
	await _climb(false)
	await _use_at(DOOR, "door")
	await _walk(HALL)
	await _use_at(FOOD, "search")
	await _use_at(NOTE, "council")
	_check(world.party.active and world.party.leader == 1 and world.party.stock == 1, "establish council")
	await _walk(HALL)
	await _walk(DOOR)
	for floor_id in range(2, 7):
		await _climb(true)
		_check(_block.level == floor_id, "floor %d" % floor_id)
	await _walk(Vector3(0, 0, 1.42))
	await _use_at(Vector3(0, 0, -1.6), "radio")
	_key(KEY_4)
	_key(KEY_7)
	_check(world.relations["방위대"] == "복속" and world.relations["구청"] == "흡수", "keep one role, absorb the other")
	_block._advance(District.PERIOD - world.clock + 0.1)
	_check(
		world.attacks == 1 and world.life.bleeding and _block.resident.health.current < 81.0,
		"assault hurts on roof"
	)
	_key(KEY_3)
	_check(not world.life.bleeding and world.life.bandage == 1, "bandage")
	var expected := world.snapshot()
	_key(KEY_K)
	_check(FileAccess.file_exists(_block.save_path), "save")
	world.relations["구청"] = "독립"
	_check(expected.relations["구청"] == "흡수", "snapshot isolates nested state")
	var reopened := preload("res://src/neighborhood/block.tscn").instantiate()
	reopened.save_path = _block.save_path
	_check(reopened.read_slot(), "inspect slot before scene transition")
	root.add_child(reopened)
	_check(reopened.level == 6 and reopened.resident.get_node("Model").wardrobe.worn == worn, "load on launch")
	reopened.free()
	_key(KEY_L)
	world = _block.district
	_check(world.snapshot() == expected and _block.level == 6, "load restores attack, loot, relations and time")
	await _walk(Vector3(0, 0, 1.42))
	for floor_id in range(5, 0, -1):
		await _climb(false)
		_check(_block.level == floor_id, "descend %d" % floor_id)
	_check(world.rooms[1].open and world.rooms[3].taken, "remember floors")
	await _walk(Vector3(0, 0, 1.85))
	_block.resident.health.apply(200.0, Vector3.FORWARD)
	_check(world.life.dead and world.party.active and world.party.leader != 1, "leader dies, members continue")
	_key(KEY_R)
	_check(
		world.people.size() == 2 and world.people[0].alive and not world.life.known and world.life.bandage == 0,
		"new life, previous family remains"
	)
	_key(KEY_E)
	_check(world.life.bandage == 1 and world.bodies[0].bandage == 0, "loot from first body")
	_key(KEY_E)
	_check(world.life.bandage == 1, "cannot duplicate loot")
	_key(KEY_K)
	_key(KEY_L)
	_check(
		_block.district.life.id == 2 and _block.district.bodies.size() == 1, "second save and load includes remains"
	)
	var bad := FileAccess.open(_block.save_path, FileAccess.WRITE)
	bad.store_var({"level": 1})
	bad.close()
	_key(KEY_L)
	_check(_block.district.life.id == 2 and _block.level == 1, "incomplete slot cannot replace the current game")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_block.save_path))
	await _walk(Vector3(0, 0, 3.25))
	if not _block.entrance.opened:
		_key(KEY_E)
	await _walk(Vector3(0, 0, 6.15))
	_check(not _block.inside and _block.resident == actor, "return to parking")
	_check_world()
	print("neighborhood_test: ", "PASS" if _failed == 0 else "FAIL", " (", _ticks, " ticks)")
	quit(0 if _failed == 0 else 1)


func _check_world() -> void:
	var world := District.new()
	world.start(14)
	world.life.known = true
	world.search(1)
	world.organize()
	world.negotiate("방위대", true)
	world.negotiate("구청", true)
	world.advance(District.PERIOD * 3, false, false)
	_check(
		world.integrity == 0 and not world.party.active and not world.life.member,
		"losing both roles can collapse the council"
	)
	var state := world.snapshot()
	var broken := state.duplicate(true)
	broken.erase("life")
	_check(not world.restore(broken) and world.snapshot() == state, "reject partial state")
	for key in ["hunger", "water", "fatigue"]:
		broken = state.duplicate(true)
		broken.life[key] = NAN if key != "water" else -1
		_check(not world.restore(broken) and world.snapshot() == state, "reject invalid " + key)
	broken = state.duplicate(true)
	broken.rooms[2].taken = 42
	_check(not world.restore(broken), "reject invalid room")
	var original := District.new()
	original.start(1)
	original.people[0].alive = true
	original.family_note()
	original.search(1)
	original.organize()
	original.advance(District.PERIOD, false, false)
	_check(not original.rooms[1].taken and original.people[0].joined, "relief delivery and autonomous family")
	original.search(1)
	original.die(1, Vector3.ZERO)
	original.rebirth()
	var branch := District.new()
	_check(branch.restore(original.snapshot()), "copy world after death")
	branch.recover(branch.bodies[0])
	branch.advance(District.PERIOD, false, false)
	original.advance(District.PERIOD, false, false)
	_check(
		original.integrity == 3 and original.bodies[0].food == 0 and branch.integrity == 2,
		"leaving food for former family changes defense"
	)
	branch.family_note()
	branch.organize()
	branch.search(2)
	branch.organize()
	_check(branch.party.leader == 2, "new resident can earn leadership")
	var sleepy := District.new()
	sleepy.start(5)
	sleepy.life.thirst = 310.0 / 360.0
	_check(is_equal_approx(sleepy.advance(60.0, false, false), 7.0), "only final ten seconds damage during rest")
	var result := District.new()
	_check(result.restore(sleepy.snapshot()), "resume random outcomes")
	for i in 8:
		result.die(1, Vector3.ZERO)
		result.rebirth()
		sleepy.die(1, Vector3.ZERO)
		sleepy.rebirth()
	_check(result.people == sleepy.people, "repeatable families after load")
