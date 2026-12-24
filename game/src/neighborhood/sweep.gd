extends "res://src/combat/gunfire.gd"
## 침투 시간은 세계에서 흐른다. 눈앞의 한 층에서만 병사와 탄도를 물리 공간에 둔다.

const Cue := preload("res://src/audio/cue.gd")
const Trauma := preload("res://src/combat/trauma.gd")
const Landing := preload("res://src/neighborhood/landing.gd")
const District := preload("res://src/neighborhood/district.gd")
const Trail := preload("res://src/neighborhood/trail.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Footsteps := preload("res://src/world/footsteps.gd")
const BOUNDS := Rect2(-6.7, -4.2, 13.4, 8.4)
const INSIDE := Vector3(2.47, 0, -1.38)
const THRESHOLD := Vector3(2.47, 0, 1.85)

var difficulty := Patrol.Difficulty.NORMAL
var current_floor := 0
var origin := Vector3.ZERO
var _opened := false
var _checked := false
var _stride := [0.0, 0.0]
var trail := Trail.new()
var _cue := false
var _steps := [Footsteps.new(), Footsteps.new()]
var _player_steps := Footsteps.new()
var _bystanders: Array[Node] = []
var _landing: Landing
var _memory := {}


func _ready() -> void:
	process_physics_priority = 11
	bullets = Bullets.new()
	add_child(bullets)
	_show_shots()
	for audio in _steps:
		add_child(audio)
	add_child(_player_steps)


func listen(who: Character) -> void:
	configure_listener(who)
	who.footstep.connect(_player_steps.play_step)


func set_family(people: Array[Node]) -> void:
	_bystanders = people
	if patrol != null:
		patrol.setup(bullets, _bystanders)


## 층이 바뀌면 이전 층의 탄과 방향음을 없앤다. 같은 층을 다시 열 때 쓸 정보만 남긴다.
func leave() -> void:
	_end()
	clear_shots()
	_player_steps.reset()


func _end() -> void:
	if patrol == null:
		return
	patrol.watch(null)
	remove_child(patrol)
	patrol.queue_free()
	patrol = null
	current_floor = 0
	for audio in _steps:
		audio.reset()


## 실제 계단 진입 시점에 주민을 직접 목격한 대원만 추격한다.
func took_stairs(world: District, destination: int) -> bool:
	if patrol == null or absi(current_floor - destination) != 1 or world.raid_level() == 0:
		return false
	for guard in patrol.guards:
		if guard.state != Guard.State.ALERT or guard.exposure <= 0.0:
			continue
		if guard.last_seen.distance_to(_actor.global_position) > 0.45:
			continue
		var other: Guard
		if patrol.guards.size() > 1:
			other = patrol.guards[1] if guard == patrol.guards[0] else patrol.guards[0]
		trail.redirect(world, current_floor, destination, guard, other)
		_memory.clear()
		_cue = false
		return true
	return false


func follow(world: District, level: int, room: Landing) -> void:
	origin = room.global_position
	var active := trail.level(world)
	if active != level or world.life.dead:
		_end()
		if not _cue and not world.life.dead and trail.on_trail(level):
			var left: float = trail.order.at - world.clock
			if left > 0.0 and left < 0.92:
				_steps[0].play_step(
					origin + Vector3(-5.11 if trail.from_above(level) else -2.71, 0, -0.5), Character.RUN_RADIUS
				)
				_cue = true
		return
	var age := trail.elapsed(world)
	var delay := Trail.STAIR_GAP if trail.on_trail(level) else Trail.COVER_DELAY
	var key := world.attacks * 10 + level
	if patrol != null and _memory.get("key") != key:
		_end()
	if patrol == null:
		_start_team(world, level, room, age, key)
	if patrol.guards.size() == 1 and (age >= delay or _memory.has("cover")):
		var rear := patrol.add_cover(_route_floor(level))
		_place(rear, 1, maxf(0, age - delay), world)
		_remember()


func _start_team(world: District, level: int, room: Landing, age: float, key: int) -> void:
	origin = room.global_position
	current_floor = level
	_landing = room
	_opened = level < Landing.ROOF and world.rooms[level].open
	if _memory.get("key") != key:
		_memory = {"key": key, "checked": false}
	_checked = _memory.checked
	_stride = [0.0, 0.0]
	patrol = Patrol.new()
	patrol.indoor_sweep(_route_floor(level))
	patrol.difficulty = difficulty
	add_child(patrol)
	patrol.setup(bullets, _bystanders)
	_connect_patrol()
	_place(patrol.guards[0], 0, age, world)
	refresh_door(_opened)
	patrol.watch(_actor)
	_remember()


func _route_floor(level: int) -> int:
	return 2 if trail.on_trail(level) else level


func _place(guard: Guard, index: int, seconds: float, world: District) -> void:
	if trail.from_above(current_floor):
		# 내려온 계단과 올라온 계단이 반대편이다. 공용 경로 상수는 바꾸지 않는다.
		guard.route = guard.route.duplicate(true)
		for point in guard.route:
			if is_equal_approx(point.at.x, -2.71):
				point.at.x = -5.11
	guard.route_origin = origin
	guard.random_seed = world.attacks * 131 + current_floor + index * 19
	guard.reset()
	var light := guard.get_node("SearchLight")
	light.light_energy = 3.2
	light.spot_range = 7.4
	light.visible = false
	var slot := "scout" if index == 0 else "cover"
	if _memory.has(slot):
		var data: Dictionary = _memory[slot]
		guard.position = origin + data.pos
		guard.rotation.y = data.yaw
		guard.restore_route(data.next, origin + data.back)
		guard.marksman.gun.ammo = data.ammo
		if data.has("injury"):
			guard.trauma.restore(data.injury)
			if guard.trauma.dead():
				guard.position = data.fallen
	elif trail.on_trail(current_floor):
		guard.marksman.gun.ammo = trail.order.ammo if index == 0 else trail.order.support
		guard.join_patrol(seconds)
		if seconds < 1.0 and index == 0:
			guard.check_room(origin + Vector3(0.2, 0, 1.85))
	else:
		guard.join_patrol(seconds)
	# 계단에서 선두가 멈춰 있으면 뒤따르는 대원은 한 걸음 뒤에서 출발한다.
	if index == 1 and not _memory.has(slot) and guard.position.distance_to(patrol.guards[0].position) < 0.78:
		var ammunition := guard.marksman.gun.ammo
		guard.reset()
		guard.marksman.gun.ammo = ammunition
		if guard.position.distance_to(patrol.guards[0].position) < 0.78:
			if _route_floor(current_floor) == 1:
				guard.position.x -= 1.0
			else:
				guard.position.z -= 0.98
	guard.reset_physics_interpolation()


func _remember() -> void:
	_memory.checked = _checked
	for i in patrol.guards.size():
		var guard := patrol.guards[i]
		var slot := "scout" if i == 0 else "cover"
		_memory[slot] = {
			"pos": guard.position - origin,
			"yaw": guard.rotation.y,
			"next": guard.next_waypoint(),
			"back": guard.return_point() - origin,
			"ammo": guard.marksman.gun.ammo
		}
		_record_injury(_memory[slot], guard)


## 낙오한 사망자는 분대의 새 층 좌표계로 옮기지 않는다.
func _record_injury(data: Dictionary, guard: Guard) -> void:
	if guard.trauma.hp < 100.0:
		data.injury = guard.trauma.snapshot()
	else:
		data.erase("injury")
	if guard.trauma.dead():
		data.fallen = guard.position
		data.pos = Vector3.ZERO
		data.back = Vector3.ZERO
		data.next = 0


func snapshot(world: District) -> Dictionary:
	var active := trail.level(world)
	var saved := {}
	if active > 0 and _memory.get("key") == world.attacks * 10 + active:
		saved = _memory.duplicate(true)
	if not trail.order.is_empty():
		saved.trail = trail.order.duplicate()
	return saved


static func _normalize(data: Dictionary) -> Dictionary:
	# 이전 저장의 병사 한 명을 선두 대원으로 읽는다.
	if data.has("pos") and data.has_all(["key", "checked"]):
		return {"key": data.key, "checked": data.checked, "scout": data.duplicate()}
	return data.duplicate(true)


func restore(data: Dictionary) -> void:
	if is_node_ready():
		leave()
	_memory = _normalize(data)
	trail.order = _memory.get("trail", {})
	_memory.erase("trail")
	_cue = false


static func valid(data: Dictionary, world: District) -> bool:
	if data.is_empty():
		return true
	var saved := _normalize(data)
	var plan := Trail.new()
	if not saved.get("trail", {}) is Dictionary or not Trail.valid(saved.get("trail", {}), world):
		return false
	if saved.has("crossing"):
		return _valid_crossing(saved.crossing, world)
	plan.order = saved.get("trail", {}).duplicate()
	if saved.size() == 1 and saved.has("trail"):
		return true
	var floor_id := plan.level(world)
	if not saved.has_all(["key", "checked", "scout"]) or not saved.checked is bool:
		return false
	if floor_id == 0 or not saved.key is int or saved.key != world.attacks * 10 + floor_id:
		return false
	var lobby := floor_id == 1 and not plan.on_trail(floor_id)
	if not _valid_guard(saved.scout, Patrol.FIRST_FLOOR_ROUTE.size() if lobby else Patrol.LANDING_ROUTE.size()):
		return false
	return (
		not saved.has("cover")
		or _valid_guard(saved.cover, Patrol.COVER_FIRST.size() if lobby else Patrol.COVER_UPPER.size())
	)


static func _valid_crossing(data: Variant, world: District) -> bool:
	if not data is Dictionary or not data.has_all(["from", "to", "started", "units"]):
		return false
	if world.raid_level() == 0 or not data.from is int or not data.to is int:
		return false
	if mini(data.from, data.to) < 1 or maxi(data.from, data.to) > 6 or absi(data.to - data.from) != 1:
		return false
	if (
		not data.started is float
		or not is_finite(data.started)
		or data.started > world.clock
		or data.started < world.attacks * District.PERIOD
	):
		return false
	if not data.units is Array or data.units.size() not in [1, 2]:
		return false
	for unit in data.units:
		if not _valid_guard(unit, maxi(Patrol.FIRST_FLOOR_ROUTE.size(), Patrol.LANDING_ROUTE.size())):
			return false
	return true


static func _valid_guard(data: Variant, route_size: int) -> bool:
	if not data is Dictionary or not data.has_all(["pos", "yaw", "next", "back", "ammo"]):
		return false
	var paused: Variant = data.get("paused", 0.0)
	if not paused is float or not (paused >= 0.0 and paused <= District.PERIOD):
		return false
	if data.has("injury"):
		var injury := Trauma.new()
		if not data.injury is Dictionary or not injury.restore(data.injury):
			return false
		if injury.dead():
			var at: Variant = data.get("fallen")
			if not at is Vector3 or not at.is_finite() or absf(at.x) > 7 or absf(at.z) > 24 or at.y < -0.1 or at.y > 16.1:
				return false
	for point in [data.pos, data.back]:
		if (
			not point is Vector3
			or not point.is_finite()
			or absf(point.y) > 0.01
			or not BOUNDS.has_point(Vector2(point.x, point.z))
		):
			return false
	return (
		data.yaw is float
		and is_finite(data.yaw)
		and data.ammo is int
		and data.ammo >= 0
		and data.ammo <= Guard.Firearm.MAGAZINE
		and data.next is int
		and data.next >= 0
		and data.next < route_size
	)


func door_clear() -> bool:
	if patrol != null:
		for guard in patrol.guards:
			if guard.trauma.down():
				continue
			var pos := guard.position - origin
			if pos.x > 1.4 and pos.x < 3.5 and pos.z > -1.25 and pos.z < 0.79:
				return false
	return true


func refresh_door(opened: bool) -> void:
	_opened = opened
	if patrol == null:
		return
	var boxes: Array[CollisionShape3D] = []
	boxes.assign(_landing.find_children("*", "CollisionShape3D", true, false))
	var guard := patrol.guards[0]
	var bounds := Rect2(BOUNDS.position + Vector2(origin.x, origin.z), BOUNDS.size)
	patrol.walkways.build(bounds, boxes, guard.position)
	for member in patrol.guards:
		member.doorway_changed()


func _physics_process(delta: float) -> void:
	super(delta)
	if patrol == null:
		return
	var guard := patrol.guards[0]
	# 보이지 않는 방 안은 알지 못한다. 열려 있는 문 앞에 도착했을 때 한 번만 조사한다.
	if _opened and not _checked and not guard.trauma.down() and guard.state == Guard.State.PATROL and guard.exposure <= 0.0:
		if guard.position.distance_to(origin + THRESHOLD) < 0.19:
			guard.check_room(origin + INSIDE)
			_checked = true
	for i in patrol.guards.size():
		var member := patrol.guards[i]
		_stride[i] += member.speed * delta
		if _stride[i] >= 0.8:
			_stride[i] -= 0.8
			if member.speed>2.5 and _steps[i].steps%2==0:
				Cue.play(self,&"movement/gear",member.global_position,-3.0)
			_steps[i].play_step(
				member.global_position, Character.RUN_RADIUS if member.speed > 2.5 else Character.WALK_RADIUS
			)
		member.get_node("SearchLight").visible = not member.trauma.down() and member.is_seen()
	_remember()
