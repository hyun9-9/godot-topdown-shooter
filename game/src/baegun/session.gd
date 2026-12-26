extends RefCounted
## 백운시의 LAN 입장·퇴장과 방장 시뮬레이션. 접속 번호와 저장된 인물 번호를 분리한다.
const Survivor := preload("res://src/baegun/survivor.gd")
const Room := preload("res://src/net/lan_room.gd")
const Roster := preload("res://src/net/roster.gd")
const Stock := preload("res://src/baegun/stock.gd")
const Kit := Stock.Kit
const Held := preload("res://src/character/held.gd")
const Drive := preload("res://src/baegun/drive.gd")
const Interior := preload("res://src/baegun/visitor_room.gd")
const Fists := preload("res://src/combat/unarmed.gd")
const RETURN := "user://baegun-before-lan.dat"
var room:=Room.new()
var relay:=preload("res://src/baegun/relay.gd").new()
var owner:=1
var s
var records:={}
var waiting:=false
var visiting:=false
var guests:={}
var pending:={}
var hands:={}
var vehicles:={}
var _shot:=0.
var _wheel:=0.
var _message:=""
var _saved_on_close:=false


func setup(survival) -> void:
	s=survival
	# 동부 세계의 접속 신호와 섞이지 않도록 백운시의 RPC 경로를 분리한다.
	var tree:SceneTree=s.get_tree()
	var branch:NodePath=s.scene.get_path()
	tree.set_multiplayer(SceneMultiplayer.new(),branch)
	room.name="BaegunLAN"
	room.protocol_id=10335 # 점프 요청과 명중 연출을 공유하는 버전
	room.faction_count=3
	room.setup(s.hero)
	s.walk.add_child(room)
	room.actions.append_array(["inspect","fire","stomp","drive","brake","sync","torch"])
	room.sync_jump=true
	s.hero.jumped.connect(room.queue_jump)
	for i in Survivor.SEX.size()*Survivor.BUILD.size():room.actions.append("style_"+str(i))
	for i in 9:room.actions.append("wheel"+str(i))
	for item in preload("res://src/baegun/household.gd").ITEMS:
		for prefix in ["use_","use_drop_"]:
			if not room.actions.has(prefix+item):room.actions.append(prefix+item)
	for item in Stock.FOOD:
		for prefix in ["shelf_","shelf_put_"]:
			if not room.actions.has(prefix+item):room.actions.append(prefix+item)
	room.admission=admit
	room.avatar_added.connect(added)
	room.avatar_removed.connect(removed)
	room.action_requested.connect(request)
	room.notice.connect(notice)
	room.closing.connect(closing)
	room.session_ended.connect(ended)
	room.world_received.connect(relay.receive)
	s.walk.shifted.connect(shifted)
	shifted(Vector3.ZERO)
	relay.setup(s)
	s.scene.tree_exited.connect(func():tree.set_multiplayer(null,branch),CONNECT_ONE_SHOT)


func shifted(offset:Vector3) -> void:
	var base:Vector2=s.walk.origin-s.scene.ORIGIN
	room.wire_origin=Vector3(base.x,0,base.y)
	if is_instance_valid(s.field.guns) and not offset.is_zero_approx():
		s.field.shift_city(offset)
		if s.citylife.s:s.citylife.raid.shift_origin(offset)
		for item in s.field.guns.live:item.ball.position-=offset
	if client():
		for actor in room.avatars.values():
			if actor!=s.hero:
				actor.position-=offset
				actor.reset_physics_interpolation()


func client() -> bool:
	return room.online() and not room.hosting()


func busy() -> bool:
	return room.online() or waiting or visiting


func notice(message:String) -> void:
	_message=message
	s.note(message)


func menu() -> void:
	var line:="같은 네트워크   ·   IPv4   ·   최대 4명"
	if waiting:line="방장에게 입장 요청 중"
	if room.online():
		var rows:=PackedStringArray()
		for id in room.factions:
			rows.append(("방장 " if id==1 else "")+s.panel.FACTIONS[room.factions[id]])
		line="%d / 4    %s\nPvP %s    가족 공격 %s"%[room.avatars.size(),"  ·  ".join(rows),"허용" if room.pvp else "금지","허용" if room.family_damage else "금지"]
	if not _message.is_empty():line+="\n"+_message
	s.panel.open_lan(line,room.online() or waiting,room.local_addresses())


