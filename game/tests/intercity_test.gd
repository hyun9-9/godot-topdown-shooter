extends SceneTree
## 실제 동부 경계와 10개 도시의 출입, 파밍, 영속 상태를 검사한다. 60Hz.
const Surface := preload("res://src/audio/surface.gd")
const Region := preload("res://src/world/region.gd")
const District := preload("res://src/neighborhood/district.gd")
const Medicine := preload("res://src/neighborhood/medicine.gd")
var game
var field
var actor
var world
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool, label:String) -> void:
	if not ok:
		printerr("FAIL ",label)
		failures+=1

func ticks(count:int) -> void:
	for i in count: await physics_frame

func place(p:Vector2) -> void:
	actor.position=Vector3(p.x,.01,p.y)
	actor.move_direction=Vector3.ZERO
	actor.velocity=Vector3.ZERO
	game._camera.snap()

func addresses() -> void:
	var ids:={}
	for i in 10:
		var kinds:={}
		for j in 400:
			var lot:=Region.lookup(400*i+j)
			if lot.is_empty(): continue
			check(not ids.has(lot.at) and Region.closest(lot.at)==lot,"unique building")
			ids[lot.at]=true
			kinds[lot.kind]=true
			for s in 2:
				var point:=Region.shelf(lot,s)
				var entry:=Region.nearby(Vector3(point.x,0,point.y),world)
				check(entry.get("id")==Region.key(lot.id,s),"storage id")
		check(kinds.size()==10,"ten building types in "+Region.NAMES[i])
	print("addresses ",ids.size()," independent shelves ",ids.size()*2)
	check(ids.size()==2794,"regional plan")

func crossing() -> void:
	place(Vector2(274,42))
	await ticks(14)
	actor.move_direction=Vector3.RIGHT
	actor.wants_run=true
	await ticks(225)
	check(actor.position.x>287 and absf(actor.position.y)<.1,"walk across old border "+str(actor.position))
	actor.wants_run=false

func city(i:int) -> void:
	# 각 도시의 중심지에서 서로 다른 업종으로 들어간다.
	var h:=Region.lot(i,-1+(i/4)%2,-1+i/8,i%4)
	var door:=Region.door(h.id)
	var side:= -1.0 if h.id%4<2 else 1.0
	place(door+Vector2(0,1.4*side))
	await ticks(11)
	check(field.territory(actor.position)==7+i,"territory")
	check(field.cities.houses.has(h.id),"streamed in "+str(h.id))
	actor.move_direction=Vector3(0,0,-side)
	await ticks(50)
	check(not field.sheltered(actor.position),"door blocks movement")
	check(field.nearby(actor).get("id")=="town_door","door prompt "+str(h.id))
	field.key(KEY_E)
	await ticks(56)
	check(world.city_doors.has(h.id) and field.sheltered(actor.position),"walk inside "+str(h.id))
	actor.move_direction=Vector3.ZERO
	var flooring := Surface.at(actor.get_world_3d().direct_space_state,actor.position)
	check(flooring==(&"wood" if h.kind in [0,7,8] else &"concrete"),"floor at "+Region.NAMES[i])
	place(door)
	await ticks(2)
	field.key(KEY_E)
	check(world.city_doors.has(h.id),"no closing on occupant")
	for s in 2:
		var p:=Region.shelf(h,s)+Vector2(0,1.33*side)
		place(p)
		await ticks(3)
		var key:=Region.key(h.id,s)
		check(field.nearby(actor).get("id")==key,"shelf "+key)
		world.kit.restore({})
		field.key(KEY_E)
		var loot:Dictionary=world.kit.snapshot()
		check(Region.taken(world,h.id,s) and not loot.bag.is_empty(),"loot "+key)
		field.key(KEY_E)
		check(world.kit.snapshot()==loot,"no second grant")
	check(field.cities.loaded.size()<=9,"bounded load")
	print(Region.NAMES[i]," ", Region.KINDS[h.kind],"  ",actor.position)

