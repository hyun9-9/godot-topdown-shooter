extends SceneTree
## 외곽 보급, 사망 계승, 총탄·폭발과 밟기를 본편 장면에서 검사한다.
const District := preload("res://src/neighborhood/district.gd")
const Kit := preload("res://src/neighborhood/inventory.gd")
const Surface := preload("res://src/audio/surface.gd")
var errors := 0
var main
var home
var player
var field

func _initialize():
	start.call_deferred()

func check(ok: bool, label: String):
	if not ok:
		errors+=1
		printerr("FAIL ",label)

func wait_ticks(count: int):
	for _i in count:
		await physics_frame

func press(code: Key):
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.physical_keycode=code
		key.keycode=code
		key.pressed=down
		Input.parse_input_event(key)
		Input.flush_buffered_events()

func council():
	var d := District.new()
	d.start(73)
	for item in ["food","water","bandage","parts"]:
		d.life[item] = 25
	var f = d.factions
	f.command(d,"found")
	check(f.is_leader(d),"found")
	for i in 9: f.command(d,"recruit")
	f.command(d,"raid")
	check(f.rivals[0].state == "전쟁","war")
	f.command(d,"truce")
	check(f.rivals[0].state == "휴전","truce")
	f.command(d,"merge")
	check(f.rivals[0].state == "통합" and d.relations["방위대"]=="흡수","merge")
	d.advance(181.0,false,false)
	check(f.waves==1,"war time")
	d.kit.loot("guard",12)
	d.kit.equip("rifle")
	d.kit.reload()
	var rounds: int=d.kit.loaded.rifle
	d.die(0,Vector3(4,0,72))
	d.rebirth()
	check(f.group.leader==-1 and d.kit.bag.is_empty() and d.people.size()==2,"succession")
	var copy := District.new()
	check(copy.restore(d.snapshot()),"restore succession")
	d.recover(d.bodies[0])
	d.recover(d.bodies[0])
	check(d.kit.bag.get("556")==rounds and d.kit.bag.get("rifle")==1,"body recovery once")
	var broken:=d.snapshot()
	broken.kit.loaded.rifle = 150
	check(not copy.restore(broken),"malformed magazine")
	var old:=d.snapshot()
	for key in ["kit","factions","caches"]: old.erase(key)
	check(copy.restore(old) and copy.kit.bag.is_empty(),"old slot")
	var bag:=Kit.new()
	bag.recover({"bag":{"pack":1,"carrier_vest":1,"pouches":1,"helmet":1,"rifle":1,"556":29}})
	for item in ["pack","carrier_vest","pouches","helmet","rifle"]:bag.equip(item)
	check(bag.capacity()==26 and bag.protection()>=0.39,"backpack + armor")
	bag.reload()
	check(bag.shoot() and bag.loaded.rifle==28,"30 round rifle")
	bag.drop("rifle")
	check(bag.bag["556"]==28 and bag.weapon=="fist","drop safely")

func fight():
	var guard = main.map.patrol.guards[0]
	guard.position=Vector3(-9,0,13.08)
	player.position=guard.position-Vector3.RIGHT*0.38
	player.rotation.y=-PI/2
	guard.rotation.y=PI/2
	for i in 4: guard.assaulted(player,true)
	await wait_ticks(35)
	press(KEY_SPACE)
	await wait_ticks(9)
	check(guard.trauma.hp==30 and player.stamina<1.0,"stomp windup")
	player.position.z-=2.2
	await wait_ticks(41)
	check(guard.trauma.hp==30,"moving away cancels")
	player.position=guard.position-Vector3.RIGHT*0.35
	press(KEY_SPACE)
	await wait_ticks(20)
	check(guard.trauma.hp==6 and player.get_node("Model").hit_hold>0,"stomp hold")
	await wait_ticks(34)
	press(KEY_SPACE)
	await wait_ticks(26)
	check(guard.trauma.dead(),"finish downed")
	press(KEY_E)
	check(home.district.kit.bag.has("rifle"),"dead guard yields weapon")

