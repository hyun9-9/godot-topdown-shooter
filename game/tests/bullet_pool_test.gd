extends SceneTree
## 총알 재사용 검사: 끝난 총알이 비워져 다음 발사에 쓰이는지, 동시 발사 수를 줄이지 않는지, 명중 신호가 실제 피해와 맞는지 본다.
## 실행 (저장소 루트에서): godot --headless --path game --fixed-fps 60 --script res://tests/bullet_pool_test.gd
## 종료 코드: 통과 0, 실패 1

const Bullets := preload("res://src/combat/bullets.gd")
const Character := preload("res://src/character/character.gd")
const CharacterScene := preload("res://src/character/character.tscn")
const Firearm := preload("res://src/combat/firearm.gd")
const Trauma := preload("res://src/combat/trauma.gd")

const TICK := 1.0 / 60.0
## 벽의 앞면
const WALL := 9.8
## 아무도 없는 줄. 여기서 +X로 쏘면 벽에 맞는다
const LANE := Vector3(0, 1.1, 3)

var _world: Node3D
var _bullets: Bullets
## 쏘는 사람은 원점, 맞는 사람은 5m 앞, NPC는 옆으로 8m에 서 있다
var _ann: Character
var _bob: Character
var _npc: Npc
var _pvp := true
## 받은 신호의 이름(순서대로)과 신호별 인자
var _order: Array[String] = []
var _swept: Array = []
var _struck: Array = []
var _npc_hits: Array = []
var _player_hits: Array = []
var _failures := 0
var _errors := ErrorLog.new()


class Npc extends Node3D:
	var trauma := Trauma.new()


class ErrorLog extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			count += 1


func _initialize() -> void:
	OS.add_logger(_errors)
	await process_frame
	for scenario: Callable in [
		_one_bullet_serves_many_shots, _shots_are_never_limited, _every_ending_returns_a_clean_bullet,
		_nothing_leaks_into_the_next_shot, _the_shooter_may_leave, _npc_hit_tells_the_way,
		_player_hit_tells_the_real_loss, _signals_may_fire_back, _signals_may_reset,
	]:
		var before := _failures
		await _restart()
		await scenario.call()
		print("bullet_pool_test: %s %s" % ["ok  " if _failures == before else "FAIL", scenario.get_method()])
	print("bullet_pool_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d checks)" % _failures))
	quit(0 if _failures == 0 else 1)


## 스크립트 오류가 나면 기다리던 흐름이 끊기므로 바로 끝낸다
func _physics_process(_delta: float) -> bool:
	if _errors.count > 0:
		printerr("bullet_pool_test: FAIL: errors were logged, see above")
		quit(1)
	return false


func _one_bullet_serves_many_shots() -> void:
	var list := _bullets.flying
	var bullet := {}
	var exclude := []
	for i in 6:
		_shoot(_ann, LANE)
		if i == 0:
			bullet = _bullets.flying[0]
			exclude = bullet.exclude
		_check(is_same(_bullets.flying[0], bullet) and is_same(_bullets.flying[0].exclude, exclude), "shot %d reuses the dictionary and its exclude list" % i)
		_check(bullet.id == i + 1, "every shot still gets its own id, got %d" % bullet.id)
		await _ticks(8)
		_check(_bullets.flying.is_empty() and _struck.size() == i + 1, "shot %d ends at the wall" % i)
	_check(is_same(_bullets.flying, list), "the list of flying bullets is never replaced")
	_check(_bullets._spare.size() == 1, "one bullet was enough, got %d" % _bullets._spare.size())


