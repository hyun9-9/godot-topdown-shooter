extends SceneTree
## 추격과 사격 검사: 실제 주차장에서 경고와 조준 예고, 점사와 재장전, 엄폐와 수색, 복귀, 다른 사람을 피한 사격을 본다.
## 실행 (저장소 루트에서): godot --headless --path game --fixed-fps 60 --script res://tests/pursuit_test.gd
## 종료 코드: 통과 0, 실패 1

const Character := preload("res://src/character/character.gd")
const Firearm := preload("res://src/combat/firearm.gd")
const Guard := preload("res://src/patrol/guard.gd")
const GuardScene := preload("res://src/patrol/guard.tscn")
const Marksman := preload("res://src/patrol/marksman.gd")
const Patrol := preload("res://src/patrol/patrol.gd")
const Sight := preload("res://src/patrol/sight.gd")

const SOUTH := 180.0
const EAST := -90.0
const DOOR := Vector3(0, 0, -12.6)

var _player: Character
var _patrol: Patrol
var _tick := 0
## 쏜 기록 {tick, guard, origin, way}와 맞은 기록
var _shots: Array[Dictionary] = []
var _hits := 0
var _reloads := 0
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
		_warns_before_shooting, _standing_in_the_open_is_fatal, _short_bursts_and_pauses, _runners_are_harder_to_hit,
		_cover_stops_the_fire, _only_shoots_what_shows, _hunts_only_the_last_seen_place, _keeps_walking_its_route_afterwards,
		_never_walks_through_things, _holds_fire_behind_others, _strikes_up_close, _reloads_when_empty, _a_post_stays,
		_leaves_the_dead, _a_dash_can_make_it, _every_real_shot_is_fair, _restart_repeats_the_same,
	]:
		var before := _failures
		await _restart()
		await scenario.call()
		print("pursuit_test: %s %s" % ["ok  " if _failures == before else "FAIL", scenario.get_method()])
	print("pursuit_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d checks)" % _failures))
	quit(0 if _failures == 0 else 1)


## 스크립트 오류가 나면 기다리던 흐름이 끊기므로 바로 끝낸다
func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _errors.count > 0:
		printerr("pursuit_test: FAIL: errors were logged, see above")
		quit(1)
	return false


func _warns_before_shooting() -> void:
	var guard := _roamer(Vector2(0, -4), SOUTH)
	_patrol.show_sight(true)
	_put(Vector3(0, 0, 3))
	await _until_alert(guard)
	var alerted := _tick
	var aimed := -1
	while _shots.is_empty() and _tick - alerted < 300:
		await physics_frame
		_check(_player.health.current == 100.0, "unhurt before the first shot")
		if aimed < 0 and guard.marksman.is_busy():
			aimed = _tick
			await _ticks(2)
			_check(_threat(guard) == Patrol.Threat.AIMING, "the screen tells about the aim, got %d" % _threat(guard))
			_check(guard.get_node("AimLine").visible, "the aim line shows with F7")
	var wait: float = (_shots[0].tick - alerted) / 60.0
	_check(wait > 1.5 and wait < 2.5, "there is time to run after the warning, got %.2f s" % wait)
	_check((_shots[0].tick - aimed) / 60.0 > 0.5, "the aim shows long enough, got %.2f s" % ((_shots[0].tick - aimed) / 60.0))
	print("pursuit_test: first shot %.2f s after the warning, aim shown for %.2f s" % [wait, (_shots[0].tick - aimed) / 60.0])


func _standing_in_the_open_is_fatal() -> void:
	for distance: float in [4.0, 8.0]:
		var guard := _roamer(Vector2(0, -4), SOUTH)
		_put(Vector3(0, 0, -4 + distance))
		await _until_alert(guard)
		var alerted := _tick
		while _player.health.is_alive() and _tick - alerted < 900:
			await physics_frame
		var time := (_tick - alerted) / 60.0
		_check(not _player.health.is_alive(), "standing still at %.0f m ends in death" % distance)
		_check(time > 2.8 and time < 9.0, "but not at once, got %.1f s at %.0f m" % [time, distance])
		print("pursuit_test: standing at %.0f m survives %.1f s after the warning" % [distance, time])
		current_scene.restart()