func _return_path() -> String:
	return RETURN if s.save_path==s.SAVE else s.save_path+".before-lan"


func connect_room(op:String) -> void:
	var panel=s.panel
	panel.close()
	if op=="leave":
		leave_room()
		return
	if busy() or s.storage.life.dead or s.hero.driving or s.field.threat>0 or not s.field.guns.live.is_empty():
		s.note("안전한 도보 상태에서 연결")
		return
	if op=="join":
		if not s.save_game(_return_path()):return
		room.ticket=Roster.device("baegun_"+panel.address,panel.port) if panel.keep_survivor else ""
		if panel.keep_survivor and room.ticket.is_empty():
			notice("참가 인물을 보관할 수 없다.")
			return
		var error:=room.join(panel.address,panel.port,panel.faction)
		waiting=error==OK
		notice("접속 중" if waiting else "사설 IPv4와 포트 확인")
	elif op=="host":
		var actor:Dictionary=s.community.campaign.players[0]
		var origin:int=panel.faction if actor.org<0 else actor.origin
		var error:=room.host(panel.port,origin,panel.pvp,panel.family_damage)
		notice("백운시 방 개설" if error==OK else "방을 열 수 없다. 포트 확인")


func mark_fight(who) -> void:
	if not room.hosting():return
	var peer=room.avatars.find_key(who)
	if peer!=null:room.mark_peer_combat(peer,5.)


func record_hit(id:int,attacker,actor) -> void:
	var index=room.avatars.find_key(attacker)
	var slot:int=guests[index].owner if guests.has(index) else 1
	s.community.kin.record_hit(id,actor.trauma,s.community.kin.current(slot)==id)
	changed()


func admit(id:int,token:String,origin:int) -> Dictionary:
	var taken:={1:true}
	for record in records.values():taken[record.owner]=true
	for state in guests.values():
		if not token.is_empty() and state.key==token:return {"deny":true}
		taken[state.owner]=true
	var slot:=2
	while taken.has(slot):slot+=1
	var old:Dictionary=records.get(token,{})
	if not old.is_empty():
		slot=old.owner
		origin=old.origin
	if slot>Roster.LIMIT+1:return {"deny":true}
	pending[id]={"owner":slot,"key":token}
	var decision:={"origin":origin}
	if not old.is_empty():
		decision.at=old.at-room.wire_origin
		decision.yaw=old.yaw
	return decision


