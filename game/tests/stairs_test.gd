extends SceneTree
## 계단 진입을 보기 전후를 비교한다. 대피, 분대의 사선과 두 번의 저장도 같은 세계 시계로 확인한다.
const Block := preload("res://src/neighborhood/block.gd")
const District := preload("res://src/neighborhood/district.gd")
const Guard := preload("res://src/patrol/guard.gd")
var world: Block
var bad := 0
var shots := 0
var ticks := 0
var slot := "user://test_stairs_%d.save" % OS.get_process_id()


func _initialize() -> void:
	_play.call_deferred()


func _physics_process(_delta: float) -> bool:
	ticks += 1
	if ticks > 4400:
		printerr("stairs_test: FAIL watchdog")
		quit(1)
	return false


func _check(ok: bool, reason: String) -> void:
	if not ok:
		bad += 1
		printerr("stairs_test: FAIL ", reason)


func _press(code: Key) -> void:
	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = code
	k.physical_keycode = code
	world._unhandled_key_input(k)


## 이동 시간만 고정한 분대 검사. 실제 경사면을 밟는 경우는 raid_walk_test에 둔다.
func _descend() -> void:
	world.sweep.took_stairs(world.district,world.level-1)
	world.show_floor(world.level-1,Block.UP+Vector3.BACK*0.60)


func _setup() -> void:
	change_scene_to_file("res://tests/squad_fixture.tscn")
	await scene_changed
	world = current_scene
	_check(world.save_path != Block.SAVE_PATH, "separate practice")
	world.save_path = slot
	shots = 0
	world.sweep.bullets.fired.connect(func(_a, _b, _c): shots += 1)
	await physics_frame


func _play() -> void:
	await _setup()
	_descend()
	_check(world.level == 2 and world.sweep.trail.order.is_empty(), "unseen departure")
	for i in 345:
		await physics_frame
	_check(world.sweep.patrol == null and shots == 0, "no magic follow")
	await _setup()
	for i in 90:
		if world.sweep.patrol.guards[0].state == Guard.State.ALERT:
			break
		await physics_frame
	var scout := world.sweep.patrol.guards[0]
	_check(scout.exposure > 0.0 and scout.state == Guard.State.ALERT, "verified sight at stairs")
	scout.marksman.gun.ammo -= 2
	var ammo := scout.marksman.gun.ammo
	_descend()
	_check(
		world.level == 2 and world.sweep.patrol == null and not world.sweep.trail.order.is_empty(), "chase starts"
	)
	if world.sweep.trail.order.is_empty():
		quit(1)
		return
	var started := world.district.clock
	var eta: float = world.sweep.trail.order.at
	_check(eta - started >= 2.4, "physical delay")
	_press(KEY_K)
	for i in 28:
		await physics_frame
	_press(KEY_L)
	_check(world.sweep.trail.order.get("at") == eta and world.sweep.patrol == null, "saved during stair travel")
	# 먼저 문 안쪽으로 피하고 E로 닫는다. 누구도 새 위치를 알 수 없다.
	world.resident.position = Vector3(2.52, 0, -0.642)
	_press(KEY_E)
	_check(not world.district.rooms[2].open, "shelter")
	for i in 380:
		await physics_frame
		if world.sweep.patrol != null:
			break
	if world.sweep.patrol == null:
		_check(false, "scout never arrived")
		quit(1)
		return
	scout = world.sweep.patrol.guards[0]
	_check(
		absf(world.district.clock - eta) < 0.04 and scout.position.distance_to(Block.UP) < 0.5,
		"right arrival stair"
	)
	_check(scout.marksman.gun.ammo == ammo and scout.last_seen == Vector3.ZERO, "no cross-floor target")
	print("stairs_test: pursuit delay %.2f s" % (world.district.clock - started))
	for i in 141:
		await physics_frame
	var team := world.sweep.patrol
	_check(team.guards.size() == 2 and team.guards[1].intercept_lead == scout, "second guard on delay")
	if team.guards.size() != 2:
		quit(1)
		return
	var cover := team.guards[1]
	_check(scout.position.distance_to(cover.position) > 0.9, "separate positions")
	var at := cover.position
	var first := scout.position
	_press(KEY_K)
	for i in 55:
		await physics_frame
	_press(KEY_L)
	team = world.sweep.patrol
	_check(
		(
			team.guards.size() == 2
			and team.guards[1].position.is_equal_approx(at)
			and team.guards[0].position.is_equal_approx(first)
		),
		"recover team"
	)
	var record := world.sweep.snapshot(world.district)
	record.cover.ammo = -1
	_check(not Block.Sweep.valid(record, world.district), "bad cover")
	record = world.sweep.snapshot(world.district)
	record.trail.to = 6
	_check(not Block.Sweep.valid(record, world.district), "invalid destination")
	for i in 340:
		await physics_frame
	_check(
		shots == 0 and team.threats().is_empty() and not team.detected and world.resident.health.current == 100.0,
		"both blocked by door"
	)
	print("stairs_test: hidden through team sweep, shots ", shots)
	await _setup()
	for i in 85:
		if world.sweep.patrol.guards[0].state == Guard.State.ALERT:
			break
		await physics_frame
	_descend()
	world.resident.position = Block.DOWN
	_descend()
	_check(world.level == 1 and world.sweep.trail.order.to == 2, "no unobserved second flight")
	for i in 400:
		await physics_frame
	_check(world.sweep.patrol == null and shots == 0, "lost pursuers")
	await _family()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(slot))
	print("stairs_test: ", "PASS" if bad == 0 else "FAIL")
	quit(0 if bad == 0 else 1)


func _family() -> void:
	change_scene_to_file("res://src/neighborhood/block.tscn")
	await scene_changed
	world = current_scene
	world.save_path = slot
	world.district.people[0].alive = true
	world.show_floor(3, Block.SPAWN)
	world._advance(155.1 - world.district.clock)
	for i in 150:
		await physics_frame
	var kin: Dictionary = world.district.people[0]
	var before: Vector3 = world._family[0].position
	_check(kin.shelter == 1 and world.district.family_floor(kin) == 3 and before.x < 4.0, "autonomous movement")
	_press(KEY_K)
	for i in 26:
		await physics_frame
	_press(KEY_L)
	_check(before.distance_to(world._family[0].position) < 0.05, "same hall position on load")
	kin = world.district.people[0]
	world.show_floor(2, Block.SPAWN)
	for i in 270:
		await physics_frame
	_check(
		world.district.family_floor(kin) == 2 and world._family.size() == 1 and world._family[0].leaving,
		"passes level two"
	)
	world.show_floor(1, Block.SPAWN)
	_check(world._family.is_empty(), "no duplicate kin at destination")
	for i in 380:
		await physics_frame
	_check(
		world.district.family_floor(kin) == 1 and world._family.size() == 1 and not world._family[0].leaving,
		"reached shelter"
	)
	var saved := world.district.snapshot()
	saved.people[0].arrival = INF
	_check(not world.district.restore(saved), "reject broken arrival")
	var fast := District.new()
	fast.start(103)
	fast.people[0].alive = true
	fast.advance(174.0, false, false)
	_check(fast.family_floor(fast.people[0]) == 1, "clock skip")
	print("stairs_test: family 3 -> 2 -> 1")