func _shots_are_never_limited() -> void:
	var count := Bullets.SPARE * 3
	for round_number in 2:
		_struck.clear()
		for i in count:
			_shoot(_ann, LANE)
		_check(_bullets.flying.size() == count, "%d bullets fly at once, got %d" % [count, _bullets.flying.size()])
		var ids := {}
		for bullet in _bullets.flying:
			ids[bullet.id] = true
		_check(ids.size() == count, "all of them are different bullets")
		await _ticks(8)
		_check(_struck.size() == count, "all of them reach the wall, got %d" % _struck.size())
		_check(_bullets._spare.size() == Bullets.SPARE, "only %d are kept for later, got %d" % [Bullets.SPARE, _bullets._spare.size()])
		_check_spare("after a barrage")


func _every_ending_returns_a_clean_bullet() -> void:
	# 규칙과 제외 목록까지 채워지도록 PvP가 꺼진 방의 플레이어가 쏜다
	_pvp = false
	# 몸은 벽 이쪽, 총구는 저쪽이다. 날지 않고 바로 끝난다
	_bullets.fire(_ann, Vector3(WALL - 0.3, 1.1, 3), Vector3(WALL + 0.7, 1.1, 3), Vector3.RIGHT, Firearm.BULLET_SPEED, Firearm.DAMAGE)
	_check(_order == ["fired", "struck"], "a wall at the muzzle ends it at once, got %s" % [_order])
	_check(_bullets.flying.is_empty() and _bullets._spare.size() == 1, "and gives the bullet back once")
	_check_spare("after the muzzle")
	_shoot(_ann, LANE)
	await _ticks(8)
	_check(_struck.size() == 2 and _bullets.flying.is_empty() and _bullets._spare.size() == 1, "the wall gives it back once")
	_check_spare("after the wall")
	# 아무것도 없는 하늘로 쏘면 사거리에서 사라진다
	_order.clear()
	_swept.clear()
	_shoot(_ann, LANE, Vector3.UP)
	await _ticks(ceili(Bullets.MAX_RANGE / Firearm.BULLET_SPEED / TICK) + 2)
	_check(not _order.has("struck") and _bullets.flying.is_empty() and _bullets._spare.size() == 1, "the end of the range gives it back once")
	_check(_swept.filter(func(piece: Array) -> bool: return piece[5]).size() == 1 and _swept[-1][5], "only its last piece is marked as the last")
	_check(_swept[-1][2].is_equal_approx(LANE + Vector3.UP * Bullets.MAX_RANGE), "it flew the whole range, got %s" % _swept[-1][2])
	_check_spare("after the range")
	_order.clear()
	for i in 5:
		_shoot(_ann, LANE, Vector3.UP)
	await _ticks(2)
	_order.clear()
	_bullets.reset()
	_check(_order == ["cleared"] and _bullets.flying.is_empty() and _bullets._spare.size() == 5, "a reset gives back all of them")
	_check_spare("after a reset")
	await _ticks(3)
	_check(_order == ["cleared"], "nothing flies on after a reset, got %s" % [_order])


func _nothing_leaks_into_the_next_shot() -> void:
	_pvp = false
	_shoot(_ann, Vector3(0, 1.1, 0))
	var bullet := _bullets.flying[0]
	await _ticks(5)
	_check(_bob.health.current == 100.0 and _struck.is_empty() and _player_hits.is_empty(), "a player's bullet is harmless in a peaceful room")
	# 이어서 순찰병이 같은 총알로 쏜다. 앞사람의 무해 규칙도, 앞사람을 지나치던 제외 목록도 남지 않는다
	_shoot(null, Vector3(-3, 1.1, 0))
	_check(is_same(_bullets.flying[0], bullet), "the next shot reuses that bullet")
	await _ticks(5)
	_check(_ann.health.current == 100.0 - Firearm.DAMAGE and _bob.health.current == 100.0, "it now hits the one who fired it before, got %.0f" % _ann.health.current)
	_shoot(null, Vector3(1, 1.1, 0))
	await _ticks(5)
	_check(_bob.health.current == 100.0 - Firearm.DAMAGE, "and it hurts the one it used to spare, got %.0f" % _bob.health.current)
	_check(_player_hits.is_empty(), "a guard's hit is not reported as PvP")
	_check_spare("after changing hands")


