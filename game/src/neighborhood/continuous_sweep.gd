extends "res://src/neighborhood/sweep.gd"
## 연결된 동에서는 수색대를 층마다 교체하지 않는다. 정기 수색과 목격 추격이 같은 계단을 쓴다.
const Route := preload("res://src/neighborhood/stair_path.gd")
const PACE := 3.65
const INTERVAL := 0.73
var floors: Array[Landing]
var _journey := {}
var _resume := {}
var _paths: Array[PackedVector3Array] = []
var _last_tick := 0.0


func leave() -> void:
	_journey.clear()
	_resume.clear()
	_paths.clear()
	super()


func took_stairs(world: District, destination: int) -> bool:
	if not _journey.is_empty() or not super(world, destination):
		return false
	_depart(world, destination)
	return true


func _depart(world: District, destination: int) -> void:
	_remember()
	var units: Array = [_memory.scout]
	if patrol.guards.size() > 1:
		units.append(_memory.cover)
	_journey = {"from": current_floor, "to": destination, "started": world.clock, "units": units}
	_begin()


func _begin() -> void:
	_opened = false
	_paths.clear()
	_last_tick = _journey.started
	for i in patrol.guards.size():
		var member := patrol.guards[i]
		var slot: Dictionary = _journey.units[i]
		member.position = origin + slot.pos
		member.rotation.y = slot.yaw
		member.marksman.gun.ammo = slot.ammo
		var path := Route.approach(origin, member.position, _journey.to > current_floor, -0.32 if i == 0 else 0.32)
		_paths.append(path)
		member.begin_stairs()


func _walk(world: District) -> void:
	var delta := world.clock - _last_tick
	_last_tick = world.clock
	var arrived := true
	for i in _paths.size():
		var distance := maxf(0.0, world.clock - _journey.started - i * INTERVAL) * PACE
		var path := _paths[i]
		if distance < Route.length_of(path):
			arrived = false
		patrol.guards[i].walk_stairs(Route.sample(path, distance), delta)
	if not arrived:
		return
	var down: bool = _journey.to < current_floor
	current_floor = _journey.to
	_landing = floors[current_floor - 1]
	origin = _landing.global_position
	_checked = false
	_memory = {"key": world.attacks * 10 + current_floor, "checked": false}
	if trail.on_trail(current_floor):
		trail.order.at = world.clock
	_journey.clear()
	_paths.clear()
	for i in patrol.guards.size():
		var route: Array = (Patrol.LANDING_ROUTE if i == 0 else Patrol.COVER_UPPER).duplicate(true)
		if down:
			for mark in route:
				if is_equal_approx(mark.at.x, Route.DOWN_X):
					mark.at.x = Route.UP_X
		patrol.guards[i].finish_stairs(origin, route)
	refresh_door(false)
	_remember()


func follow(world: District, _level: int, _room: Landing) -> void:
	var scheduled := trail.level(world)
	if world.life.dead or world.raid_level() == 0:
		if patrol != null:
			leave()
		return
	if not _resume.is_empty():
		var first: int = _resume.from
		_start_team(world, first, floors[first - 1], 0.0, world.attacks * 10 + first)
		if _resume.units.size() > 1:
			_place(patrol.add_cover(_route_floor(first)), 1, 0.0, world)
		_journey = _resume
		_resume = {}
		_begin()
		_walk(world)
		for guard in patrol.guards:
			guard.reset_physics_interpolation()
		return
	if not _journey.is_empty():
		_walk(world)
		return
	if scheduled == 0:
		_end()
	elif patrol != null and current_floor != scheduled:
		_depart(world, current_floor + signi(scheduled - current_floor))
	else:
		super(world, scheduled, floors[scheduled - 1])


func _remember() -> void:
	if _journey.is_empty():
		super()


func snapshot(world: District) -> Dictionary:
	if _journey.is_empty():
		return super(world)
	return {"crossing": _journey.duplicate(true), "trail": trail.order.duplicate()}


func restore(data: Dictionary) -> void:
	super(data)
	_resume = _memory.get("crossing", {})
	_memory.erase("crossing")


func door_clear() -> bool:
	return patrol == null or absf(_actor.position.y - origin.y) > 1.0 or super()


func refresh_door(_opened_now: bool) -> void:
	if _landing != null and _journey.is_empty():
		super(_landing.door != null and not is_zero_approx(_landing.door.rotation.y))
