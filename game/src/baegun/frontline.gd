extends RefCounted
## 지역 좌표는 전도 기준 m. 카메라와 물리 원점이 바뀌어도 사건은 같은 도로에서 이어진다.
const STRIKE := 5.0
const INVADERS := 100
const OPS := ["sabotage","restore_power","intercept"]
var s
var roster:={}
var offences:={}
var shipments:={}
var countdown:=0.
var site:=-1
var incoming:=-1
var blackout:=0.
var occupation:=0.
var alarm_point:=Vector2.ZERO
var _last_turn:=-1
var _visible_alert:=false
var _routes:={}


func local(p:Vector2) -> Vector3:
	var abs_pos:Vector2=p+s.scene.ORIGIN
	var offset:Vector2=abs_pos-s.walk.origin
	return Vector3(offset.x,s.walk.relief.altitude(abs_pos)+.08,offset.y)


func holder(base:int) -> int:
	var c=s.community.campaign
	var owner:int=c.zones[s.community.AREAS[16+base]].owner
	if owner<0 and c.orgs[0].members>0:return 0
	return owner


func enemy(soldier,actor) -> bool:
	var base:int=soldier.get_meta("base")
	if base>=INVADERS:return true
	var slot:=1
	if actor!=s.hero:
		var id=s.link.room.avatars.find_key(actor)
		if not s.link.guests.has(id):return false
		slot=s.link.guests[id].owner
	var c=s.community.campaign
	var theirs:=holder(base)
	var mine:int=c.players[slot-1].org
	var uid:String=soldier.get_meta("identity")
	if offences.get(slot,0.)>s.community.clock:return true
	if roster.has(uid):
		var r:Dictionary=roster[uid]
		if r.owner==theirs and theirs>=0 and r.generation==c.orgs[theirs].generation:
			if r.role=="deserter":return false
			if r.role=="rebel":return c.allied(mine,theirs)
	return mine<0 or theirs<0 or not (c.allied(mine,theirs) or c._at_peace(mine,theirs))


func retaliate(actor) -> void:
	var peer=s.link.room.avatars.find_key(actor)
	var slot:int=s.link.guests[peer].owner if s.link.guests.has(peer) else 1
	offences[slot]=s.community.clock+90.


func order(slot:int,pos:Vector2,cmd:String,life:Dictionary) -> String:
	var c=s.community.campaign
	var zone:int=s.community.zone(pos)
	if zone<0:return "권역 밖"
	var old:int=c.zones[zone].owner
	var before:=[c.veterans,c.resistance,c.deserters]
	var started:bool=c.shipments.has(zone)
	var text:String=s.community.act(slot,pos,cmd,life)
	var now:int=c.zones[zone].owner
	if cmd=="supply" and not started and c.shipments.has(zone):
		shipments[zone]=s.community.clock
	if cmd=="absorb" and now>=0 and old>=0 and old!=now:
		for base in 3:
			if s.community.AREAS[16+base]!=zone:continue
			var roles:=["regular","regular","regular"]
			if c.veterans>before[0]:roles[0]="veteran"
			if c.resistance>before[1]:roles[1]="rebel"
			if c.deserters>before[2]:roles[2]="deserter"
			for i in 3:
				roster["unit%d-%d"%[base,i]]={"owner":now,"role":roles[i],"generation":c.orgs[now].generation}
	return text


func alert(index:int) -> void:
	if index<0 or index>=s.community.sites.size():return
	incoming=index
	alarm_point=s.scene.access(index)
	countdown=STRIKE
	_visible_alert=false
	show_alert()
	s.link.changed()


func show_alert() -> void:
	if incoming<0 or _visible_alert:return
	var at:=local(alarm_point)
	if at.distance_to(s.hero.position)<145:
		s.citylife.raid.alert(at,countdown)
		if not s.link.client():s.citylife.partners._noise(at,145.,"공습 경보에 깼다.")
		_visible_alert=true


