extends RefCounted
## 경보와 교전을 피해 가까운 열린 집으로 걸어 들어갔다가 돌아오는 시민.
## 갈 곳과 돌아올 때만 여기서 정하고, 벽과 가구, 차, 닫힌 문을 피하는 걸음은 s.passage가 고른다.
## 방장과 솔로가 advance()로 판정하고, 참가자는 follow()로 방장이 보낸 자취를 따라 보여 준다.
## 자리는 모두 백운시 로컬 m로 기억하므로 지도 원점이 옮겨져도 그대로 쓴다.

const Interior := preload("res://src/baegun/room.gd")
const Addresses := preload("res://src/baegun/addresses.gd")

## 위협의 크기. NEAR는 외부군이 머무는 정도라 숨어서 말을 나눌 수 있고, ACUTE에는 몸을 낮춘다
const NONE := 0
const NEAR := 1
const ACUTE := 2
## 숨어서 기다림, 숨을 곳으로 달림, 일하던 자리로 돌아감
const HIDE := 0
const FLEE := 1
const BACK := 2

## 공습 경보가 들리는 거리와 교전이나 외부군을 알아채는 거리 (m)
const SIREN := 145.0
const ALARM := 30.0
## 포격 피해가 닿는 12 m보다 조금 넓게 피한다
const BLAST := 14.0
## 열린 집을 찾는 거리, 집이 없을 때 가려진 자리를 찾는 둘레 (m)
const RANGE := 48.0
const COVER: Array[float] = [4.0, 8.0, 13.0]
const RUN := 2.7
const WALK := 1.25
## 위협이 사라진 뒤 집을 나서기까지, 막힌 문을 다시 볼 때까지, 보는 사람이 없을 때 자리를 기억하는 시간 (초)
const CALM := 7.0
const SHUT := 12.0
const STAY := 40.0
## 길찾기는 길을 준비하는 동안에도 제자리를 돌려준다. 이보다 오래(초) 서 있어야 막힌 것으로 본다
const JAM := 3.5
## 길찾기가 벽이나 차 곁의 목적지에 못 미쳐 멈추는 거리 (m). 남은 만큼은 앞이 트였을 때만 곧장 걷는다
const SHORT := 1.3
## 참가자에게 보내는 자취의 간격(초)과 개수. 1초마다 오는 기록 사이를 끊김 없이 잇는다
const BEAT := 0.25
const TRAIL := 10
## 참가자의 화면이 자취에서 이보다 멀면 (m) 바로 맞춘다
const LOST := 6.0

const CELL := Rect2(-80, -80, 416, 416)
## room.gd가 가구를 놓는 5 m 칸의 중심과, 그 안에서 늘 비어 있는 자리. x는 현관 통로 쪽이 음수다
const CELLS: Array[Vector2] = [Vector2(2.5, -2.5), Vector2(-2.5, -2.5), Vector2(2.5, -7.5), Vector2(-2.5, -7.5)]
const NOOKS: Array[Vector2] = [Vector2(-0.15, 0.25), Vector2(-1.25, -0.75), Vector2(-1.35, 0.55)]


## 자리를 비운 시민 하나
class Trip:
	var aim := 0
	## 갈 자리와 그곳의 발 높이
	var spot := Vector2.INF
	var height := 0.0
	## 들어간 집의 출입구 번호와 문턱, _houses()의 행. 밖에 숨었으면 비어 있다
	var door := ""
	var gate := Vector2.INF
	var house := {}
	## 위협이 있던 자리와, 그 위협을 피해 밖에서 가려진 자리를 찾아 본 곳
	var foe := Vector2.INF
	var dodged := Vector2.INF
	## 위협이 사라진 뒤 흐른 시간과 다음 시도까지 남은 시간
	var calm := 0.0
	var wait := 0.0
	## 서 있던 시간, 걸으려 해도 막힌 시간, 목적지에 가까워지지 못한 시간
	var idle := 1.0
	var stuck := 0.0
	var slow := 0.0
	var best := INF
	## 길이 끝나 마지막 몇 걸음을 곧장 걷는 중
	var close := false
	## 돌아가는 길에 멈춰 이야기를 받아 준 시간
	var chat := 0.0
	var heading := Vector3.ZERO
	## 막혔던 출입구 → 다시 볼 세계 시각
	var shut := {}
	## 최근에 지나온 자리. 마지막이 가장 새롭다
	var trail := PackedVector3Array()
	var beat := 0.0
	## 참가자: 방장 쪽에서는 이미 돌아왔다. 남은 자취만 마저 걷는다
	var done := false
	## 몸이 사라진 세계 시각
	var left := 0.0


