extends "res://tests/intercity_test.gd"
## 도심 안의 계단은 별도 층 이동 명령 없이 충돌면을 따라 다닌다.
var upper_count:=0

func inspect_layout() -> void:
	var unique:={}
	for city_id in 10:
		var count:=0
		for index in 400:
			var h:=Region.lookup(city_id*400+index)
			if h.is_empty(): continue
			var tall:=Region.upstairs(h)
			if tall: count+=1
			for s in (4 if tall else 2):
				var at:=Region.shelf(h,s)
				var loc:=Vector3(at.x,Region.HEIGHT if s>=2 else 0.0,at.y)
				var entry:=Region.nearby(loc,world)
				var k:=Region.key(h.id,s)
				check(entry.get("id")==k and not unique.has(k),"separate storage "+k)
				unique[k]=1
				check(Region.valid(loc),"legal floor")
		check(count>0,"city has upper floors")
		print(Region.NAMES[city_id]," ",count)
		upper_count+=count
	print("upper buildings ",upper_count," total slots ",unique.size())
	check(not Region.valid(Vector3(696,3.6,450)), "reject floating road")

func walk(h:Dictionary,relative:Vector2)->bool:
	var signum:float=-1 if h.id%4<2 else 1
	for j in 360:
		var delta:=relative-Region.local_point(h,Vector2(actor.position.x,actor.position.z))
		if delta.length()<.1:
			actor.move_direction=Vector3.ZERO
			await ticks(10)
			return true
		actor.move_direction=Vector3(delta.x,0,delta.y).normalized()*signum
		await physics_frame
	actor.move_direction=Vector3.ZERO
	check(false,"blocked on way to "+str(relative)+" at "+str(actor.position))
	return false

func visit(h:Dictionary,save:bool) -> void:
	var signum:float=-1 if h.id%4<2 else 1
	place(Region.door(h.id)+Vector2(0,signum*1.35))
	await ticks(15)
	field.key(KEY_E)
	check(world.city_doors.has(h.id),"opened")
	var x:=Region.STAIR_X
	if not await walk(h,Vector2(0,4.72)): return
	if not await walk(h,Vector2(x,4.72)): return
	if not await walk(h,Vector2(x,.4)): return
	var halfway:Vector3=actor.position
	await ticks(23)
	check(halfway.y>1.3 and halfway.y<2.2 and actor.position.distance_to(halfway)<.05,"pause halfway "+str(halfway))
	if not await walk(h,Vector2(x,2.1)): return
	check(actor.position.y<halfway.y-.65,"reverse")
	if not await walk(h,Vector2(x,-4.32)): return
	check(absf(actor.position.y-Region.HEIGHT)<.1,"ascended "+str(actor.position))
	check(field.cities.houses[h.id]._loft.visible and not field.cities.houses[h.id]._inside.visible,"storey cut")
	if not await walk(h,Vector2(-.9,-4.32)): return
	if not await walk(h,Vector2(-.9,-.72)): return
	if not await walk(h,Vector2(-4.7,-.72)): return
	check(field.nearby(actor).get("id")==Region.key(h.id,2),"upper cabinet")
	world.kit.restore({})
	if save:
		var k:=Region.key(h.id,2)
		var before:int=world.life.bandage
		check(field.key(KEY_F) and field.panel.active() and field.panel._view=="shelf","select shelf")
		check(not world.caches.has(k) and not world.kit.bag.has("medkit"),"preview leaves stock intact")
		field.panel._pick("medkit")
		check(world.kit.bag.get("medkit")==1 and not Region.taken(world,h.id,2) and world.life.bandage==before,"take only a medkit")
		field.panel._pick("bandage")
		check(world.life.bandage==before+1,"single bandage")
		var mirror:=District.new()
		check(mirror.restore(world.snapshot()) and mirror.caches[k]==world.caches[k],"partial save")
		field.panel._pick("all")
		check(not field.panel.active() and world.kit.bag.get("medkit")==1,"empty shelf closes")
	else:
		field.key(KEY_E)
	check(Region.taken(world,h.id,2) and not Region.taken(world,h.id,0),"independent stock")
	check(Region.local_state(actor.position,world).caches.has(Region.key(h.id,2)),"nearby sync")
	if save:
		check(field.key(KEY_F) and field.storing,"open empty storage")
		field.panel._pick("medkit")
		field.panel._pick("bandage")
		field.panel.close()
		check(not world.kit.bag.has("medkit") and not Region.taken(world,h.id,2),"put items")
		var block=game.building
		block.save_path="user://upper.save"
		var here:Vector3=actor.position
		block._save()
		check(block.read_slot(),"loadable")
		place(Vector2(51,41))
		await ticks(4)
		block._apply_slot()
		world=block.district
		await ticks(15)
		check(actor.position.distance_to(here)<.12 and not Region.taken(world,h.id,2),"loaded upper floor "+str(actor.position))
		field.key(KEY_F)
		field.panel._pick("medkit")
		check(world.kit.bag.get("medkit")==1 and not Region.taken(world,h.id,2),"supplies left after restore")
		field.panel._pick("all")
		check(Region.taken(world,h.id,2),"recovered items")
		var copy:=District.new()
		check(copy.restore(world.snapshot()),"restore")
		copy.die(0,here)
		check(District.new().restore(copy.snapshot()),"death upstairs")
	if not await walk(h,Vector2(-.9,-.72)): return
	if not await walk(h,Vector2(-.9,-4.32)): return
	if not await walk(h,Vector2(x,-4.32)): return
	if not await walk(h,Vector2(x,4.7)): return
	check(absf(actor.position.y)<.1,"descended")
	if not await walk(h,Vector2(0,4.7)): return
	if not await walk(h,Vector2(0,7.3)): return
	check(not field.sheltered(actor.position),"walk out")
	print("walked both directions ",h.id)

func run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	game=current_scene
	field=game.field
	actor=field.hero
	game._player.set_physics_process(false)
	game.building.begin_journey()
	world=game.building.district
	inspect_layout()
	await visit(Region.lot(2,-1,-1,3),true)
	await visit(Region.lot(5,0,0,0),false)
	print("upper_storey_test ", "PASS" if failures==0 else "FAIL")
	quit(int(failures>0))
