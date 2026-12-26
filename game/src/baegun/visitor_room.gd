extends RefCounted
## 참가자가 혼자 들어간 건물도 방장의 물리 세계에서 실내 충돌과 보관함을 갖는다.
## 같은 층에서는 기존 실내를 참조하고 방문자 전용 실내는 방장 화면에 그리지 않는다.
const Interior := preload("res://src/baegun/room.gd")
var private_room: Interior
var inside: Interior
var door := {}
var candidates := []
var last := Vector2.INF
var _origin:=Vector2.INF


func clear() -> void:
	if is_instance_valid(private_room):
		if private_room.get_parent():private_room.get_parent().remove_child(private_room)
		private_room.queue_free()
	private_room=null
	inside=null


func update(s,actor,shared:Array) -> void:
	if actor.has_meta("cellar"):actor.remove_meta("cellar")
	var p: Vector2=s.city_at(actor)
	if last.distance_to(p)>5 or _origin!=s.walk.origin or candidates.any(func(row):return not is_instance_valid(row.patch) or not row.patch.is_inside_tree()):
		_origin=s.walk.origin
		last=p
		candidates.clear()
		for patch in s.walk.blocks.values():
			for b in patch.entries:
				if b.bounds.grow(15).has_point(p-patch.nw):
					candidates.append({"patch":patch,"b":b,"d":b.entry})
	var loc: Dictionary=s.locate(actor,p,candidates)
	door=loc.door
	var chosen: Dictionary=loc.house
	if chosen.is_empty() or actor.driving:
		clear()
		return
	for other in shared:
		if not is_instance_valid(other) or not other.is_inside_tree() or other.entry.id!=chosen.d.id:continue
		var pt:Vector3=other.to_local(actor.position)
		if other.hall.location(Vector2(pt.x,pt.z),pt.y)==other.active:
			clear()
			inside=other
			if inside.active==-1:actor.set_meta("cellar",inside)
			return
	if not is_instance_valid(private_room) or private_room.entry.id!=chosen.d.id or not private_room.is_inside_tree():
		clear()
		private_room=Interior.new()
		private_room.collision_only=true
		private_room.hide()
		chosen.patch.add_child(private_room)
		private_room.setup(chosen.patch,chosen.b)
	inside=private_room
	var local:=inside.to_local(actor.position)
	inside.level(inside.hall.location(Vector2(local.x,local.z),local.y))
	if inside.active==-1:actor.set_meta("cellar",inside)
	shared.append(inside)
