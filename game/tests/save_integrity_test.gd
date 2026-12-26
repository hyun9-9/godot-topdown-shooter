extends "res://tests/intercity_test.gd"
## LAN 복구본, 남문 밖 병사와 잘못된 저장 시도 뒤의 기존 슬롯을 검사한다.
func run()->void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	game=current_scene
	field=game.field
	actor=field.hero
	var home=game.building
	home.save_path="user://integrity_%s.save"%Time.get_ticks_usec()
	home.begin_journey()
	world=home.district
	game._player.set_physics_process(false)
	await ticks(10)
	actor.sleep_left=10.0
	actor.move_direction=Vector3.RIGHT
	actor._physics_process(1.0/60)
	actor.move_direction=Vector3.ZERO
	check(actor.sleep_left==0,"movement wakes sleeper")
	var soldier=game.map.patrol.guards[0]
	soldier.trauma.hp=0.0
	soldier.position=Vector3(0,0,29)
	world.journal.opened(world)
	world.journal.step(field.shared,61)
	var path:String=home.save_path
	check(FileAccess.file_exists(path+".lan") and home.save_ok,"periodic backup")
	check(home.read_slot(),"recovery without manual slot")
	home._apply_slot()
	world=home.district
	check(soldier.trauma.dead() and soldier.position.z>24,"south gate casualty preserved")
	world.life.parts=5
	home._save()
	check(home.save_ok and home.district==world,"validated without replacing live world")
	var good:=FileAccess.get_file_as_bytes(path)
	check(good.size()>500,"normal save")
	soldier.position.x=99999
	home._save()
	check(not home.save_ok and FileAccess.get_file_as_bytes(path)==good,"corrupt snapshot cannot replace last save")
	check(home.read_slot() and home.district.life.parts==5,"last valid slot readable")
	home._apply_slot()
	check(soldier.position.z>24 and absf(soldier.position.x)<1,"restored original position")
	game.queue_free()
	await ticks(7)
	print("save_integrity_test ", "PASS" if not failures else "FAIL")
	quit(int(failures>0))