func _short_bursts_and_pauses() -> void:
	var guard := _roamer(Vector2(0, -4), SOUTH)
	_put(Vector3(0, 0, 3))
	while _shots.size() < 15 and _tick < 3000:
		await physics_frame
		_player.health.reset()
	var burst := 1
	var ways: Array = [_shots[0].way]
	for i in range(1, _shots.size()):
		var gap: int = _shots[i].tick - _shots[i - 1].tick
		ways.append(_shots[i].way)
		if gap <= 12:
			_check(gap >= 6, "no faster than the rifle, got %d ticks" % gap)
			burst += 1
			_check(burst <= Marksman.BURST.y, "a burst is short, got %d" % burst)
		else:
			_check(burst >= Marksman.BURST.x, "a burst has at least two rounds, got %d" % burst)
			_check(gap >= 50, "aims again between bursts, got %d ticks" % gap)
			burst = 1
	_check(range(1, ways.size()).all(func(i: int) -> bool: return ways[i] != ways[i - 1]), "every round goes its own way")
	_check(_hits > 4 and _hits < _shots.size(), "neither always hits nor always misses, %d of %d" % [_hits, _shots.size()])
	_check(guard.marksman.gun.ammo == Firearm.MAGAZINE - _shots.size(), "each shot uses a round")


func _runners_are_harder_to_hit() -> void:
	var rates := {}
	for mode: String in ["stand", "walk", "run"]:
		_shots.clear()
		_hits = 0
		for i in 6:
			_player.move_direction = Vector3.ZERO
			var guard := _post(Vector2(0, -6), SOUTH)
			guard.random_seed = 50 + i * 31
			guard.reset()
			_put(Vector3(-2.5, 0, 2))
			await _until_alert(guard)
			_player.wants_run = mode == "run"
			var way := 1.0
			for tick in 420:
				if mode != "stand":
					if absf(_player.global_position.x) > 2.6:
						way = -signf(_player.global_position.x)
					_player.move_direction = Vector3.RIGHT * way
				await physics_frame
				_player.health.reset()
		await _ticks(10)
		rates[mode] = float(_hits) / _shots.size()
	print("pursuit_test: hit rate at 8 m: %s" % [rates])
	_check(rates.stand > rates.walk + 0.1 and rates.stand > rates.run + 0.2, "moving helps, got %s" % [rates])
	_check(rates.run > 0.1 and rates.run < 0.65, "a runner is hit sometimes, got %s" % [rates])
	_check(rates.stand < 0.97, "even standing is not a sure hit, got %s" % [rates])


func _cover_stops_the_fire() -> void:
	# 점사가 시작되자마자 밴 뒤로 숨는다
	var guard := _post(Vector2(-6, -0.2), SOUTH)
	_patrol.show_sight(true)
	_put(Vector3(-9.6, 0, 6.4))
	while _shots.is_empty() and _tick < 900:
		await physics_frame
	_check(_shots.size() == 1, "a burst begins")
	_put(Vector3(-6, 0, 5.98))
	await _ticks(2)
	var fired := _shots.size()
	var hp := _player.health.current
	for i in 240:
		await physics_frame
		_check(is_zero_approx(guard.exposure), "the van hides the player")
	_check(_shots.size() == fired and _player.health.current >= hp, "nobody shoots at a hidden player, %d more" % (_shots.size() - fired))
	_check(not guard.get_node("AimLine").visible, "the aim line goes away")
	# 다시 나오면 곧바로 맞지 않고 새로 겨눈다
	guard.state = Guard.State.PATROL
	guard.gauge = 1.0
	_put(Vector3(-9.6, 0, 6.4))
	var out := _tick
	while _shots.size() == fired and _tick - out < 300:
		await physics_frame
	_check((_tick - out) / 60.0 > 0.6, "coming out again leaves a moment, got %.2f s" % ((_tick - out) / 60.0))


