extends RefCounted
## 지표와 다른 층의 인물을 그리지 않는다. 위치와 물리 공간은 바꾸지 않는다.
const UNDER:=1<<17
var saved:=-1
var shown:={}
var _age:=0


func clear(camera:Camera3D) -> void:
	if saved<0:return
	camera.cull_mask=saved
	saved=-1
	for actor in shown:_release(actor)
	shown.clear()


func _release(actor) -> void:
	for part in shown[actor]:
		if is_instance_valid(part):part.layers&=~UNDER


func _show(actor:Node3D, refresh:=false) -> void:
	if shown.has(actor) and not refresh:return
	var list:Array=shown.get_or_add(actor,[])
	var geometry:=actor.find_children("*","VisualInstance3D",true,false)
	if actor is GeometryInstance3D:geometry.append(actor)
	for part in geometry:
		if not part.layers&UNDER:
			part.layers|=UNDER
			list.append(part)


func update(s) -> void:
	var cam:Camera3D=s.walk.camera
	var room=s.current
	if not is_instance_valid(room) or room.active!=-1:
		clear(cam)
		return
	if saved<0:
		saved=cam.cull_mask
		cam.cull_mask=UNDER
		_age=0
	_age+=1
	_show(room.fittings)
	_show(room.downstairs)
	_show(s.hero,_age%8==0)
	_show(s.effects,_age%8==0)
	_show(s.brass,_age%8==0)
	var keep:=[room.fittings,room.downstairs,s.hero,s.effects,s.brass]
	var plan=room.hall.below
	for actor in s.field.players()+s.field.soldiers()+s.family.actors+s.citylife.residents.actors+s.markers.values():
		if not is_instance_valid(actor) or actor==s.hero or not actor.is_inside_tree():continue
		var p:Vector3=room.to_local(actor.global_position)
		if plan.on_flight(room.hall,Vector2(p.x,p.z),p.y):
			_show(actor,_age%15==0)
			keep.append(actor)
	for actor in shown.keys():
		if actor not in keep:
			_release(actor)
			shown.erase(actor)
