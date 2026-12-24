extends SceneTree
## 실내 침투 검사. 세계 시간·저장과 실제 물리 장면의 판정을 따로 확인한다.
## godot --headless --path game --fixed-fps 60 --script res://tests/indoor_sweep_test.gd

const Block := preload("res://src/neighborhood/block.gd")
const District := preload("res://src/neighborhood/district.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Patrol := preload("res://src/patrol/patrol.gd")
const Sight := preload("res://src/patrol/sight.gd")
const BEHIND := Vector3(2.52, 0, -0.642)
var _block: Block
var _shots := 0
var _hits := 0
var _errors := 0
var _ticks := 0


func _initialize() -> void:
	_play.call_deferred()


func _physics_process(_delta: float) -> bool:
	_ticks += 1
	if _ticks > 8000:
		printerr("indoor_sweep_test: FAIL timeout")
		quit(1)
	return false


func _check(passed: bool, label: String) -> void:
	if not passed:
		_errors += 1
		printerr("indoor_sweep_test: FAIL ", label)


func _play() -> void:
	_clock()
	await _family_route()
	await _shelter()
	await _slam()
	await _search()
	await _save_in_raid()
	await _stairs()
	print("indoor_sweep_test: ", "PASS" if _errors == 0 else "FAIL")
	quit(0 if _errors == 0 else 1)


func _clock() -> void:
	var world := District.new()
	world.start(103)
	_check(
		is_zero_approx(world.advance(180.0, false, false)) and world.raid_level() == 0,
		"no sweep after successful defense"
	)
	var old := world.snapshot()
	old.erase("last_breach")
	_check(world.restore(old) and world.raid_level() == 0, "old save")
	var loss := world.advance(180.0, false, false)
	_check(is_zero_approx(loss) and not world.life.bleeding, "no synthetic damage on breach")
	for level in range(1, 7):
		_check(
			world.raid_level() == level and is_equal_approx(world.raid_remaining(), 15.0),
			"15 seconds in %d" % level
		)
		world.advance(15.0, false, false)
	_check(world.raid_level() == 0 and world.raid_remaining() == 0, "withdrawal")
	var before := world.snapshot()
	var corrupt := before.duplicate(true)
	corrupt.last_breach = world.attacks + 1
	_check(not world.restore(corrupt) and world.snapshot() == before, "invalid wave has no effect")
	_check(world.restore(old), "old save can replace a breached one")
	world.advance(180.0 + 60.0, false, false)
	_check(world.raid_level() == 5, "clock skip")
	world.advance(120.0, false, false)
	_check(world.raid_level() == 0, "next successful defense clears sweep")


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	event.physical_keycode = code
	_block._unhandled_key_input(event)


func _setup(level: int, opened: bool, at: Vector3) -> void:
	change_scene_to_file("res://src/neighborhood/block.tscn")
	await scene_changed
	_block = current_scene
	_block.save_path = "user://test_sweep_%d_%d.save" % [OS.get_process_id(), Time.get_ticks_usec()]
	_block.district.people[0].alive = false
	_block.district.relations["구청"] = "흡수"
	if level < 6:
		_block.district.rooms[level].open = opened
	_block.show_floor(level, at)
	_shots = 0
	_hits = 0
	_block.sweep.bullets.fired.connect(func(_from, _way, _shooter): _shots += 1)
	_block.sweep.bullets.struck.connect(
		func(_at, _normal, kind, _body):
			if kind == "flesh":
				_hits += 1
	)
	await physics_frame


func _start() -> void:
	_block._advance(180.0 - _block.district.clock)
	_block.district.advance((_block.level - 1) * 15.0, false, false)
	for i in 3:
		await physics_frame
	var team := _block.sweep.patrol
	_check(team != null and team.guards.size() == 1 and not team.checkpoint.enabled, "one hostile, no checkpoint")


func _shelter() -> void:
	await _setup(1, false, Vector3(1.5, 0, -2.1))
	_block._advance(148.0)
	_key(KEY_E)
	_check(is_equal_approx(_block._until_attack(), 25.0), "warning ends sleep")
	_key(KEY_E)
	_check(is_equal_approx(_block._until_attack(), 25.0), "no time skip in alarm")
	await _start()
	var soldier := _block.sweep.patrol.guards[0]
	_key(KEY_E)
	_check(_block.district.raid_level() == 1, "cannot sleep through a sweep")
	var space := soldier.get_world_3d().direct_space_state
	for x in [0.1, 2.47, 4.1]:
		_check(not Sight.is_clear(space, Vector3(x, 1.6, 1.8), Vector3(x, 1.6, -1.5)), "full height wall and door")
	var gun := _block.sweep.bullets
	gun.fire(soldier, Vector3(0, 1.4, 2), Vector3(0, 1.4, 1.7), Vector3.FORWARD, 110, 17)
	for i in 5:
		await physics_frame
	_check(gun.flying.is_empty() and _hits == 0, "projectile hits cutaway wall")
	_check(_block.sweep.impact_marks.get_child_count() == 0, "no floating marks above cutaway")
	gun.fire(soldier, Vector3(2.46, 1.4, 2), Vector3(2.46, 1.4, 1.7), Vector3.FORWARD, 110, 17)
	for i in 5:
		await physics_frame
	_check(_block.sweep.impact_marks.get_child_count() == 1, "door stops round")
	_shots = 0
	var leaked := false
	for i in 900:
		if _block.sweep.patrol != null:
			leaked = (
				leaked or soldier.is_seen() or soldier.exposure > 0 or not _block.sweep.patrol.threats().is_empty()
			)
		await physics_frame
	_check(not leaked and _shots == 0 and _block.resident.health.current == 100.0, "concealed for entire sweep")
	_check(_block.sweep.patrol == null and _block.district.raid_level() == 2, "soldier leaves floor")
	print("indoor_sweep_test: closed door shots ", _shots, " health ", _block.resident.health.current)


func _slam() -> void:
	await _setup(1, true, BEHIND)
	await _start()
	_block.district.search(1)
	for i in 420:
		if _shots >= 2:
			break
		await physics_frame
	var soldier := _block.sweep.patrol.guards[0]
	_check(_shots == 2 and _hits >= 1 and _block.district.life.bleeding, "active shot and bleeding")
	_key(KEY_E)
	_check(not _block.district.rooms[1].open, "door closes")
	for i in 12:
		await physics_frame
	_key(KEY_3)
	var remaining := _block.resident.health.current
	_check(not _block.district.life.bleeding and remaining > 0.0, "first aid")
	var stayed_out := true
	for i in 360:
		await physics_frame
		stayed_out = stayed_out and soldier.position.z > 0.6 and not soldier.is_seen()
	_check(
		stayed_out and _shots == 2 and _block.resident.health.current == remaining,
		"no path or shots across closed door"
	)
	print("indoor_sweep_test: shut after ", _shots, " shots, health ", remaining)


func _search() -> void:
	await _setup(3, true, Vector3(1.6, 0, -3.36))
	await _start()
	var guard := _block.sweep.patrol.guards[0]
	var entered := false
	var contacted := false
	var first := -1
	for i in 880:
		await physics_frame
		if _block.district.life.dead:
			break
		if guard.position.z < 0.0 and guard.position.x > 1.9:
			entered = true
		if guard.exposure > 0 and not contacted:
			contacted = true
			first = i
		if not contacted:
			_check(guard.last_seen == Vector3.ZERO, "room check does not know player location")
		if _shots > 0:
			_check(contacted and i - first >= 60, "must see and warn before firing")
			break
	_check(entered and _shots > 0, "hostile walks through open door then fires")
	print("indoor_sweep_test: room entry ", entered, " first sight tick ", first)


func _save_in_raid() -> void:
	await _setup(2, false, BEHIND)
	_block.sweep.difficulty = Patrol.Difficulty.HARD
	await _start()
	for i in 190:
		await physics_frame
	var pose := _block.sweep.patrol.guards[0].position
	var clock := _block.district.clock
	_key(KEY_K)
	for i in 45:
		await physics_frame
	_key(KEY_L)
	_check(
		is_equal_approx(clock, _block.district.clock) and _block.district.raid_level() == 2, "resume on same floor"
	)
	_check(_block.sweep.patrol.guards[0].position.is_equal_approx(pose), "resume at same position")
	_check(_block.sweep.patrol.difficulty == Patrol.Difficulty.HARD, "restore difficulty")
	_check(_block.resident.footstep.get_connections().size() == 2, "one patrol and one sound listener")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_block.save_path))