func _the_shooter_may_leave() -> void:
	# 나간 사람의 총알도 끝까지 날아 피해를 준다. 알릴 때는 사라진 인물 대신 null을 넘긴다
	var id := _ann.get_instance_id()
	_shoot(_ann, Vector3(0, 1.1, 0))
	_ann.free()
	await _ticks(5)
	_check(_swept.all(func(piece: Array) -> bool: return piece[3] == id), "the pieces still carry the id of the one who left")
	_check(_bob.health.current == 100.0 - Firearm.DAMAGE, "the bullet still lands")
	_check(_player_hits.size() == 1 and typeof(_player_hits[0][0]) == TYPE_NIL and _player_hits[0][1] == _bob, "reported without the one who left, got %s" % [_player_hits])
	_check_spare("after the shooter left")
	# PvP가 꺼진 방에서 쏘고 나갔으면, 그사이 규칙이 바뀌어도 쏠 때의 규칙을 따른다
	await _restart()
	_pvp = false
	_shoot(_ann, Vector3(0, 1.1, 0))
	_ann.free()
	_pvp = true
	await _ticks(5)
	_check(_bob.health.current == 100.0 and _struck.is_empty() and _player_hits.is_empty(), "the rule of the moment it was fired stays")
	_check_spare("after leaving a peaceful room")
	# 나는 중에 치워도 사라진 인물을 건드리지 않는다
	await _restart()
	_shoot(_ann, LANE)
	_ann.free()
	_bullets.reset()
	_check(_bullets.flying.is_empty(), "reset after leaving")
	_check_spare("after leaving and a reset")


func _npc_hit_tells_the_way() -> void:
	# 겨눈 벡터의 길이가 1이 아니어도 날아간 방향은 길이 1이다
	var from := Vector3(1, 1.4, 0)
	var way := _npc.position + Vector3.UP - from
	_bullets.fire(_ann, from, from, way, Firearm.BULLET_SPEED, 52.0)
	await _ticks(8)
	_check(_npc_hits.size() == 1, "hits the NPC once, got %d" % _npc_hits.size())
	if _npc_hits.size() == 1:
		_check(_npc_hits[0][0] == _ann and _npc_hits[0][1] == _npc and _npc_hits[0][2] == 52.0, "tells who, whom and the unchanged damage")
		_check(_npc_hits[0][3].is_equal_approx(way.normalized()), "tells the way it flew, got %s" % _npc_hits[0][3])
	_check(_player_hits.is_empty(), "an NPC is not a player")


func _player_hit_tells_the_real_loss() -> void:
	for shot: Array in [
		# 맞는 높이, 방어구, 남은 체력, 총알의 피해, 실제로 줄어드는 체력
		[1.1, 0.0, 100.0, 20.0, 20.0],
		[1.1, 0.4, 100.0, 20.0, 12.0],
		[1.6, 0.0, 100.0, 20.0, 30.0],
		[0.3, 0.0, 100.0, 20.0, 12.0],
		[1.1, 0.0, 5.0, 20.0, 5.0],
	]:
		_bob.revive()
		_bob.armor = shot[1]
		_bob.health.current = shot[2]
		_order.clear()
		_player_hits.clear()
		_shoot(_ann, Vector3(0, shot[0], 0), Vector3.RIGHT, shot[3])
		await _ticks(5)
		_check(_player_hits.size() == 1, "one report for %s, got %d" % [shot, _player_hits.size()])
		if _player_hits.size() == 1:
			var hit: Array = _player_hits[0]
			_check(hit[0] == _ann and hit[1] == _bob and hit[3].is_equal_approx(Vector3.RIGHT), "tells who, whom and the way")
			_check(is_equal_approx(hit[2], shot[4]) and is_equal_approx(_bob.health.current, shot[2] - shot[4]), "loses %.1f, got %.1f" % [shot[4], hit[2]])
		_check(_order.slice(-5) == ["swept", "flew", "struck", "hurt", "player_hit"], "reported after the damage, got %s" % [_order.slice(-5)])
	# 체력이 줄지 않았으면 맞아도 알리지 않는다
	_bob.revive()
	_bob.armor = 0.0
	_bob.health.safe = true
	_order.clear()
	_player_hits.clear()
	_shoot(_ann, Vector3(0, 1.1, 0))
	await _ticks(5)
	_check(_order.has("struck") and _player_hits.is_empty() and _bob.health.current == 100.0, "no report when nothing was lost")


