extends Node3D
## 백운시에 서 있는 가족. 기록은 community.kin이 맡고 여기서는 몸과 자리만 다룬다.
const REACH := 2.3
const ALARM := 30.0
const ROAM := 0.75 # 벽이 없다고 확인한 둘레. 이 안에서만 서성인다.
var actors: Array[Node3D] = []
var survival
var community
var _bodies := {} # 가족 번호 → 몸
var _homes := {} # 가족 번호 → {"site", "spot"}. spot은 백운시 로컬 좌표
var _remote := {}
var _orders := {} # 가족 번호별 동행 여부, 대기해도 이전 자리로 되돌리지 않는다.
var _waits := {} # 가족 번호 → 자리를 고를 시각. 막 깔린 벽이 물리 판정에 들어오길 기다린다.
var _clock := 0.0
var _heard := -1.0 # 마지막으로 본 세계 시각. 참가자는 다음 소식이 올 때까지 직접 센다.

class KinBody extends "res://src/neighborhood/relative.gd":
	var drift := Vector2.ZERO
	var goal := Vector3.ZERO
	## 이번 틱의 이동을 걸음으로 보인다. 지도 원점이 바뀐 틱에는 자리만 옮긴다.
	func _animate_step(_before: Vector3, progress: float, delta: float) -> void:
		var start := position
		position = goal
		if start.distance_to(goal) > 0.5: reset_physics_interpolation()
		super(start, progress, delta)

## 불러올 때마다 다시 부른다. 이 뒤에 지도가 옮겨질 수 있어 자리는 advance에서 고른다.
func setup(layer, society) -> void:
	survival = layer
	community = society
	for id: int in _bodies.keys(): _drop(id)
	for store in [_homes, _waits, _remote, _orders, actors]: store.clear()

## 문턱과 길가의 충돌 정보가 도착하는 순서는 접속자마다 다르다. 방장이 고른 자리를 공유한다.
func poses(viewer:Node3D) -> Dictionary:
	var result:={}
	for id:int in _bodies:
		var body:KinBody=_bodies[id]
		if viewer.position.distance_squared_to(body.position)>85.*85.:continue
		var home:Dictionary=_homes[id]
		result[id]=[home.site,home.spot,body.drift,body.fear,body.position.y,_orders.get(id,false),_orders.has(id)]
		if result.size()>=96:break
	return result


func receive_poses(poses_by_id:Dictionary) -> void:
	_remote=poses_by_id
	for id:int in _remote:
		var row:Array=_remote[id]
		if _homes.has(id) and _homes[id].site!=row[0]:_drop(id)
		_homes[id]={"site":row[0],"spot":row[1],"y":row[4]}
		if row[6]:_orders[id]=row[5]
		else:_orders.erase(id)


func advance(delta: float) -> void:
	_clock = _clock + delta if community.clock == _heard else community.clock
	_heard = community.clock
	var people: Array = [survival.hero] + survival.walk.visitors.values()
	var records: Dictionary = community.kin.records
	actors.clear()
	for id: int in _bodies.keys():
		if not records.has(id) or community.site(records[id].zone) != _homes[id].site:
			_orders.erase(id)
			_drop(id)
	for id: int in records:
		var rec: Dictionary = records[id]
		var body: KinBody = _bodies.get(id)
		if survival.link.client() and (not _remote.has(id) or _remote[id][0]!=community.site(rec.zone)):
			_drop(id)
			continue
		var at: Vector2 = survival.scene.ORIGIN + position_in_city(id)
		var gaps := people.map(func(person: Node3D) -> float: return at.distance_to(survival.city_at(person)))
		# 눈앞에서 숨진 몸은 남겨 두고, 전에 숨진 가족은 세우지 않는다.
		if not (body or rec.alive) or gaps.min() > (85.0 if body else 70.0):
			_drop(id)
			continue
		if body == null:
			if _clock < _waits.get_or_add(id, _clock + 0.25): continue
			body = _place(id, community.site(rec.zone))
		if survival.link.client():
			body.fear=_remote[id][3]
			body.drift=body.drift.move_toward(_remote[id][2],delta*1.2)
		else:
			if _danger(body.position): body.fear = maxf(body.fear, 1.0)
			if rec.alive and not rec.has("fall"):
				if _orders.has(id):_follow(id,body,rec,delta)
				else:body.drift = _step(id, body, people, delta)
		if _orders.has(id):
			var next:=_anchor(_homes[id])
			var dist:=body.position.distance_to(next)
			body.goal=body.position.move_toward(next,delta*maxf(3.8,dist*9.)) if survival.link.client() and dist<4. else next
		else:body.goal = _stand(_homes[id].spot, body.drift)
		var fall: Dictionary = rec.get("fall", {"left": 0.0, "direction": body.trauma.fall_direction})
		body.sync_contact([body.goal, rec.health, fall.left, fall.direction], delta)
		body.visible = _seen(survival.hero, body)
		if rec.alive: actors.append(body)