func _only_shoots_what_shows() -> void:
	# 1.22m 담장 뒤: 서 있으면 담장 위로 나온 몸을 노리고, 웅크리면 쏘지 않는다
	_post(Vector2(7.5, 0), EAST)
	_put(Vector3(12.85, 0, 0))
	for i in 900:
		await physics_frame
		_player.health.reset()
	_check(_shots.size() >= 6 and _hits >= 2, "the body above the wall is in danger, %d of %d" % [_hits, _shots.size()])
	var over := 0.0
	for shot in _shots:
		over += (shot.origin + shot.way * ((12.18 - shot.origin.x) / shot.way.x)).y / _shots.size()
	_check(over > 1.22, "aims over the wall, got %.2f m" % over)
	_player.wants_crouch = true
	await _ticks(50)
	var fired := _shots.size()
	await _ticks(300)
	_check(_shots.size() == fired, "a crouch behind the wall is safe")


func _hunts_only_the_last_seen_place() -> void:
	# 밴 남쪽에서 들킨 뒤 숨어서 멀리 옮겨 간다. 순찰병은 옮겨 간 곳을 모르고, 차를 돌아 마지막으로 본 곳까지만 온다
	var guard := _roamer(Vector2(-3.0, -0.2), SOUTH)
	_put(Vector3(-2.6, 0, 6.0))
	await _until_alert(guard)
	await _ticks(30)
	_put(Vector3(6, 0, 10.5))
	await _ticks(2)
	var seen := guard.last_seen
	_check(seen.distance_to(Vector3(-2.6, 0, 6.0)) < 0.2, "remembers where the player was")
	_check(is_zero_approx(guard.exposure), "the new place is hidden")
	var states: Array = []
	var nearest := INF
	var searched := 0
	var left := 60 * 40
	while guard.state != Guard.State.PATROL and left > 0:
		if states.is_empty() or states[-1] != guard.state:
			states.append(guard.state)
		_player.global_position = Vector3(16.5, 0, 14.0)
		await physics_frame
		left -= 1
		_check(guard.last_seen == seen, "learns nothing new")
		nearest = minf(nearest, guard.global_position.distance_to(seen))
		if guard.state == Guard.State.SEARCH and guard.global_position.distance_to(seen) < 0.6:
			searched += 1
	_check(states == [Guard.State.ALERT, Guard.State.SEARCH, Guard.State.RETURN], "chase, search, return, got %s" % [states])
	_check(nearest < 0.6, "reaches the last seen place, got %.2f m" % nearest)
	_check(searched >= int(Guard.SEARCH_TIME * 60.0) - 5, "looks around there, got %d ticks" % searched)
	_check(_shots.is_empty(), "never shoots without seeing")
	_check(_threat(guard) < 0 and _patrol.detected, "calm again, but the record stays")


func _keeps_walking_its_route_afterwards() -> void:
	var guard := _patrol.guards[0]
	await _ticks(300)
	_put(guard.global_position + Vector3(0.5, 0, 4))
	await _until_alert(guard)
	# 멀어지며 달아난다
	_player.wants_run = true
	_player.move_direction = Vector3.BACK
	await _ticks(60)
	var from := guard._left_at if guard._strayed else guard.global_position
	_player.move_direction = Vector3.ZERO
	_put(Vector3(17, 0, 14))
	var strayed := 0.0
	var left := 60 * 60
	while guard.state != Guard.State.PATROL and left > 0:
		await physics_frame
		left -= 1
		if guard._strayed:
			from = guard._left_at
		strayed = maxf(strayed, guard.global_position.distance_to(from))
	_check(left > 0, "returns to the patrol, still %s" % Guard.State.find_key(guard.state))
	_check(strayed > 1.0, "really left the route, got %.1f m" % strayed)
	_check(guard.global_position.distance_to(from) < 0.1, "goes back to where it left the route")
	var visited := {}
	for i in 60 * 60:
		await physics_frame
		for point: Dictionary in guard.route:
			if guard.position.distance_to(Vector3(point.at.x, 0, point.at.y)) < 0.05:
				visited[point.at] = true
	_check(visited.size() == 3, "then visits every point again, got %d" % visited.size())


