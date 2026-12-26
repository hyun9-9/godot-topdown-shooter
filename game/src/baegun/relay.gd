extends RefCounted
## 영구 변경과 개인 소지품은 순서가 보장되는 채널, 경비병 동작은 별도 채널로 보낸다.
const Survivor := preload("res://src/baegun/survivor.gd")
const Pose := preload("res://src/net/indoor_replica.gd")
const Kit := preload("res://src/neighborhood/inventory.gd")
var s
var room
var link:
	get:return s.link
var dirty:=true
var tags:={}
var _motion:=0.
var _period:=0.
var _social:=0.
var _last:={}
var _outfits:={}
var _rows:={}
var _traces:={}
var _render:=Pose.new()
var _ready:=false


func setup(survival) -> void:
	s=survival
	room=link.room
	s.scene.drive.impacted.connect(crash)
	s.field.bullets.fired.connect(func(pos,way,who):
		if room.hosting():effect("shot",pos,[way,room.avatars.find_key(who)]))
	s.field.bullets.struck.connect(func(pos,n,material,actor):effect("impact",pos,[n,material,room.avatars.find_key(actor),String(s.impact_kind(material,actor,pos,n))]))
	s.field.bullets.swept.connect(_trace)
	s.field.bullets.cleared.connect(func():_traces.clear())
	s.field.guns.thrown.connect(func(pos,v,who):effect("throw",pos,[v,room.avatars.find_key(who)]))
	s.field.guns.detonated.connect(func(pos):effect("blast",pos,0))


func reset() -> void:
	_traces.clear()
	tags.clear()
	_ready=false
	_last.clear()
	_rows.clear()
	_outfits.clear()
	dirty=true


func forget(id:int) -> void:
	_last.erase(id)
	_outfits.erase(id)


func first(id:int) -> void:
	room.send_world({"welcome":link.guests[id].owner,"pvp":room.pvp,"family":room.family_damage},true,id)
	var keys:Array=s.book.opened.keys()
	for i in range(0,keys.size(),320):
		room.send_world({"doors":keys.slice(i,i+320)},true,id)
	var batch:={}
	for key in s.book.alterations:
		batch[key]=s.book.alterations[key]
		if batch.size()>=36 or var_to_bytes(batch).size()>=32000:
			room.send_world({"works":batch},true,id)
			batch={}
	if not batch.is_empty():room.send_world({"works":batch},true,id)
	room.send_world({"doors_ready":true},true,id)
	publish(id,"",true)
	society(id)


func society(id:int) -> void:
	var actor=room.avatars[id]
	var slot:int=link.guests[id].owner
	# 가족의 관계와 개인 자원은 해당 인물에게만 전달한다.
	var people:={}
	for key in s.community.kin.records:
		var rec:Dictionary=s.community.kin.records[key]
		if rec.owner==slot and rec.active:
			people[key]=rec
			continue
		var pos:Vector2=s.family.position_in_city(key)
		if not rec.alive or pos.distance_to(s.city_at(actor)-s.scene.ORIGIN)>125:continue
		var visible:Dictionary=rec.duplicate()
		visible.merge({"owner":100,"active":false,"trust":0,"food":0,"note":""},true)
		people[key]=visible
	# 큰 캠페인과 주변 인물 묶음을 분리해 방장 기록이 길어져도 패킷 상한을 지킨다.
	var state:Dictionary=s.community.campaign.snapshot()
	room.send_world({"campaign":state,"time":s.community.clock,"factions":room.factions},true,id)
	var city=s.citylife
	room.send_world({"war":city.front.snapshot(),"stops":city.stops.used},true,id)
	room.send_world({"residents":city.residents.snapshot()},true,id)
	room.send_world({"food":city.food.public_state(slot)},true,id)
	var ids:Array=people.keys()
	room.send_world({"kin_begin":true},true,id)
	for i in range(0,ids.size(),70):
		var chunk:={}
		for k in ids.slice(i,i+70):chunk[k]=people[k]
		room.send_world({"kin":chunk},true,id)
	room.send_world({"kin_end":true},true,id)