func _signals_may_fire_back() -> void:
	# 맞은 쪽이 신호를 받은 자리에서 되쏜 총알도 잃지 않고, 하던 대로 같은 틱부터 난다
	_bullets.struck.connect(func(_point: Vector3, _normal: Vector3, _kind: String, _victim: Node3D) -> void:
		_shoot(null, LANE + Vector3.BACK), CONNECT_ONE_SHOT)
	_shoot(null, LANE + Vector3.RIGHT * 9.0)
	_shoot(null, LANE)
	await _ticks(1)
	_check(_struck.size() == 1 and _bullets.flying.size() == 2, "one ended, one flies on, one was fired back")
	_check(_bullets.flying.map(func(bullet: Dictionary) -> int: return bullet.id) == [2, 3], "in the order they were fired")
	_check(_bullets.flying.all(func(bullet: Dictionary) -> bool: return is_equal_approx(bullet.at.x, Firearm.BULLET_SPEED * TICK)), "both moved one tick")
	await _ticks(8)
	_check(_struck.size() == 3 and _bullets.flying.is_empty() and _bullets._spare.size() == 3, "both reach the wall")
	_check_spare("after firing back")


func _signals_may_reset() -> void:
	for at: String in ["swept", "struck"]:
		await _restart()
		# 벽에 닿는 순간 모두 치우고 한 발을 새로 쏜다. 새 총알은 방금 치운 딕셔너리를 이어 쓴다
		var restart := func() -> void:
			if _order.count("cleared") == 0:
				_bullets.reset()
				_shoot(null, LANE + Vector3.BACK)
		if at == "swept":
			_bullets.swept.connect(func(_id: int, _from: Vector3, _to: Vector3, _who: int, victim: Node3D, _last: bool) -> void:
				if victim != null:
					restart.call())
		else:
			_bullets.struck.connect(func(_point: Vector3, _normal: Vector3, _kind: String, _victim: Node3D) -> void: restart.call())
		for i in 3:
			_shoot(null, LANE + Vector3.RIGHT * (6.0 - i))
		await _ticks(3)
		_check(_order.count("cleared") == 1 and _bullets.flying.size() == 1, "%s: only the new bullet is left, got %d" % [at, _bullets.flying.size()])
		await _ticks(8)
		# struck에서 치우면 이미 맞은 한 발은 남고, swept에서 치우면 그 총알도 맞히지 않는다
		_check(_struck.size() == (2 if at == "struck" else 1) and _struck[-1][0].is_equal_approx(Vector3(WALL, 1.1, 4)), "%s: the old ones never land, got %d" % [at, _struck.size()])
		_check(_bullets.flying.is_empty() and _bullets._spare.size() == 3, "%s: three bullets were enough, got %d" % [at, _bullets._spare.size()])
		_check_spare("after a reset inside " + at)
	# 사람이 맞는 순간 치우고 새로 쏴도 이미 맞은 한 발의 피해와 쏜 사람은 그대로다
	await _restart()
	_bullets.struck.connect(func(_point: Vector3, _normal: Vector3, _kind: String, _victim: Node3D) -> void:
		_bullets.reset()
		_shoot(null, LANE, Vector3.RIGHT, 1.0), CONNECT_ONE_SHOT)
	_shoot(_ann, Vector3(0, 1.1, 0))
	await _ticks(5)
	_check(_bob.health.current == 100.0 - Firearm.DAMAGE, "a hit already made keeps its damage, got %.0f" % _bob.health.current)
	_check(_player_hits.size() == 1 and _player_hits[0][0] == _ann and _player_hits[0][3].is_equal_approx(Vector3.RIGHT), "and its shooter and way, got %s" % [_player_hits])


