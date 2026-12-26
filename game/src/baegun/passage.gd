extends RefCounted
## 백운시 NPC의 실내외 통합 길찾기. 가까운 실외, 열린 현관, 계단, 방과 옥상을 한 길로 잇는다.
## 방장과 솔로만 step을 부른다. step은 다음 발 위치만 돌려주고 인물을 직접 옮기지 않는다.
## 길은 백운시 북서 모서리 기준 좌표로 보관한다. 지도 원점이 옮겨져도 그대로 이어 걷는다.
const Relief := preload("res://src/baegun/relief.gd")
const Indoor := preload("res://src/baegun/passage_indoor.gd")
const Outdoor := preload("res://src/baegun/passage_outdoor.gd")
const PLANS := 3 ## 한 틱에 새로 찾는 길의 수
const BAKES := 2 ## 동시에 굽는 층의 수
const KEEP := 6 ## 기억하는 건물의 수
const ASTRAY := 1.5 ## 길에서 이보다 벗어나면 다시 찾는다 (m)


class Walker:
	var points := PackedVector3Array()
	var gates := PackedStringArray() # 그 지점까지 갈 때 지나는 현관. 없으면 빈 문자열
	var rooms: Array = [] # 발 높이를 물을 건물. 실외는 null
	var next := 0
	var goal := Vector3.INF
	var made := -INF
	var retry := -INF
	var seen := 0.0
	var complete := false
	var revision := -1
	var side := 1.0

	func clear() -> void:
		points.clear()
		gates.clear()
		rooms.clear()
		next = 0
		complete = false

	func add(at: Vector3, room, gate := "") -> void:
		points.append(at)
		gates.append(gate)
		rooms.append(room)


var s
var _walkers := {} # 인물의 인스턴스 ID → Walker
var _dens := {} # 현관 ID → Indoor
var _air := Outdoor.new()
var _lab: SubViewport
var _clock := 0.0
var _sweep_at := 0.0
var _plans := PLANS
var _revision := 0
var _waiting := false


func setup(survival) -> void:
	s = survival
	reset()


## 길과 구운 층을 모두 버린다. 사용한 지도와 구역은 서버가 살아 있는 동안 반납한다.
func reset() -> void:
	_walkers.clear()
	for den: Indoor in _dens.values():den.dispose()
	_dens.clear()
	_air.reset()
	_revision += 1
	_plans = PLANS
	if is_instance_valid(_lab):
		_lab.queue_free()
	_lab = null


func _live() -> bool:
	return is_instance_valid(s) and s.is_inside_tree() and is_instance_valid(s.walk) and s.walk.active and s.walk.relief != null


func tick(delta: float) -> void:
	if not _live():
		return
	_clock += delta
	_plans = PLANS
	_air.tick(s, _clock)
	_bake()
	if _clock >= _sweep_at:
		_sweep_at = _clock + 0.5
		_sweep()


## who를 goal 쪽으로 meters만큼 옮긴 자리. 길을 준비하는 중이거나 문이 닫혀 있으면 제자리를 돌려준다.
func step(who: Node3D, goal: Vector3, meters: float) -> Vector3:
	var here := who.global_position
	if not _live() or not goal.is_finite() or meters <= 0.0 or s.link.client():
		return here
	var key := who.get_instance_id()
	var walker: Walker = _walkers.get(key)
	if walker == null:
		walker = Walker.new()
		walker.side = 1.0 if key % 2 == 0 else -1.0
		_walkers[key] = walker
	walker.seen = _clock
	var base := _base()
	var offset := Vector3(base.x, 0.0, base.y)
	if _plans > 0 and _stale(walker, here + offset, goal + offset):
		_plans -= 1
		_plan(walker, here + offset, goal + offset)
	return _follow(walker, here, meters, base)


# 지도 원점의 백운시 좌표. 둘 다 256 m의 배수라서 오차가 없다.
func _base() -> Vector2:
	return s.walk.origin - Relief.START


func _stale(walker: Walker, at: Vector3, goal: Vector3) -> bool:
	if _clock < walker.retry:
		return false
	if walker.revision != _revision:
		return true
	var moved := walker.goal.distance_to(goal)
	if walker.next >= walker.points.size():
		# 다 걸은 뒤 밀려난 인물도 다시 목표로 돌아간다.
		return not walker.complete or moved > 0.25 or Vector2(at.x - goal.x, at.z - goal.z).length() > ASTRAY
	var age := _clock - walker.made
	if age < 0.3:
		return false
	return moved > maxf(0.45, at.distance_to(goal) * 0.1) or age > 5.0 or _astray(walker, at)