func _never_walks_through_things() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.6
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 1
	var space := _patrol.get_world_3d().direct_space_state
	var random := RandomNumberGenerator.new()
	var farthest := 0.0
	for trial in 14:
		random.seed = trial
		current_scene.restart()
		await _ticks(random.randi_range(0, 900))
		var guard := _patrol.guards[trial % 2]
		_put(guard.global_position + Vector3(random.randf_range(-4, 4), 0, random.randf_range(-4, 4)))
		_player.wants_run = trial % 3 != 0
		for tick in 780:
			if tick == 600:
				_player.health.safe = true
			if tick % 40 == 0:
				_player.move_direction = Vector3.FORWARD.rotated(Vector3.UP, random.randf() * TAU)
			var before := _patrol.guards.map(func(each: Guard) -> Vector3: return each.global_position)
			await physics_frame
			if tick < 600:
				_player.health.reset()
			for i in 2:
				var each := _patrol.guards[i]
				query.transform = Transform3D(Basis.IDENTITY, each.global_position + Vector3.UP * 0.9)
				_check(space.intersect_shape(query, 1).is_empty(), "%s is inside something at %s" % [each.name, each.global_position])
				_check(each.global_position.distance_to(before[i]) * 60.0 < Guard.CHASE_SPEED + 0.1, "%s never jumps" % each.name)
				if each._strayed:
					farthest = maxf(farthest, each.global_position.distance_to(each._left_at))
		var left := 60 * 30
		while left > 0 and _patrol.guards.any(func(each: Guard) -> bool: return each.state != Guard.State.PATROL):
			await physics_frame
			left -= 1
		_check(left > 0, "everyone gets back in trial %d" % trial)
	_check(farthest > 4.0, "the chases went off the route, got %.1f m" % farthest)


func _holds_fire_behind_others() -> void:
	# 회수반이나 동료가 사선에 있으면 쏘지 않고, 비키면 쏜다
	var worker: Node3D = current_scene.map.crew.workers[0]
	worker.set_physics_process(false)
	for spot: Array in [[Vector3(0, 0, 0), "between"], [Vector3(0, 0, 5), "right behind"]]:
		_shots.clear()
		var guard := _post(Vector2(0, -4), SOUTH)
		worker.position = spot[0]
		_put(Vector3(0, 0, 3))
		await _until_alert(guard)
		await _ticks(240)
		_check(_shots.is_empty(), "holds fire with a worker %s the player, got %d" % [spot[1], _shots.size()])
		_check(guard.state == Guard.State.ALERT and guard.exposure > 0.9, "though the player is in plain sight")
		worker.position = Vector3(3, 0, 0)
		await _ticks(90)
		_check(not _shots.is_empty(), "fires once the lane is empty")
	_shots.clear()
	var first := _post(Vector2(0, -4), SOUTH)
	var second := _add(Vector2(0, -1), SOUTH, [])
	_put(Vector3(0, 0, 3))
	await _until_alert(first)
	await _ticks(180)
	_check(_shots.all(func(shot: Dictionary) -> bool: return shot.guard == second), "a guard does not shoot past the other")


