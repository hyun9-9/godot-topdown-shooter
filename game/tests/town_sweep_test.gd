extends "res://tests/intercity_test.gd"
## 시내 경비의 현관 통과, 옥내 수색, 계단 왕복. 실제 문과 60Hz 이동을 쓴다.
func run()->void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	game=current_scene
	field=game.field
	actor=field.hero
	game._player.set_physics_process(false)
	game.building.begin_journey()
	world=game.building.district
	for city_id in 10:
		var lot:=Region.lookup(city_id*400+220)
		place(lot.at+Vector2(0,-8))
		await ticks(4)
		var roof=field.cities.houses[lot.id]._roof
		check(roof.get_child_count()>=2,"landmark "+Region.NAMES[city_id])
		for batch in roof.get_children():
			var multi:MultiMesh=batch.multimesh
			for i in multi.instance_count:
				var size:=multi.get_instance_transform(i).basis.get_scale()
				check(size.x>0 and size.y>0 and size.z>0,"positive dimensions")
	var south:=Region.lot(0,0,0,2)
	place(south.at-Vector2(0,6.54))
	await ticks(8)
	check(not field.cities.houses[south.id]._upper.visible,"alley rear occlusion")
	var h:Dictionary
	var chosen:Dictionary={}
	for i in 10:
		for x:int in [-1,0]:
			h=Region.lot(i,x,0 if i%2 else -1,(2 if i%2 else 0)+(1 if x<0 else 0))
			if Region.upstairs(h):chosen=h
	check(not chosen.is_empty(),"at least one tall house on patrol")
	if not chosen.is_empty():
		h=chosen
		var signum:=1 if h.id%4>=2 else -1
		var origin:=Vector3(h.at.x,0,h.at.y+15*signum)
		place(h.at)
		await ticks(6)
		var guard=field.watch.guards[7+h.city]
		guard.reset()
		guard.position=origin
		guard.set_physics_process(false)
		guard.sweep.update(guard,h.city,world,field.cities)
		check(guard.sweep.door<0,"closed door")
		world.city_doors[h.id]=true
		field.cities.changed()
		await ticks(3)
		guard.sweep.update(guard,h.city,world,field.cities)
		check(guard.sweep.door==h.id,"began from road")
		var rise:=0
		var fall:=0
		var top:=false
		var closed:=false
		var bad:=false
		for tick in 3500:
			var old:Vector3=guard.position
			guard.sweep.update(guard,h.city,world,field.cities)
			guard._decide(1.0/60)
			if guard.state==guard.State.SEARCH:guard._search_around(1.0/60)
			elif guard.state==guard.State.RETURN:guard._return_to_route(1.0/60)
			else:break
			var p:Vector3=guard.position
			if not Region.valid(p) or p.distance_to(old)>.12:bad=true
			if p.y>old.y+.001:rise+=1
			if p.y<old.y-.001:fall+=1
			if p.y>3.5:
				top=true
				if not closed:
					world.city_doors.erase(h.id)
					closed=true
		print("steps ",rise," ",fall," last ",guard.position," home ",origin)
		check(rise>80 and fall>80 and top and not bad,"continuous stair use")
		check(guard.position.distance_to(origin)<.06 and world.city_doors.has(h.id),"exit and resume")
	game.queue_free()
	await ticks(6)
	print("town_sweep_test ", "PASS" if failures==0 else "FAIL")
	quit(int(failures>0))
