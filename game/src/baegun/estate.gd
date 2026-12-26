extends RefCounted
## 좌표 대신 집·층·가구 순번만 저장한다. 호스트가 매번 가장 가까운 문과 창, 가벽을 다시 찾는다.
const Room:=preload("res://src/baegun/room.gd")
const OPS := ["lock","unlock","break","fix","board","unboard","glass","glaze","open_wall","fix_wall"]
const LABEL := {"lock":"안에서 잠그기","unlock":"잠금 풀기","break":"문 부수기","fix":"문 수리 · 부품 2",
	"board":"가구로 막기","unboard":"가구 되돌리기","glass":"유리 깨기","glaze":"유리 교체 · 부품 1",
	"open_wall":"가벽 철거","fix_wall":"가벽 복구 · 부품 1"}
var s


static func valid(rows:Variant) -> bool:
	if not rows is Dictionary or rows.size()>80000:return false
	for key in rows:
		if not key is String or key.length()>46:return false
		var r:Variant=rows[key]
		if not r is Dictionary or r.size()>5:return false
		for k in r:
			match k:
				"lock","glass","broken":
					if not r[k] is bool or not r[k]:return false
				"board":
					if not r[k] is int or r[k]<0 or r[k]>160:return false
				"walls":
					if not r[k] is Dictionary or r[k].size()>18000:return false
					for wall in r[k]:
						if not wall is String or wall.length()>36 or r[k][wall]!=true:return false
				_:return false
		if r.has("broken") and (r.has("lock") or r.has("board")):return false
	return true


func status(id:String) -> String:
	var r:Dictionary=s.book.alterations.get(id,{})
	if r.has("broken"):return "파손된 문"
	if r.has("board"):return "가구로 막힌 문"
	if r.has("lock"):return "잠긴 문"
	return ""


func focus(actor) -> Dictionary:
	var indoor=s.current
	var candidates:Array=s.doors
	if actor!=s.hero:
		var m=s.link.guests[s.link.room.avatars.find_key(actor)]
		indoor=m.interior.inside
		candidates=m.interior.candidates
	var p:Vector2=s.city_at(actor)
	var door:Dictionary=s.locate(actor,p,candidates).door
	var result:={}
	var best:=2.25
	for rec in candidates:
		if not is_instance_valid(rec.patch) or not rec.patch.is_inside_tree() or not rec.d.has("window"):continue
		var gap:=p.distance_to(rec.patch.nw+rec.d.window)
		if gap>=best:continue
		var point:Vector3=rec.patch.to_global(rec.d.pane.origin)
		if absf(actor.position.y+1.-point.y)>1.24 or not s._visible(actor,point):continue
		best=gap
		result.glazing=rec
	if not door.is_empty():
		result.door=door
		var inside:bool=(p-door.patch.nw-door.d.at).dot(door.d.out)<-.08
		if inside and is_instance_valid(indoor) and indoor.entry.id==door.d.id and indoor.active==0:
			result.inside=true
	if not is_instance_valid(indoor):return result
	result.room=indoor
	var local:Vector3=indoor.to_local(actor.position)
	var pt:=Vector2(local.x,local.z)
	if not indoor.inside(pt):return result
	best=1.95
	for wall in indoor.partitions:
		var offset:Vector2=pt-wall.at
		var delta:=offset-offset.clamp(-wall.size*.5,wall.size*.5)
		if delta.length()>=best:continue
		var target:Vector3=indoor.to_global(local-Vector3(delta.x,-1,delta.y))
		if not s._visible(actor,target,indoor.fittings):continue
		best=delta.length()
		result.wall=wall
	if result.has("inside"):
		best=4.9
		for i in indoor.fittings.holders.size():
			var h:Dictionary=indoor.fittings.holders[i]
			if not h.has("original") or h.original.length()>best:continue
			best=h.original.length()
			result.furniture=i
	return result


func choices(f:Dictionary) -> Dictionary:
	var ops:={}
	if f.has("door"):
		var id:String=f.door.d.id
		var r:Dictionary=s.book.alterations.get(id,{})
		if r.has("broken"):ops.fix=LABEL.fix
		elif not s.book.opened.has(id):
			if f.has("inside"):
				var k:="unlock" if r.has("lock") else "lock"
				ops[k]=LABEL[k]
				if r.has("board"):ops.unboard=LABEL.unboard
				elif f.has("furniture"):ops.board=LABEL.board
			ops["break"]=LABEL["break"]
	if f.has("glazing"):
		var k:="glaze" if s.book.alterations.get(f.glazing.d.id,{}).has("glass") else "glass"
		ops[k]=LABEL[k]
	if f.has("wall"):
		var k:="fix_wall" if s.book.alterations.get(f.room.entry.id,{}).get("walls",{}).has(f.wall.id) else "open_wall"
		ops[k]=LABEL[k]
	return ops


