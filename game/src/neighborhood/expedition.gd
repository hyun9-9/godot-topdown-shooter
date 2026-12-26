extends Node
## 각 장소의 가방, 조사와 전투 입력. 손님의 입력도 방장의 같은 판정을 거친다.
const Region := preload("res://src/world/region.gd")
const Medicine := preload("res://src/neighborhood/medicine.gd")
const Intercity := preload("res://src/world/intercity.gd")
var cities: Intercity
var fleet
const Inventory := preload("res://src/neighborhood/inventory.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Sight := preload("res://src/patrol/sight.gd")
const Cue := preload("res://src/audio/cue.gd")
const Brawl := preload("res://src/combat/brawl.gd")
const Held := preload("res://src/character/held.gd")
const PLOTS := [Rect2(-38,89,30,16), Rect2(-38,66,13,18), Rect2(27,89,11,15)]
const RADIO := Vector3(3.6,0,155.4)
const START := Vector3(1.21, 0, 13.56)
var shelf_id := ""
var shelf_revision := 0
var storing := false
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
	return (is_instance_valid(venues) and venues.inside(at)>=0) or Region.indoor(at)

func indoors(at: Vector3) -> bool:
	return (absf(at.x)<7.05 and at.z < -14.55 and at.z >= -23.55 and at.y < 15.95) or main.first_stores.indoors(at) or sheltered(at)

func cue(id: StringName, at: Vector3, gain := 0.0) -> void:
	Cue.play(self,id,at,gain)
	if main.room.hosting():
		main.room.send_world({"event":String(id),"at":at,"db":gain},true)

var case: Node3D
var contacts:={}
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
	cities = Intercity.new()
	main.map.add_child(cities)
	fleet=preload("res://src/world/fleet.gd").new()
	main.map.add_child(fleet)
	fleet.setup(self)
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
	for actor in contacts.values():
		if is_instance_valid(actor):actor.queue_free()
	contacts.clear()
	shared.contacts.clear()
	shared.care.pace=1.0
	for parcel in parcels.values():
		if is_instance_valid(parcel):
			parcel.queue_free()
	parcels.clear()
	panel.close()
	panel.waypoint=Vector2.INF
	kit = null
	hero.armor = 0.0
	hero.held_weapon = "fist"
	hand.equip("fist")
	meters.text = ""
	queued_shot = false
	queued_throw = false
	area = ""
	if is_instance_valid(cities): cities.changed()
	if is_instance_valid(fleet):
		fleet.drivers.clear()
		fleet.riders.clear()
		fleet.speeds.clear()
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
	hero.held_weapon = kit.weapon
	if hand.equipped != kit.weapon:
		hand.equip(kit.weapon)
	main.fight.style = kit.weapon if not kit.weapon in Inventory.GUNS else "fist"

func say(message: String) -> void:
	if not message.is_empty():
		main._combat_hud.announce(message)

func territory(at:Vector3) -> int:
	var district := Region.city_at(Vector2(at.x,at.z))
	if district >= 0: return district+7
	if at.x > 41: return 4 if at.z<62 else (5 if at.z<108 else 6)
	return 0 if at.z<17 else (1 if at.z<62 else (2 if at.z<108 else 3))

func regional_report() -> String:
	var place:String="" if hero.position.z<1760 else Region.South.VILLAGES[Region.South.district(Vector2(hero.position.x,hero.position.z))]+" · 관할 "
	if shared.client(): return place+shared.region
	var d = main.building.district
	d.campaign.register(1,d.factions.origin)
	return place+d.campaign.report(1,territory(hero.position))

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
	panel.open_map(hero.position,hero.rotation.y,weather.hour(),routes,points,shared.choices if shared.client() else d.campaign.choices(1,territory(hero.position)),regional_report(),message)
	panel.atlas.footprint.assign(borough.foot)
	for site in venues.LOTS:
		panel.atlas.footprint.append(Rect2(site[0]-site[2]*.5,site[1]-site[3]*.5,site[2],site[3]))
	panel.atlas.claims=shared.flags if shared.client() else d.campaign.flags()
	panel.atlas.intel=shared.map_data if shared.client() else d.campaign.intelligence(1)

func container(who)->Dictionary:
	if who.position.x>=281:
		return Region.nearby(who.position,main.building.district,true)
	var src:=nearby(who,true)
	return src if src.has("slot") else {}

func refresh_shelf(opening:=false) -> void:
	var world=main.building.district
	var source:=container(hero)
	if not source.has("slot") or (not opening and source.id!=shelf_id):
		panel.close()
		return
	shelf_id=source.id
	var stock:=Region.stock(world,source)
	var empty:bool=stock.bag.is_empty() and stock.get("supplies",{}).is_empty()
	if opening: storing=empty
	if empty and not storing:
		panel.close()
		return
	var spare:=Region.spare(kit,world.life)
	var revision:=hash([stock,spare,storing,kit.weight(),kit.capacity()])
	if opening or shelf_revision!=revision:
		panel.open_shelf(kit,source.title,stock,spare,storing)
		shelf_revision=revision

func select(id: String) -> void:
	var world = main.building.district
	if panel._view == "lan":
		shared.connect_room(id)
		return
	if not hero.health.is_alive() or stopped(hero):
		panel.close()
		return
	if panel._view == "shelf":
		var source:=container(hero)
		if source.get("id","")!=shelf_id or not source.has("slot"):
			panel.close()
			return
		if id=="switch":
			storing=not storing
			refresh_shelf()
			return
		if storing: id="put_"+id
		if shared.client():
			main.room.action("shelf_"+id)
		else:
			say(collect(hero,kit,world.life,source,id))
			refresh_shelf()
		return
	if panel._view == "map":
		if shared.client():
			main.room.action("region_"+id)
		else:
			world.campaign.register(1,world.factions.origin)
			var result: String = world.act(1,id,territory(hero.position),world.life)
			panel.situation.text = regional_report()
			panel.refresh_orders(world.campaign.choices(1,territory(hero.position)))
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
	panel.open_bag(kit,world.life,hero,kitchen())

func kitchen()->Dictionary:
	var d=main.building.district
	return d.Kitchen.menu(d,hero.position)

func use_item(who, gear, id: String) -> String:
	if id in ["cook","serve"]:
		if who.incapacity() or who.driving or who.passenger:return ""
		var d=main.building.district
		var supplies:Dictionary=d.life if who==hero else shared.guests[main.room.avatars.find_key(who)].life
		var result:String=d.Kitchen.act(d,supplies,who.position,id)
		if result.begins_with("수프를") or result.begins_with("따뜻한"):cue(&"field/kit",who.position,-6)
		return result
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
	if id in Medicine.ITEMS:
		var health: Dictionary = main.building.district.life if who == hero else shared.guests[main.room.avatars.find_key(who)].life
		var before: int = gear.bag.get(id,0)
		var feedback := Medicine.use(who,health,gear,id)
		if before > gear.bag.get(id,0): cue(&"field/cloth",who.global_position,-4.0)
		return feedback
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

func stopped(who) -> bool:
	var order = main.map.patrol.checkpoint
	return order.subject == who and order.is_active()

## 검문 수납은 장비만 해제한다. 장전 완료 전에는 예비탄이 차감되지 않는다.
func stow(who, gear: Inventory, held: Held) -> void:
	if gear.weapon == "fist" or not main.map.patrol.checkpoint.accepts_stow(who):
		return
	guns.reloads.erase(who)
	gear.equip("fist")
	if who == hero:
		sync_gear()
	else:
		held.equip(gear.weapon)
		who.held_weapon = gear.weapon
	cue(&"weapon/swap", who.global_position, -6.0)

func key(code: Key) -> bool:
	if hero.driving and code not in [KEY_E,KEY_M,KEY_F9,KEY_F10,KEY_F11]:
		return true
	if hero.health.is_alive() and stopped(hero):
		if code == KEY_E:
			if main.map.patrol.checkpoint.accepts_stow(hero) and not (
				queued_shot or queued_throw or main.fight.queued or main.fight.punch.busy()
			):
				if shared.client():
					main.room.action("stow")
				else:
					stow(hero, main.building.district.kit, hand)
			return true
		if code == KEY_R and hero.held_weapon != "fist":
			return true
		if code in [KEY_I, KEY_M, KEY_F, KEY_F5, KEY_F11, KEY_1, KEY_2, KEY_3]:
			return true
	if panel.active():
		return true
	if code == KEY_F11 and main._practice.is_empty():
		panel.open_lan(shared.status(),main.room.online(),main.room.local_addresses())
		return true
	if main.room.online() and code in [KEY_F6,KEY_F8,KEY_L]:
		return true
	if shared.client() and not hero.health.is_alive():
		if code == KEY_R:
			main.room.action("respawn")
		elif code in [KEY_1,KEY_2,KEY_3]:
			main.room.action("respawn_%d"%(code-KEY_1))
		return true
	if not hero.health.is_alive():
		return false
	if hero.faint>0:return true
	if code==KEY_Y and not hero.incapacity() and shared.client():
		main.room.action("family")
		return true
	if code in shared.care.ACTIONS and not main._busy_hands() and not main.fight.punch.busy():
		var op:String=shared.care.ACTIONS[code]
		if shared.client():main.room.action(op)
		else:
			main.building.begin_journey()
			say(shared.care.act(shared,1,op))
		return true
	if hero.incapacity() or hero.passenger:return true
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
	if code==KEY_F and container(hero).has("slot"):
		if not shared.client(): main.building.begin_journey()
		refresh_shelf(true)
		return true
	if code == KEY_M:
		if not shared.client(): main.building.begin_journey()
		open_map()
		return true
	if code in [KEY_I,KEY_F5]:
		if code == KEY_I:
			panel.open_bag(kit, world.life,hero,kitchen())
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
	if code == KEY_E:
		var source := nearby(hero)
		if source.size() > 0:
			main.building.begin_journey()
			say(collect(hero,kit,world.life,source))
			return true
	return false

func fire() -> void:
	if hero.incapacity() or hero.passenger:return
	if hero.driving: return
	if shared.client():
		main.room.action("melee")
		return
	sync_gear()
	if kit.weapon in Inventory.GUNS:
		queued_shot = true
	else:
		main.fight.queued = true

## 방장 시야 밖에서도 참가자 주위의 가족에게 전투 판정을 적용한다.
func show_relatives(delta:float)->void:
	var kin=main.building.district.kinship
	var nearby_people:Dictionary=shared.contacts
	if not shared.client():
		kin.tick(delta)
		nearby_people=kin.positions(hero.position)
		if main.room.hosting():
			for peer in main.room.avatars.values():
				if peer!=hero:nearby_people.merge(kin.positions(peer.position))
	for id in contacts.keys():
		if not nearby_people.has(id):
			contacts[id].queue_free()
			contacts.erase(id)
	for id in nearby_people:
		var state:Array=nearby_people[id]
		if not contacts.has(id):
			var person:=preload("res://src/neighborhood/relative.gd").new()
			main.map.add_child(person)
			person.settle(state[0],id)
			contacts[id]=person
		var actor=contacts[id]
		actor.position=state[0]
		actor.visible=hero.position.distance_squared_to(actor.position)<900 and Sight.is_clear(hero.get_world_3d().direct_space_state,hero.position+Vector3.UP*1.5,actor.position+Vector3.UP*1.2)
		actor.sync_contact(state,delta)

func refresh_parcels() -> void:
	var world=main.building.district
	var bundles:Dictionary=world.bundles.duplicate()
	bundles.merge(world.Remains.nearby(world.remains,hero.position))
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
			if world.remains.has(point):
				shop._box(parcel,Vector3(0,.24,.05),Vector3(.48,.28,.29),"5a4231")
				shop._box(parcel,Vector3(0,.4,.04),Vector3(.19,.065,.1),"b19261")
			parcels[point] = parcel
		var here: Vector3 = hero.global_position
		parcels[point].visible = absf(here.y-point.y)<1.5 and here.distance_squared_to(point)<144 and Sight.is_clear(hero.get_world_3d().direct_space_state,here+Vector3.UP*1.35,point+Vector3.UP*0.22)


func remaining(key_id: String) -> bool:
	var caches: Dictionary = main.building.district.caches
	return not caches.has(key_id) or not caches[key_id].get("bag",{}).is_empty() or not caches[key_id].get("supplies",{}).is_empty()

func available(key:String) -> bool:
	var d = main.building.district
	return remaining(key) or d.clock >= d.restock.get(key, INF)

func nearby(who,storage:=false) -> Dictionary:
	var at: Vector3 = who.global_position
	var vehicle: Dictionary = fleet.nearby(who)
	if not vehicle.is_empty(): return vehicle
	var d=main.building.district
	for pos:Vector3 in d.remains:
		if at.distance_squared_to(pos)<2.25 and absf(at.y-pos.y)<.55 and Sight.is_clear(who.get_world_3d().direct_space_state,at+Vector3.UP,pos+Vector3.UP*.32):
			return {"id":"remains","point":pos,"title":"유품 조사"}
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
	if at.distance_to(START) < 1.28 and (storage or remaining("start")):
		return {"id":"start","slot":0,"source":"start","title":"비상 공구함"}
	var world = main.building.district
	if at.x>=281:
		var city_source := Region.nearby(at,world)
		if not city_source.is_empty(): return city_source
	if at.z > 16.0:
		if at.x >= 39:
			for i in borough.supplies.size():
				var cache: Vector3 = borough.supplies[i]
				if at.distance_squared_to(cache)>2.95: continue
				var key := "east_%d"%i
				if (storage or available(key)) and Sight.is_clear(who.get_world_3d().direct_space_state,at+Vector3.UP,cache+Vector3.UP*0.68):
					var kind := "city" if cache.z<62 else ("farm" if cache.z<108 else "peak")
					return {"id":key,"slot":0,"source":kind,"title":"보급함 조사","east":i}
		var use: Dictionary = venues.nearby(at)
		if use.get("id") == "door":
			return use
		if use.get("id") == "shelf":
			var key := "room_%d" % use.index
			if storage or available(key):
				return {"id":key,"slot":0,"site":use.index,"title":use.title,"source":"farm" if use.index in [6,7] else "flat"}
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
			if at.distance_to(p) < 1.78 and (storage or remaining(key_id)) and Sight.is_clear(who.get_world_3d().direct_space_state,at+Vector3.UP,p+Vector3.UP*0.6):
				var zone := "city" if p.z < 62 else ("farm" if p.z < 110 else "peak")
				return {"id":key_id,"slot":0,"source":zone,"title":"보급 상자","index":i}
	for person in shared.street():
		if not person.trauma.dead() or not remaining(person.name):
			continue
		var body: Vector3 = person.global_position + person.global_basis * person.trauma.fall_direction * 0.7
		if at.distance_to(body) < 1.56 and Sight.is_clear(who.get_world_3d().direct_space_state,at+Vector3.UP,body+Vector3.UP*0.28):
			return {"id":String(person.name),"source":"guard" if person is Guard else "worker","title":"소지품 조사"}
	return {}

func collect(who,gear,life: Dictionary,source: Dictionary,pick:String="all") -> String:
	var world = main.building.district
	var target: String = source.id
	if target in ["drive","ride","park","trunk"]:
		return fleet.interact(who,gear,life,source)
	var effect: StringName = &"field/kit"
	match target:
		"door": effect = &"field/latch"
		"relay": effect = &"field/tools"
		"harvest","parcel","depot": effect = &"field/cloth"
	if source.has("slot") and not source.has("code"):
		if container(who)!=source:return ""
		var first:bool=not world.caches.has(target) or (not remaining(target) and world.clock>=world.restock.get(target,INF))
		var result:String
		if pick.begins_with("put_"):
			result=Region.deposit(world,gear,life,source,pick.trim_prefix("put_"))
		else:result=Region.search(world,gear,life,source,pick)
		if result.is_empty():return ""
		if first and (source.has("site") or source.has("east")):
			world.restock[target]=world.clock+480.0
		cue(effect,who.position)
		who.disturbance.emit(who.position,who.WALK_RADIUS)
		return result+("   I  가방" if target=="start" and pick=="all" else "")
	if source.has("code"):
		# 방장에서 다시 거리와 지번을 확인해 중복 수색을 막는다.
		if Region.nearby(who.global_position,world,pick.begins_with("put_"))!=source: return ""
		if target=="town_door":
			var pos := Region.door(source.code)
			if world.city_doors.has(source.code):
				for body in [hero]+main.room.avatars.values()+guns.people():
					var d := (Vector2(body.position.x,body.position.z)-pos).abs()
					if absf(body.position.y)<.75 and d.x<1.58 and d.y<.72: return "문 앞을 비워야 한다."
				world.city_doors.erase(source.code)
			else:
				world.city_doors[source.code] = true
			cities.changed()
			cue(&"field/latch", Vector3(pos.x,1,pos.y))
			who.disturbance.emit(who.position,who.WALK_RADIUS)
			return ""
		cities.changed()
		cue(&"field/kit",who.position)
		who.disturbance.emit(who.position,who.WALK_RADIUS)
		if pick.begins_with("put_"):
			return Region.deposit(world,gear,life,source,pick.trim_prefix("put_"))
		return Region.search(world,gear,life,source,pick)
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
		"remains":
			return world.Remains.recover(world,source.point,gear,life) if nearby(who)==source else ""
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
	world.caches[source.id] = pile
	if pile.bag.is_empty():
		return "비어 있다."
	var loot: String = gear.recover(pile)
	return loot + ("   I  가방" if source.id == "start" else "")

func advance(delta: float) -> void:
	var world = main.building.district
	var actors := [hero.position]
	if main.room.hosting():
		for other in main.room.avatars.values():
			if other != hero: actors.append(other.position)
	borough.update(actors)
	cities.update(actors,world)
	fleet.update(actors,delta)
	if not shared.client() and hero.health.is_alive():
		Medicine.tick(hero,world.life,delta*shared.care.pace)
	venues.apply(world.gates)
	venues.update(hero.position)
	if shared.client():
		world.clock+=delta
	weather.update(world.clock,world.roll.seed,hero.position,indoors(hero.position),delta)
	if main.building.district.kit != kit or hero.held_weapon != kit.weapon:
		sync_gear()
	if panel.active() and (not hero.health.is_alive() or stopped(hero)):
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
	show_relatives(delta)
	if panel.active() and panel._view=="lan":
		if panel._linked != main.room.online():
			panel.open_lan(shared.status(),main.room.online(),main.room.local_addresses())
		elif panel._linked and Engine.get_physics_frames()%15==0:
			panel.open_lan(shared.status(),true)
	if panel.active() and panel._view=="shelf": refresh_shelf()
	if panel.active() and panel._view=="bag":panel.refresh_food(kitchen())
	refresh_parcels()
	case.visible = remaining("start") or not main.building.district.depot.is_empty()
	var zone: String = land.zone(hero.position) if hero.position.z > 16.6 else ""
	if hero.position.x>=281: zone=Region.street_name(hero.position)
	elif hero.position.x>41: zone=borough.zone(hero.position)
	var store:int = venues.inside(hero.position)
	if store>=0: zone=venues.ENTRIES[store].name
	if area != zone:
		area = zone
		say(area if area else "103동 주차장")
	var lines := PackedStringArray()
	if hero.driving: lines.append(fleet.dashboard())
	elif kit.weapon in Inventory.GUNS:
		lines.append("%s    %02d  /  %02d" % [kit.LABELS[kit.weapon], kit.loaded[kit.weapon],kit.bag.get(kit.GUNS[kit.weapon].ammo,0)])
	if not hero.driving and kit.bag.has("grenade"):
		lines.append("H  ◈  %d" % kit.bag.grenade)
	if panel.active() and panel._view=="map":
		if Engine.get_physics_frames()%20==0:
			panel.situation.text=regional_report()
			panel.atlas.claims=shared.flags if shared.client() else world.campaign.flags()
			panel.atlas.intel=shared.map_data if shared.client() else world.campaign.intelligence(1)
			if not shared.client():panel.refresh_orders(world.campaign.choices(1,territory(hero.position)))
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
	if hero.sleep_left>0:return "N   일어나기   ×%d"%shared.care.pace
	if hero.faint>0:return "의식 회복 중"
	if hero.carried_by or hero.passenger:return "V   내려놓기"
	var source := nearby(hero)
	if not source.is_empty():
		return "E   "+source.title+("     F   선택" if source.has("slot") else "")
	if hero.position.x>=281 and Region.nearby(hero.position,main.building.district,true).has("slot"):
		return "F   보관"
	for actor in guns.people():
		if actor.trauma.down() and not actor.trauma.dead() and actor.global_position.distance_to(hero.global_position) < 2.1:
			if main.fight.punch._nearest(hero, guns.people(), true) != null:
				return "Space   밟기"
	return ""
