extends SceneTree
## 총알과 피격 검사: 탄도와 충돌, 자세별 명중, 총의 상태, 피해와 회복, 쓰러짐과 다시 시작, 화면 표시를 본다.
## 실행 (저장소 루트에서): godot --headless --path game --fixed-fps 60 --script res://tests/gunfire_test.gd
## 종료 코드: 통과 0, 실패 1

const Bullets := preload("res://src/combat/bullets.gd")
const Character := preload("res://src/character/character.gd")
const CharacterScene := preload("res://src/character/character.tscn")
const Firearm := preload("res://src/combat/firearm.gd")

const TICK := 1.0 / 60.0
## 사방 4m가 빈 중앙 통로
const OPEN := Vector3(0, 0, 0)

var _player: Character
var _bullets: Bullets
## 날아간 구간들과 맞은 기록 [위치, 법선, 종류, 맞은 것]
var _path: Array = []
var _struck: Array = []
var _failures := 0
var _errors := ErrorLog.new()


class ErrorLog extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			count += 1


func _initialize() -> void:
	OS.add_logger(_errors)
	await process_frame
	root.size = Vector2i(1600, 900)
	for scenario: Callable in [
		_bullets_take_time_and_keep_their_way, _nothing_is_tunnelled, _the_nearest_thing_is_hit, _stance_decides_the_hit,
		_a_wall_at_the_muzzle_stops_it, _anyone_can_shoot, _the_rifle_counts_rounds, _spread_grows_and_settles,
		_body_parts_and_recovery, _the_body_flinches_away, _shake_can_be_turned_off, _death_falls_and_locks,
		_falls_where_there_is_room, _restart_heals, _entry_needs_cover, _hud_shows_only_when_hurt,
	]:
		var before := _failures
		await _restart()
		await scenario.call()
		print("gunfire_test: %s %s" % ["ok  " if _failures == before else "FAIL", scenario.get_method()])
	print("gunfire_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d checks)" % _failures))
	quit(0 if _failures == 0 else 1)


## 스크립트 오류가 나면 기다리던 흐름이 끊기므로 바로 끝낸다
func _physics_process(_delta: float) -> bool:
	if _errors.count > 0:
		printerr("gunfire_test: FAIL: errors were logged, see above")
		quit(1)
	return false


func _bullets_take_time_and_keep_their_way() -> void:
	# 11m 앞에서 옆으로 달리는 사람의 지금 자리를 쏘면, 총알이 닿을 때는 이미 지나갔다
	await _put(OPEN + Vector3(-1.5, 0, 0))
	_player.move_direction = Vector3.RIGHT
	_player.wants_run = true
	await _ticks(25)
	var at := _player.global_position
	var from := Vector3(at.x, 1.2, at.z + 11.0)
	_shoot(from, Vector3.FORWARD)
	await _ticks(20)
	_check(_struck.is_empty() or _struck[0][2] != "flesh", "a shot at where a runner was misses")
	_check(is_equal_approx(_path[0][0].distance_to(_path[0][1]), Firearm.BULLET_SPEED * TICK), "flies %.2f m each tick" % (Firearm.BULLET_SPEED * TICK))
	for i in range(1, _path.size()):
		_check(_path[i][0].is_equal_approx(_path[i - 1][1]), "each piece starts where the last one ended")
		_check(absf(_path[i][1].x - at.x) < 0.001, "does not turn after the runner")
	# 앞서 겨누면 맞는다
	_bullets.reset()
	_struck.clear()
	await _put(OPEN + Vector3(-1.5, 0, 0))
	_player.move_direction = Vector3.RIGHT
	await _ticks(25)
	at = _player.global_position
	_shoot(Vector3(at.x, 1.2, at.z + 11.0), Vector3(_player.run_speed * 11.0 / Firearm.BULLET_SPEED, 0, -11.0).normalized())
	await _ticks(20)
	_check(_kinds() == ["flesh"], "leading the runner hits, got %s" % [_kinds()])