## 시민 번호 → Trip. 평소 자리에 있는 시민은 없다
var trips := {}
## peril()이 마지막으로 찾은 위협의 세계 좌표
var source := Vector3.ZERO
var s
var town
var _rooms := {} # 출입구 번호 → 집 안의 빈자리
var _looked := -1 # 집을 찾은 물리 틱. 한 틱에 한 사람만 찾는다
var _probe := PhysicsShapeQueryParameters3D.new()


func setup(survival, residents) -> void:
	s = survival
	town = residents
	var ball := SphereShape3D.new()
	ball.radius = 0.5 # 실외 길찾기가 벽에서 띄우는 0.45 m보다 조금 넓다
	_probe.shape = ball
	_probe.collision_mask = 1


## 세계 좌표와 백운시 로컬 좌표. 원점의 차를 먼저 구해야 큰 좌표에서 소수점이 깎이지 않는다.
func city(at: Vector3) -> Vector2:
	return Vector2(at.x, at.z) + (s.walk.origin - s.scene.ORIGIN)


func world(spot: Vector2, height: float) -> Vector3:
	var flat: Vector2 = spot + (s.scene.ORIGIN - s.walk.origin)
	return Vector3(flat.x, height, flat.y)


## at에서 알아챌 위협의 크기. 위협이 있는 자리는 source에 남긴다.
func peril(at: Vector3) -> int:
	var front = s.citylife.front
	if front.incoming >= 0 and city(at).distance_to(front.alarm_point) < SIREN:
		source = front.local(front.alarm_point)
		return ACUTE
	var found := NONE
	for guard in s.field.soldiers():
		if guard.trauma.down() or at.distance_to(guard.global_position) >= ALARM:
			continue
		if guard.state == guard.State.ALERT:
			source = guard.global_position
			return ACUTE
		if guard.get_meta("base", 0) >= front.INVADERS:
			source = guard.global_position
			found = NEAR
	var room = s.link.room
	for peer: int in room.avatars:
		if room.in_combat(peer) and at.distance_to(room.avatars[peer].position) < ALARM:
			source = room.avatars[peer].position
			return ACUTE
	if s.field.threat > 0.0 and at.distance_to(s.hero.position) < ALARM:
		source = s.hero.position
		return ACUTE
	return found


# ── 방장과 솔로의 판정 ──

## 자리를 비웠으면 이번 틱의 자리를 정하고 true를 돌려준다. false면 평소처럼 일터를 오간다.
func advance(id: int, body, delta: float) -> bool:
	var level := peril(body.position)
	if level == ACUTE:
		body.fear = maxf(body.fear, 1.5)
	# 길찾기가 없는 장면에서는 제자리에서 몸만 낮춘다.
	if s.get("passage") == null:
		return false
	var trip: Trip = trips.get(id)
	if trip == null:
		if level == NONE or body.trauma.down():
			return false
		trip = _begin(id, body)
	# 숨은 곳이 조용해도 돌아갈 자리가 위험하면 기다린다.
	var home: Vector2 = town._homeward(body)
	if level != NONE or peril(world(home, body.position.y)) != NONE:
		trip.calm = 0.0
		trip.foe = city(source)
	else:
		trip.calm += delta
	if body.trauma.down():
		_halt(body, trip, delta)
		return true
	trip.wait = maxf(0.0, trip.wait - delta)
	if trip.aim != BACK and trip.calm > CALM + id % 5 * 0.6:
		_recall(body, trip)
		_set_out(trip, BACK, home)
	elif trip.aim == BACK and trip.calm <= 0.0:
		_give_up(trip)
	if trip.aim == HIDE and trip.calm <= 0.0 and trip.door.is_empty() and trip.wait <= 0.0:
		_seek(id, body, trip)
	if trip.aim == BACK:
		return _walk_home(id, body, trip, delta)
	if trip.aim == FLEE:
		_flee(id, body, trip, delta)
	else:
		_rest(body, trip, delta)
	return true