func _astray(walker: Walker, at: Vector3) -> bool:
	if walker.next == 0:
		return false
	var a := walker.points[walker.next - 1]
	var b := walker.points[walker.next]
	var p := Vector2(at.x, at.z)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z))) > ASTRAY


# 준비된 구간까지만 잇는다. 나머지는 그 끝에 닿거나 잠시 뒤에 다시 찾는다.
func _plan(walker: Walker, at: Vector3, goal: Vector3) -> void:
	walker.clear()
	walker.goal = goal
	walker.made = _clock
	walker.revision = _revision
	_waiting = false
	walker.complete = _connect(walker, at, goal)
	walker.retry = _clock if walker.complete else _clock + (0.15 if _waiting else 0.7)


func _connect(walker: Walker, at: Vector3, goal: Vector3) -> bool:
	var from := _den_at(at)
	var into := _den_at(goal)
	if into:
		# 현관까지 걷는 동안 굽도록 도착층과 1층을 미리 부탁한다.
		var place := into.spot(into.from_city(goal))
		if place.y == 0:
			into.want(place.x)
		if from != into:
			into.want(0)
	if from == into:
		return _indoors(walker, from, at, goal) if from else _open_air(walker, at, goal)
	var here := at
	if from:
		if not from.doorway(from.from_city(at)) and not _indoors(walker, from, at, from.gate(false)):
			return false
		if not s.book.opened.has(from.id):
			return false
		here = from.gate(true)
		walker.add(here, from, from.id)
	if into == null:
		return _open_air(walker, here, goal)
	if from or not into.doorway(into.from_city(at)):
		if not _open_air(walker, here, into.gate(true)):
			return false
		# 차가 현관을 가려 옆으로 비켜선 자리에서는 문틀을 비스듬히 지나지 않는다.
		var tip := here if walker.points.is_empty() else walker.points[walker.points.size() - 1]
		if not into.doorway(into.from_city(tip)):
			return false
	if not s.book.opened.has(into.id):
		return false
	walker.add(into.gate(false), into, into.id)
	return _indoors(walker, into, into.gate(false), goal)


func _indoors(walker: Walker, den: Indoor, from: Vector3, to: Vector3) -> bool:
	var found := den.route(den.from_city(from), den.from_city(to), walker.side)
	for p: Vector3 in found.points:
		walker.add(den.to_city(p), den)
	if not found.ready:
		_waiting = true
	return found.reached


func _open_air(walker: Walker, from: Vector3, to: Vector3) -> bool:
	var found := _air.path(s, Vector2(from.x, from.z), Vector2(to.x, to.z), _clock)
	for p: Vector2 in found.points:
		walker.add(Vector3(p.x, to.y, p.y), null)
	if not found.ready:
		_waiting = true
	return found.reached


func _follow(walker: Walker, here: Vector3, meters: float, base: Vector2) -> Vector3:
	var at := here
	var left := meters
	var offset := Vector3(base.x, 0.0, base.y)
	while left > 0.0005 and walker.next < walker.points.size():
		var stop := walker.points[walker.next] - offset
		var way := Vector2(stop.x - at.x, stop.z - at.z)
		var gap := way.length()
		if gap < 0.02:
			walker.next += 1
			continue
		var gate := walker.gates[walker.next]
		if not gate.is_empty() and _shut(gate, at, stop, base):
			walker.clear()
			walker.retry = _clock + 0.4
			break
		var room: Indoor = walker.rooms[walker.next]
		var hop := minf(left, gap)
		var moved := _place(at, way / gap, hop, room, base)
		# 계단과 비탈에서도 한 틱에 옮기는 실제 거리는 meters를 넘지 않는다.
		var length := at.distance_to(moved)
		if length > left:
			hop *= left / length
			moved = _place(at, way / gap, hop, room, base)
		left -= maxf(hop, at.distance_to(moved))
		at = moved
	return here.move_toward(at,meters)


