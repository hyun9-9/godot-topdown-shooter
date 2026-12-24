extends Node
## 각 장소의 가방, 조사와 전투 입력. 손님의 입력도 방장의 같은 판정을 거친다.
const Inventory := preload("res://src/neighborhood/inventory.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Sight := preload("res://src/patrol/sight.gd")
const Cue := preload("res://src/audio/cue.gd")
const Brawl := preload("res://src/combat/brawl.gd")
const Held := preload("res://src/character/held.gd")
const PLOTS := [Rect2(-38,89,30,16), Rect2(-38,66,13,18), Rect2(27,89,11,15)]
const RADIO := Vector3(3.6,0,155.4)
const START := Vector3(1.21, 0, 13.56)
var panel := preload("res://src/ui/field_panel.gd").new()
const Ordnance := preload("res://src/combat/ordnance.gd")
var guns: Ordnance
var hand := Held.new()
var main: Node
const RoadWatch := preload("res://src/world/road_watch.gd")
var watch: RoadWatch
var land: Node3D
var area := ""
var weather
var venues
var borough

func sheltered(at: Vector3) -> bool:
	return is_instance_valid(venues) and venues.inside(at)>=0

func indoors(at: Vector3) -> bool:
	return (absf(at.x)<7.05 and at.z < -14.55 and at.z >= -23.55 and at.y < 15.95) or main.first_stores.indoors(at) or sheltered(at)

func cue(id: StringName, at: Vector3, gain := 0.0) -> void:
	Cue.play(self,id,at,gain)
	if main.room.hosting():
		main.room.send_world({"event":String(id),"at":at,"db":gain},true)

var case: Node3D
var parcels := {}
var hero
var kit
var queued_shot := false
var queued_throw := false
var shared := preload("res://src/net/shared_world.gd").new()
var meters := preload("res://src/ui/plain_label.gd").new("",12,Color("ffe6b3"))

func setup(game: Node) -> void:
	main = game
	hero = main._player.character
	hero.get_node("Model").add_child(hand)
	add_child(panel)
	panel.selected.connect(select)
	panel.visibility_changed.connect(func(): main._player.ui_blocked = panel.active())
	main._combat_hud.add_child(meters)
	meters.hide()
	meters.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	meters.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	meters.offset_left = -300
	meters.offset_top = -39
	meters.offset_right = -23
	meters.offset_bottom = -10
	shared.setup(game, self)

func attach() -> void:
	if is_instance_valid(guns) and guns.is_inside_tree():
		guns.queue_free()
	guns = preload("res://src/combat/ordnance.gd").new()
	main.map.add_child(guns)
	guns.setup(main)
	guns.detonated.connect(shared.blast)
	guns.thrown.connect(shared.throw_fx)
	main.map.bullets.struck.connect(shared.impact)
	main.map.bullets.fired.connect(shared.shot)
	land = preload("res://src/world/overworld.gd").new()
	main.map.add_child(land)
	venues = preload("res://src/world/premises.gd").new()
	main.map.add_child(venues)
	borough = preload("res://src/world/borough.gd").new()
	main.map.add_child(borough)
	# 지번과 산길은 고정하고 날씨·물자·사건만 세계별로 다르게 뽑는다.
	borough.setup(4107)
	weather = preload("res://src/world/weather.gd").new()
	main.map.add_child(weather)
	weather.setup(main.map,main._camera)
	weather.thunder.connect(main.sound.rain_mix.thunder)
	watch = RoadWatch.new()
	main.map.add_child(watch)
	watch.build(land,main)
	case = Node3D.new()
	case.position = START
	main.map.add_child(case)
	var shop = main.first_stores
	shop._box(case,Vector3(0,0.15,0),Vector3(0.79,0.30,0.43),"394039")
	shop._box(case,Vector3(0,0.31,0),Vector3(0.82,0.08,0.47),"59624a")
	shop._box(case,Vector3(0,0.324,0),Vector3(0.19,0.07,0.48),"d18e38")
	for s in [-1,1]:
		shop._box(case,Vector3(s*0.25,0.20,0),Vector3(0.064,0.32,0.48),"292d2a")
		shop._box(case,Vector3(s*0.25,0.26,0.245),Vector3(0.084,0.09,0.025),"aaa999")

func reset() -> void:
	for parcel in parcels.values():
		if is_instance_valid(parcel):
			parcel.queue_free()
	parcels.clear()
	panel.close()
	panel.waypoint=Vector2.INF
	kit = null
	hero.armor = 0.0
	hand.equip("fist")
	meters.text = ""
	queued_shot = false
	queued_throw = false
	area = ""
	if is_instance_valid(watch):
		watch.reset()
	if is_instance_valid(guns):
		guns.clear()
	main.fight.landed.connect(shared.mark_hit)
	main.fight.swung.connect(shared.swing.bind(1))
	main.fight.contact.connect(shared.contact.bind(1))

func sync_gear() -> void:
	kit = main.building.district.kit
	hero.armor = kit.protection()
	if hand.equipped != kit.weapon:
		hand.equip(kit.weapon)
	main.fight.style = kit.weapon if not kit.weapon in Inventory.GUNS else "fist"

func say(message: String) -> void:
	if not message.is_empty():
		main._combat_hud.announce(message)

func territory(at:Vector3) -> int:
	if at.x > 41: return 4 if at.z<62 else (5 if at.z<108 else 6)
	return 0 if at.z<17 else (1 if at.z<62 else (2 if at.z<108 else 3))

func regional_report() -> String:
	if shared.client(): return shared.region
	var d = main.building.district
	d.campaign.register(1,d.factions.origin)
	return d.campaign.report(1,territory(hero.position))

func open_map(message: String = "") -> void:
	var d = main.building.district
	var routes := [[Vector2(0,-14),Vector2(0,151)],[Vector2(-41,42),Vector2(41,42)],
		[Vector2(0,87),Vector2(41,87)],[Vector2(0,134),Vector2(41,134)]]
	for road in borough.ROADS:
		var route: Array = []
		for node:Vector3 in road[0]:
			route.append(Vector2(node.x,node.z))
		routes.append(route)
	var points: Array[Vector3] = []
	for i in borough.supplies.size():
		var at:Vector3=borough.supplies[i]
		if d.caches.has("east_%d"%i) or at.distance_to(hero.position)<10: points.append(at)
	for i in land.supplies.size():
		var at:Vector3=land.supplies[i]
		if d.caches.has("case_%d"%i) or at.distance_to(hero.position)<10: points.append(at)
	panel.open_map(hero.position,hero.rotation.y,weather.hour(),routes,points,d.campaign.ACTIONS,regional_report(),message)
	panel.atlas.footprint.assign(borough.foot)
	for site in venues.LOTS:
		panel.atlas.footprint.append(Rect2(site[0]-site[2]*.5,site[1]-site[3]*.5,site[2],site[3]))
	panel.atlas.claims=shared.flags if shared.client() else d.campaign.flags()

func select(id: String) -> void:
	var world = main.building.district
	if panel._view == "lan":
		shared.connect_room(id)
		return
	if not hero.health.is_alive() or main.map.patrol.checkpoint.is_active():
		panel.close()
		return
	if panel._view == "map":
		if shared.client():
			main.room.action("region_"+id)
		else:
			world.campaign.register(1,world.factions.origin)
			var result: String = world.act(1,id,territory(hero.position),world.life)
			panel.situation.text = regional_report()
			panel.atlas.claims=world.campaign.flags()
			panel._note.text = result
			Cue.play(self,&"ui/select",null,-12.0)
		return
	if panel._view == "council":
		if shared.client():
			return
		var message: String = world.factions.command(world,id)
		panel.open_council(world.factions.report(world)+"\n\n"+message)
		Cue.play(self,&"ui/select",null,-12.0)
		return
	if shared.client():
		main.room.action("use_"+id)
		return
	say(use_item(hero, world.kit, id))
	sync_gear()
	panel.open_bag(kit,world.life)

func use_item(who, gear, id: String) -> String:
	if id.begins_with("drop_"):
		var item := id.trim_prefix("drop_")
		var world = main.building.district
		var at: Vector3 = who.global_position
		for point: Vector3 in world.bundles:
			if point.distance_to(at) <= 0.22:
				at = point
				break
		if not world.bundles.has(at) and world.bundles.size() >= world.MAX_BUNDLES:
			return "가까운 꾸러미에 합치자."
		var before: int = gear.bag.get(item,0)
		var result: String = gear.drop(item)
		if before > gear.bag.get(item,0):
			var pile: Dictionary = world.bundles.get(at,{})
			pile[item] = pile.get(item,0) + 1
			world.bundles[at] = pile
			cue(&"field/cloth",at,-1.0)
		gear.apply_to(who.get_node("Model").wardrobe)
		who.armor = gear.protection()
		return result
	if id in ["water","food","bandage"]:
		if who == hero:
			return main.building._use(id)
		return shared.use_supply(who,id)
	if id == "grenade":
		return "H   바라보는 방향으로 투척"
	if id in ["9mm","556"]:
		return "총을 들고 R   장전"
	if id == "parts":
		return "회의실에서 수리·재건에 사용"
	if not gear.LABELS.has(id):
		return ""
	if guns.reloads.has(who):
		return "장전 중"
	var response: String = gear.equip(id)
	gear.apply_to(who.get_node("Model").wardrobe)
	who.armor = gear.protection()
	cue(&"field/cloth" if id in Inventory.SLOT_OF else &"weapon/swap",who.global_position,-2.0 if id in Inventory.SLOT_OF else -7.0)
	return response

func key(code: Key) -> bool:
	if panel.active():
		return true
	if code == KEY_F11 and main._practice.is_empty():
		panel.open_lan(shared.status(),main.room.online())
		return true
	if main.room.online() and code in [KEY_F6,KEY_F8,KEY_L]:
		return true
	if shared.client() and not hero.health.is_alive():
		if code == KEY_R:
			main.room.action("respawn")
		return true
	if not hero.health.is_alive():
		return false
	if code == KEY_F12:
		main.fight.freeze_enabled = not main.fight.freeze_enabled
		say("접촉 자세 유지 " + ("켬" if main.fight.freeze_enabled else "끔"))
		return true
	if code == KEY_J:
		main.fight.sparks_enabled = not main.fight.sparks_enabled
		say("타격 불티 " + ("켬" if main.fight.sparks_enabled else "끔"))
		return true
	if main._busy_hands() or main.fight.queued or main.fight.punch.busy():
		return code in [KEY_H,KEY_R,KEY_I,KEY_F5,KEY_M]
	var world = main.building.district
	sync_gear()
	if code == KEY_M and not main.map.patrol.checkpoint.is_active():
		if not shared.client(): main.building.begin_journey()
		open_map()
		return true
	if code in [KEY_I,KEY_F5] and not main.map.patrol.checkpoint.is_active():
		if code == KEY_I:
			panel.open_bag(kit, world.life)
		elif shared.client():
			panel.open_council(shared.report,true)
		else:
			main.building.begin_journey()
			panel.open_council(world.factions.report(world))
		return true
	if shared.client():
		if code in [KEY_E,KEY_SPACE,KEY_R,KEY_H]:
			main.room.action({KEY_E:"interact",KEY_SPACE:"shove",KEY_R:"reload",KEY_H:"throw"}[code])
			return true
		if code in [KEY_1, KEY_2, KEY_3]:
			main.room.action("use_"+["food","water","bandage"][code-KEY_1])
		return code not in [KEY_F1,KEY_F9]
	if code == KEY_K and not main.building.entered and not main.map.patrol.detected:
		main.building.begin_journey()
	if code in [KEY_L, KEY_K] and (not guns.live.is_empty() or guns.reloads.has(hero) or main.fight.punch.busy()):
		say("동작이 끝난 뒤 다시 시도하자.")
		return true
	if code == KEY_R and kit.weapon in Inventory.GUNS:
		say(guns.reload(hero,kit))
		return true
	if code == KEY_H:
		if not guns.ready_for(hero):
			say("동작이 끝난 뒤 투척하자.")
			return true
		queued_throw = true
		return true
	if code == KEY_SPACE and not guns.reloads.has(hero):
		if main.fight.stomp(main.building,main.map):
			return true
		if hero.position.z > 20.0:
			for team in watch.squads:
				if team.visible and main.map.shove.request(hero,team):
					main.map.shove_team = team
					return true
	if code == KEY_E and not main.map.patrol.checkpoint.is_active():
		var source := nearby(hero)
		if source.size() > 0:
			main.building.begin_journey()
			say(collect(hero,kit,world.life,source))
			return true
	return false

func fire() -> void:
	if shared.client():
		main.room.action("melee")
		return
	sync_gear()
	if kit.weapon in Inventory.GUNS:
		queued_shot = true
	else:
		main.fight.queued = true

## 같은 바닥의 물건만 보이게 하고, 다른 층과 벽을 통과한 회수를 막는다.
func refresh_parcels() -> void:
	var bundles: Dictionary = main.building.district.bundles
	for point: Vector3 in parcels.keys():
		if not bundles.has(point):
			parcels[point].queue_free()
			parcels.erase(point)
	for point: Vector3 in bundles:
		if not parcels.has(point):
			var parcel := Node3D.new()
			main.map.add_child(parcel)
			parcel.global_position = point
			var shop = main.first_stores
			shop._box(parcel,Vector3(0,0.09,0),Vector3(0.42,0.18,0.31),"63644d")
			for side in [-1,1]:
				shop._box(parcel,Vector3(0.115*side,0.095,0),Vector3(0.04,0.195,0.32),"292f29")
			shop._box(parcel,Vector3(0,0.19,0),Vector3(0.11,0.012,0.065),"d4ba80",true)
			parcels[point] = parcel
		var here: Vector3 = hero.global_position
		parcels[point].visible = absf(here.y-point.y)<1.5 and here.distance_squared_to(point)<144 and Sight.is_clear(hero.get_world_3d().direct_space_state,here+Vector3.UP*1.35,point+Vector3.UP*0.22)


func remaining(key_id: String) -> bool:
	var caches: Dictionary = main.building.district.caches
	return not caches.has(key_id) or not caches[key_id].get("bag",{}).is_empty()

func available(key:String) -> bool:
	var d = main.building.district
	return remaining(key) or d.clock >= d.restock.get(key, INF)

func nearby(who) -> Dictionary:
	var at: Vector3 = who.global_position
	var piles: Dictionary = main.building.district.bundles
	var nearest := 1.35
	var found := {}
	for point: Vector3 in piles:
		var gap := point.distance_to(at)
		if gap < nearest and absf(point.y-at.y) < 0.5 and Sight.is_clear(who.get_world_3d().direct_space_state,at+Vector3.UP,point+Vector3.UP*0.2):
			nearest = gap
			var label: String = Inventory.LABELS[piles[point].keys()[0]]
			found = {"id":"parcel","point":point,"title":label + (" 외  ·  줍기" if piles[point].size()>1 else "  ·  줍기")}
	if not found.is_empty():
		return found
	if at.distance_to(START) < 1.28 and remaining("start"):
		return {"id":"start","source":"start","title":"비상 공구함"}
	var world = main.building.district
	if at.z > 16.0:
		if at.x >= 39:
			for i in borough.supplies.size():
				var cache: Vector3 = borough.supplies[i]
				if at.distance_squared_to(cache)>2.95: continue
				var key := "east_%d"%i
				if available(key) and Sight.is_clear(who.get_world_3d().direct_space_state,at+Vector3.UP,cache+Vector3.UP*0.68):
					var kind := "city" if cache.z<62 else ("farm" if cache.z<108 else "peak")
					return {"id":key,"source":kind,"title":"보급함 조사","east":i}
		var use: Dictionary = venues.nearby(at)
		if use.get("id") == "door":
			return use
		if use.get("id") == "shelf":
			var key := "room_%d" % use.index
			if available(key):
				return {"id":key,"site":use.index,"title":use.title,"source":"farm" if use.index in [6,7] else "flat"}
	if at.distance_to(START) < 1.28 and not world.depot.is_empty():
		return {"id":"depot","title":"동료의 보관품"}
	if at.distance_to(RADIO) < 1.65 and at.z < 156.2 and not world.relay:
		return {"id":"relay","title":"송신탑 수리  ·  부품 2"}
	if at.z >= 66.0 and at.z < 105.0:
		for i in PLOTS.size():
			if world.clock >= world.harvest[i] and PLOTS[i].has_point(Vector2(at.x,at.z)):
				return {"id":"harvest","plot":i,"title":"작물 수확"}
	if at.z >= 15.0:
		for i in land.supplies.size():
			var p: Vector3 = land.supplies[i]
			var key_id := "case_%d" % i
			if at.distance_to(p) < 1.78 and remaining(key_id) and Sight.is_clear(who.get_world_3d().direct_space_state,at+Vector3.UP,p+Vector3.UP*0.6):
				var zone := "city" if p.z < 62 else ("farm" if p.z < 110 else "peak")
				return {"id":key_id,"source":zone,"title":"보급 상자","index":i}
	for person in shared.street():
		if not person.trauma.dead() or not remaining(person.name):
			continue
		var body: Vector3 = person.global_position + person.global_basis * person.trauma.fall_direction * 0.7
		if at.distance_to(body) < 1.56 and Sight.is_clear(who.get_world_3d().direct_space_state,at+Vector3.UP,body+Vector3.UP*0.28):
			return {"id":String(person.name),"source":"guard" if person is Guard else "worker","title":"소지품 조사"}
	return {}

func collect(who,gear,life: Dictionary,source: Dictionary) -> String:
	var world = main.building.district
	var target: String = source.id
	var effect: StringName = &"field/kit"
	match target:
		"door": effect = &"field/latch"
		"relay": effect = &"field/tools"
		"harvest","parcel","depot": effect = &"field/cloth"
	if target == "door":
		var i:int = source.index
		var door: Dictionary = venues.ENTRIES[i]
		if world.gates[i]:
			for body in [hero] + main.room.avatars.values() + guns.people():
				if absf(body.global_position.y-door.door.y)<2 and venues.in_doorway(i,body.global_position):
					return "문 앞을 비워야 한다."
		world.gates[i] = not world.gates[i]
		venues.apply(world.gates)
		cue(effect,door.door)
		who.disturbance.emit(door.door,who.WALK_RADIUS)
		return ""
	cue(effect,who.global_position)
	who.disturbance.emit(who.global_position,who.WALK_RADIUS)
	match source.id:
		"parcel":
			if not world.bundles.has(source.point):
				return ""
			var picked: String = gear.recover({"bag":world.bundles[source.point]})
			if world.bundles[source.point].is_empty():
				world.bundles.erase(source.point)
			return picked
		"depot":
			return world.collect_depot(gear,life)
		"harvest":
			if world.clock >= world.harvest[source.plot]:
				world.harvest[source.plot] = world.clock + 360.0
				life.food += 2
				return "수확  ·  식량 +2"
			return "다시 자라길 기다리자."
		"relay":
			if world.relay or life.parts < 2:
				return "이미 수리함" if world.relay else "부품 2개가 필요하다."
			life.parts -= 2
			world.relay = true
			world.note("산길 송신탑 복구")
			return "송신탑 복구  ·  다음 습격 방어력 +1"
	if world.caches.has(target) and not remaining(target) and world.clock>=world.restock.get(target,INF):
		world.caches.erase(target)
	if world.caches.has(source.id):
		return gear.recover(world.caches[source.id])
	var preview := Inventory.new()
	preview.loot(source.source,hash([world.roll.seed,source.id]))
	var pile := preview.snapshot()
	var label := ""
	if source.has("site") or source.has("east"):
		world.restock[target] = world.clock + 480.0
		var site:int = source.get("site",-1)
		var supply:String = ["food","water","bandage","food","parts","water","parts","food"][site] if site>=0 else ["food","water","bandage","parts"][source.east%4]
		var amount := 2 if site in [0,2,3,6] else 1
		life[supply] += amount
		label = "%s +%d" % [panel.SUPPLIES[supply],amount]
		if site>=0:
			var bonus: String = ["pack","basic_shirt","basic_gloves","knife","belt","basic_pants","pipe","boots"][site]
			pile.bag[bonus]=1
		elif source.east%4==0:
			pile.bag["556"]=8
	if source.has("index"):
		life.water += 1
		life.food += 1
		label = "식수 · 통조림"
		match int(source.index):
			0: pile.bag.merge({"pistol":1, "9mm":12},true)
			1: pile.bag.merge({"belt":1, "knife":1},true)
			2: pile.bag.merge({"pack":1},true)
			3: pile.bag.merge({"uniform_jacket":1, "cargo_trousers":1},true)
			4: pile.bag.merge({"boots":1,"basic_gloves":1},true)
			5: pile.bag.merge({"carrier_vest":1, "pouches":1},true)
			6: pile.bag.merge({"helmet":1,"grenade":1},true)
			7: pile.bag.merge({"rifle":1,"556":18},true)
			_: pile.bag.merge({"556":8,"9mm":6},true)
		life.parts += 1
		life.bandage += 1
		label += " · 붕대 · 부품"
	world.caches[source.id] = pile
	if pile.bag.is_empty():
		return label if label else "비어 있다."
	var loot: String = gear.recover(pile)
	return loot + ("   I  가방" if source.id == "start" else "  ·  "+label if label else "")

func advance(delta: float) -> void:
	var world = main.building.district
	var actors := [hero.position]
	if main.room.hosting():
		for other in main.room.avatars.values():
			if other != hero: actors.append(other.position)
	borough.update(actors)
	venues.apply(world.gates)
	venues.update(hero.position)
	if shared.client():
		world.clock+=delta
	weather.update(world.clock,world.roll.seed,hero.position,indoors(hero.position),delta)
	if main.building.district.kit != kit:
		sync_gear()
	if not hero.health.is_alive():
		panel.close()
	if queued_shot or queued_throw:
		if not main._busy_hands() and not main.fight.punch.busy() and guns.ready_for(hero):
			if queued_throw:
				if guns.toss(hero,kit):
					shared.mark_attack()
				else:
					say("수류탄 없음")
			elif guns.shoot(hero,kit,hand):
				shared.mark_attack()
	queued_throw = false
	queued_shot = false
	if shared.client():
		main.fight.flash_wait = maxf(0.0,main.fight.flash_wait-delta)
	guns.advance(delta)
	watch.update(main)
	shared.tick(delta)
	refresh_parcels()
	case.visible = remaining("start") or not main.building.district.depot.is_empty()
	var zone: String = land.zone(hero.position) if hero.position.z > 16.6 else ""
	if hero.position.x>41: zone=borough.zone(hero.position)
	var store:int = venues.inside(hero.position)
	if store>=0: zone=venues.ENTRIES[store].name
	if area != zone:
		area = zone
		say(area if area else "103동 주차장")
	var lines := PackedStringArray()
	if kit.weapon in Inventory.GUNS:
		lines.append("%s    %02d  /  %02d" % [kit.LABELS[kit.weapon], kit.loaded[kit.weapon],kit.bag.get(kit.GUNS[kit.weapon].ammo,0)])
	if kit.bag.has("grenade"):
		lines.append("H  ◈  %d" % kit.bag.grenade)
	if panel.active() and panel._view=="map":
		if Engine.get_physics_frames()%20==0:
			panel.situation.text=regional_report()
			panel.atlas.claims=shared.flags if shared.client() else world.campaign.flags()
		panel.atlas.focus=hero.position
		panel.atlas.bearing=hero.rotation.y
		panel.atlas.queue_redraw()
	if panel.waypoint.is_finite():
		var v := panel.waypoint - Vector2(hero.position.x,hero.position.z)
		if v.length()<1.6:
			panel.waypoint=Vector2.INF
			say("목적지 도착")
		else:
			var dir:String=["동","남동","남","남서","서","북서","북","북동"][posmod(roundi(v.angle()*4.0/PI),8)]
			lines.append("%s   %dm"%[dir,roundi(v.length())])
	meters.text = "     ".join(lines) if hero.health.is_alive() else ""
	meters.visible = not panel.active() and not meters.text.is_empty()

func hint() -> String:
	var source := nearby(hero)
	if not source.is_empty():
		return "E   "+source.title
	for actor in guns.people():
		if actor.trauma.down() and not actor.trauma.dead() and actor.global_position.distance_to(hero.global_position) < 2.1:
			if main.fight.punch._nearest(hero, guns.people(), true) != null:
				return "Space   밟기"
	return ""