func _impact() -> void:
	countdown=0
	site=incoming
	incoming=-1
	occupation=165.
	blackout=105.
	_visible_alert=false
	var at:=local(alarm_point)
	if s.link.room.hosting():s.link.room.send_world({"bomb":alarm_point,"war":snapshot()},true)
	if at.distance_to(s.hero.position)<180:s.citylife.raid.impact(at)
	for actor in s.field.players()+s.field.soldiers()+s.family.actors+s.citylife.residents.actors:
		if not is_instance_valid(actor):continue
		var gap:float=actor.position.distance_to(at)
		if gap>12:continue
		var chest:Vector3=actor.position+Vector3.UP
		var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.84,chest,1)
		var covered:bool=not s.walk.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
		var amount:=maxf(0.,121.-10.1*gap)*(.07 if covered else 1.)
		if amount<1:continue
		if actor.has_method("take_hit"):
			if actor.health.is_alive():actor.take_hit(amount,at.direction_to(chest),chest)
		elif actor in s.citylife.residents.actors:
			s.citylife.residents.hit(actor,null,amount,true)
		else:
			actor.assaulted(s.hero,true,amount,true)
			var kin:int=s.family.identity(actor)
			if kin:s.community.kin.record_hit(kin,actor.trauma,false)
	for patch in s.walk.blocks.values():
		for house in patch.entries:
			var d:Dictionary=house.entry
			if not d.has("window") or (patch.nw+d.window-s.scene.ORIGIN).distance_to(alarm_point)>15.:continue
			var change:Dictionary=s.book.alterations.get(d.id,{}).duplicate(true)
			change.glass=true
			s.citylife.estate.apply(d.id,change)
			if s.link.room.hosting():s.link.room.send_world({"estate":d.id,"opened":s.book.opened.has(d.id),"row":change,"point":at+s.link.room.wire_origin,"sound":"destruction/glass"},true)
	s.citylife.partners._noise(at,60.,"폭격에 깼다.")
	s.field.remember()
	s.link.changed()


func advance(delta:float,elapsed:float) -> void:
	var c=s.community.campaign
	blackout=maxf(0.,blackout-elapsed)
	occupation=maxf(0.,occupation-elapsed)
	if incoming>=0:
		show_alert()
		countdown=maxf(0.,countdown-delta)
		if countdown<=0 and not s.link.client():_impact()
	elif not s.link.client() and c.waves%3==2 and _last_turn!=c.waves and fmod(s.community.clock,180.)>=174.9:
		_last_turn=c.waves
		alert(s.community.site(c.weakest_city()))
	_convoys(delta)


func _convoys(delta:float) -> void:
	var c=s.community.campaign
	for zone in shipments.keys():
		if not c.shipments.has(zone):
			if _routes.has(zone) and _routes[zone].has("car"):_routes[zone].car.queue_free()
			_routes.erase(zone)
			shipments.erase(zone)
	for zone in shipments:
		if not _routes.has(zone):
			var road=s.scene.drive
			if not road._loaded:road._loaded=road.route.load_graph(FileAccess.get_file_as_bytes(road.Relief.DIR+"drive.bwg"))
			var start:Vector2=s.scene.access(s.community.site(c.orgs[c.shipments[zone]].base))
			var end:Vector2=s.scene.access(s.community.site(zone))
			if start.distance_to(end)<45:start=s.scene.access(4 if zone!=16 else 13)
			var path:PackedVector2Array=road.route.path(start,end)
			var lengths:=PackedFloat32Array([0.])
			for i in range(1,path.size()):lengths.append(lengths[-1]+path[i-1].distance_to(path[i]))
			_routes[zone]={"path":path,"dist":lengths}
		var data:Dictionary=_routes[zone]
		if data.path.size()<2:continue
		var dist:PackedFloat32Array=data.dist
		var time:float=s.community.clock-shipments[zone]
		var target:=clampf(dist[-1]-(180.-fmod(shipments[zone],180.)-time)*16.,0.,dist[-1])
		var i:=clampi(dist.bsearch(target),1,dist.size()-1)
		var a:Vector2=data.path[i-1]
		var b:Vector2=data.path[i]
		var pos:=a.lerp(b,(target-dist[i-1])/maxf(.001,dist[i]-dist[i-1]))
		data.pos=pos
		if (s.walk.at()-s.scene.ORIGIN).distance_to(pos)>160:
			if data.has("car"):data.car.hide()
			continue
		if not data.has("car"):
			var car:=preload("res://src/world/road_car.gd").new()
			s.walk.add_child(car)
			car.build(1)
			if zone in [5,10,11]:car.coachwork("ambulance",false)
			elif zone%3==1:car.coachwork("sedan")
			elif zone%3==2:car.coachwork("car")
			car.collision(false)
			data.car=car
		data.car.show()
		data.car.position=local(pos)
		data.car.rotation.y=atan2(a.x-b.x,a.y-b.y)
		data.car.display(16. if target>0 else 0.,true,delta)