func _nothing_is_tunnelled() -> void:
	# 한 틱에 5m를 나는 총알도 27cm 담장과 36cm 고깔, 인물을 지나치지 않는다. 출발 위치를 조금씩 바꿔 본다
	await _put(OPEN)
	for i in 12:
		var back := 0.7 + i * 0.21
		for shot: Array in [
			[Vector3(9.12 + back, 0.8, 5.6), Vector3.LEFT, "concrete", 9.12 + 0.135],
			[Vector3(2.55, 0.3, 9.72 + back), Vector3.FORWARD, "concrete", 9.72 + 0.2],
			[Vector3(0, 1.2, back), Vector3.FORWARD, "flesh", 0.3],
		]:
			_struck.clear()
			_bullets.fire(null, shot[0], shot[0], shot[1], 300.0, 0.0)
			await _ticks(4)
			_check(_struck.size() == 1 and _struck[0][2] == shot[2], "300 m/s stops at %s from %.2f m, got %s" % [shot[2], back, _kinds()])
			if _struck.size() == 1:
				var reached: float = _struck[0][0].x if shot[1].x != 0.0 else _struck[0][0].z
				_check(absf(reached - shot[3]) < 0.04, "stops on the surface, got %.2f for %.2f" % [reached, shot[3]])
				_check(_struck[0][1].dot(shot[1]) < -0.9, "the normal faces the shooter")


func _the_nearest_thing_is_hit() -> void:
	# 승용차 지붕(1.47m)보다 낮으면 차가, 높으면 뒤에 선 사람이 맞는다
	await _put(Vector3(5.8, 0, -5.98))
	_shoot(Vector3(5.8, 1.2, -1), Vector3.FORWARD)
	await _ticks(10)
	_check(_kinds() == ["metal"], "the car takes the low shot, got %s" % [_kinds()])
	_check(_player.health.current == _player.health.maximum, "nobody behind the car is hurt")
	_check(_path[-1][1].is_equal_approx(_struck[0][0]), "the flight ends at the surface")
	_struck.clear()
	_shoot(Vector3(5.8, 1.6, -1), Vector3.FORWARD)
	await _ticks(10)
	_check(_kinds() == ["flesh"], "the head above the car is hit, got %s" % [_kinds()])


func _stance_decides_the_hit() -> void:
	await _put(OPEN)
	for try: Array in [[false, 1.6, true], [true, 1.6, false], [true, 1.0, true]]:
		_player.wants_crouch = try[0]
		await _ticks(30)
		_struck.clear()
		_shoot(Vector3(0, try[1], 5), Vector3.FORWARD)
		await _ticks(6)
		_check(("flesh" in _kinds()) == try[2], "crouch=%s at %.1f m hits=%s, got %s" % [try[0], try[1], try[2], _kinds()])
		_bullets.reset()


func _a_wall_at_the_muzzle_stops_it() -> void:
	# 몸은 담장 이쪽, 총구는 저쪽에 있다
	await _put(Vector3(11.5, 0, 5.6))
	_bullets.fire(null, Vector3(8.7, 1.1, 5.6), Vector3(9.5, 1.1, 5.6), Vector3.RIGHT, Firearm.BULLET_SPEED, Firearm.DAMAGE)
	_check(_kinds() == ["concrete"] and _bullets.flying.is_empty(), "stops at the wall at once, got %s" % [_kinds()])
	await _ticks(6)
	_check(_player.health.current == _player.health.maximum, "nobody across the wall is hurt")
	# 총구보다 가까이 붙은 사람은 지나치지 않는다
	await _put(OPEN)
	_struck.clear()
	_bullets.fire(null, Vector3(0, 1.3, 0.6), Vector3(0, 1.3, -0.5), Vector3.FORWARD, Firearm.BULLET_SPEED, Firearm.DAMAGE)
	_check(_kinds() == ["flesh"], "someone inside the muzzle is hit, got %s" % [_kinds()])