func _stairs() -> void:
	await _setup(3, false, Vector3(-2.71, 0, 0.86))
	await _start()
	_key(KEY_F9)
	_check(not _block.camera.shake_enabled, "camera setting")
	var gun := _block.sweep.bullets
	gun.fire(null, Vector3(0, 1.3, 1.9), Vector3(0.2, 1.3, 1.9), Vector3.RIGHT, 10, 17)
	_check(not gun.flying.is_empty(), "bullet in flight")
	# 단일 층 검사에서는 배치 직후 날아가던 탄과 연결을 확인한다. 실제 동선은 raid_walk_test에서 검증한다.
	_block.show_floor(2,Block.UP + Vector3.BACK * 0.60)
	_check(_block.level == 2 and _block.sweep.patrol == null and gun.flying.is_empty(), "no transferred attack")
	_check(_block.resident.footstep.get_connections().size() == 1, "disconnect old patrol")
	for step in 30:
		await physics_frame
	_block.show_floor(3,Block.DOWN + Vector3.BACK * 0.60)
	_check(_block.level == 3 and _block.sweep.patrol != null, "same search on reentry")
	_block.resident.health.apply(200.0, Vector3.FORWARD)
	_key(KEY_5)
	_check(
		_block.district.life.id == 2 and _block.level == 5 and _block.district.raid_level() == 3,
		"death and new character keep raid"
	)


func _family_route() -> void:
	await _setup(3, false, Vector3(5.8, 0, 2.1))
	_block.district.people[0].alive = true
	_block._show_people()
	var kin = _block._family[0]
	_key(KEY_E)
	_check(kin.leaving and _block.district.people[0].shelter == 1, "kin takes stairs")
	for i in 190:
		await physics_frame
	_check(is_instance_valid(kin) and kin.position.x < 4.0, "family member crossed the hall")
	for i in 330:
		await physics_frame
	_check(_block._family.is_empty() and _block.sweep._bystanders.is_empty(), "kin left the floor")
	_block.show_floor(1, BEHIND)
	_block._advance(160.0 - _block.district.clock)
	for i in 72:
		await physics_frame
	_check(_block._family[0].position.z > 3 and _block._family[0].sheltering, "family ducks at alarm")
	var door := _block.landing.door
	var marks := _block.sweep.impact_marks
	marks.add_mark(door.position + Vector3.BACK * 0.06, Vector3.BACK, "concrete", door)
	var before: Vector3 = marks.get_child(0).global_position
	_key(KEY_E)
	_check(before.distance_to(marks.get_child(0).global_position) > 0.4, "marks move with the door")