func _strikes_up_close() -> void:
	var guard := _post(Vector2(0, -4), SOUTH)
	_put(Vector3(0, 0, -3.0))
	await _until_alert(guard)
	var alerted := _tick
	while _player.health.current == 100.0 and _tick - alerted < 300:
		await physics_frame
	var time := (_tick - alerted) / 60.0
	_check(time > 1.4 and time < 2.5, "a blow comes after a warning and a wind-up, got %.2f s" % time)
	_check(_shots.is_empty(), "does not shoot at arm's length")
	_check(is_equal_approx(_player.health.current, 100.0 - Guard.STRIKE_DAMAGE), "the blow hurts, got %.0f" % _player.health.current)
	# 휘두르는 사이에 물러서면 맞지 않는다
	_player.health.reset()
	while guard._windup <= 0.0 and _tick - alerted < 600:
		await physics_frame
	_put(Vector3(0, 0, -1.6))
	await _ticks(30)
	_check(_player.health.current == 100.0, "stepping back avoids it")


func _reloads_when_empty() -> void:
	var guard := _post(Vector2(0, -4), SOUTH)
	_put(Vector3(0, 0, 3))
	await _until_alert(guard)
	guard.marksman.gun.ammo = 3
	while _shots.size() < 3 and _tick < 900:
		await physics_frame
	var emptied: int = _shots[-1].tick
	await _ticks(2)
	_check(guard.marksman.gun.reloading and _reloads == 1, "an empty rifle starts one reload, got %d" % _reloads)
	while _shots.size() < 4 and _tick - emptied < 600:
		await physics_frame
		_player.health.reset()
	var pause: float = (_shots[-1].tick - emptied) / 60.0
	_check(pause > Firearm.RELOAD_TIME + 0.3 and pause < 5.0, "reloads and aims before the next shot, got %.2f s" % pause)
	_check(guard.marksman.gun.ammo == Firearm.MAGAZINE - 1 and guard.marksman.gun.reserve == Firearm.RESERVE - Firearm.MAGAZINE, "a full magazine from the reserve")


func _a_post_stays() -> void:
	var guard := _post(Vector2(0, -4), SOUTH)
	var at := guard.global_position
	_put(Vector3(0, 0, 3))
	await _until_alert(guard)
	await _ticks(150)
	_put(Vector3(-6, 0, 5.98))
	await _ticks(420)
	_check(guard.global_position.is_equal_approx(at) and guard.state == Guard.State.PATROL, "a post shoots but never leaves")
	_check(not _shots.is_empty(), "a post is armed")


func _leaves_the_dead() -> void:
	var guard := _roamer(Vector2(0, -4), SOUTH)
	_put(Vector3(0, 0, 2))
	await _until_alert(guard)
	var left := 900
	while _player.health.is_alive() and left > 0:
		await physics_frame
		left -= 1
	_check(not _player.health.is_alive(), "the player dies")
	await _ticks(1)
	var fired := _shots.size()
	left = 60 * 30
	while guard.state != Guard.State.PATROL and left > 0:
		await physics_frame
		left -= 1
	_check(_shots.size() == fired, "stops shooting at once")
	_check(left > 0, "goes back to the patrol")
	_check(not current_scene.arrived and _hud_text("Title") == "쓰러짐", "the screen keeps the result")


## 원래 순찰 두 명 앞을 곧장 달려도 살아서 닿을 수 있고, 현관 앞에서도 피격될 수 있다
func _a_dash_can_make_it() -> void:
	var alive := 0
	var detected := 0
	for wait: int in [0, 4, 8, 12, 16, 28]:
		current_scene.restart()
		await _ticks(wait * 60)
		await _run_to(DOOR)
		if _player.health.is_alive():
			alive += 1
			_check(current_scene.arrived, "arrives after %d s" % wait)
		detected += int(_patrol.detected)
		if current_scene.arrived:
			_check(not _player.health.safe and not current_scene.building.entered, "no safe zone outside")
		await _ticks(240)
		_check(not current_scene.building.entered, "waiting does not enter")
	_check(alive >= 5 and detected >= 4, "a dash is dangerous but survivable, %d alive, %d detected" % [alive, detected])


