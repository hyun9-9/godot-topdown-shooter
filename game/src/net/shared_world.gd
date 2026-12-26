extends RefCounted
## 방장의 동네를 공유한다. 손님은 서버에 좌표나 주운 물건을 지정할 수 없다.
const Region := preload("res://src/world/region.gd")
const Medicine := preload("res://src/neighborhood/medicine.gd")
const Character := preload("res://src/character/character.gd")
const Checkpoint := preload("res://src/patrol/checkpoint.gd")
const Inventory := preload("res://src/neighborhood/inventory.gd")
const Held := preload("res://src/character/held.gd")
const Brawl := preload("res://src/combat/brawl.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Cue := preload("res://src/audio/cue.gd")
var care:=preload("res://src/net/cooperation.gd").new()
var game
var field
var room
var guests := {}
var keys := {}
const Roster := preload("res://src/net/roster.gd")
var hands := {}
var contacts:={}
var report := ""
var region := ""
var flags := []
var choices:Dictionary={}
var map_data:Dictionary={}
var replica := preload("res://src/net/indoor_replica.gd").new()
var broadcast := 0.0
var was_guest := false
var elapsed := 0.0
var _last_order := []
var _last_seats:=[]
var _car_id:=0
var _seen_car:=-1
var restore_solo := false
var queued := {}
var waiting := false

func setup(main, kit_view) -> void:
	game = main
	room = game.room
	field = kit_view
	room.admission = admit
	room.closing.connect(save_host)
	room.session_ended.connect(ended)
	room.notice.connect(field.say)
	room.avatar_added.connect(added)
	room.avatar_removed.connect(removed)
	room.action_requested.connect(request)
	room.world_received.connect(receive)

func status() -> String:
	if not room.online():
		return "같은 네트워크의 IPv4로 접속  ·  최대 4명"
	var labels := PackedStringArray()
	for id in room.factions:
		labels.append(("방장 " if id == 1 else "") + ["시민","군인","정치"][room.factions[id]])
	var status_line:="%d / 4     " % room.avatars.size() + "  ·  ".join(labels)
	status_line+="\nPvP %s    가족 공격 %s"%["허용" if room.pvp else "금지","허용" if room.family_damage else "금지"]
	if room.hosting():
		var rows:Array=game.building.district.journal.rows
		status_line+="\n"+"\n".join(rows.slice(maxi(0,rows.size()-4)))
	return status_line

func client() -> bool:
	return room.online() and not room.hosting()

func connect_room(id: String) -> void:
	var panel = field.panel
	panel.close()
	if id == "leave":
		room.leave()
		return
	if waiting or room.online():
		return
	var house = game.building
	if house._on_stairs() or not field.hero.health.is_alive() or game.map.patrol.checkpoint.is_active():
		field.say("안전한 곳에서 다시 시도하자.")
		return
	if id == "join":
		var old: String = house.save_path
		house.save_path = "user://before_lan.save"
		house._save()
		restore_solo = house._message == "103동 기록 저장"
		house.save_path = old
		if not restore_solo:
			field.say("기존 동네를 보관하지 못했다.")
			return
		room.ticket = Roster.device(panel.address,panel.port) if panel.keep_survivor else ""
		if panel.keep_survivor and room.ticket.is_empty():
			field.say("인물 표식을 저장할 수 없다.")
			return
		var problem: int = room.join(panel.address, panel.port, panel.faction)
		waiting = problem == OK
		field.say("접속 중" if waiting else "접속 실패 · 주소를 확인하자.")
	else:
		var opened: int = room.host(panel.port,panel.faction,panel.pvp,panel.family_damage)
		field.say("방을 열었다  ·  UDP %d" % panel.port if opened == OK else "포트를 열 수 없다.")

func save_host() -> void:
	if not is_instance_valid(game.building) or not game.building.is_inside_tree():
		return
	var house = game.building
	house.district.journal.closed(house.district)
	field.fleet.park_all()
	if not house.resident.health.is_alive():
		# 다음 접속에서 세계와 남은 가족을 잃지 않도록 다음 인물로 저장한다.
		house.district.rebirth()
		house.resident.revive()
		house._reborn_clothes()
		house.show_floor(1, house.SPAWN)
	if house.inside and (house._on_stairs() or absf(house._local().y)>0.1):
		house.show_floor(house.level, house.SPAWN)
	house._save()
	if house._message != "103동 기록 저장":
		push_warning("방장 저장 실패")

func ended() -> void:
	choices={}
	map_data={}
	_last_order=[]
	_last_seats=[]
	_seen_car=-1
	care.pace=1.0
	field.hero.sleep_left=0
	field.hero.passenger=0
	field.hero.carried_by=0
	game.get_tree().auto_accept_quit = true
	waiting = false
	keys.clear()
	guests.clear()
	hands.clear()
	queued.clear()
	if game.is_inside_tree(): game.get_node("Controls").set_process_unhandled_key_input(not game.building.inside)
	if not was_guest:
		return
	was_guest = false
	replica.clear(game.building)
	_freeze(false)
	game.restart()
	if restore_solo:
		var house = game.building
		var old: String = house.save_path
		house.save_path = "user://before_lan.save"
		if house.read_slot():
			house._apply_slot()
		house.save_path = old
	restore_solo = false

func _freeze(value: bool) -> void:
	for group in [game.map.patrol,game.map.crew,game.map.bullets,game.building.sweep,field.watch]:
		group.process_mode = Node.PROCESS_MODE_DISABLED if value else Node.PROCESS_MODE_INHERIT
	# 순찰병의 겉모습은 계속 갱신할 수 있다.
	for npc in street():
		npc.set_physics_process(not value)

func admit(id: int, key: String, _origin: int) -> Dictionary:
	var roster = game.building.district.roster
	if key != "" and (keys.values().has(key) or (not roster.records.has(key) and roster.records.size() >= Roster.LIMIT)):
		return {"deny":true}
	keys[id] = key
	if not roster.records.has(key):
		return {}
	var saved: Dictionary = roster.records[key]
	return {"origin":saved.origin, "at":Region.safe_spawn(saved.at), "yaw":saved.yaw}


func owner_id(id: int) -> int:
	return 1 if id==1 else guests[id].owner


func remember(id: int) -> void:
	if not guests.has(id) or not room.avatars.has(id):
		return
	var entry: Dictionary = guests[id]
	var d = game.building.district
	var actor = room.avatars[id]
	if not actor.health.is_alive():
		if not entry.get("died",false):
			guest_died(id)
		return
	if keys.get(id,"") == "":
		d.deposit(entry.kit,entry.life)
	else:
		d.roster.write_entry(keys[id],entry,actor)


func guest_died(id: int) -> void:
	var d = game.building.district
	var entry: Dictionary = guests[id]
	if entry.get("died",false):
		return
	entry.died = true
	d.journal.log_event(d,entry.owner,"사망",true)
	game.map.patrol.checkpoint.forget(room.avatars[id])
	d.kinship.orphan(entry.owner)
	d.campaign.death(entry.owner)
	var actor=room.avatars[id]
	if actor.driving:field.fleet.park(actor,true)
	d.Remains.leave(d,actor.global_position,entry.kit,entry.life)
	d.roster.records.erase(keys.get(id,""))
	entry.kit.restore({})
	entry.life = fresh()


func added(id: int, actor, origin: int) -> void:
	if actor == field.hero:
		game.get_tree().auto_accept_quit = false
		waiting = false
		if client():
			was_guest = true
			var spawn: Transform3D = actor.global_transform
			game.restart()
			actor.global_transform = spawn
			actor.reset_physics_interpolation()
			_freeze(true)
			field.say("방에 들어왔다.")
		game.building.begin_journey()
		game.building.district.factions.origin = origin
		if room.hosting():game.building.district.journal.opened(game.building.district)
		game.get_node("Controls").set_process_unhandled_key_input(false)
		game._camera.snap()
		return
	var hand := Held.new()
	actor.get_node("Model").add_child(hand)
	hands[id] = hand
	if room.hosting():
		guests[id] = {"kit":Inventory.new(),"fight":Brawl.new(),
			"shove":preload("res://src/combat/shove.gd").new(),"team":game.map.patrol,"life":fresh(),"hurt":0.0,"lock":0.0}
		var d = game.building.district
		var key: String = keys.get(id,"")
		var saved: Dictionary = d.roster.records.get(key,{})
		var person := 2
		if not saved.is_empty():
			person = saved.owner
		else:
			var used := {}
			for record in d.roster.records.values():
				used[record.owner] = true
			for guest in guests.values():
				used[guest.get("owner",0)] = true
			while used.has(person):
				person += 1
		guests[id].owner = person
		d.journal.log_event(d,person,"재접속" if not saved.is_empty() else "참가")
		guests[id].origin = origin
		d.campaign.register(person,origin)
		d.kinship.arrive(person,0,d.roll.seed)
		d.roster.apply(key,guests[id],actor,hand)
		actor.held_weapon = guests[id].kit.weapon
		if key != "":
			d.roster.write_entry(key,guests[id],actor)
		guests[id].fight.contact.connect(contact.bind(id))
		actor.health.recovery_rate = 0
		actor.health.hurt.connect(func(_a,_b):
			if guests.has(id):
				guests[id].life.bleeding = true
				Medicine.Wounds.hit(guests[id].life,actor.wound_part(),_a))
		actor.disturbance.connect(game.map.patrol._on_footstep)
		actor.footstep.connect(game.map.patrol._on_footstep)
		# 첫 소지품과 같은 신뢰성 채널로 한 번 보낸 뒤 주기적인 위치 갱신을 따른다.
		room.send_world({"indoor":replica.packet(game.building), "initial":true,"pvp":room.pvp,"family_damage":room.family_damage}, true, id)
		publish(id)

func fresh() -> Dictionary:
	return {"food":0,"water":0,"bandage":0,"parts":0,"thirst":0.0,"hunger":0.0,"fatigue":0.0,"warmth":1.0,"bleeding":false}

func removed(id: int) -> void:
	care.clear(self,id)
	if is_instance_valid(game.map) and room.avatars.has(id):
		game.map.patrol.checkpoint.forget(room.avatars[id])
		if room.hosting(): field.fleet.park(room.avatars[id],true)
	if guests.has(id) and is_instance_valid(game.building):
		var d=game.building.district
		d.journal.log_event(d,guests[id].owner,"퇴장",true)
		remember(id)
		if keys.get(id,"")=="":
			game.building.district.campaign.death(guests[id].owner)
			game.building.district.kinship.orphan(guests[id].owner)
	keys.erase(id)
	guests.erase(id)
	hands.erase(id)
	queued.erase(id)
	if room.hosting() and is_instance_valid(game.map):
		for guard in game.map.patrol.guards:
			if guard.target == room.avatars.get(id):
				guard.target = field.hero

func request(id: int, op: String) -> void:
	if guests.has(id) and not queued.has(id):
		queued[id] = op

func use_supply(actor, item: String) -> String:
	var id: int = room.avatars.find_key(actor)
	var life: Dictionary = guests[id].life
	if life[item] < 1:
		return "물자 부족"
	if item == "bandage":
		if not life.bleeding:
			return "출혈 없음"
		life.bleeding = false
		Medicine.Wounds.treat(life,item)
	elif item == "water":
		life.thirst = maxf(0.0,life.thirst-0.5)
	else:
		life.hunger = maxf(0.0,life.hunger-0.5)
	life[item] -= 1
	return "사용했다."

func handle(id: int, op: String) -> String:
	var actor = room.avatars[id]
	var entry: Dictionary = guests[id]
	var fight: Brawl = entry.fight
	var kit: Inventory = entry.kit
	if not actor.health.is_alive():
		if op in ["respawn","respawn_0","respawn_1","respawn_2"]:
			guest_died(id)
			entry.died = false
			entry.fight.cancel()
			entry.hurt = 0.0
			actor.revive()
			actor.position = game.map.start.position
			entry.life = fresh()
			var world=game.building.district
			var zone:=0
			if op!="respawn":
				entry.origin=int(op.right(1))
				room.factions[id]=entry.origin
				var city:int=[0,4,2][entry.origin]
				var at:=Region.center(city)+Vector2(4,8)
				actor.position=Vector3(at.x,0,at.y)
				zone=city+7
			actor.reset_physics_interpolation()
			world.kinship.arrive(entry.owner,zone,world.roll.seed)
			world.campaign.register(entry.owner,entry.origin)
			world.journal.log_event(world,entry.owner,"새 인물 · "+world.campaign.ZONES[zone].name,true)
			kit.restore({})
			kit.apply_to(actor.get_node("Model").wardrobe)
			actor.armor = 0
			actor.held_weapon = "fist"
			hands[id].equip("fist")
		return ""
	if fight.punch.busy() or entry.shove.busy() or entry.lock > 0.0:
		return ""
	if actor.driving and op!="interact": return ""
	if op in care.ACTIONS.values():
		if actor.faint>0:return ""
		return care.act(self,id,op)
	if actor.incapacity() or actor.passenger:return ""
	if op == "stow":
		field.stow(actor, kit, hands[id])
		return ""
	if field.stopped(actor) and op not in ["melee", "throw", "shove"]:
		return ""
	var at: Vector3 = actor.position
	if op=="family":
		return game.building.district.kinship.contact(entry.owner,actor,entry.life)
	if op.begins_with("region_"):
		return game.building.district.act(entry.owner,op.trim_prefix("region_"),field.territory(at),entry.life)
	if op.begins_with("shelf_"):
		var shelf:Dictionary=field.container(actor)
		if not shelf.has("slot"): return ""
		return field.collect(actor,kit,entry.life,shelf,op.trim_prefix("shelf_"))
	if op == "interact":
		var source: Dictionary = field.nearby(actor)
		if source.size() > 0:
			return field.collect(actor,kit,entry.life,source)
		var house = game.building
		var word := replica.talk(house,actor,entry.life)
		if not word.is_empty(): return word
		if at.distance_to(house.FRONT)<2.18 and absf(at.z-house.FRONT.z)>0.54:
			house.entrance.set_open(not house.entrance.opened)
			return ""
		var market = game.first_stores
		var local: Vector3 = market.arcade.to_local(at)
		if market.arcade.near_door(local) >= 0:
			return market.arcade.toggle(local,market.arcade.near_door(local))
		var stall: int = market.nearby(at)
		if stall >= 0 and house.district.clock >= house.district.stocks[stall]:
			entry.life[market.STALLS[stall].item] += 2
			house.district.stocks[stall] = house.district.clock + market.RESTOCK
			return market.STALLS[stall].name
		for n in range(1,6):
			var pos: Vector3 = house.floors[n-1].to_local(at)
			var flat: Dictionary = house.district.rooms[n]
			if pos.distance_to(house.DOOR) < 1.65:
				flat.open = not flat.open
				house.floors[n-1].move_door(flat.open)
				break
			if pos.distance_to(house.CUPBOARD)<1.6 and flat.open and not flat.taken:
				flat.taken = true
				house.floors[n-1].collect()
				for item in ["food","water","bandage"]:
					entry.life[item] += 1
				return kit.loot("flat", house.district.roll.seed + n)
		return ""
	if op.begins_with("use_"):
		var response: String = field.use_item(actor,kit,op.trim_prefix("use_"))
		actor.held_weapon = kit.weapon
		hands[id].equip(kit.weapon)
		return response
	if op == "reload":
		return field.guns.reload(actor,kit)
	if op == "throw":
		if field.guns.toss(actor,kit):
			room.mark_peer_combat(id)
		return ""
	if op == "melee" and kit.weapon in kit.GUNS:
		if field.guns.shoot(actor,kit,hands[id]):
			room.mark_peer_combat(id)
		return ""
	var style := "stomp" if op == "shove" else kit.weapon
	var people: Array[Node3D] = fight.melee_targets(game.building,game.map,actor)
	if style == "stomp" and fight.punch._nearest(actor,people,true) == null:
		for team in [game.map.patrol] + field.watch.squads:
			if team.visible and entry.shove.request(actor,team):
				entry.team = team
				room.mark_peer_combat(id)
				break
		return ""
	if fight.punch.request(actor,people,style):
		room.mark_peer_combat(id)
		if style != "stomp":
			Cue.play(actor,&"melee/swing",at,-2.0 if style in ["pipe","knife"] else -6.0)
		swing(style,id)
	return ""

func mark_attack() -> void:
	if room.hosting():
		room.mark_combat()

func mark_hit(_kind: String, _at: Vector3) -> void:
	mark_attack()

func blast(at: Vector3) -> void:
	for body in care.participants(self).values():
		if body.position.distance_to(at)<14:
			body.sleep_left=0
			body.panic=1
			care.pace=1.0
	if room.hosting():
		room.send_world({"blast":at},true)

## 실제로 공격 동작이 시작된 경우만 불응이다. 빈 총의 격발과 입력 실패는 제외한다.
func _resist(who) -> void:
	if is_instance_valid(who) and field.stopped(who):
		game.map.patrol.checkpoint.refuse(who)

func swing(style: String, id: int) -> void:
	_resist(field.hero if id == 1 else room.avatars.get(id))
	if room.hosting():
		room.mark_peer_combat(id)
		room.send_world({"swing":id,"style":style},true)

func contact(style: String, at: Vector3, armored: bool, id: int) -> void:
	if room.hosting():
		room.send_world({"contact":at,"style":style,"armor":armored,"id":id},true)

func throw_fx(at: Vector3, v: Vector3, shooter) -> void:
	_resist(shooter)
	if room.hosting():
		room.send_world({"arc":at,"v":v,"id":room.avatars.find_key(shooter)},true)

func shot(at: Vector3, way: Vector3, shooter) -> void:
	_resist(shooter)
	if room.hosting():
		var peer = room.avatars.find_key(shooter)
		room.send_world({"shot":at,"way":way,"id":peer if peer != null else 0},true)

func impact(at: Vector3, normal: Vector3, material: String, _hit) -> void:
	if room.hosting():
		room.send_world({"impact":at,"normal":normal,"material":material},true)

func street() -> Array:
	return game.map.patrol.guards + game.map.crew.workers + field.watch.guards

func _reveal_guests() -> void:
	var me = field.hero
	var origin:Vector3=me.global_position+Vector3.UP*me.height*0.93
	var space = me.get_world_3d().direct_space_state
	for peer in room.avatars.values():
		if peer == me: continue
		var pos:Vector3 = peer.global_position
		# 층이 다르거나 벽이 가로막으면 장비까지 감춘다. 판정과 물리는 방장 쪽에서 유지한다.
		var close:bool = absf(origin.y-pos.y-me.height*0.93)<2.3 and origin.distance_squared_to(pos)<28.0*28.0
		var aim:Vector3=pos+Vector3.UP*(peer.height*0.86 if peer.health.is_alive() else 0.25)
		peer.get_node("Model").visible = not peer.driving and close and field.Sight.is_clear(space,origin,aim)

## 불응자를 쫓는 동안 가까운 동료에게 추격을 넘기지 않는다.
func _watch_player(guard: Guard, order: Checkpoint) -> void:
	var next = field.hero
	if (order.is_active() or order.phase == Checkpoint.Phase.FLED) and order.has_subject():
		next = order.subject
	else:
		var best := INF
		for actor in room.avatars.values():
			if not actor.health.is_alive() or order.is_cleared(actor):
				continue
			var distance: float = actor.position.distance_squared_to(guard.position)
			if distance < best:
				best = distance
				next = actor
	if guard.target != next:
		guard.stand_down()
		guard.target = next

func tick(delta: float) -> void:
	if room.online(): _reveal_guests()
	if room.hosting():game.building.district.journal.step(self,delta)
	if not room.hosting() or guests.is_empty():
		return
	elapsed += delta
	broadcast += delta
	var order: Checkpoint = game.map.patrol.checkpoint
	for id in guests:
		var entry: Dictionary = guests[id]
		var actor = room.avatars[id]
		actor.set_hands_up(order.subject == actor and order.phase == Checkpoint.Phase.INSPECT)
		var life: Dictionary = entry.life
		entry.lock = maxf(0,entry.lock-delta)
		if room._stranded.has(id):queued.erase(id)
		if queued.has(id) and entry.lock <= 0.0:
			var message := handle(id,queued[id])
			entry.lock = 0.09
			queued.erase(id)
			publish(id,message)
		entry.shove.tick(delta,actor,entry.team)
		entry.fight.tick(delta,game.building,game.map,entry.shove.busy(),actor)
		if not actor.health.is_alive():
			guest_died(id)
			continue
		life = entry.life
		var step:float=delta*care.pace
		Medicine.tick(actor,life,step)
		life.thirst = minf(1,life.thirst+step/480.0)
		life.hunger = minf(1,life.hunger+step/720.0)
		var sheltered:bool=field.indoors(actor.position)
		var resting:bool=sheltered and actor.crouched and actor.velocity.length_squared()<.02 and not life.bleeding
		var chill:float=entry.kit.chill(field.weather.rain,field.weather.wind)
		life.warmth=move_toward(life.warmth,1.0 if sheltered else 0.0,step*(1.0 if sheltered else chill)/180.0)
		life.fatigue=clampf(life.fatigue+step*((1.6 if actor.state==actor.State.RUN else 1.0)/570.0-(.009 if resting and actor.sleep_left<=0 else 0.0)),0,1)
		actor.bleeding = life.bleeding
		actor.fatigue = life.fatigue
		actor.thirst = life.thirst
		entry.hurt += step*((0.55 if life.bleeding else 0.0)+(1.0 if life.hunger>=1 or life.thirst>=1 or life.warmth<=0 or life.fatigue>=1 else 0.0))
		if entry.hurt >= 1.0:
			actor.health.apply(1.0,Vector3.ZERO,false)
			entry.hurt -= 1.0
	if elapsed < 0.1:
		return
	elapsed = 0.0
	# NPC 1명당 40바이트. 17개 권역의 순찰 상태를 MTU 안에 넣는다.
	var rows := PackedFloat32Array()
	for npc in street():
		var at: Vector3 = npc.position
		var fall: Vector3 = npc.trauma.fall_direction
		rows.append_array(PackedFloat32Array([at.x,at.y,at.z,npc.rotation.y,npc.trauma.hp,
			npc.trauma.remaining,fall.x,fall.y,fall.z,npc._fall]))
		if npc is Guard and npc not in field.watch.guards:
			_watch_player(npc, order)
	# 검문 전환은 순찰 좌표와 분리한다. 먼저 도착한 차량 좌표가 손들기와 통과 기록을 덮을 수 없다.
	var subject_id = room.avatars.find_key(order.subject) if order.has_subject() else 0
	var passed := PackedInt32Array()
	for id in room.avatars:
		if order.is_cleared(room.avatars[id]):
			passed.append(id)
	var key := [subject_id,order.phase,passed,guests.keys()]
	if key != _last_order or broadcast >= .32:
		room.send_world({"subject":subject_id,"phase":order.phase,
			"ring":order.indicator(),"passed":passed},true)
		_last_order = key
	room.send_world({"npc":rows,"ring":order.indicator(),"phase":order.phase,"subject":subject_id},false)
	room.send_world({"indoor":replica.packet(game.building)},false)
	# 자리 변경은 재전송한다. 늦게 온 과거의 좌석 정보로 주행을 덮지 않는다.
	var seats:=[field.fleet.drivers,field.fleet.riders,guests.keys()]
	var changed:bool=seats!=_last_seats
	if changed:_last_seats=seats.duplicate(true)
	_car_id+=1
	room.send_world({"serial":_car_id,"cars":field.fleet.packet(),"riders":field.fleet.riders,
		"seats":field.fleet.drivers,"speeds":field.fleet.speeds},changed)
	if broadcast < 0.32: return
	broadcast = 0.0
	for id in guests:
		publish(id)

func publish(id: int, message := "") -> void:
	var h = game.building
	var d = h.district
	var outfits := {1:d.kit.snapshot()}
	for key in guests:
		outfits[key] = guests[key].kit.snapshot()
	var doors := []
	for door in game.first_stores.arcade.doors:
		doors.append(door.opened)
	var status_text:String=d.campaign.report(guests[id].owner,field.territory(room.avatars[id].position))
	# 도시는 화면 주위의 문·선반만 갱신한다. 전체 저장 파일은 방장이 보관한다.
	status_text+="\n"+d.kinship.report(guests[id].owner)
	var local := Region.local_state(room.avatars[id].position,d)
	var kitchen:int=d.Kitchen.address(room.avatars[id].position)
	var pots:Dictionary={kitchen:d.pots[kitchen]} if d.pots.has(kitchen) else {}
	var markers:Dictionary=d.campaign.intelligence(guests[id].owner)
	var relative:int=d.kinship.current(guests[id].owner)
	if relative and d.kinship.records[relative].alive:
		var where:Vector3=d.kinship.point(relative)
		markers["kin"]=Vector2(where.x,where.z)
	room.send_world({"markers":markers,"pots":pots,"choices":d.campaign.choices(guests[id].owner,field.territory(room.avatars[id].position)),"origins":room.factions,"contacts":d.kinship.positions(room.avatars[id].position),"care":care.packet(self),"pace":care.pace,"remains":d.Remains.nearby(d.remains,room.avatars[id].position),"city_doors":local.doors,"flags":d.campaign.flags(),"region":status_text,"seed":d.roll.seed,"gates":d.gates,"restock":d.restock,"bags":outfits,"life":guests[id].life,"gate":h.entrance.opened,"rooms":d.rooms,"shops":doors,
		"bundles":d.bundles,"depot":d.depot,"relay":d.relay,"harvest":d.harvest,"clock":d.clock,"stocks":d.stocks,"caches":local.caches,"report":d.factions.report(d),"text":message},true,id)

func receive(data: Dictionary) -> void:
	var h = game.building
	var d = h.district
	if data.has("cars"):
		if data.get("serial",0)<=_seen_car:return
		_seen_car=data.get("serial",0)
		field.fleet.receive(data.cars,data.seats,data.speeds,data.get("riders",{}))
	elif data.has("indoor"):
		if data.get("initial",false):
			room.pvp=data.pvp
			room.family_damage=data.family_damage
		replica.apply(h, data.indoor, data.get("initial", false))
	elif data.has("event"):
		Cue.play(field,StringName(data.event),data.at,data.db)
	elif data.has("blast"):
		field.guns.show_blast(data.blast)
	elif data.has("arc"):
		field.guns.projectile(data.arc,data.v,room.avatars.get(data.id))
	elif data.has("shot"):
		game.map._shot_fx.fire(data.shot,data.way,true)
		if room.avatars.get(data.id) == field.hero:
			field.hand.kick()
			game._camera.jolt(-data.way, 0.23 if field.hand.equipped=="rifle" else 0.16)
		elif hands.has(data.id):
			hands[data.id].kick()
	elif data.has("impact"):
		game.map._shot_fx.impact(data.impact,data.normal,data.material)
	elif data.has("contact"):
		var performer = room.avatars.get(data.id)
		if performer != null:
			game.fight.feedback(performer,h,data.style,data.contact,data.armor)
	elif data.has("swing"):
		var actor = room.avatars.get(data.swing)
		if actor != null:
			var model = actor.get_node("Model")
			if data.style != "stomp":
				Cue.play(actor,&"melee/swing",actor.position,-2.0 if data.style in ["pipe","knife"] else -6.0)
			match data.style:
				"stomp": model.stomp()
				"pipe","knife": model.swing_melee()
				_: model.punch()
	elif data.has("passed"):
		var order: Checkpoint = game.map.patrol.checkpoint
		var passed: Array[Character] = []
		for id in data.passed:
			if room.avatars.has(id):
				passed.append(room.avatars[id])
		order.mirror(room.avatars.get(data.subject), data.phase, data.ring, passed)
		for actor in room.avatars.values():
			actor.set_hands_up(order.subject == actor and order.phase == Checkpoint.Phase.INSPECT)
	elif data.has("npc"):
		var order: Checkpoint = game.map.patrol.checkpoint
		if order.phase==data.phase and order.subject==room.avatars.get(data.subject):
			order._remote_ring=data.ring
		var group := street()
		var rows: PackedFloat32Array = data.npc
		for i in mini(group.size(), rows.size()/10):
			var npc = group[i]
			var j := i*10
			npc.position = Vector3(rows[j],rows[j+1],rows[j+2])
			npc.rotation.y = rows[j+3]
			npc.trauma.hp = rows[j+4]
			npc.trauma.remaining = rows[j+5]
			npc.trauma.fall_direction = Vector3(rows[j+6],rows[j+7],rows[j+8])
			npc._fall = rows[j+9]
			if npc is Guard:
				npc._downed = npc.trauma.down()
				npc._place_model()
			else:
				npc._align_with_pavement()
			npc.target = field.hero
			npc._model.visible = npc._target_sees_me()
	elif data.has("bags"):
		flags = data.flags
		map_data=data.markers
		choices=data.choices
		room.factions=data.origins
		d.factions.origin=room.factions.get(room.multiplayer.get_unique_id(),0)
		region = data.region
		if field.panel.active() and field.panel._view=="map":
			field.panel.situation.text=field.regional_report()
			field.panel.atlas.intel=map_data
			field.panel.refresh_orders(choices)
			field.panel.atlas.claims=flags
			if data.text!="": field.panel._note.text=data.text
		report = data.report
		d.roll.seed = data.seed
		d.city_doors = data.city_doors
		field.cities.changed()
		d.gates = data.gates
		d.restock = data.restock
		h.entrance.set_open(data.gate)
		d.clock = data.clock
		d.depot = data.depot
		d.pots=data.pots
		d.remains=data.get("remains",{})
		d.bundles = data.bundles
		d.harvest = data.harvest
		d.relay = data.relay
		d.stocks = data.stocks
		d.caches = data.caches
		contacts=data.contacts
		care.apply(self,data.care)
		care.pace=data.pace
		d.life.merge(data.life,true)
		game.first_stores.refresh()
		for i in data.shops.size():
			game.first_stores.arcade.doors[i].set_open(data.shops[i])
		if d.rooms != data.rooms:
			d.rooms = data.rooms
			h._restore_rooms()
		for id in data.bags:
			var actor = room.avatars.get(id)
			if actor == null: continue
			var local: bool = actor == field.hero
			var gear: Inventory = d.kit if local else Inventory.new()
			if not gear.restore(data.bags[id]): continue
			actor.held_weapon = gear.weapon
			gear.apply_to(actor.get_node("Model").wardrobe)
			var hand = field.hand if local else hands[id]
			if hand.equipped != gear.weapon: hand.equip(gear.weapon)
		field.sync_gear()
		if data.text != "":
			field.say(data.text)
			if field.panel.active() and field.panel._view == "bag":
				field.panel.open_bag(d.kit,d.life,field.hero,field.kitchen())