func added(id:int,actor,origin:int) -> void:
	if actor==s.hero:
		s.get_tree().auto_accept_quit=false
		if room.hosting():
			s.community.campaign.register(1,origin)
			return
		waiting=false
		visiting=true
		s.scene.drive.mirror=true
		var at:Vector3=actor.position+room.wire_origin
		s.field.reset_posts()
		s.combat.reset()
		s.field.clear_shots()
		s.field.guns.clear()
		s.field.threat=0
		s.field.archive={}
		s.field.trigger=false
		s.leave()
		s.storage=Stock.new()
		s.community.kin.records={}
		s.family.setup(s,s.community)
		s.book.opened={}
		s.citylife.restore({})
		s.walk.jump(s.scene.ORIGIN+Vector2(at.x,at.z),true)
		actor.position.y=at.y
		s.walk._dry=actor.position
		s.walk.camera.snap()
		s.scan()
		s._sync()
		s.scene.select(-1)
		s.scene._walk()
		relay.reset()
		room.action("style_"+str(Survivor.style(s.profile)))
		notice("방에 참가했다.")
		return
	var hand:=Held.new()
	actor.get_node("Model").add_child(hand)
	hands[id]=hand
	var car:=Drive.new()
	car.driver=actor
	car.mirror=client()
	car.impacted.connect(relay.crash)
	car.name="Van%d"%id
	s.walk.add_child(car)
	vehicles[id]=car
	if client():return
	var member:Dictionary=pending[id]
	pending.erase(id)
	var colors:=[1,2,3]
	for other in guests.values():colors.erase(other.shirt)
	member.shirt=colors[0]
	member.style=Survivor.style(Survivor.DEFAULT)
	var stock:=Stock.new()
	stock.drops=s.storage.drops
	stock.shelves=s.storage.shelves
	member.merge({"actor":actor,"stock":stock,"interior":Interior.new(),"fists":Fists.new(),"inspected":"","origin":origin,"cd":0.})
	guests[id]=member
	var saved:Dictionary=records.get(member.key,{})
	car.restore(saved.get("car",{}))
	actor.health.recovery_rate=0
	actor.floor_snap_length=.36
	actor.floor_max_angle=deg_to_rad(53.)
	actor.floor_constant_speed=true
	if not saved.is_empty():
		stock.district.life=saved.life.duplicate(true)
		stock.gear.restore(saved.kit)
		# 사망한 채 퇴장한 사람도 출발지와 출신을 고른 뒤 합류한다.
		# died에 유품 생성을 연결하기 전이므로 사망 처리가 반복되지 않는다.
		if saved.life.dead:actor.health.apply(actor.health.maximum,Vector3.ZERO,false)
		else:actor.health.current=saved.hp
		actor.limp=saved.limp
		actor.limp_side=saved.limp_side
		actor.load_stamina(saved)
	else:
		s.community.arrive(member.owner,origin)
	sync_actor(id)
	s.walk.visitors[id]=actor
	s.walk.sync_visitors()
	# 재접속 첫 물리 틱부터 지하실을 등록해야 지면 이탈 보정이 저장 높이를 덮지 않는다.
	if not saved.is_empty():
		var shared:=[s.current]
		for other in guests.values():
			if other.actor!=actor and is_instance_valid(other.interior.inside):shared.append(other.interior.inside)
		member.interior.update(s,actor,shared)
	actor.health.hurt.connect(_hurt.bind(id))
	actor.health.died.connect(_died.bind(id))
	actor.footstep.connect(_noise.bind(actor))
	actor.disturbance.connect(_noise.bind(actor))
	relay.first(id)
	changed()


# 동시에 들어온 인물의 기본 셔츠만 구별한다. 군복을 비롯한 장비의 원래 재질은 유지한다.
const SHIRTS:=[preload("res://src/character/civilian_style.gd").TINT.basic_shirt,"4272a3","b55444","638047"]


func shirt(actor,slot:int) -> void:
	var wardrobe=actor.get_node("Model").wardrobe
	if wardrobe.worn.get("top")=="basic_shirt":
		wardrobe.parts.top.material_override.set_shader_parameter("tint",Color(SHIRTS[slot]))


func sync_actor(id:int) -> void:
	var m:Dictionary=guests[id]
	var kit=m.stock.gear
	m.actor.held_weapon=kit.weapon
	m.actor.armor=kit.protection()
	m.actor.bleeding=m.stock.life.bleeding
	kit.apply_to(m.actor.get_node("Model").wardrobe)
	shirt(m.actor,m.shirt)
	hands[id].equip(kit.weapon)


func _noise(pos:Vector3,radius:float,actor) -> void:
	for guard in s.field.soldiers():
		if guard.target==actor:guard.hear_step(pos,radius)


func _hurt(amount:float,direction:Vector3,id:int) -> void:
	if amount<=0 or not guests.has(id):return
	var m:Dictionary=guests[id]
	m.actor.recoil(direction,amount)
	m.stock.life.bleeding=true
	m.actor.bleeding=true
	Stock.Medicine.Wounds.hit(m.stock.life,m.actor.wound_part(),amount)


func _died(_direction:Vector3,id:int) -> void:
	if not guests.has(id):return
	var m:Dictionary=guests[id]
	if m.stock.life.dead:return
	vehicles[id].stop()
	m.stock.die(absolute(m.actor))
	m.inspected=""
	m.fists.cancel()
	m.torch=false
	s.community.death(m.owner)
	s.citylife.death(id,m.owner)
	sync_actor(id)
	s._refresh_drops()
	changed()


func absolute(actor) -> Vector3:
	return actor.position+Vector3(s.walk.origin.x,0,s.walk.origin.y)