## 실제 순찰과 회수반 사이에서 걷고 달리는 동안 쏜 모든 총알을 본다
func _every_real_shot_is_fair() -> void:
	var total := 0
	for try: Array in [[0, false, [DOOR]], [4, false, [DOOR]], [8, false, [Vector3(-11, 0, 13), Vector3(-11, 0, -11), DOOR]],
			[12, false, [Vector3(11, 0, 13), Vector3(11, 0, 1.5), Vector3(1.5, 0, 0), DOOR]], [28, true, [Vector3(11, 0, 13), Vector3(11, 0, 1.5), Vector3(1.5, 0, 0), DOOR]]]:
		current_scene.restart()
		_shots.clear()
		await _ticks(try[0] * 60)
		for point: Vector3 in try[2]:
			await _run_to(point, try[1])
		total += _shots.size()
		for shot in _shots:
			_check(shot.exposure > 0.0 and shot.seen, "both can see each other")
			_check(shot.turn < Guard.BODY_ALIGNMENT * 2.0 and shot.speed < 0.3, "stands and faces the target, got %.2f rad %.1f m/s" % [shot.turn, shot.speed])
			_check(shot.clear, "the muzzle is on this side of the wall")
			_check(shot.off < 1.3, "goes near the player, got %.2f m" % shot.off)
			_check(shot.bystander > 0.3, "nobody else is in the lane, got %.2f m" % shot.bystander)
	_check(total > 15, "there were shots to look at, got %d" % total)
	print("pursuit_test: looked at %d shots in the real patrol" % total)


func _restart_repeats_the_same() -> void:
	var logs: Array = []
	_patrol.show_sight(true)
	for i in 2:
		_key(KEY_R)
		_shots.clear()
		_check(current_scene.map.bullets.flying.is_empty() and _player.health.current == 100.0, "R clears the fight")
		for guard in _patrol.guards:
			_check(guard.state == Guard.State.PATROL and not guard._strayed, "R calms %s" % guard.name)
			_check(guard.marksman.gun.ammo == Firearm.MAGAZINE and not guard.marksman.is_busy(), "R fills the rifle of %s" % guard.name)
			_check(not guard.get_node("AimLine").visible, "R hides the aim line of %s" % guard.name)
		var began := _tick
		_player.wants_run = false
		_player.move_direction = Vector3.FORWARD
		await _ticks(600)
		_player.move_direction = Vector3.ZERO
		logs.append([_shots.map(func(shot: Dictionary) -> Array: return [shot.tick - began, shot.origin, shot.way]), _player.health.current])
	_check(not logs[0][0].is_empty(), "there was a fight")
	_check(is_equal_approx(logs[0][1], logs[1][1]) and logs[0][0].size() == logs[1][0].size(), "the same moves after R end the same way")
	for i in mini(logs[0][0].size(), logs[1][0].size()):
		var one: Array = logs[0][0][i]
		var two: Array = logs[1][0][i]
		_check(one[0] == two[0] and one[1].distance_to(two[1]) < 0.001 and one[2].distance_to(two[2]) < 0.001, "shot %d repeats after R" % i)
	# 싸우는 중에 맵을 바꿔도 남는 것이 없다
	_key(KEY_F6)
	await _ticks(30)
	_check(_player.health.current == 100.0 and not current_scene.get_node("AlertHud").visible, "no fight in the training yard")
	_key(KEY_F6)
	_check(current_scene.map.patrol.guards.all(func(guard: Guard) -> bool: return guard.state == Guard.State.PATROL), "a fresh patrol")


## 시작 장면을 새로 연다. 정확한 방향으로 가도록 키 입력 대신 인물의 의도를 직접 채운다
func _restart() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	_player = current_scene.get_node("LocalPlayer").character
	_patrol = current_scene.map.patrol
	# 정지한 표적을 겨누는 기존 전투 검사는 적대 순찰로 진행한다.
	_patrol.orders = Patrol.Orders.ATTACK
	current_scene.get_node("LocalPlayer").set_physics_process(false)
	_shots.clear()
	_hits = 0
	_reloads = 0
	_tick = 0
	current_scene.map.bullets.fired.connect(_on_fired)
	current_scene.map.bullets.struck.connect(func(_point: Vector3, _normal: Vector3, kind: String, _victim: Node3D) -> void:
		_hits += int(kind == "flesh"))
	_patrol.reloading.connect(func(_point: Vector3) -> void: _reloads += 1)
	await _ticks(5)