func _begin(id: int, body) -> Trip:
	var trip := Trip.new()
	trip.wait = id % 4 * 0.15 # 모두 같은 순간에 뛰지 않는다
	trip.trail.append(_point(body))
	trips[id] = trip
	body.chore = -1.0
	s.link.changed()
	return trip


func _set_out(trip: Trip, aim: int, spot: Vector2) -> void:
	trip.aim = aim
	trip.spot = spot
	trip.height = town._stand(spot).y
	trip.best = INF
	trip.slow = 0.0
	trip.stuck = 0.0
	trip.close = false
	trip.chat = 0.0
	s.link.changed()


func _enter(trip: Trip, row: Dictionary) -> void:
	trip.door = row.house.entry.id
	trip.gate = row.corner + row.house.entry.at
	trip.house = row


## 불러온 시민은 어느 집에 숨었는지 모른다. 닫힌 문 앞을 막고 서지 않도록 나서기 전에 찾아 둔다.
func _recall(body, trip: Trip) -> void:
	if not trip.house.is_empty():
		return
	var here := city(body.position)
	for row: Dictionary in _houses(here):
		if _holds(row, here):
			_enter(trip, row)
			return


## 가던 곳을 버리고 다음 틱에 다시 찾는다.
func _give_up(trip: Trip) -> void:
	trip.aim = HIDE
	trip.door = ""
	trip.house = {}
	trip.dodged = Vector2.INF
	trip.wait = 0.0


func _flee(id: int, body, trip: Trip, delta: float) -> void:
	body.fear = maxf(body.fear, 1.5)
	if not trip.door.is_empty() and not s.book.opened.has(trip.door) and not _indoors(body, trip):
		# 가는 길에 문이 닫혔다. 밖에서 피하고, 다시 열리면 _seek()이 이어서 들여보낸다.
		_give_up(trip)
		_halt(body, trip, delta)
		return
	if _go(id, body, trip, _pace(id, body, RUN), delta):
		trip.aim = HIDE
		s.link.changed()
	elif trip.stuck > JAM or trip.slow > 12.0:
		if not trip.door.is_empty() and not _indoors(body, trip):
			trip.shut[trip.door] = s.community.clock + SHUT
			_give_up(trip)
		# 집 안이거나 집을 고르지 않았으면 닿은 자리에서 숨는다.
		trip.aim = HIDE
		s.link.changed()


## 숨은 자리에서 기다린다. 말을 걸 사람이 오면 돌아보고, 아니면 문이나 위협이 있던 쪽을 본다.
func _rest(body, trip: Trip, delta: float) -> void:
	_halt(body, trip, delta)
	var friend: Node3D = town._company(body)
	if friend != null and body.fear <= 0.0:
		_look(body, city(friend.position))
	else:
		_look(body, trip.foe if trip.door.is_empty() else trip.gate)


## 일하던 길에 닿으면 기록을 지우고 false를 돌려준다. 막히면 잠시 서 있다가 다시 걷는다.
func _walk_home(id: int, body, trip: Trip, delta: float) -> bool:
	var friend: Node3D = town._company(body)
	if friend != null and trip.chat < 8.0:
		trip.chat += delta
		_halt(body, trip, delta)
		_look(body, city(friend.position))
		return true
	if trip.wait > 0.0 or _locked_in(body, trip):
		_halt(body, trip, delta)
		return true
	if _go(id, body, trip, _pace(id, body, WALK), delta):
		trips.erase(id)
		s.link.changed()
		return false
	if trip.stuck > JAM or trip.slow > 20.0:
		trip.wait = 1.5
		trip.stuck = 0.0
		trip.slow = 0.0
		trip.best = INF
	return true