func publish(id:int,message:="",force:=false) -> void:
	if not link.guests.has(id) or not room._guests.has(id):return
	var m:Dictionary=link.guests[id]
	var stock=m.stock
	var bundle:={"poses":s.family.poses(m.actor),"life":stock.life,"kit":stock.gear.snapshot(),"look":{},"vehicles":{},"shelf":{},"drops":{}}
	bundle.partners=s.citylife.partners.snapshot()
	bundle.cars={}
	bundle.reloading=[]
	bundle.lamps={}
	bundle.drive_notice=link.vehicles[id].notice
	for peer in room.avatars:
		var other=s.storage if peer==1 else link.guests[peer].stock
		bundle.look[peer]=[other.gear.weapon,other.gear.worn,0 if peer==1 else link.guests[peer].shirt,
				Survivor.style(s.profile) if peer==1 else link.guests[peer].style]
		if s.field.guns.reloads.has(room.avatars[peer]):bundle.reloading.append(peer)
		var car=s.scene.drive if peer==1 else link.vehicles[peer]
		bundle.cars[peer]=car.snapshot()
		bundle.lamps[peer]=s.citylife.flashlight if peer==1 else link.guests[peer].get("torch",false)
		if room.avatars[peer].driving:bundle.vehicles[peer]=[car.speed,car._yaw]
	# 참가자가 머무는 층의 표식만 전송한다. 다른 보관함의 내용물은 공개하지 않는다.
	bundle.tags={}
	if is_instance_valid(m.interior.inside) and m.interior.inside.fittings:
		for item in m.interior.inside.fittings.holders:
			if stock.shelves.has(item.id):bundle.tags[item.id]=stock.tag(item.id)
	if m.inspected!="" and stock.shelves.has(m.inspected):
		bundle.shelf[m.inspected]=stock.shelves[m.inspected]
	for key in nearby_drops(stock,link.absolute(m.actor)):
		bundle.drops[key]=stock.drops[key]
		bundle.shelf[key]=stock.shelves[key]
	if force:bundle.reply=message
	if room.send_world(bundle,true,id)!=OK:
		push_error("백운시 참가자 물자 동기화 실패")


## 오래된 꾸러미가 전송 한도를 차지해 발밑 물건이 사라지지 않게 한다.
static func nearby_drops(stock,at:Vector3) -> Array:
	var distance:={}
	for key in stock.drops:
		var gap:float=stock.drops[key].point.distance_squared_to(at)
		if gap>58.*58.:continue
		var inventory:Dictionary=stock.shelves[key]
		if inventory.bag.is_empty() and inventory.supplies.is_empty():continue
		distance[key]=gap
	var keys:=distance.keys()
	if keys.size()>36:
		keys.sort_custom(func(a,b):return distance[a]<distance[b] if distance[a]!=distance[b] else a<b)
		keys.resize(36)
	return keys


func tick(delta:float) -> void:
	if room.online():
		for actor in room.avatars.values():
			if actor==s.hero:continue
			var above:=Vector3.UP*(1.1 if actor.health.is_alive() else .22)
			actor.visible=s.hero.position.distance_squared_to(actor.position)<10000. and s._visible(s.hero,actor.position+above)
	if link.client():
		s.field.guns.advance(delta,true)
		apply_guards(delta)
		return
	if not room.hosting() or link.guests.is_empty():return
	_period-=delta
	_social-=delta
	_motion-=delta
	if _motion<=0:
		_motion=.09
		for unit in s.field.units():
			if unit.number<0:continue
			var men:=[]
			for i in unit.guards.size():
				var row:=Pose._soldier_row(i,unit.guards[i])
				row[Pose.X]+=room.wire_origin.x
				row[Pose.Z]+=room.wire_origin.z
				row[Pose.AIM_X]+=room.wire_origin.x
				row[Pose.AIM_Z]+=room.wire_origin.z
				men.append(row)
			for id in room._guests:
				if room.avatars[id].position.distance_to(unit.camp.position)<155:
					room.send_world({"guards":men,"base":unit.number},false,id)
	if _period<=0:
		_period=.2
		for id in room._guests:publish(id)
	if dirty or _social<=0:
		for id in room._guests:society(id)
		dirty=false
		_social=1.


# 한 발의 이동 구간을 합쳐 한 번만 전송한다. 피해는 이미 방장이 판정했다.
func _trace(id:int,a:Vector3,b:Vector3,shooter:int,victim:Node3D,last:bool) -> void:
	if not room.hosting():return
	if not _traces.has(id):_traces[id]=a
	if not last:return
	var start:Vector3=_traces[id]
	_traces.erase(id)
	var actor=instance_from_id(shooter) if shooter else null
	effect("trace",start,[id,b-start,room.avatars.find_key(actor),room.avatars.find_key(victim)])


func crash(at:Vector3,normal:Vector3,force:float,first,second) -> void:
	if room.hosting():
		effect("crash",at,[normal,force,room.avatars.find_key(first),room.avatars.find_key(second) if second else 0])


func effect(op:String,pos:Vector3,value) -> void:
	if not room.hosting():return
	for id in room._guests:
		if room.avatars[id].position.distance_to(pos)<90:
			room.send_world({"fx":op,"at":pos+room.wire_origin,"value":value},false,id)