func _on_fired(origin: Vector3, way: Vector3, guard: Guard) -> void:
	var space := _patrol.get_world_3d().direct_space_state
	var chest := _player.global_position + Vector3.UP * _player.height * 0.6
	var bystander := INF
	for other: Node3D in current_scene.map.crew.workers + _patrol.guards:
		if other != guard:
			# 표적까지의 탄도에서 다른 사람까지의 수평 거리
			var ends := Geometry2D.get_closest_point_to_segment(Vector2(other.global_position.x, other.global_position.z),
					Vector2(origin.x, origin.z), Vector2(origin.x, origin.z) + Vector2(way.x, way.z) * origin.distance_to(chest))
			bystander = minf(bystander, ends.distance_to(Vector2(other.global_position.x, other.global_position.z)))
	_shots.append({"tick": _tick, "guard": guard, "origin": origin, "way": way, "exposure": guard.exposure, "seen": guard.is_seen(),
			"turn": (-guard.global_basis.z).angle_to(way), "speed": guard.speed, "off": way.cross(chest - origin).length(), "bystander": bystander,
			"clear": Sight.is_clear(space, Vector3(guard.global_position.x, origin.y, guard.global_position.z), origin)})


## 원래 순찰을 치우고 한 자리에 초소를 세운다
func _post(at: Vector2, yaw: float) -> Guard:
	_clear_guards()
	return _add(at, yaw, [])


## 원래 순찰을 치우고 바라보는 쪽으로 한 걸음만 순찰하는 군인을 세운다. 초소와 달리 쫓아간다
func _roamer(at: Vector2, yaw: float) -> Guard:
	_clear_guards()
	var ahead := Vector2(0, -0.6).rotated(-deg_to_rad(yaw))
	return _add(at, yaw, [{"at": at + ahead, "looks": [yaw], "hold": 600.0}])


func _clear_guards() -> void:
	for guard in _patrol.guards:
		guard.free()
	_patrol.guards.clear()


func _add(at: Vector2, yaw: float, more: Array) -> Guard:
	var guard: Guard = GuardScene.instantiate()
	guard.route = [{"at": at, "looks": [yaw]}] + more
	guard.target = _player
	_patrol.add_guard(guard)
	return guard


func _until_alert(guard: Guard) -> void:
	var left := 300
	while guard.state != Guard.State.ALERT and left > 0:
		await physics_frame
		left -= 1
	_check(left > 0, "%s notices the player" % guard.name)


func _run_to(point: Vector3, run := true) -> void:
	_player.wants_run = run
	var left := 1500
	while _flat(point - _player.global_position).length() > 0.15 and left > 0 and _player.health.is_alive():
		_player.move_direction = _flat(point - _player.global_position).limit_length()
		await physics_frame
		left -= 1
	_player.move_direction = Vector3.ZERO


func _put(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.move_direction = Vector3.ZERO
	_player.reset_physics_interpolation()


## 화면이 이 순찰병에 대해 알리는 위험의 종류. 알리지 않으면 -1
func _threat(guard: Guard) -> int:
	for threat: Dictionary in current_scene.get_node("AlertHud").threats:
		if threat.at.is_equal_approx(guard.global_position):
			return threat.kind
	return -1


func _hud_text(part: String) -> String:
	return current_scene.get_node("AlertHud/Result").get_node(part).text


func _flat(at: Vector3) -> Vector3:
	return at * Vector3(1, 0, 1)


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
		printerr("pursuit_test: FAIL: " + what)