func _anchor(home:Dictionary)->Vector3:
	var flat:Vector2=home.spot+(survival.scene.ORIGIN-survival.walk.origin)
	return Vector3(flat.x,home.y,flat.y)


func shift(offset:Vector3)->void:
	for member in _bodies.values():
		member.position-=offset
		member.goal-=offset
		member.reset_physics_interpolation()


func following(owner:int)->bool:
	return _orders.get(community.kin.current(owner),false)


func command(owner:int,actor,follow:bool)->String:
	if survival.link.client() or not near(owner,actor):return "가족 곁에서 요청"
	var id:int=community.kin.current(owner)
	var who:KinBody=_bodies[id]
	_orders[id]=follow
	_remember(id,who,who.position)
	return "가족과 동행" if follow else "가족이 여기서 기다린다"


func _remember(id:int,who:KinBody,pos:Vector3)->void:
	who.drift=Vector2.ZERO
	_homes[id].spot=Vector2(pos.x,pos.z)+(survival.walk.origin-survival.scene.ORIGIN)
	_homes[id].y=pos.y


func _follow(id:int,body:KinBody,rec:Dictionary,delta:float)->void:
	if not _orders[id]:return
	if not rec.active:
		_orders[id]=false
		return
	var actor=survival.hero if rec.owner==1 else null
	for m in survival.link.guests.values():
		if m.owner==rec.owner:actor=m.actor
	if not is_instance_valid(actor) or actor.driving or not actor.health.is_alive():return
	var dist:=body.position.distance_to(actor.position)
	if dist>75.:
		_orders[id]=false
		return
	if dist<1.15 and absf(body.position.y-actor.position.y)<.7 and _seen(actor,body):return
	var stride:=delta*(3.2 if dist>4. else 2.15)
	var next:Vector3=survival.passage.step(body,actor.global_position,stride)
	if next.is_finite() and next.distance_to(body.position)<stride+.32:_remember(id,body,next)


func snapshot()->Dictionary:
	var data:={}
	for id in _orders:
		if not _homes.has(id) or not community.kin.records.has(id):continue
		var home:Dictionary=_homes[id]
		if not home.has("y") or community.site(community.kin.records[id].zone)!=home.site:continue
		data[id]={"at":Vector3(home.spot.x,home.y,home.spot.y),"follow":_orders[id]}
	return data


func restore(data:Dictionary)->void:
	for id in data:
		var at:Vector3=data[id].at
		_homes[id]={"site":community.site(community.kin.records[id].zone),"spot":Vector2(at.x,at.z),"y":at.y}
		_orders[id]=data[id].follow


func identity(actor: Node3D) -> int:
	return _bodies.find_key(actor) if _bodies.values().has(actor) else 0

func near(owner_id: int, actor: Node3D) -> bool:
	var id: int = community.kin.current(owner_id)
	var rec: Dictionary = community.kin.records.get(id, {})
	if not _bodies.has(id) or not rec.get("alive",false) or rec.has("fall"): return false
	return _bodies[id].global_position.distance_to(actor.global_position) <= REACH and _seen(actor, _bodies[id])

## 아직 세우지 않은 가족은 거점 앞 도로로 안내한다.
func position_in_city(id: int) -> Vector2:
	var rec: Dictionary = community.kin.records.get(id, {})
	if rec.is_empty(): return Vector2.ZERO
	var site: int = community.site(rec.zone)
	if _homes.get(id, {}).get("site", -1) != site: return survival.scene.access(site)
	return _homes[id].spot + (_bodies[id].drift if _bodies.has(id) else Vector2.ZERO)

func _drop(id: int) -> void:
	if _bodies.has(id): _bodies[id].queue_free()
	_bodies.erase(id)

func _seen(actor: Node3D, body: KinBody) -> bool:
	var height := 0.3 if body.trauma.down() else 1.5 - body.duck_amount() * 0.6
	return survival._visible(actor, body.global_position + Vector3.UP * height)

