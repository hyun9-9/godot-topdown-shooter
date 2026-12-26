extends RefCounted
## 103동 저장에 함께 넣는 거리 인물과 가족의 부상. 수색대는 자체 경로와 함께 저장한다.
const Trauma := preload("res://src/combat/trauma.gd")
const Relative := preload("res://src/neighborhood/relative.gd")
const Unarmed := preload("res://src/combat/unarmed.gd")


static func snapshot(house) -> Dictionary:
	var states := {}
	for actor in house.main.field.shared.street():
		if actor.trauma.hp < 100.0:
			states[String(actor.name)] = _record(actor)
	for actor: Relative in house._residents.values():
		if actor.trauma.hp < 100.0 or actor.fear > 0.0:
			states[actor.person_id] = _record(actor)
	if is_instance_valid(house._visitor):
		states[0] = _record(house._visitor)
	return {"actors": states, "cooldown": house.main.fight.punch.cooldown}


static func _record(actor: Node3D) -> Dictionary:
	return {
		"injury": actor.trauma.snapshot(), "position": actor.global_position,
		"yaw": actor.rotation.y, "fear": actor.fear if actor is Relative else 0.0
	}


static func valid(data: Variant, world) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	var cooldown: Variant = data.get("cooldown")
	if not cooldown is float or not (cooldown >= 0 and cooldown <= 0.79):
		return false
	if not data.get("actors") is Dictionary:
		return false
	var street := preload("res://src/patrol/patrol.gd").ROUTES.keys()
	street.append_array(preload("res://src/salvage/crew.gd").MEMBERS.keys())
	for id in data.actors:
		var state: Variant = data.actors[id]
		if not state is Dictionary or not state.has_all(["position", "yaw", "injury", "fear"]):
			return false
		var injury := Trauma.new()
		if not state.injury is Dictionary or not injury.restore(state.injury):
			return false
		if not state.yaw is float or not is_finite(state.yaw) or not state.fear is float or not (state.fear >= 0 and state.fear <= 60):
			return false
		if not state.position is Vector3 or not state.position.is_finite():
			return false
		var p: Vector3 = state.position
		if id is int:
			if id < 0 or id > world.people.size() or absf(p.x) > 7 or absf(p.z + 19.0) > 5 or p.y < -0.1 or p.y > 16.1:
				return false
			if id == 0:
				if injury.dead():
					if world.attacks < 1 or world.arrivals.pending != 0:
						return false
				elif not world.arrivals.available(world):
					return false
			elif injury.dead() == world.people[id - 1].alive:
				return false
		elif id is String and id in preload("res://src/world/road_watch.gd").CITY_POSTS:
			if not preload("res://src/world/region.gd").valid(p): return false
		elif id is String and id in preload("res://src/world/road_watch.gd").POSTS:
			if p.x < -41 or p.x>281 or p.z<16 or p.z>158 or absf(p.y)>0.5:
				return false
		elif not id is String or id not in street:
			return false
		else:
			# 남문에서 추격이 이어져도 같은 인물이므로 거리 이동 범위와 함께 확인한다.
			var in_lot:=absf(p.x)<=19.1 and absf(p.z)<=24
			var outside:=Rect2(-41,16,322,142).has_point(Vector2(p.x,p.z))
			var shops:=Rect2(-26,-12,10,24).has_point(Vector2(p.x,p.z))
			if not (in_lot or outside or shops) or absf(p.y)>.5:return false
	return true


static func restore(house, data: Dictionary) -> void:
	house.main.fight.cancel()
	house.main.fight.punch.cooldown = data.get("cooldown", 0.0)
	var lot = house.main.map
	lot.patrol.reset()
	lot.crew.reset()
	lot.clear_shots()
	var states: Dictionary = data.get("actors", {})
	house.main.field.watch.reset()
	for actor in house.main.field.shared.street():
		var id := String(actor.name)
		if states.has(id):
			_restore_actor(actor, states[id])
	for id in states:
		if not id is int:
			continue
		if id == 0:
			if not is_instance_valid(house._visitor):
				house._spawn_visitor(house.district.attacks)
			_restore_actor(house._visitor, states[id])
		else:
			_restore_actor(house._get_resident(id), states[id])


static func _restore_actor(actor: Node3D, state: Dictionary) -> void:
	actor.trauma.restore(state.injury)
	if actor is Relative:
		actor.fear = state.fear
		if actor.trauma.down():
			actor.wait_at_table(0.0)
	if actor.trauma.down() or actor is Relative:
		actor.global_position = state.position
		actor.rotation.y = state.yaw
		actor.reset_physics_interpolation()