func remember() -> void:
	for id in guests:
		var m:Dictionary=guests[id]
		if m.key.is_empty():continue
		var a=m.actor
		records[m.key]={"car":vehicles[id].snapshot(),"owner":m.owner,"origin":m.origin,"life":m.stock.life.duplicate(true),"kit":m.stock.gear.snapshot(),
			"hp":a.health.current,"at":a.position+room.wire_origin,"yaw":a.rotation.y,"limp":a.limp,"limp_side":a.limp_side,
			"stamina":a.stamina,"exhausted":a.exhausted,"pain":a.pain,"recovery_wait":a.recovery_wait()}


static func valid(data:Variant) -> bool:
	if not data is Dictionary or data.size()>Roster.LIMIT:return false
	var used:={}
	var kit:=Kit.new()
	for key in data:
		if not key is String or key.length()!=64 or not key.is_valid_hex_number(false):return false
		var v:Variant=data[key]
		if not v is Dictionary or not v.get("owner") is int or v.owner<2 or v.owner>Roster.LIMIT+1 or used.has(v.owner):return false
		used[v.owner]=true
		if not Drive.valid(v.get("car",{})):return false
		if not v.get("origin") in [0,1,2] or not v.get("at") is Vector3 or not v.at.is_finite():return false
		if not Rect2(0,0,20000,20000).has_point(Vector2(v.at.x,v.at.z)) or absf(v.at.y)>1000:return false
		if not v.get("kit") is Dictionary or not kit.restore(v.kit) or not v.get("life") is Dictionary:return false
		if not Stock.valid_life(v.life) or not v.get("exhausted") is bool:return false
		for k in ["hp","yaw","limp","limp_side","stamina","pain","recovery_wait"]:
			if not v.get(k) is float or not is_finite(v[k]):return false
		if v.hp<0 or v.hp>100 or v.life.dead!=(v.hp==0):return false
	return true


## 인물 보관을 해제한 손님은 수동 저장 시점에 접속하고 있어도 다음 세계의 계승자가 될 수 없다.
func release_visitors() -> void:
	var registered:={1:true}
	for record in records.values():registered[record.owner]=true
	for slot in range(2, Roster.LIMIT+2):
		if not registered.has(slot):s.community.death(slot)


func removed(id:int) -> void:
	s.citylife.partners.remove(id)
	if guests.has(id):
		remember()
		var m:Dictionary=guests[id]
		if m.key.is_empty() and not m.stock.life.dead:
			s.community.death(m.owner)
			s.citylife.death(id,m.owner)
		m.interior.clear()
		s.walk.visitors.erase(id)
		guests.erase(id)
		if not room._ending:s.walk.sync_visitors()
	if vehicles.has(id):
		vehicles[id].queue_free()
		vehicles.erase(id)
	hands.erase(id)
	relay.forget(id)


func leave_room() -> bool:
	if room.online() and (room.in_combat(room.multiplayer.get_unique_id()) or (s.field.threat>0 and s.hero.health.is_alive())):
		s.note("전투 중에는 나갈 수 없다.")
		return false
	if room.hosting():
		_saved_on_close=s.save_game(s.save_path,true)
		if not _saved_on_close:
			s.note("저장 실패 · 방 유지")
			return false
	return room.leave()


func closing() -> void:
	if not _saved_on_close and is_instance_valid(s.hero) and s.is_inside_tree():
		s.save_game(s.save_path,true)
	_saved_on_close=false


func ended() -> void:
	s.get_tree().auto_accept_quit=not s.scene.campaign_mode or s.scene.get_parent().quick_session
	waiting=false
	s.panel.close()
	if visiting:
		visiting=false
		owner=1
		s.field.threat=0.
		s.field.trigger=false
		s.scene.drive.mirror=false
		shirt(s.hero,0)
		relay.reset()
		if not s.load_game(_return_path(),true):notice("개인 기록 복원 실패 · L로 수동 저장 복원")
		else:s.note("개인 세계로 돌아왔다.")
	else:
		s.walk.sync_visitors()
		s.field.reset_posts()
		s.note(_message)


