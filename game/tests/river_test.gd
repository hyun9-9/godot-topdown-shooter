extends "res://tests/intercity_test.gd"
const Geo:=Region.Geography

func topology()->void:
	var layouts:={}
	var alleys:=0
	for i in 10:
		var roads:=Geo.grid(i)
		var edges:={}
		for link in roads:
			var a:=Vector2i(link[0],link[1])
			var b:=a+(Vector2i.DOWN if link[2] else Vector2i.RIGHT)
			if not edges.has(a): edges[a]=[]
			if not edges.has(b): edges[b]=[]
			edges[a].append(b)
			edges[b].append(a)
		var queue:=[Vector2i.ZERO]
		var visited:={}
		while not queue.is_empty():
			var point:Vector2i=queue.pop_back()
			if visited.has(point): continue
			visited[point]=true
			queue.append_array(edges[point])
		check(visited.size()==121,"connected "+Region.NAMES[i])
		layouts[hash(roads)]=true
		alleys+=220-roads.size()
	check(layouts.size()==10,"distinct roads")
	print("connected 1210 junctions, ",alleys," walkable lanes")
	for i in 5:
		var x:=Geo.bridge_x(i)
		var z:=Geo.river(x)
		check(Geo.on_water(Vector2(x+12,z)) and not Geo.on_water(Vector2(x,z)),"bridge water")
		var dry:=Geo.dry(Vector2(x+40,z),1.5)
		check(not Geo.on_water(dry,1.5),"safe old location")

func bridges()->void:
	# 강변도로의 양쪽 차로를 실제 차량 충돌체로 3m 간격 검사한다.
	var failures_before:=failures
	for x in range(696,3961,3):
		var z:=Geo.riverside(x)
		if (x-696)%48==0:
			place(Vector2(x,z))
			await ticks(2)
		var yaw:=atan2(2.0,Geo.riverside(x+1)-Geo.riverside(x-1))
		for lane in [-2.0,2.0]:
			check(field.fleet._free(actor,Vector3(x,0,z+lane),yaw),"river road "+str(Vector2(x,z+lane)))
	print("river road obstructions ",failures-failures_before)
	for i in 5:
		var x:=Geo.bridge_x(i)
		var z:=Geo.river(x)
		place(Vector2(x,z-32))
		await ticks(10)
		var space=actor.get_world_3d().direct_space_state
		for track in [-2.25,0,2.25,12.0]:
			var a:=Vector3(x+track,.37,z-35)
			var hit:Dictionary=space.intersect_ray(PhysicsRayQueryParameters3D.create(a,a+Vector3.BACK*70,1))
			check(hit.is_empty()==(track!=12.0),"surface "+Geo.BRIDGES[i])
		check(Surface.at(space,Vector3(x,0,z))==&"concrete","deck")
		# 실제 차체 크기로 양쪽 차로를 끝까지 쓸어 본다.
		for lane in [-2.2,2.2]:
			for meter in range(-38,39):
				check(field.fleet._free(actor,Vector3(x+lane,0,z+meter),PI),"road blocked "+Geo.BRIDGES[i]+" "+str(meter))
		var d:=Vector2(x+17,z-24)
		place(d)
		actor.move_direction=Vector3.BACK
		await ticks(130)
		check(actor.position.z<z-20.9 and actor.position.z>z-23,"bank "+str(actor.position))
		print(Geo.BRIDGES[i]," ",Vector2(x,z))
	# 속도와 연료, 충돌을 그대로 둔 채 남천교를 남쪽으로 횡단한다.
	var center:=Vector2(Geo.bridge_x(2),Geo.river(Geo.bridge_x(2)))
	var row:Dictionary=world.cars[3]
	row.p=center+Vector2(1.9,-40)
	row.yaw=PI
	place(row.p+Vector2(-1.67,0))
	await ticks(17)
	field.key(KEY_E)
	check(actor.driving,"enter")
	actor.move_direction=Vector3.FORWARD
	await ticks(321)
	actor.move_direction=Vector3.ZERO
	await ticks(179)
	field.key(KEY_E)
	check(row.hp==100 and row.p.y>center.y+34 and not actor.driving,"crossed "+str(row))
	print("car crossing ",row)

func run()->void:
	topology()
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	game=current_scene
	field=game.field
	actor=field.hero
	game._player.set_physics_process(false)
	game.building.begin_journey()
	world=game.building.district
	await bridges()
	print("river_test ", "PASS" if failures==0 else "FAIL")
	quit(int(failures>0))