func trips():
	main.restart()
	player.position=Vector3(0.53,0,13.12)
	press(KEY_E)
	press(KEY_I)
	check(field.panel.active() and home.district.kit.bag.get("grenade")==1,"kit from case")
	field.select("pipe")
	field.select("gloves")
	press(KEY_I)
	check(field.hand.equipped=="pipe" and player.armor>0 and not field.panel.active(),"equip via bag")
	press(KEY_E)
	check(home.district.kit.bag.pipe==1,"no duplication")
	for i in field.land.supplies.size():
		var p: Vector3=field.land.supplies[i]
		player.position=p-Vector3.RIGHT*signf(p.x)
		await wait_ticks(2)
		var source: Dictionary = field.nearby(player)
		check(source.get("index")==i,"accessible case %d" % i)
		if i==0:
			press(KEY_E)
	var space=player.get_world_3d().direct_space_state
	for pair in [[Vector3(0,0,33),"concrete"],[Vector3(5,0,81),"grass"],[Vector3(0,0,130),"gravel"],[Vector3(0,0,151),"wood"]]:
		check(Surface.at(space,pair[0])==pair[1],"surface "+pair[1])
	player.position=Vector3(0,0,72)
	await wait_ticks(3)
	press(KEY_I)
	field.select("pistol")
	press(KEY_I)
	press(KEY_R)
	await wait_ticks(10)
	check(field.kit.loaded.pistol==0,"loading delay")
	await wait_ticks(60)
	check(field.kit.loaded.pistol==12,"reload complete")
	press(KEY_I)
	field.select("drop_pipe")
	press(KEY_I)
	await wait_ticks(2)
	check(field.parcels.size()==1 and not field.kit.bag.has("pipe"),"drop on ground")
	if field.parcels.size() == 1:
		var ground = field.parcels.values()[0]
		check(ground.pieces.has("pipe") and ground.pieces.pipe.mesh.resource_name == "pipe","바닥의 쇠파이프")
	home._save()
	var loc: Vector3=player.position
	player.position=Vector3.ZERO
	check(home.read_slot(),"street slot")
	if not home._loaded.is_empty():
		home._apply_slot()
		check(loc.distance_to(player.position)<0.02 and not home.inside and field.kit.loaded.pistol==12,"outside return")
		check(not field.remaining("case_0"),"saved caches")
		check(home.district.bundles.size()==1 and not field.kit.bag.has("pipe"),"saved parcel")
		press(KEY_E)
		press(KEY_E)
		await wait_ticks(2)
		check(field.parcels.is_empty() and field.kit.bag.get("pipe")==1,"pick up once")
	var wall:=StaticBody3D.new()
	var hit:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(0.3,4.0,4.0)
	hit.shape=box
	wall.add_child(hit)
	wall.position=Vector3(1.8,1.9,72)
	main.map.add_child(wall)
	var guard=field.watch.guards[1]
	guard.set_physics_process(false)
	guard.position=Vector3(3.5,0,72)
	player.rotation.y=-PI*0.5
	await wait_ticks(5)
	field.fire()
	await wait_ticks(21)
	check(guard.trauma.hp==100 and field.kit.loaded.pistol==11,"wall blocks bullet")
	field.guns.detonate(Vector3(3.5,0.1,72),player)
	check(player.health.current==100 and guard.trauma.dead(),"blast shield")
	guard.trauma.reset()
	wall.queue_free()
	await wait_ticks(5)
	field.fire()
	await wait_ticks(18)
	check(guard.trauma.hp<100 and guard.trauma.hp>0,"player firearm")
	press(KEY_H)
	await wait_ticks(12)
	check(field.guns.live.size()==1 and not field.kit.bag.has("grenade"),"throw consumes")
	await wait_ticks(95)
	check(field.guns.live.is_empty(),"fuse")
	await wait_ticks(205)
	check(field.guns.get_child_count()==0,"cleanup")

func hike():
	main.restart()
	main._player.set_physics_process(false)
	for npc in field.watch.guards:
		npc.set_physics_process(false)
	# 103동에서 길이 막히거나 땅이 끊기지 않고 전망대에 닿는다.
	player.wants_run = true
	player.move_direction = Vector3.BACK
	for i in 3500:
		await physics_frame
		if player.position.z > 151 or absf(player.position.y) > 0.5:
			break
	print("road end ", player.position)
	check(player.position.z > 151 and absf(player.position.y)<0.5,"walk to lookout")
	player.move_direction = Vector3.ZERO
	player.wants_run = false
	await wait_ticks(10)
	var d = home.district
	d.life.parts = 2
	player.position = field.RADIO - Vector3.BACK
	press(KEY_E)
	press(KEY_E)
	check(d.relay and d.life.parts==0,"tower one use")
	var before: int = d.life.food
	for plot in field.PLOTS:
		var pt: Vector2 = plot.get_center()
		player.position = Vector3(pt.x,0,pt.y)
		press(KEY_E)
		press(KEY_E)
	check(d.life.food==before+6,"three crops")
	var returned := Kit.new()
	returned.recover({"bag":{"pistol":1,"9mm":18}})
	returned.equip("pistol")
	returned.reload()
	d.deposit(returned,{"water":2})
	var back := District.new()
	check(back.restore(d.snapshot()),"tower storage")
	check(back.harvest==d.harvest and back.relay,"outpost restoration")
	back.collect_depot(back.kit,back.life)
	back.collect_depot(back.kit,back.life)
	check(back.depot.is_empty() and back.life.water==d.life.water+2 and back.kit.bag.get("9mm")==18,"guest baggage once")
	back.relations["방위대"]="흡수"
	back.advance(back.PERIOD-back.clock+0.1,false,false)
	check(not back.relay and back.last_breach==0,"radio reinforcement")
	main._player.set_physics_process(true)


func start():
	council()
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	await wait_ticks(5)
	main=current_scene
	home=main.building
	field=main.field
	player=home.resident
	home.save_path="user://expedition_test.save"
	await fight()
	await trips()
	await hike()
	main.queue_free()
	await wait_ticks(9)
	print("expedition_test PASS" if not errors else "expedition_test FAIL %d" % errors)
	quit(1 if errors else 0)