## 명중 확인은 공격자에게만 전송한다. 좌표로 인접한 다른 인물을 고르지 않는다.
func confirm(actor, victim, way: Vector3, strength: float, melee: bool) -> void:
	var peer=room.avatars.find_key(actor)
	if not peer or not room._guests.has(peer):return
	var key: Array
	if victim.has_meta("identity"):
		key=["guard",victim.get_meta("identity")]
	elif victim.has_method("take_hit"):
		key=["player",room.avatars.find_key(victim)]
	elif s.family.identity(victim):
		key=["kin",s.family.identity(victim)]
	else:
		key=["resident",s.citylife.residents._identity(victim),victim.generation]
	room.send_world({"confirm":key,"way":way,"strength":strength,"melee":melee},true,peer)


func _confirmed(key: Array) -> Node3D:
	match key[0]:
		"guard":
			for guard in s.field.soldiers():
				if guard.get_meta("identity","")==key[1]:return guard
		"player":return room.avatars.get(key[1])
		"kin":return s.family._bodies.get(key[1])
		"resident":
			var body=s.citylife.residents._bodies.get(key[1])
			if body and body.generation==key[2]:return body
	return null


func apply_guards(delta:float) -> void:
	for unit in s.field.units():
		if unit.number>=0 and _rows.has(unit.number):_pose_unit(unit,delta)


func _pose_unit(unit,delta:float) -> void:
	var base:int=unit.number
	var men:Array=_rows[base]
	for i in mini(men.size(),unit.guards.size()):
		var guard=unit.guards[i]
		var row:PackedFloat32Array=men[i].duplicate()
		row[Pose.X]-=room.wire_origin.x
		row[Pose.Z]-=room.wire_origin.z
		row[Pose.AIM_X]-=room.wire_origin.x
		row[Pose.AIM_Z]-=room.wire_origin.z
		var at:=Vector3(row[Pose.X],row[Pose.Y],row[Pose.Z])
		if guard.position.distance_to(at)<1.5:
			var shown:Vector3=guard.position.lerp(at,1.-exp(-delta*27.))
			row[Pose.X]=shown.x
			row[Pose.Z]=shown.z
		Pose._wound(guard.trauma,row)
		guard._downed=guard.trauma.down()
		_render._move_guard(guard,row)


func _effect(d:Dictionary) -> void:
	var at:Vector3=d.at-room.wire_origin
	var value=d.value
	match d.fx:
		"crash":
			var me:int=room.multiplayer.get_unique_id()
			s.scene.drive.crash_fx(at,value[0],value[1],me==value[2],me==value[3])
		"shot":
			s.field._shot_fx.fire(at,value[0],true)
			s.effects.muzzle(at,value[0])
			s.brass.eject(at,value[0])
			if link.hands.has(value[1]):link.hands[value[1]].kick()
			if value[1]==room.multiplayer.get_unique_id():
				s.walk.camera.jolt(-value[0],.19)
				s.field.held.kick()
		"trace":
			var hit=room.avatars.get(value[3])
			var shooter=room.avatars.get(value[2])
			s.field._shot_fx.streak(at,at+value[1])
			s.field._follow_bullet(value[0],at,at+value[1],shooter.get_instance_id() if shooter else 0,hit,true)
		"throw":s.field.guns.projectile(at,value[0],room.avatars.get(value[1]))
		"impact":
			var actor=room.avatars.get(value[2])
			s.field._impact(at,value[0],value[1],actor)
			if value[1]!="flesh":s.impact_at(at,value[0],value[3])
			s.field.impact_marks.add_mark(at,value[0],value[1],actor)
		"swing":
			var actor=room.avatars.get(value[0])
			if not actor:return
			var model=actor.get_node("Model")
			if value[1]=="stomp":model.stomp()
			elif not value[2] and value[1] in ["pipe","knife"]:model.swing_melee()
			else:model.punch(value[2])
		"blast":s.field.guns.show_blast(at)
		"hit":s.field.sound.play(value,at)