## 쉬는 총알이 비어 있고 같은 총알이 두 번 들어 있지 않은지 본다. 사라진 인물은 == null로는 걸러지지 않아 자료형을 본다
func _check_spare(when: String) -> void:
	var spare := _bullets._spare
	for i in spare.size():
		var bullet := spare[i]
		_check(typeof(bullet.shooter) == TYPE_NIL and bullet.shooter_id == 0 and not bullet.by_player, "no shooter is left %s" % when)
		_check(not bullet.harmless_to_players and bullet.exclude.is_empty() and bullet.ray.exclude.is_empty(), "no rule or RID is left %s" % when)
		_check(bullet.id == 0 and bullet.left == 0.0 and bullet.damage == 0.0, "nothing of the flight is left %s" % when)
		for other in i:
			_check(not is_same(bullet, spare[other]), "returned only once %s" % when)


func _restart() -> void:
	if _world != null:
		_world.free()
	_world = Node3D.new()
	root.add_child(_world)
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(0.4, 4, 30)
	wall.add_child(shape)
	wall.position = Vector3(WALL + 0.2, 2, 0)
	_world.add_child(wall)
	_ann = _add_character(Vector3.ZERO)
	_bob = _add_character(Vector3(5, 0, 0))
	_npc = Npc.new()
	_npc.position = Vector3(0, 0, -8)
	_world.add_child(_npc)
	_pvp = true
	_bullets = Bullets.new()
	_bullets.targets = func() -> Array[Node3D]: return [_npc]
	_bullets.friendly_fire = func() -> bool: return _pvp
	_world.add_child(_bullets)
	_order.clear()
	_swept.clear()
	_struck.clear()
	_npc_hits.clear()
	_player_hits.clear()
	_bullets.cleared.connect(func() -> void: _order.append("cleared"))
	_bullets.fired.connect(func(_origin: Vector3, _way: Vector3, _who: Node3D) -> void: _order.append("fired"))
	_bullets.flew.connect(func(_from: Vector3, _to: Vector3) -> void: _order.append("flew"))
	_bullets.swept.connect(func(id: int, from: Vector3, to: Vector3, who: int, victim: Node3D, last: bool) -> void:
		_order.append("swept")
		_swept.append([id, from, to, who, victim, last]))
	_bullets.struck.connect(func(point: Vector3, normal: Vector3, kind: String, victim: Node3D) -> void:
		_order.append("struck")
		_struck.append([point, normal, kind, victim]))
	_bullets.npc_hit.connect(func(who: Node3D, victim: Node3D, damage: float, way: Vector3) -> void:
		_order.append("npc_hit")
		_npc_hits.append([who, victim, damage, way]))
	_bullets.player_hit.connect(func(who: Node3D, victim: Node3D, damage: float, way: Vector3) -> void:
		_order.append("player_hit")
		_player_hits.append([who, victim, damage, way]))
	_bob.health.hurt.connect(func(_amount: float, _way: Vector3) -> void: _order.append("hurt"))
	await _ticks(2)


## 제자리에 서 있기만 하는 인물
func _add_character(at: Vector3) -> Character:
	var character: Character = CharacterScene.instantiate()
	character.position = at
	_world.add_child(character)
	character.set_physics_process(false)
	character.health.set_physics_process(false)
	return character


func _shoot(who: Node3D, from: Vector3, way := Vector3.RIGHT, damage := Firearm.DAMAGE) -> void:
	_bullets.fire(who, from, from, way, Firearm.BULLET_SPEED, damage)


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		printerr("bullet_pool_test: FAIL: " + what)