func occupied(patch,d:Dictionary,window:bool) -> bool:
	var at:Vector2=patch.nw+(d.window if window else d.at)
	for actor in s.field.players()+s.family.actors+s.citylife.residents.actors:
		if not is_instance_valid(actor):continue
		var gap:Vector2=s.city_at(actor)-at
		if absf(gap.dot(d.out))<.97 and gap.length()<1.56 and absf(actor.position.y-s.walk.relief.altitude(at))<1.95:return true
	return false


func _blocked(indoor,pt:Vector2,half:Vector2) -> bool:
	for actor in s.field.players()+s.family.actors+s.citylife.residents.actors:
		if not is_instance_valid(actor):continue
		var pos:Vector3=indoor.to_local(actor.position)
		if absf(pos.y-indoor.surface(pt))>1.6:continue
		if Rect2(pt-half,half*2).grow(.36).has_point(Vector2(pos.x,pos.z)):return true
	return false


func act(op:String,actor,life:Dictionary) -> String:
	var f:=focus(actor)
	if not choices(f).has(op):return "대상 가까이에서 다시 시도"
	var target:Dictionary
	if op.ends_with("_wall"):target={"d":f.room.entry,"patch":f.room.body}
	elif op in ["glass","glaze"]:target=f.glazing
	else:target=f.door
	var id:String=target.d.id
	var r:Dictionary=s.book.alterations.get(id,{}).duplicate(true)
	var price:int={"glaze":1,"fix":2,"fix_wall":1}.get(op,0)
	if life.parts<price:return "부품 부족"
	var cue:=&"field/latch"
	match op:
		"lock":r.lock=true
		"unlock":r.erase("lock")
		"break","unboard":
			if r.has("board"):
				for room in target.patch.get_children():
					if not room is Room or room.entry.id!=id or room.active!=0:continue
					if r.board>=room.fittings.holders.size():return "가구 위치 확인 필요"
					if _blocked(room,room.fittings.holders[r.board].original,Vector2(.8,.4)):return "가구 자리 비우기"
				r.erase("board")
			if op=="break":
				r.erase("lock")
				r.broken=true
				cue=&"destruction/wood"
		"fix","glaze":
			if occupied(target.patch,target.d,op=="glaze"):return "통로 비우기"
			r.erase("glass" if op=="glaze" else "broken")
			cue=&"field/kit"
		"board":
			if _blocked(f.room,Vector2(0,-.48),Vector2(.8,.4)):return "문에서 한 걸음 물러나기"
			r.board=f.furniture
		"glass":
			r.glass=true
			cue=&"destruction/glass"
		"open_wall":
			if not r.has("walls"):r.walls={}
			r.walls[f.wall.id]=true
			cue=&"destruction/wood"
		"fix_wall":
			if _blocked(f.room,f.wall.at,f.wall.size*.5):return "가벽 자리 비우기"
			r.walls.erase(f.wall.id)
			if r.walls.is_empty():r.erase("walls")
	life.parts-=price
	var noisy:=op in ["break","glass","open_wall"]
	actor.disturbance.emit(actor.position,34. if noisy else 6.)
	s.field.sound.play(cue,actor.position)
	if op=="break":s.book.opened[id]=true
	if op=="fix":s.book.opened.erase(id)
	apply(id,r)
	if s.link.room.hosting():
		s.link.room.send_world({"estate":id,"row":r,"opened":s.book.opened.has(id),"sound":str(cue),"point":actor.position+s.link.room.wire_origin},true)
	return LABEL[op]+" 완료"


func apply(id:String,row:Dictionary) -> void:
	if row.is_empty():s.book.alterations.erase(id)
	else:s.book.alterations[id]=row
	for patch in s.walk.blocks.values():
		if patch.entries.any(func(b):return b.entry.id==id):patch.refresh_doors()
	var rooms:=[s.current]
	for m in s.link.guests.values():
		if not m.interior.inside in rooms:rooms.append(m.interior.inside)
	for indoor in rooms:
		if is_instance_valid(indoor) and indoor.entry.id==id:
			var level:int=indoor.active
			indoor.active=-1
			indoor.level(level)
	s._last=Vector2.INF