func _danger(at: Vector3) -> bool:
	for id in survival.walk.visitors:
		if survival.link.room.in_combat(id) and at.distance_to(survival.walk.visitors[id].position)<ALARM:return true
	if survival.field.threat > 0.0 and at.distance_to(survival.hero.position) < ALARM: return true
	var alert: Array = survival.field.soldiers().filter(func(guard) -> bool: return guard.state == guard.State.ALERT and not guard.trauma.down())
	return alert.any(func(guard) -> bool: return at.distance_to(guard.global_position) < ALARM)

## 시계로 정한 곳까지 한두 걸음 옮긴다. 겁이 나거나 곁에 사람이 있으면 멈추고, 몸이 겹치면 비켜선다.
func _step(id: int, body: KinBody, people: Array, delta: float) -> Vector2:
	var roll := hash([id, int(_clock / 7.0 + id * 0.37)])
	var goal := body.drift if body.fear > 0.0 else Vector2.from_angle(roll % 360 * TAU / 360.0) * ROAM * (roll % 97) / 97.0
	for person: Node3D in people:
		var gap := Vector2(body.position.x - person.position.x, body.position.z - person.position.z)
		if gap.length() < REACH: goal = body.drift
		if gap.length() < 0.7: goal = (body.drift + gap.normalized()).limit_length(ROAM)
	var next := body.drift.move_toward(goal, 0.9 * delta)
	var way := Vector3(next.x - body.drift.x, 0.0, next.y - body.drift.y).normalized() * 0.45
	var waist := body.position + Vector3.UP * 0.6
	return body.drift if _cast(waist, waist + way) else next

func _cast(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))

## 지형 높이에서 시작해 보도처럼 실제로 밟는 면에 발을 맞춘다.
func _stand(spot: Vector2, drift := Vector2.ZERO) -> Vector3:
	var flat: Vector2 = spot + (survival.scene.ORIGIN - survival.walk.origin) + drift
	var at := Vector3(flat.x, survival.walk.relief.altitude(survival.scene.ORIGIN + spot + drift), flat.y)
	var hit := _cast(at + Vector3.UP * 0.4, at + Vector3.DOWN)
	return hit.position if hit else at

func _place(id: int, site: int) -> KinBody:
	var road: Vector2 = survival.scene.access(site)
	if _homes.get(id, {}).get("site", -1) != site:
		_homes[id] = {"site": site, "spot": _search(id, road, site == 0)}
	var spot: Vector2 = _homes[id].spot
	var body := KinBody.new()
	body.position = _anchor(_homes[id]) if _orders.has(id) else _stand(spot)
	body._facing = atan2(spot.x - road.x, spot.y - road.y)
	add_child(body)
	body.settle(body.position, id)
	_bodies[id] = body
	return body

## 길에서 보이고 벽, 문간, 도로와 떨어진 자리. 103동은 첫 현관 둘레부터, 그 밖에는 군 시설과 진입로를 빼고 찾는다.
func _search(id: int, road: Vector2, home: bool) -> Vector2:
	var avoid: Array = []
	for patch in survival.walk.blocks.values():
		for house in patch.entries:
			var door: Vector2 = patch.nw + house.entry.at - survival.scene.ORIGIN
			if door.distance_to(road) < 45.0: avoid.append(door)
	avoid.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(road) < b.distance_to(road))
	var first: Vector2 = avoid[0] if home and not avoid.is_empty() else road
	avoid += [road] + _homes.values().map(func(other: Dictionary) -> Vector2: return other.spot)
	for center: Vector2 in [first, road]:
		for turn in 120:
			var spot := center + Vector2.from_angle(id * 2.4 + turn * TAU / 12.0) * (3.0 + floorf(turn / 12.0) * 1.5)
			if center == road and survival.walk.relief.addresses.plot(spot) >= 0: continue
			if _fits(spot, road, avoid): return spot
	return road + Vector2.from_angle(id * 2.4) * 3.0

func _fits(spot: Vector2, road: Vector2, avoid: Array) -> bool:
	if survival.walk.land_at(survival.scene.ORIGIN + spot) in [0, 8] or avoid.any(func(other: Vector2) -> bool: return other.distance_to(spot) < 2.4): return false
	var at := _stand(spot)
	if _cast(_stand(road) + Vector3.UP * 1.7, at + Vector3.UP * 1.7) or _cast(at + Vector3.UP * 1.7, at + Vector3.UP * 0.45): return false
	for side in 8:
		var edge := Vector3.FORWARD.rotated(Vector3.UP, side * TAU / 8.0) * (ROAM + 0.4)
		if _cast(at + Vector3.UP * 0.6, at + Vector3.UP * 0.6 + edge) or not survival.walk.road_surface(at + edge).is_empty(): return false
	return true
