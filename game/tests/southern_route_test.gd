extends "res://tests/intercity_test.gd"
const South:=Region.South

func run()->void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	game=current_scene
	field=game.field
	actor=field.hero
	game._player.set_physics_process(false)
	game.building.begin_journey()
	world=game.building.district
	var checked:={}
	var count:=0
	for i in range(South.START,Region.COUNT,2):
		var h:=Region.lookup(i)
		if h.is_empty():continue
		count+=1
		check(Region.closest(h.at)==h and Region.closest(Region.door(i))==h,"address "+str(i))
		for slot in (4 if Region.upstairs(h) else 2):
			var a:=Region.shelf(h,slot)
			var point:=Vector3(a.x,Region.HEIGHT if slot>=2 else 0.0,a.y)
			check(Region.valid(point) and Region.nearby(point,world).get("id")==Region.key(i,slot),"floor "+str(i))
		var x:=Region.center(h.city).x
		if checked.has(h.village) or absf(h.at.x-x)>39:continue
		checked[h.village]=true
		var dir:float=1 if i%4==2 else -1
		place(Region.door(i)+Vector2(0,1.2*dir))
		await ticks(12)
		check(field.cities.houses.has(i),"loading "+str(i))
		field.key(KEY_E)
		actor.move_direction=Vector3(0,0,-dir)
		await ticks(58)
		check(field.sheltered(actor.position) and world.city_doors.has(i),"entered "+str(i))
		place(Region.shelf(h,0)+Vector2(0,dir*1.33))
		await ticks(3)
		world.kit.restore({})
		field.key(KEY_E)
		check(Region.taken(world,i,0) and Region.local_state(actor.position,world).caches.has(Region.key(i,0)),"loot "+str(i))
	check(count==319 and checked.size()==15,"all villages")
	check(District.new().restore(world.snapshot()),"village inventory restore")
	for row in 3:
		for x in range(300,4360,4):
			var z:=South.lane(row,x)
			if (x-300)%48==0:
				place(Vector2(x,z))
				await ticks(3)
			var yaw:=atan2(2.0,South.lane(row,x+1)-South.lane(row,x-1))
			for side in [-2,2]:
				check(field.fleet._free(actor,Vector3(x,0,z+side),yaw),"road "+str(Vector2(x,z)))
	# 기존 남쪽 경계를 차로 통과한다.
	var car:Dictionary=world.cars[1]
	car.p=Vector2(696,1715)
	car.yaw=PI
	place(car.p+Vector2(-1.6,0))
	await ticks(14)
	field.key(KEY_E)
	actor.move_direction=Vector3.FORWARD
	await ticks(349)
	actor.move_direction=Vector3.ZERO
	await ticks(170)
	field.key(KEY_E)
	check(car.p.y>1780 and car.hp==100 and not actor.driving,"south link")
	print("southern_route_test ",count," buildings ",checked.size()," villages ", "PASS" if not failures else "FAIL")
	quit(int(failures>0))
