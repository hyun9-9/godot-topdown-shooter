extends SceneTree
## 주차장 바깥부터 건물과 교량을 잇는 실제 이동, 보급과 저장 복원을 검사한다.
const District := preload("res://src/neighborhood/district.gd")
var errors := 0
var p
var f
var game
var house
var world

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool, label:String):
	if not ok:
		printerr("FAIL ", label)
		errors += 1

func ticks(n):
	for i in n: await physics_frame

func buildings():
	for i in 8:
		var door:Dictionary=f.venues.ENTRIES[i]
		p.position=door.door+door.normal*1.12
		p.velocity=Vector3.ZERO
		p.move_direction=-door.normal
		await ticks(35)
		check(f.venues.inside(p.position)<0,"door closed "+door.name)
		var thing:Dictionary=f.nearby(p)
		check(thing.get("id")=="door","door handle "+door.name)
		f.key(KEY_E)
		check(world.gates[i],"open "+door.name)
		await ticks(36)
		check(f.venues.inside(p.position)==i,"enter "+door.name)
		p.move_direction=Vector3.ZERO
		p.velocity=Vector3.ZERO
		p.position=door.shelf
		await ticks(4)
		check(f.nearby(p).get("site")==i,"shelf "+door.name)
		f.key(KEY_E)
		check(world.caches.has("room_%d"%i),"loot "+door.name)
		var count:int=world.life.food+world.life.water+world.life.parts+world.life.bandage
		f.key(KEY_E)
		check(count==world.life.food+world.life.water+world.life.parts+world.life.bandage,"no duplication "+door.name)
		print("checked ",door.name,"  ",p.position)
		p.position=door.door
		await ticks(2)
		f.key(KEY_E)
		check(world.gates[i],"cannot close on player")
		p.position=door.door+door.normal*1.2
		await ticks(2)
		f.key(KEY_E)
		check(not world.gates[i],"close "+door.name)
	world.gates[3]=true

func routes():
	var east=f.borough
	check(east.supplies.size()>=60,"supplies")
	for z in [87,134,42]:
		p.position=Vector3(37,0,z)
		p.velocity=Vector3.ZERO
		p.wants_run=true
		p.move_direction=Vector3.RIGHT
		for i in (6200 if z==42 else 310):
			await physics_frame
			if p.position.x>=(271.0 if z==42 else 47.0) or p.position.y< -1: break
		print("route ",z," end ",p.position)
		check(p.position.x>=(271.0 if z==42 else 47.0),"through gate "+str(z))
		p.move_direction=Vector3.ZERO
		p.wants_run=false
		await ticks(5)
	var reached:=0
	for i in east.supplies.size():
		var at:Vector3=east.supplies[i]
		p.position=at+Vector3.FORWARD*0.86
		p.position.y=east.ground(p.position.x,p.position.z)+0.02
		p.velocity=Vector3.ZERO
		await ticks(4)
		if f.nearby(p).get("east")!=i:
			printerr("unreachable ",i," ",p.position)
			continue
		reached+=1
		if i%12==0:
			f.key(KEY_E)
			check(world.caches.has("east_%d"%i),"supply "+str(i))
	check(reached==east.supplies.size(),"landmarks %d"%reached)
	p.position=Vector3(220,east.ground(220,143),143)
	await ticks(10)
	world.life.parts+=2
	world.life.food+=3
	f.key(KEY_M)
	check(f.panel.active() and f.panel._view=="map","map")
	f.select("found")
	f.panel.close()
	check(world.contested,"local campaign")
	house._save()
	check(house.read_slot(),"load from mountain")
	var copy := District.new()
	check(copy.restore(world.snapshot()) and copy.gates[3] and copy.contested and copy.restock==world.restock,"territory and shelves")
	var bad:Dictionary=world.snapshot()
	bad.gates[4]=0
	check(not copy.restore(bad),"reject broken door array")
	world.die(0,p.position)
	check(copy.restore(world.snapshot()) and copy.campaign.players[0].org==-1,"mountain body and succession")

func run():
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	await ticks(5)
	game=current_scene
	f=game.field
	p=f.hero
	house=game.building
	house.save_path="user://frontier-test.save"
	house.begin_journey()
	world=house.district
	game._player.set_physics_process(false)
	for npc in f.shared.street(): npc.set_physics_process(false)
	await buildings()
	await routes()
	var gear = preload("res://src/neighborhood/inventory.gd").new()
	check(gear.chill(1.0,1.0)>gear.chill(0.0,0.0),"rain exposure")
	gear.recover({"bag":{"uniform_jacket":1}})
	var carried:float=gear.chill(1.0,1.0)
	gear.equip("uniform_jacket")
	check(gear.chill(1.0,1.0)<carried,"insulation worn")
	var wet:=false
	var hour:int=f.weather.hour()
	for i in range(120,1800,15):
		f.weather.update(i,4107,p.position,false,1)
		if f.weather.rain>.5: wet=true
	check(wet and f.weather.hour()!=hour,"time and rain")
	game.queue_free()
	await ticks(8)
	print("frontier_test ", "FAIL" if errors else "PASS")
	quit(int(errors>0))