func _anyone_can_shoot() -> void:
	# 인물이 쏘면 자기 몸은 빼고 다른 인물을 맞힌다
	await _put(OPEN)
	var other: Character = CharacterScene.instantiate()
	current_scene.get_node("Characters").add_child(other)
	other.global_position = Vector3(0, 0, -5)
	await _ticks(3)
	_bullets.fire(_player, Vector3(0, 1.2, 0), Vector3(0, 1.2, -0.2), Vector3.FORWARD, Firearm.BULLET_SPEED, Firearm.DAMAGE)
	await _ticks(6)
	_check(_struck.size() == 1 and _struck[0][3] == other, "hits the other one, not the shooter")
	_check(_player.health.current == 100.0 and other.health.current == 100.0 - Firearm.DAMAGE, "only the other one is hurt")


func _the_rifle_counts_rounds() -> void:
	var gun := Firearm.new()
	gun.reset(3)
	var times: Array[int] = []
	var tick := 0
	while gun.ammo > 0 and tick < 600:
		gun.tick(TICK)
		if gun.is_ready():
			gun.spend()
			times.append(tick)
		tick += 1
	_check(times.size() == Firearm.MAGAZINE, "a magazine holds %d" % Firearm.MAGAZINE)
	for i in range(1, times.size()):
		_check(times[i] - times[i - 1] == 6, "one round every 6 ticks, got %d" % (times[i] - times[i - 1]))
	_check(not gun.is_ready() and gun.reload() and not gun.reload(), "an empty rifle reloads once")
	var wait := 0
	while gun.reloading and wait < 600:
		gun.tick(TICK)
		_check(not gun.reloading or not gun.is_ready(), "cannot fire while reloading")
		wait += 1
	_check(absi(wait - roundi(Firearm.RELOAD_TIME * 60.0)) <= 1, "reloading takes %.1f s, got %d ticks" % [Firearm.RELOAD_TIME, wait])
	_check(gun.ammo == Firearm.MAGAZINE and gun.reserve == Firearm.RESERVE - Firearm.MAGAZINE, "rounds move from the reserve")
	gun.ammo = 0
	gun.reserve = 0
	_check(not gun.reload(), "nothing left to load")


func _spread_grows_and_settles() -> void:
	var sizes := {}
	for mode: String in ["first", "third", "moving", "settled"]:
		var gun := Firearm.new()
		gun.reset(11)
		var total := 0.0
		for i in 300:
			gun.bloom = 0.0
			gun.kick = Vector2.ZERO
			gun.ammo = Firearm.MAGAZINE
			if mode in ["third", "settled"]:
				gun.spend()
				gun.spend()
			if mode == "settled":
				for _tick in 40:
					gun.tick(TICK)
			if mode == "moving":
				gun.tick(TICK, 3.0)
			total += rad_to_deg(gun.scatter(Vector3.FORWARD).angle_to(Vector3.FORWARD))
		sizes[mode] = total / 300.0
	_check(sizes.first > 0.2 and sizes.first < 1.0, "the first shot is tight but not perfect, got %.2f" % sizes.first)
	_check(sizes.third > sizes.first * 1.5, "a burst opens up, got %s" % [sizes])
	_check(sizes.moving > sizes.third, "walking is worse, got %s" % [sizes])
	_check(absf(sizes.settled - sizes.first) < 0.15, "settles after a pause, got %s" % [sizes])
	print("gunfire_test: mean error in degrees %s" % [sizes])
	var again: Array = []
	for i in 2:
		var gun := Firearm.new()
		gun.reset(5)
		var ways: Array = []
		for shot in 10:
			ways.append(gun.scatter(Vector3.RIGHT))
			gun.spend()
		again.append(ways)
	_check(again[0] == again[1] and again[0][0] != again[0][1], "the same seed gives the same shots")


