extends "res://tests/lan_resume_test.gd"
## 서로 다른 로컬 저장 폴더에서 -- --loopback host, guest로 실행한다.
const Region := preload("res://src/world/region.gd")


func run():
	var args := OS.get_cmdline_user_args()
	if "--loopback" not in args:
		print("use -- --loopback host or guest")
		quit()
		return
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	game = current_scene
	field = game.field
	room = game.room
	house = game.building
	house.save_path = "user://convoy_test.save"
	field.panel.port = 30787
	if "host" in args:
		await _host()
	else:
		await _guest()
	if room.online():
		room._end()
	game.queue_free()
	for i in 8:
		await physics_frame
	print("lan_convoy_test ", "PASS" if fail == 0 else "FAIL")
	quit(int(fail > 0))


func _host()->void:
	field.shared.connect_room("host")
	print("WAIT_GUEST")
	if not await until(func():return room.avatars.size()==4,38):
		check(false,"room incomplete")
		return
	var fleet=field.fleet
	var d=house.district
	var car:Dictionary=d.cars[1]
	var start:Vector2=car.p
	game._player.set_physics_process(false)
	field.hero.position=Vector3(start.x,.01,start.y+1.62)
	check(await until(func():return field.nearby(field.hero).get("id")=="drive"),"driver")
	field.key(KEY_E)
	var ids:Array=field.shared.guests.keys()
	for i in 3:
		room.avatars[ids[i]].position=Vector3(start.x+(i-1)*.92,.01,start.y-1.62)
	check(await until(func():return fleet.riders.size()==3,24),"full car")
	await create_timer(1.5).timeout
	field.hero.move_direction=Vector3.FORWARD
	check(await until(func():return car.p.x>start.x+7),"moved east")
	field.hero.move_direction=Vector3.ZERO
	check(await until(func():return absf(fleet.speeds.get(1,0.0))<.1),"brake")
	for id in ids:check(room.avatars[id].position.distance_to(field.hero.position)<.25,"rider moved")
	# 왼쪽에 벽이 있을 때도 네 명이 모두 차 밖의 서로 다른 자리에 내려야 한다.
	var wall:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(.36,2,5)
	shape.shape=box
	wall.add_child(shape)
	wall.position=field.hero.position+Vector3.UP+Vector3.LEFT.rotated(Vector3.UP,car.yaw)*1.68
	wall.rotation.y=car.yaw
	game.add_child(wall)
	await physics_frame
	await physics_frame
	fleet.park_all()
	var exits:=[]
	for person in room.avatars.values():
		var offset:Vector3=(person.position-Vector3(car.p.x,0,car.p.y)).rotated(Vector3.UP,-car.yaw)
		check(absf(offset.x)>1.3 or absf(offset.z)>2.4,"clear of parked vehicle")
		for pos:Vector3 in exits:check(person.position.distance_to(pos)>.7,"independent exit")
		exits.append(person.position)
	wall.queue_free()
	check(fleet.drivers.is_empty() and fleet.riders.is_empty(),"park all")
	await create_timer(1.5).timeout
	for i in 3:
		var h:=Region.lot([4,5,9][i],-1,-1,2)
		var p:=Region.shelf(h,0)
		room.avatars[ids[i]].position=Vector3(p.x,.01,p.y+1.33)
	check(await until(func():return ids.all(func(id):return field.shared.guests[id].kit.bag.has("disinfectant")),28),"separate cities with independent loot")
	await create_timer(1.8).timeout
	check(room.leave(),"clean shutdown")
	check(house.save_ok,"host save with all visitors")
	check(house.read_slot() and house.district.roster.records.size()==3,"all three records recoverable")
	var visited:={}
	for survivor in house.district.roster.records.values():
		var city:=Region.city_at(Vector2(survivor.at.x,survivor.at.z))
		visited[city]=true
		check(survivor.kit.bag.get("disinfectant",0)==1,"one item per survivor")
	check(visited.has_all([4,5,9]),"three saved cities")

func _guest()->void:
	field.shared.connect_room("join")
	if not await until(func():return room.online(),26):
		check(false,"offline")
		return
	check(await until(func():return field.nearby(field.hero).get("id")=="ride",25),"board")
	room.action("interact")
	check(await until(func():return field.fleet.riders.size()==3,23),"three passengers")
	check(await until(func():return not field.hero.driving,18),"disembark")
	check(await until(func():return field.nearby(field.hero).get("slot",-1)==0,23),"local shelf")
	room.action("shelf_disinfectant")
	check(await until(func():return house.district.kit.bag.has("disinfectant")),"local supplies")
	check(await until(func():return not room.online()),"closed")