func request(id:int,op:String) -> void:
	if not guests.has(id):return
	var m:Dictionary=guests[id]
	var actor=m.actor
	if op=="sync" or op.begins_with("style_"):
		if not m.has("synced"):
			if op.begins_with("style_"):
				var style:=op.trim_prefix("style_").to_int()
				if style<0 or style>=Survivor.SEX.size()*Survivor.BUILD.size():return
				m.style=style
				Survivor.skin(actor,Survivor.appearance(style))
				sync_actor(id)
				relay.dirty=true
			m.synced=true
			relay.first(id)
		return
	if op.begins_with("respawn"):
		if not m.stock.life.dead:return
		var start:=0
		if op.begins_with("respawn_at_"):start=clampi(op.get_slice("_",2).to_int(),0,15)
		if op!="respawn" and op.right(1)!="3":m.origin=clampi(op.right(1).to_int(),0,2)
		room.factions[id]=m.origin
		m.stock.district.rebirth()
		s.community.arrive(m.owner,m.origin,start)
		actor.revive()
		var p:Vector2=s.scene.access(start)+s.scene.ORIGIN
		actor.position=Vector3(p.x-s.walk.origin.x,s.walk.relief.altitude(p)+.04,p.y-s.walk.origin.y)
		actor.reset_physics_interpolation()
		s.walk.sync_visitors()
		sync_actor(id)
		changed()
		room.send_world({"warp":actor.position+room.wire_origin},true,id)
		relay.publish(id,"새 인물로 시작했다.",true)
		return
	if not actor.health.is_alive():return
	if s.citylife.restricted(actor) and not op.begins_with("city3_"):return
	if op=="torch":
		if m.get("lamp_delay",0.)<=0.:
			m.torch=not m.get("torch",false)
			m.lamp_delay=.16
		return
	if op=="drive":
		if not m.interior.inside and not room.in_combat(id):vehicles[id].requested=true
		return
	if actor.driving:
		if op.begins_with("wheel") or op=="brake":vehicles[id].controls(op)
		return
	if op=="jump":
		actor.request_jump(true)
		return
	if op in ["fire","melee","stomp"]:
		if m.cd>0:return
		m.cd=.07
		var weapon:String=m.stock.gear.weapon
		if op!="stomp" and weapon in Kit.GUNS:
			if s.field.guns.shoot(actor,m.stock.gear,hands[id]):mark_fight(actor)
		else:
			s.field.melee(m.fists,actor,"stomp" if op=="stomp" else weapon)
		return
	var msg:=operate(m,id,op)
	sync_actor(id)
	relay.publish(id,msg,true)


func operate(m:Dictionary,id:int,op:String) -> String:
	var actor=m.actor
	var stock=m.stock
	if op.begins_with("city"):
		if m.get("delay",0.)>0.:return "잠시 후 다시 시도"
		m.delay=.22
		return s.citylife.perform(id,op)
	if op.begins_with("region_"):
		var p:Vector2=s.city_at(actor)-s.scene.ORIGIN
		changed()
		return s.citylife.front.order(m.owner,p,op.trim_prefix("region_"),stock.life)
	if op=="family":
		changed()
		return s.board.help_family(m.owner,actor,stock.life)
	if op=="reload":return s.field.guns.reload(actor,stock.gear)
	if op=="throw":
		if s.field.guns.toss(actor,stock.gear):mark_fight(actor)
		return ""
	if op=="rest":
		var inside=m.interior.inside
		if inside and not inside.is_roof() and not room.in_combat(id) and not stock.life.bleeding:
			var pt:Vector3=inside.to_local(actor.position)
			if inside.inside(Vector2(pt.x,pt.z)):return s.rest(actor,stock.life)
		return "안전한 실내에서 휴식"
	if op.begins_with("use_"):
		if s.field.guns.reloads.has(actor):return "장전 중"
		var result:String=stock.use(actor,op.trim_prefix("use_"),absolute(actor))
		if op.begins_with("use_drop_"):s._refresh_drops()
		return result
	if op in ["interact","inspect"] or op.begins_with("shelf_"):
		var area=m.interior
		var item:Dictionary=s.find_item(actor,area.inside,area.door)
		if op.begins_with("shelf_"):
			if item.is_empty() or item.id!=m.inspected:return "보관함이 멀다."
			var putting:=op.begins_with("shelf_put_")
			var key:=op.trim_prefix("shelf_put_" if putting else "shelf_")
			var result:String=stock.transfer(item.id,item.kind,key,putting)
			s._refresh_drops()
			if s.panel.active() and s.panel._view=="shelf" and s._open.get("id")==item.id:s._show_shelf()
			return result
		m.inspected=""
		if item.is_empty():
			if op=="interact" and s.Ladder.attach(actor,area.inside):return ""
			if area.door.is_empty():return "문이나 수납장에 더 가까이"
			return s.operate_door(actor,area.door)
		actor.disturbance.emit(actor.position,4.)
		if op=="inspect":
			m.inspected=item.id
			var inv:Dictionary=stock.inventory(item.id,item.kind,item.get("role",""))
			room.send_world({"inspect":item.id,"kind":item.kind,"inv":inv},true,id)
			return ""
		var answer:String=stock.transfer(item.id,item.kind,"all",false,item.get("role",""))
		s._refresh_drops()
		return answer
	return ""