func _body_parts_and_recovery() -> void:
	await _put(OPEN)
	var lost := {}
	for part: Array in [["leg", 0.4], ["chest", 1.2], ["head", 1.65]]:
		_player.health.reset()
		_shoot(Vector3(0, part[1], 5), Vector3.FORWARD)
		await _ticks(6)
		lost[part[0]] = _player.health.maximum - _player.health.current
	_check(lost.leg > 0.0 and lost.leg < lost.chest and lost.chest < lost.head, "leg < chest < head, got %s" % [lost])
	_check(lost.head < 50.0, "one shot never kills, got %s" % [lost])
	# 첫 주차장에서도 피가 멎은 뒤에만 기존 자동 회복 시간을 잰다.
	_check(_player.bleeding, "parking hit needs treatment")
	current_scene.building.district.life.bandage = 1
	_key(KEY_3)
	_check(not _player.bleeding, "field dressing stops bleeding")
	var hurt := _player.health.current
	await _ticks(int(_player.health.recovery_delay * 60.0) - 30)
	_check(is_equal_approx(_player.health.current, hurt), "does not heal at once")
	await _ticks(60 * 8)
	_check(is_equal_approx(_player.health.current, _player.health.maximum), "heals after a while, got %.0f" % _player.health.current)


func _the_body_flinches_away() -> void:
	# 네 방향의 짧은 반동을 같은 부상 자세에서 비교한다. 통증으로 구부린 상체는 반동보다 오래 남는다.
	await _put(OPEN)
	_player.pain = 1.0
	await _ticks(40)
	for way: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		_player.health.reset()
		var still := _head()
		_player.take_hit(17.0, way, _player.global_position + Vector3.UP * 1.2)
		var pushed := 0.0
		for i in 12:
			await physics_frame
			await process_frame
			pushed = maxf(pushed, (_head() - still).dot(way))
		_check(pushed > 0.08 and pushed < 0.4, "the head moves toward %s, got %.2f m" % [way, pushed])
		await _ticks(40)
		_check(_head().distance_to(still) < 0.02, "and comes back, got %.3f" % _head().distance_to(still))
	_player.move_direction = Vector3.RIGHT
	_player.wants_run = true
	await _ticks(20)
	_player.take_hit(17.0, Vector3.LEFT, _player.global_position + Vector3.UP * 1.2)
	await _ticks(2)
	_check(is_equal_approx(_player.velocity.x, _player.run_speed), "a hit does not stop a runner")


func _shake_can_be_turned_off() -> void:
	await _put(OPEN)
	await _ticks(90)
	var camera: Camera3D = current_scene.get_node("QuarterCamera")
	for on: bool in [true, false]:
		if not on:
			_key(KEY_F9)
		var still := camera.global_position
		var turned := camera.global_basis
		var moved := Vector3.ZERO
		_player.take_hit(17.0, Vector3.RIGHT, _player.global_position + Vector3.UP * 1.2)
		for i in 40:
			await physics_frame
			if (camera.global_position - still).length() > moved.length():
				moved = camera.global_position - still
			_check(camera.global_basis == turned, "the view never tilts")
		if on:
			_check(moved.length() > 0.03 and moved.length() < 0.16, "a light push, got %.3f m" % moved.length())
			_check(moved.dot(Vector3.LEFT) > 0.0, "the picture is pushed along with the bullet, got %s" % moved)
		else:
			_check(moved.is_zero_approx(), "F9 stops the shake, got %s" % moved)
		_check(camera.global_position.distance_to(still) < 0.002, "ends where it was")
	_check(_part("CombatHud", "Marks").get_parent()._hits.size() > 0, "the direction still shows without the shake")
	_key(KEY_F9)
	_check(camera.shake_enabled, "F9 turns it on again")