## 목적지로 이번 틱만큼 걷는다. 이미 닿았으면 true다.
func _go(id: int, body, trip: Trip, pace: float, delta: float) -> bool:
	var goal := world(trip.spot, trip.height)
	var from: Vector3 = body.position
	var gap := Vector2(goal.x - from.x, goal.z - from.z).length()
	if gap < 0.03:
		_halt(body, trip, delta)
		return true
	if _yields(id, body, trip):
		body.goal = from
		return false
	var meters := pace * delta
	var next: Vector3
	if gap < SHORT and trip.stuck > 0.5:
		trip.close = true
	if (trip.close or gap < 0.4) and _straight(from, goal):
		next = from.move_toward(goal, meters)
	else:
		next = s.passage.step(body, goal, meters)
	body.goal = next
	var step := next - from
	if Vector2(step.x, step.z).length() > meters * 0.2:
		trip.heading = step.normalized()
		trip.idle = 0.0
		trip.stuck = 0.0
	else:
		trip.idle += delta
		trip.stuck += delta
	body.leaving = trip.idle < 0.35 # 길을 준비하는 동안에는 몸을 낮춘다
	var rest := Vector2(goal.x - next.x, goal.z - next.z).length()
	if rest < trip.best - 0.05:
		trip.best = rest
		trip.slow = 0.0
	else:
		trip.slow += delta
	_record(trip, next, delta)
	return false


## 침대와 소파 높이, 식탁 높이에 걸리는 것이 없는지
func _straight(from: Vector3, to: Vector3) -> bool:
	for height: float in [0.35, 0.7]:
		if not town._cast(from + Vector3.UP * height, to + Vector3.UP * height).is_empty():
			return false
	return true


func _halt(body, trip: Trip, delta: float) -> void:
	body.goal = body.position
	trip.idle += delta
	body.leaving = trip.idle < 0.35


func _look(body, toward: Vector2) -> void:
	var way := toward - city(body.position)
	if way.is_finite() and way.length() > 0.2:
		body._facing = atan2(-way.x, -way.y)


## 다친 사람은 느리게 움직인다.
func _pace(id: int, body, speed: float) -> float:
	return (speed + id % 5 * 0.05 * speed) * (0.6 if body.trauma.hp < 45.0 else 1.0)


## 번호가 작은 이웃이 바로 앞에서 걷고 있으면 문을 먼저 내준다. 서 있는 사람은 기다리지 않아 서로 막히지 않는다.
func _yields(id: int, body, trip: Trip) -> bool:
	for other: int in trips:
		var ahead = town._bodies.get(other)
		if other >= id or ahead == null or trips[other].idle > 0.2:
			continue
		var gap: Vector3 = ahead.position - body.position
		if gap.length() < 0.75 and gap.dot(trip.heading) > 0.0:
			return true
	return false


func _indoors(body, trip: Trip) -> bool:
	return not trip.house.is_empty() and _holds(trip.house, city(body.position))


## 숨은 집의 문이 닫혔다. 스스로 열지 않고 다시 열릴 때까지 숨은 자리에서 기다린다.
func _locked_in(body, trip: Trip) -> bool:
	return not trip.door.is_empty() and not s.book.opened.has(trip.door) and _indoors(body, trip)


# ── 숨을 곳 ──

## 가까운 열린 집을 고른다. 없으면 위협에서 가려지는 바깥 자리로 피하고, 기다리면서 열린 문을 다시 찾는다.
func _seek(id: int, body, trip: Trip) -> void:
	if _looked == Engine.get_physics_frames():
		return
	_looked = Engine.get_physics_frames()
	trip.wait = 1.4
	var here := city(body.position)
	var houses := _houses(here)
	var options := []
	for row: Dictionary in houses:
		var entry: Dictionary = row.house.entry
		var gate: Vector2 = row.corner + entry.at
		var cost := here.distance_to(gate)
		if _holds(row, here):
			cost = -1.0 # 이미 들어와 있으면 문이 닫혀 있어도 그 집에 머문다
		elif cost > RANGE or row.house.has("post") or not s.book.opened.has(entry.id):
			continue
		elif trip.shut.get(entry.id, 0.0) > s.community.clock:
			continue
		else:
			cost += maxf(0.0, BLAST - gate.distance_to(trip.foe))
		options.append([cost, row])
	options.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for option: Array in options:
		var row: Dictionary = option[1]
		for spot in _nooks(row):
			if _taken(id, spot):
				continue
			_enter(trip, row)
			_set_out(trip, FLEE, spot)
			return
		if option[0] < 0.0:
			_enter(trip, row) # 빈자리가 없어도 밖으로 나가지 않는다
			return
	# 같은 위협이면 고른 자리를 지킨다. 위협이 옮겨 왔을 때만 다시 고른다.
	if trip.dodged.distance_to(trip.foe) < 8.0:
		return
	trip.dodged = trip.foe
	var cover := _cover(here, trip.foe, body.position.y, houses)
	if cover.is_finite():
		_set_out(trip, FLEE, cover)