func report() -> String:
	var c=s.community.campaign
	var text:="전역 보급대 %d    전향 %d   이탈 %d   저항 %d"%[shipments.size(),c.veterans,c.deserters,c.resistance]
	if incoming>=0:text+="\n폭격 경보    "+s.community.sites[incoming][0]
	elif occupation>0:text+="\n외부군 수색 중    "+s.community.sites[site][0]
	else:
		var likely:int=s.community.site(c.weakest_city())
		if likely>=0:text+="\n방어 취약    "+s.community.sites[likely][0]
	if blackout>0:text+="\n정전   ·   피격지에서 부품 2개로 복구"
	return text


func options(slot:int,actor) -> Dictionary:
	var pos:Vector2=s.city_at(actor)-s.scene.ORIGIN
	var opts:={}
	var c=s.community.campaign
	var org:int=c.players[slot-1].org
	if blackout>0 and pos.distance_to(alarm_point)<17:opts.restore_power="전력 복구"
	for base in 3:
		var z:int=s.community.AREAS[16+base]
		if pos.distance_to(s.scene.access(16+base))<42 and not c.allied(org,holder(base)) and c.zones[z].guard>0:opts.sabotage="초소 교란"
	for z in _routes:
		if c.shipments.has(z) and not c.allied(org,c.shipments[z]) and _routes[z].get("pos",Vector2.INF).distance_to(pos)<9.:opts.intercept="보급대 차단"
	return opts


func act(op:String,slot:int,actor,life:Dictionary) -> String:
	if not options(slot,actor).has(op):return "작전 지점이 멀다"
	var pos:Vector2=s.city_at(actor)-s.scene.ORIGIN
	var c=s.community.campaign
	if op=="restore_power":
		if life.parts<2:return "부품 2개 필요"
		life.parts-=2
		blackout=0.
		return "전력 복구"
	if op=="sabotage":
		if life.parts<1:return "부품 1개 필요"
		for i in 3:
			if pos.distance_to(s.scene.access(16+i))<42:
				c.zones[s.community.AREAS[16+i]].guard-=1
				life.parts-=1
				retaliate(actor)
				actor.disturbance.emit(actor.position,40.)
				return "초소 방어 약화"
	for z in _routes:
		if c.shipments.has(z) and not c.allied(c.players[slot-1].org,c.shipments[z]) and _routes[z].get("pos",Vector2.INF).distance_to(pos)<9.:
			c.shipments.erase(z)
			life.food+=1
			life.parts+=1
			return "보급품 확보"
	return "이미 통과했다"


func snapshot() -> Dictionary:
	return {"site":site,"incoming":incoming,"alarm":alarm_point,"count":countdown,"dark":blackout,"until":occupation,"turn":_last_turn,
		"roster":roster,"offences":offences,"shipments":shipments}


static func valid(d:Variant) -> bool:
	if not d is Dictionary:return false
	if d.is_empty():return true
	for key in ["site","incoming","turn"]:
		if not d.get(key) is int or d[key]<-1 or d[key]>(10000000 if key=="turn" else 18):return false
	for key in ["count","dark","until"]:
		if not d.get(key) is float or not is_finite(d[key]) or d[key]<0 or d[key]>180:return false
	if d.site<0 and (d.dark>0 or d.until>0):return false
	if not d.get("alarm") is Vector2 or not Rect2(0,0,20000,20000).has_point(d.alarm):return false
	if not d.get("roster") is Dictionary or d.roster.size()>9:return false
	for row in d.roster.values():
		if not row is Dictionary or not row.get("role") in ["regular","veteran","rebel","deserter"]:return false
		if not row.get("owner") is int or row.owner<0 or row.owner>=9 or not row.get("generation") is int:return false
	for key in ["offences","shipments"]:
		if not d.get(key) is Dictionary:return false
		for i in d[key]:
			if not i is int or i<0 or i>(16 if key=="shipments" else 100):return false
			if not d[key][i] is float or not is_finite(d[key][i]) or d[key][i]<0:return false
	return true


func restore(d:Dictionary,reset:=true) -> void:
	if reset:
		for row in _routes.values():
			if row.has("car"):row.car.queue_free()
		_routes.clear()
	if reset or incoming!=d.get("incoming",-1):_visible_alert=false
	site=d.get("site",-1)
	incoming=d.get("incoming",-1)
	alarm_point=d.get("alarm",Vector2.ZERO)
	countdown=d.get("count",0.)
	occupation=d.get("until",0.)
	blackout=d.get("dark",0.)
	_last_turn=d.get("turn",-1)
	roster=d.get("roster",{})
	offences=d.get("offences",{})
	shipments=d.get("shipments",{})
	for zone in _routes.keys():
		if shipments.has(zone):continue
		if _routes[zone].has("car"):_routes[zone].car.queue_free()
		_routes.erase(zone)