func _death_falls_and_locks() -> void:
	await _put(OPEN)
	_player.move_direction = Vector3.RIGHT
	_player.wants_run = true
	await _ticks(10)
	var hits := 0
	while _player.health.is_alive() and hits < 20:
		_player.take_hit(Firearm.DAMAGE, Vector3.FORWARD, _player.global_position + Vector3.UP * 1.2)
		hits += 1
	_check(hits == 6, "six body shots, got %d" % hits)
	_check(_player.state == Character.State.DOWN, "goes down")
	await _ticks(70)
	var at := _player.global_position
	await process_frame
	var head := _head()
	_check(head.y < 0.45 and head.y > 0.05, "lies on the ground, head at %.2f" % head.y)
	_check((head - at).dot(Vector3.FORWARD) > 1.0, "falls the way it was pushed, got %s" % (head - at))
	_player.wants_crouch = true
	_player.look_direction = Vector3.LEFT
	var facing := _player.global_basis
	await _ticks(40)
	_check(_player.global_position.is_equal_approx(at) and _player.global_basis.is_equal_approx(facing), "cannot move or turn")
	_struck.clear()
	_shoot(at + Vector3(0, 1.2, 4), Vector3.FORWARD)
	await _ticks(6)
	_check(not "flesh" in _kinds(), "bullets do not hit the empty air above")
	_check(_part("AlertHud", "Title").is_visible_in_tree() and _part("AlertHud", "Title").text == "쓰러짐", "the screen says so")
	_check(not current_scene.arrived, "no result for the dead")
	# 남은 몸을 문 앞으로 옮겨도 도착이 아니다
	_player.global_position = Vector3(0, 0, -12.6)
	await _ticks(3)
	_check(not current_scene.arrived, "the dead do not arrive")


func _falls_where_there_is_room() -> void:
	# 차 바로 앞에서 차 쪽으로 맞아도 차 안으로 넘어지지 않는다
	await _put(Vector3(3.2, 0, -4.5))
	_player.take_hit(500.0, Vector3.RIGHT, _player.global_position + Vector3.UP)
	await _ticks(70)
	await process_frame
	var query := PhysicsPointQueryParameters3D.new()
	query.position = _head()
	query.collision_mask = 1
	_check(_player.get_world_3d().direct_space_state.intersect_point(query).is_empty(), "the head is not inside the car, at %s" % _head())


func _restart_heals() -> void:
	await _put(OPEN)
	await _ticks(5)
	var model: Node3D = _player.get_node("Model")
	var worn: Dictionary = model.wardrobe.worn.duplicate()
	_player.take_hit(500.0, Vector3.FORWARD, _player.global_position + Vector3.UP)
	_shoot(Vector3(0, 3, 12), Vector3.FORWARD)
	await _ticks(20)
	_shoot(Vector3(0, 3, 12), Vector3.FORWARD)
	_key(KEY_R)
	_check(_player.health.current == 100.0 and _player.state == Character.State.IDLE, "R heals")
	_check(_bullets.flying.is_empty(), "R clears the bullets")
	_check(model.transform.is_equal_approx(Transform3D.IDENTITY) and _player.collision_layer == 2, "R stands the body up")
	_check(model.wardrobe.worn == worn, "same equipment")
	await _ticks(3)
	await process_frame
	_check(_head().y > 1.3, "stands, head at %.2f" % _head().y)
	_check(not _part("AlertHud", "Title").is_visible_in_tree() and not _part("CombatHud", "Edge").visible, "a clean screen")
	_player.move_direction = Vector3.FORWARD
	await _ticks(20)
	_check(_player.global_position.z < 12.9, "moves again")
	_player.take_hit(500.0, Vector3.FORWARD, _player.global_position + Vector3.UP)
	_key(KEY_F6)
	_check(_player.health.is_alive() and current_scene.map.name == &"TrainingYard", "F6 heals too")
	await _ticks(20)
	_check(_player.global_position.z < -0.1, "walks in the training yard")
	_key(KEY_F6)
	_check(current_scene.map.bullets.flying.is_empty(), "fresh bullets in a fresh map")


func _entry_needs_cover() -> void:
	await _put(Vector3(0, 0, -10.6))
	_player.take_hit(80.0, Vector3.FORWARD, _player.global_position + Vector3.UP)
	_player.move_direction = Vector3.FORWARD
	await _ticks(60)
	_check(current_scene.arrived, "arrives hurt")
	_check(not _player.health.safe, "no invulnerability at the doorway")
	_player.move_direction = Vector3.ZERO
	_shoot(_player.global_position + Vector3(0, 1.2, 3), Vector3.FORWARD)
	await _ticks(6)
	_check(_player.health.current < 20.0, "the uncovered approach is dangerous")
	_key(KEY_R)
	await _put(Vector3(0,0,-15.9))
	var entry = current_scene.building.entrance
	_shoot(Vector3(0,1.15,-12.2), Vector3.FORWARD)
	await _ticks(6)
	_check(not _struck.is_empty() and entry.is_ancestor_of(_struck.back()[3]) and _player.health.current == 100.0, "closed door takes the shot")
	entry.set_open(true)
	await _ticks(14)
	_shoot(Vector3(0,1.15,-12.2), Vector3.FORWARD)
	await _ticks(6)
	_check(_player.health.current < 100.0, "open doorway passes the same shot")