## here 둘레의 집. 걸친 구역만 훑고 나머지 지도는 보지 않는다.
func _houses(here: Vector2) -> Array:
	var rows := []
	for patch in s.walk.blocks.values():
		var corner: Vector2 = patch.nw - s.scene.ORIGIN
		var p := here - corner
		if not CELL.has_point(p):
			continue
		for house: Dictionary in patch.entries:
			var area: Rect2 = house.bounds
			if area.grow(RANGE).has_point(p):
				rows.append({"patch": patch, "house": house, "corner": corner})
	return rows


## 외곽선 안이고 중정이 아닌지
func _holds(row: Dictionary, spot: Vector2) -> bool:
	var p: Vector2 = spot - row.corner
	var area: Rect2 = row.house.bounds
	var rings: Array = row.house.rings
	if not area.has_point(p) or not Geometry2D.is_point_in_polygon(p, rings[0]):
		return false
	for i in range(1, rings.size()):
		if Geometry2D.is_point_in_polygon(p, rings[i]):
			return false
	return true


func _taken(id: int, spot: Vector2) -> bool:
	for other: int in trips:
		if other != id and trips[other].spot.distance_to(spot) < 0.7:
			return true
	return false


## 문 안쪽에서 문짝과 통로를 비켜 설 자리. 가구는 사람이 들어올 때 생기므로 room.gd의 배치 규칙으로 미리 피한다.
func _nooks(row: Dictionary) -> PackedVector2Array:
	var key: String = row.house.entry.id
	if _rooms.has(key):
		return _rooms[key]
	if _rooms.size() >= 40:
		_rooms.clear()
	var plan := Interior.new()
	plan.layout(row.patch, row.house)
	var found := PackedVector2Array()
	for cell in CELLS:
		if _vacant(plan, Rect2(cell - Vector2.ONE * 2.29, Vector2.ONE * 4.58)):
			for nook in NOOKS:
				found.append(cell + Vector2(nook.x * signf(cell.x), nook.y))
	if found.is_empty():
		# 방 칸이 나오지 않는 좁은 집. 현관 양옆에 수납장이 들어가면 통로 안쪽이 비고, 아니면 안쪽에 수납장이 선다.
		if _vacant(plan, Rect2(-2.48, -1.83, 1.76, 0.92)) or _vacant(plan, Rect2(0.72, -1.83, 1.76, 0.92)):
			for nook: Vector2 in [Vector2(0.0, -2.7), Vector2(-0.9, -3.1), Vector2(0.9, -3.1)]:
				if _vacant(plan, Rect2(nook - Vector2.ONE * 0.35, Vector2.ONE * 0.7)):
					found.append(nook)
		for nook: Vector2 in [Vector2(-0.42, -1.25), Vector2(0.42, -1.25)]:
			if _vacant(plan, Rect2(nook - Vector2.ONE * 0.3, Vector2.ONE * 0.6)):
				found.append(nook)
	var spots := PackedVector2Array()
	for p in found:
		var at: Vector3 = plan.transform * Vector3(p.x, 0.0, p.y)
		spots.append(row.corner + Vector2(at.x, at.z))
	plan.free()
	_rooms[key] = spots
	return spots