func attack() -> void:
	if s.storage.life.dead or s.hero.driving or _shot>0:return
	room.action("fire")
	_shot=.135 if s.storage.gear.weapon=="rifle" else .255


func key(code:Key) -> bool:
	if code==KEY_F11:
		menu()
		return true
	if waiting:return true
	if not room.online():return false
	if code==KEY_L or (code==KEY_K and client()):
		s.note("방장이 저장하며 불러오기는 방을 닫은 뒤 가능")
		return true
	if code in [KEY_O,KEY_ESCAPE] and not s.scene.chart.visible and not s.scene.city.visible:
		s.note("F11에서 연결 끊기")
		return true
	if not client():return false
	if s.storage.life.dead:
		if code in [KEY_ENTER,KEY_1,KEY_2,KEY_3]:
			room.action("respawn_at_%d_%d"%[s.citylife.start,3 if code==KEY_ENTER else code-KEY_1])
			s.citylife.start=0
		return true
	if s.scene.chart.visible or s.scene.city.visible:return false
	var ops:={KEY_T:"torch",KEY_E:"interact",KEY_F:"inspect",KEY_B:"use_bandage",KEY_N:"rest",KEY_H:"throw",KEY_R:"reload",KEY_X:"stomp",KEY_V:"drive",KEY_G:"family"}
	if not ops.has(code):return false
	room.action(ops[code])
	return true


func advance(delta:float) -> void:
	if room.hosting():
		var shared:=[s.current]
		for id in guests:
			var m:Dictionary=guests[id]
			var actor=m.actor
			m.cd=maxf(0,m.cd-delta)
			m.delay=maxf(0,m.get("delay",0.)-delta)
			m.lamp_delay=maxf(0,m.get("lamp_delay",0.)-delta)
			m.interior.update(s,actor,shared)
			m.stock.tick(actor,delta,not actor.driving and (not is_instance_valid(m.interior.inside) or m.interior.inside.is_roof()))
			s.field.swing(m.fists,actor,delta)
	if client():
		_shot=maxf(0,_shot-delta)
		if s.field.trigger and s.storage.gear.weapon=="rifle" and not s.panel.active() and not s.scene.city.visible and not s.scene.chart.visible:
			attack()
		if s.hero.driving:
			_wheel-=delta
			if _wheel<=0:
				_wheel=.10
				var gas:=roundi(Input.get_axis("move_back","move_forward"))
				var steer:=roundi(Input.get_axis("move_right","move_left"))
				var stop:bool=Input.is_action_pressed("run") or s.walk.get_node("LocalPlayer").ui_blocked
				room.action("brake" if stop else "wheel"+str(3*(gas+1)+steer+1))
	if room.online():relay.tick(delta)


func changed() -> void:
	relay.dirty=true


func effect(op:String,pos:Vector3,value) -> void:
	if room.hosting():relay.effect(op,pos,value)


func door_changed(key:String,opened:bool,at:Vector3) -> void:
	if room.hosting():room.send_world({"door":key,"opened":opened,"point":at+room.wire_origin},true)