func receive(d:Dictionary) -> void:
	if not link.client():return
	if d.has("warp"):
		room._sent.clear()
		s.combat.reset()
		s.leave()
		s.walk.jump(s.scene.ORIGIN+Vector2(d.warp.x,d.warp.z),true)
		s.hero.position.y=d.warp.y
		s.walk._dry=s.hero.position
		s.walk.camera.snap()
		s.scan()
	elif d.has("welcome"):
		link.owner=d.welcome
		room.pvp=d.pvp
		room.family_damage=d.family
	elif d.has("works"):
		s.book.alterations.merge(d.works,true)
	elif d.has("estate"):
		if d.opened:s.book.opened[d.estate]=true
		else:s.book.opened.erase(d.estate)
		s.citylife.estate.apply(d.estate,d.row)
		var point:Vector3=d.point-room.wire_origin
		if point.distance_to(s.hero.position)<45:s.field.sound.play(StringName(d.sound),point)
	elif d.has("war"):
		s.citylife.front.restore(d.war,false)
		if d.has("stops"):s.citylife.stops.used=d.stops
		if d.has("bomb"):
			var point:Vector3=s.citylife.front.local(d.bomb)
			if point.distance_to(s.hero.position)<180:s.citylife.raid.impact(point)
	elif d.has("residents"):s.citylife.residents.receive(d.residents)
	elif d.has("food"):s.citylife.food.receive(d.food)
	elif d.has("doors"):
		for key in d.doors:s.book.opened[key]=true
	elif d.has("doors_ready") or d.has("door"):
		if d.has("door"):
			if d.opened:s.book.opened[d.door]=true
			else:s.book.opened.erase(d.door)
			s.field.sound.play(&"door/open" if d.opened else &"door/close",d.point-room.wire_origin)
		for patch in s.walk.blocks.values():
			if not d.has("door") or patch.entries.any(func(b):return b.entry.id==d.door):
				patch.refresh_doors()
		s._door_and_room()
	elif d.has("campaign"):
		if s.community.campaign.restore(d.campaign):s.community.clock=d.time
		room.factions=d.factions
	elif d.has("kin_begin"):_last={}
	elif d.has("kin"):_last.merge(d.kin)
	elif d.has("kin_end"):
		s.community.kin.records=_last
		_ready=true
		s.board.markers()
		if s.panel.active() and s.panel._view=="neighbors":s.board.show_report(false)
	elif d.has("guards"):_rows[d.base]=d.guards
	elif d.has("confirm"):
		s.field.response.show_hit(s.hero,_confirmed(d.confirm),s.walk.camera,d.way,d.strength,d.melee)
	elif d.has("fx"):_effect(d)
	elif d.has("inspect"):
		s.storage.shelves[d.inspect]=d.inv
		s._open={"id":d.inspect,"kind":d.kind,"point":s.hero.position}
		s._storing=false
		s._show_shelf()
	elif d.has("life"):_profile(d)


func _profile(d:Dictionary) -> void:
	s.citylife.partners.receive(d.partners)
	s.scene.drive.notice=d.drive_notice
	s.family.receive_poses(d.poses)
	var stock=s.storage
	var changed:bool=stock.gear.snapshot()!=d.kit
	var bags: bool = stock.drops != d.drops
	# 일부만 회수하면 위치와 종류가 그대로여도 표시할 내용물이 바뀐다.
	if not bags:
		for key in d.drops:
			if stock.shelves.get(key) != d.shelf.get(key):
				bags = true
				break
	var seen:bool=s.panel.active() and s.panel._view=="shelf"
	var shelf:String=s._open.get("id","")
	var updated:bool=seen and stock.shelves.get(shelf)!=d.shelf.get(shelf)
	if changed and not stock.gear.restore(d.kit):return
	stock.district.life=d.life
	s.hero.thirst=d.life.thirst
	s.hero.fatigue=d.life.fatigue
	if changed:s._sync()
	stock.drops=d.drops
	stock.shelves=d.shelf
	tags=d.tags
	if bags:s._refresh_drops()
	if s.panel.active() and d.life.dead and s.panel._view!="lan":s.panel.close()
	for id in d.look:
		var actor=room.avatars.get(id)
		if not actor:continue
		var car=s.scene.drive if actor==s.hero else link.vehicles.get(id)
		if car:
			car.display_vehicle(d.vehicles.get(id,[]))
			car.sync_parked(d.cars.get(id,{}))
		if actor==s.hero:
			s.field.held.loading=id in d.reloading
			s.citylife.flashlight=d.lamps.get(id,false)
			link.shirt(actor,d.look[id][2])
			continue
		link.hands[id].loading=id in d.reloading
		actor.set_meta("torch",d.lamps.get(id,false))
		if _outfits.get(id)==d.look[id]:continue
		Survivor.skin(actor,Survivor.appearance(d.look[id][3]))
		var kit:=Kit.new()
		kit.worn=d.look[id][1]
		kit.apply_to(actor.get_node("Model").wardrobe)
		link.shirt(actor,d.look[id][2])
		actor.held_weapon=d.look[id][0]
		link.hands[id].equip(d.look[id][0])
		_outfits[id]=d.look[id]
	if d.has("reply") and not d.reply.is_empty():
		s.note(d.reply)
		s.board.result=d.reply
	if not s.panel.active():return
	if s.panel._view=="city" and d.has("reply"):
		s.citylife.result=d.reply
		s.citylife.show_report()
	if seen and (updated or d.has("reply")):
		if d.shelf.has(shelf):s._show_shelf()
		else:s.panel.close()
	elif s.panel._view=="bag" and (changed or d.has("reply")):s.panel.open_bag(stock.gear,stock.life,s.hero)
	elif s.panel._view=="neighbors" and d.has("reply"):s.board.show_report()