static func _vacant(plan: Interior, area: Rect2) -> bool:
	return plan.hall.clear_space(area) and plan.fits(area)


## 벽이나 차가 위협을 가리고 포격 반경에서 벗어난 바깥 자리. 지금 자리보다 나은 곳이 없으면 INF다.
func _cover(here: Vector2, foe: Vector2, level: float, houses: Array) -> Vector2:
	var walls := houses.filter(func(row: Dictionary) -> bool:
		return row.house.bounds.grow(14.0).has_point(here - row.corner))
	var eye: Vector3 = town._stand(foe) + Vector3.UP * 1.4
	var best := Vector2.INF
	var least := _exposure(here, foe, eye) - 1.0
	for reach in COVER:
		for turn in 12:
			var spot := here + Vector2.from_angle(turn * TAU / 12.0) * reach
			if reach + maxf(0.0, BLAST - spot.distance_to(foe)) * 2.0 >= least or not _clear(spot, level, walls):
				continue
			var cost := reach + _exposure(spot, foe, eye)
			if cost < least:
				least = cost
				best = spot
	return best


func _exposure(spot: Vector2, foe: Vector2, eye: Vector3) -> float:
	var chest: Vector3 = town._stand(spot) + Vector3.UP
	var open: bool = town._cast(eye, chest).is_empty()
	return (14.0 if open else 0.0) + maxf(0.0, BLAST - spot.distance_to(foe)) * 2.0


## 물, 군 시설, 건물 안과 가파른 턱을 빼고 몸이 들어가는 자리
func _clear(spot: Vector2, level: float, walls: Array) -> bool:
	if s.walk.land_at(s.scene.ORIGIN + spot) in [0, 8] or Addresses.plot(spot) >= 0:
		return false
	for row: Dictionary in walls:
		if _holds(row, spot):
			return false
	var at: Vector3 = town._stand(spot)
	if absf(at.y - level) > 3.0:
		return false
	_probe.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.85)
	return town.get_world_3d().direct_space_state.intersect_shape(_probe, 1).is_empty()


# ── 참가자의 화면 ──

## 방장이 지나온 자취를 1초쯤 늦게 같은 빠르기로 따라간다. 자취를 벗어나지 않아 모퉁이와 문설주를 뚫지 않는다.
func follow(id: int, body, delta: float) -> bool:
	if peril(body.position) == ACUTE:
		body.fear = maxf(body.fear, 1.5)
	var trip: Trip = trips.get(id)
	if trip == null:
		return false
	var trail := trip.trail
	var last := trail.size() - 1
	var here := _point(body)
	var at := trail[last]
	var index := last
	var reach := here.distance_to(at)
	for i in range(last - 1, -1, -1):
		var near := Geometry3D.get_closest_point_to_segment(here, trail[i], trail[i + 1])
		if here.distance_to(near) < reach - 0.02:
			reach = here.distance_to(near)
			at = near
			index = i
	var next := trail[last]
	if reach < LOST:
		var left := 0.0
		var mark := at
		for i in range(index + 1, last + 1):
			left += mark.distance_to(trail[i])
			mark = trail[i]
		# 남은 자취가 1.2초보다 짧으면 늦추고 길면 당겨, 다음 기록이 올 때까지 멈추지 않는다.
		var seconds := maxi(last - index, 1) * BEAT
		var pace := maxf(left / seconds, WALK) * clampf(seconds / 1.2, 0.75, 1.2)
		var budget := pace * delta
		next = at
		for i in range(index + 1, last + 1):
			var span := next.distance_to(trail[i])
			next = next.move_toward(trail[i], budget)
			budget -= span
			if budget <= 0.0:
				break
		next = here.move_toward(next, pace * delta)
	if trip.done and next.distance_to(trail[last]) < 0.05:
		trips.erase(id)
		return false
	trip.idle = 0.0 if here.distance_to(next) > 0.2 * WALK * delta else trip.idle + delta
	body.goal = world(Vector2(next.x, next.z), next.y)
	body.leaving = trip.idle < 0.35
	body._facing = body.rotation.y
	var friend: Node3D = town._company(body)
	if friend != null and body.fear <= 0.0:
		_look(body, city(friend.position))
	return true