func _hud_shows_only_when_hurt() -> void:
	await process_frame
	for part: String in ["Health", "Edge", "Notice"]:
		_check(not _part("CombatHud", part).visible, "%s is hidden at first" % part)
	var hud: CanvasLayer = current_scene.get_node("CombatHud")
	var camera: Camera3D = current_scene.get_node("QuarterCamera")
	await _put(OPEN)
	for from: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
		hud.reset()
		_player.health.reset()
		await _ticks(60)
		_player.take_hit(20.0, -from, _player.global_position + Vector3.UP * 1.2)
		var seen := camera.unproject_position(OPEN + from) - camera.unproject_position(OPEN)
		_check(hud._hits.size() == 1 and absf(hud._hits[0].toward.angle_to(seen)) < 0.25, "points at the shooter from %s" % from)
	_key(KEY_F1)
	for width: int in [480, 900, 1600]:
		root.size.x = width
		for open in [false, true]:
			if open:
				_key(KEY_TAB)
			await process_frame
			await process_frame
			var rect: Rect2 = _part("CombatHud", "Health").get_global_rect()
			_check(_part("CombatHud", "Health").visible, "health shows while hurt")
			for other: Control in [_part("Controls", "Help"), _part("ObjectiveHud", "Objective")]:
				_check(other.is_visible_in_tree() and not rect.intersects(other.get_global_rect()), "does not cover the help at %d px" % width)
			_check(not open or not rect.intersects(_part("Controls", "WardrobePanel").get_global_rect()), "does not cover the equipment at %d px" % width)
			_check(rect.end.x <= width and rect.end.y <= root.size.y, "stays on screen at %d px" % width)
		_key(KEY_TAB)
	_check(absf(hud.health_part - 0.8) < 0.01, "shows how much is left, got %.2f" % hud.health_part)
	for label: Label in hud.find_children("*", "Label", true, false):
		_check(not label.is_visible_in_tree(), "tells it without words or numbers")
	for part: Control in current_scene.get_node("CombatHud").find_children("*", "Control", true, false):
		_check(part.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s lets the mouse through" % part.name)


## 시작 장면을 새로 열고 순찰병을 치운다
func _restart() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	_player = current_scene.get_node("LocalPlayer").character
	_bullets = current_scene.map.bullets
	current_scene.get_node("LocalPlayer").set_physics_process(false)
	var patrol: Node3D = current_scene.map.patrol
	for guard in patrol.guards:
		guard.free()
	patrol.guards.clear()
	_path.clear()
	_struck.clear()
	_bullets.flew.connect(func(from: Vector3, to: Vector3) -> void: _path.append([from, to]))
	_bullets.struck.connect(func(point: Vector3, normal: Vector3, kind: String, victim: Node3D) -> void:
		_struck.append([point, normal, kind, victim]))
	await _ticks(5)


func _shoot(from: Vector3, way: Vector3) -> void:
	_bullets.fire(null, from, from, way, Firearm.BULLET_SPEED, Firearm.DAMAGE)


func _put(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.move_direction = Vector3.ZERO
	_player.reset_physics_interpolation()
	await _ticks(3)


func _head() -> Vector3:
	var skeleton: Skeleton3D = _player.get_node("Model").skeleton
	return skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("mixamorig_Head")).origin


func _kinds() -> Array:
	return _struck.map(func(hit: Array) -> String: return hit[2])


func _part(layer: String, part: String) -> Control:
	return current_scene.get_node(layer).find_child(part, true, false)


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		printerr("gunfire_test: FAIL: " + what)