func _place(at: Vector3, way: Vector2, hop: float, room: Indoor, base: Vector2) -> Vector3:
	var next := Vector3(at.x + way.x * hop, at.y, at.z + way.y * hop)
	var ground := 0.0
	if room:
		var local := room.to_local(next, base)
		ground = room.height(Vector2(local.x, local.z), at.y)
	else:
		ground = s.walk.relief.altitude(s.walk.origin + Vector2(next.x, next.z))
	# 발이 떠 있던 인물도 한 번에 떨어지지 않고 걸으면서 바닥에 닿는다.
	next.y = move_toward(at.y, ground, hop * 2.0 + 0.01)
	return next


# 이미 문턱을 넘은 사람은 뒤에서 문이 닫혀도 계속 걷는다.
func _shut(id: String, at: Vector3, stop: Vector3, base: Vector2) -> bool:
	if s.book.opened.has(id):
		return false
	var den: Indoor = _dens.get(id)
	return den == null or den.to_local(at, base).z * den.to_local(stop, base).z < 0.0


# 좌표가 놓인 건물. 옥상과 위층도 같은 외곽선 안이다. 현관이 없는 건물에는 실내가 없다.
func _den_at(city: Vector3) -> Indoor:
	var at := Vector2(city.x, city.z)
	for patch in s.walk.blocks.values():
		var p: Vector2 = at - (patch.nw - Relief.START)
		for house: Dictionary in patch._buckets.get(Vector2i((p / patch.BUCKET).floor()), []):
			if house.entry.is_empty() or not house.bounds.has_point(p) or not Geometry2D.is_point_in_polygon(p, house.rings[0]):
				continue
			var hollow := false
			for i in range(1, house.rings.size()):
				hollow = hollow or Geometry2D.is_point_in_polygon(p, house.rings[i])
			if not hollow:
				return _den(patch, house)
	return null


func _den(patch: Node3D, house: Dictionary) -> Indoor:
	var id: String = house.entry.id
	var den: Indoor = _dens.get(id)
	if den == null:
		den = Indoor.new()
		den.setup(patch, house)
		_dens[id] = den
	den.attach(patch, house)
	den.used = _clock
	return den


# 틱마다 한 층의 자료만 모으고, 굽기는 작업 스레드에 맡긴다.
func _bake() -> void:
	var busy := 0
	var chosen: Indoor = null
	for den: Indoor in _dens.values():
		busy += den.collect()
		if chosen == null and den.queued() != Indoor.NONE and den.present():
			chosen = den
	if chosen == null or busy >= BAKES:
		return
	var level := chosen.queued()
	var live := _open_room(chosen.id, level)
	chosen.start(level, live, null if live else _stand())


# 방장이나 손님이 이미 그 층에 있으면 보이는 가구를 그대로 읽고 새로 만들지 않는다.
func _open_room(id: String, level: int) -> Node3D:
	var rooms: Array = [s.current]
	for guest: Dictionary in s.link.guests.values():
		rooms.append(guest.interior.inside)
	for room in rooms:
		if is_instance_valid(room) and room.is_inside_tree() and room.entry.id == id and room.active == level and is_instance_valid(room.fittings):
			return room
	return null


# 다른 층의 가구를 잠깐 만들어 자리만 읽는 작업대. 세계가 분리되어 화면과 게임의 충돌에 나타나지 않는다.
func _stand() -> Node3D:
	if not is_instance_valid(_lab):
		_lab = SubViewport.new()
		_lab.own_world_3d = true
		_lab.size = Vector2i(2, 2)
		_lab.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_lab.add_child(Node3D.new())
		s.add_child(_lab)
	return _lab.get_child(0) as Node3D


func _sweep() -> void:
	for key: int in _walkers.keys():
		var walker: Walker = _walkers[key]
		if _clock - walker.seen > 8.0:
			_walkers.erase(key)
	for den: Indoor in _dens.values():
		# 가벽이나 문을 막은 가구가 바뀌면 옛길을 그대로 걷지 않는다.
		if den.refresh():
			_revision += 1
	while _dens.size() > KEEP:
		var oldest := ""
		var age := INF
		for id: String in _dens:
			var den: Indoor = _dens[id]
			if den.used < age:
				age = den.used
				oldest = id
		if _clock - age < 20.0:
			break
		_dens[oldest].dispose()
		_dens.erase(oldest)
		_revision += 1