# ── 기록 ──

func _point(body) -> Vector3:
	var flat := city(body.position)
	return Vector3(flat.x, body.position.y, flat.y)


func _record(trip: Trip, at: Vector3, delta: float) -> void:
	trip.beat += delta
	if trip.beat < BEAT:
		return
	var flat := city(at)
	var point := Vector3(flat.x, at.y, flat.y)
	if trip.trail[trip.trail.size() - 1].distance_to(point) < 0.04:
		return
	trip.beat = 0.0
	trip.trail.append(point)
	if trip.trail.size() > TRAIL:
		trip.trail.remove_at(0)


## 시민 번호 → 최근 자취 [x, y, z, ...]. 마지막 점이 지금 자리다. 저장본과 참가자가 같은 형식을 쓴다.
func rows(bodies: Dictionary) -> Dictionary:
	var result := {}
	for id: int in trips:
		var trip: Trip = trips[id]
		var points := trip.trail.duplicate()
		if bodies.has(id):
			var here := _point(bodies[id])
			if points[points.size() - 1].distance_to(here) > 0.02:
				points.append(here)
		var row := PackedFloat32Array()
		for point in points:
			row.append(point.x)
			row.append(point.y)
			row.append(point.z)
		result[id] = row
	return result


static func valid(data: Variant, count: int) -> bool:
	if not data is Dictionary or data.size() > count:
		return false
	for id: Variant in data:
		var row: Variant = data[id]
		if not id is int or id < 0 or id >= count or not row is PackedFloat32Array:
			return false
		if row.is_empty() or row.size() % 3 != 0 or row.size() > (TRAIL + 1) * 3:
			return false
		for value: float in row:
			if not is_finite(value) or absf(value) > 20000.0:
				return false
	return true


## 검증을 마친 기록으로 바꾼다. 불러온 시민은 그 자리에 숨어 있다가 주위가 조용하면 걸어서 돌아간다.
func adopt(data: Dictionary) -> void:
	for id: int in trips.keys():
		if data.has(id):
			continue
		if town._guest and town._bodies.has(id):
			trips[id].done = true
		else:
			trips.erase(id)
	for id: int in data:
		var row: PackedFloat32Array = data[id]
		if not trips.has(id):
			trips[id] = Trip.new()
		var trip: Trip = trips[id]
		trip.done = false
		trip.left = s.community.clock
		trip.trail = PackedVector3Array()
		# 지나온 자취는 참가자만 쓴다. 방장은 마지막 자리에서 새로 적어 정해진 개수를 넘기지 않는다.
		for i in range(0 if town._guest else row.size() - 3, row.size(), 3):
			trip.trail.append(Vector3(row[i], row[i + 1], row[i + 2]))


## 비운 자리 대신 지금 있는 곳
func where(id: int) -> Vector2:
	var trip: Trip = trips[id]
	var at := trip.trail[trip.trail.size() - 1]
	return Vector2(at.x, at.z)


func landing(id: int) -> Vector3:
	var trip: Trip = trips[id]
	return world(where(id), trip.trail[trip.trail.size() - 1].y)


## 보는 사람이 멀어져 몸을 거둘 때 자리를 남긴다. 숨진 사람은 몸과 함께 지운다.
func part(id: int, body) -> void:
	var trip: Trip = trips.get(id)
	if trip == null:
		return
	if body.trauma.dead():
		trips.erase(id)
		return
	_give_up(trip)
	trip.calm = 0.0
	trip.trail = PackedVector3Array([_point(body)])
	trip.left = s.community.clock


## 한동안 아무도 보지 않았으면 그사이 돌아온 것으로 친다.
func expire(id: int) -> void:
	if trips.has(id) and s.community.clock - trips[id].left > STAY:
		trips.erase(id)


func note(id: int, body) -> String:
	if not trips.has(id) or body.trauma.down():
		return ""
	if body.leaving:
		return "숨을 곳을 찾아 달린다." if body.fear > 0.0 else "일하던 자리로 돌아간다."
	return "" if body.fear > 0.0 else "밖이 조용해지기를 기다린다."