func medicine() -> void:
	var gear=world.kit
	gear.restore({"bag":{"disinfectant":2,"splint":1,"painkiller":1,"medkit":1}})
	world.life.bleeding=true
	Medicine.tick(actor,world.life,72)
	field.use_item(actor,gear,"disinfectant")
	check(gear.bag.disinfectant==2,"bleeding needs dressing")
	world.life.bleeding=false
	Medicine.tick(actor,world.life,185)
	check(world.life.medical.infection>.5,"infected")
	field.use_item(actor,gear,"disinfectant")
	check(gear.bag.disinfectant==1 and world.life.medical.infection<.1,"cleaned")
	actor.limp=.7
	actor.pain=.8
	actor.health.current=49.0
	field.use_item(actor,gear,"splint")
	field.use_item(actor,gear,"painkiller")
	check(actor.limp<=.11 and actor.pain<=.11,"support")
	field.use_item(actor,gear,"medkit")
	check(actor.health.current==89 and not gear.bag.has("medkit"),"medkit")
	check(not Medicine.valid({"medical":{"infection":INF}}),"invalid health")

func persistence() -> void:
	var here:Vector3=actor.position
	var house=game.building
	house.save_path="user://city-check.save"
	world.bundles[here]={"pack":1}
	house._save()
	check(house.read_slot(),"save in far city")
	var copy:=District.new()
	check(copy.restore(world.snapshot()),"world restored")
	check(copy.city_doors.size()==10 and copy.caches.size()>=20 and copy.life.medical==world.life.medical,"doors, inventory and treatment")
	var bad:Dictionary=world.snapshot().duplicate(true)
	bad.city_doors[4000]=true
	check(not copy.restore(bad),"reject bad door")
	world.die(0,here)
	check(copy.restore(world.snapshot()) and copy.bodies.back().pos==here,"remain in city after death")

func driving() -> void:
	# 동부 첫 차량으로 다리를 건너 기존 경계 너머의 간선도로로 진입한다.
	var first:Dictionary=world.cars[0]
	place(first.p+Vector2(0,1.62))
	await ticks(15)
	field.key(KEY_E)
	check(actor.driving, "enter eastern car")
	actor.move_direction=Vector3.FORWARD
	await ticks(1000)
	actor.move_direction=Vector3.ZERO
	await ticks(170)
	field.key(KEY_E)
	check(not actor.driving and first.p.x>330 and first.hp==100,"drive across eastern bridge "+str(first))
	check(Surface.at(actor.get_world_3d().direct_space_state,actor.position)==&"concrete","asphalt")
	place(Vector2(400,62))
	await ticks(10)
	check(Surface.at(actor.get_world_3d().direct_space_state,actor.position)==&"grass","grass")
	var car:Dictionary=world.cars[1]
	place(car.p+Vector2(-2.85,0))
	await ticks(12)
	check(field.nearby(actor).get("id")=="trunk","trunk")
	field.key(KEY_E)
	check(world.caches.has("trunk_1"),"trunk search")
	place(car.p+Vector2(0,-1.62))
	await ticks(3)
	field.key(KEY_E)
	check(actor.driving,"get in")
	var start:Vector2=car.p
	actor.move_direction=Vector3.FORWARD
	await ticks(147)
	field.key(KEY_E)
	check(actor.driving and car.p.x>start.x+12 and car.fuel<6500,"moving vehicle and exit lock "+str(car))
	actor.move_direction=Vector3.ZERO
	await ticks(155)
	field.key(KEY_E)
	check(not actor.driving and actor.get_node("Model").visible,"exit car")
	var copy:=District.new()
	check(copy.restore(world.snapshot()) and copy.cars[1]==car,"parked position saved")

func run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	game=current_scene
	field=game.field
	actor=field.hero
	game._player.set_physics_process(false)
	game.building.begin_journey()
	world=game.building.district
	await ticks(5)
	addresses()
	for npc in field.shared.street(): npc.set_physics_process(false)
	await crossing()
	await driving()
	for i in 10: await city(i)
	medicine()
	persistence()
	print("intercity_test ", "PASS" if failures==0 else "FAIL")
	quit(int(failures>0))
