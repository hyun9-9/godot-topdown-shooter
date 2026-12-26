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
	house.save_path = "user://journey_test.save"
	field.panel.port = 30786
	if "host" in args:
		await _host()
	else:
		await _guest()
	if room.online():
		room._end()
	game.queue_free()
	for i in 8:
		await physics_frame
	print("lan_journey_test ", "PASS" if fail == 0 else "FAIL")
	quit(int(fail > 0))


func _host() -> void:
	field.shared.connect_room("host")
	print("WAIT_GUEST")
	if not await until(func(): return room.avatars.size()==2,28):
		check(false,"guest timeout")
		return
	var id:int=field.shared.guests.keys()[0]
	var other=room.avatars[id]
	var d=house.district
	var guest:Dictionary=field.shared.guests[id]
	var car:Dictionary=d.cars[10]
	var fleet=field.fleet
	var start:Vector2=car.p
	game._player.set_physics_process(false)
	field.hero.position=Vector3(start.x,.01,start.y+1.63)
	other.position=Vector3(start.x,.01,start.y-1.63)
	check(await until(func():return field.nearby(field.hero).get("id")=="drive"),"driver door")
	field.key(KEY_E)
	check(await until(func():return fleet.riders.get(id)==10 and fleet.drivers.get(10)==1),"guest rides with driver")
	# 방장과 손님의 블록 생성 프레임이 달라도 승차 상태가 한 차례는 왕복하도록 한다.
	await create_timer(.65).timeout
	field.hero.move_direction=Vector3.FORWARD
	check(await until(func():return car.p.x>start.x+4),"driver moved")
	check(field.hero.position.distance_to(other.position)<.16,"rider follows")
	field.key(KEY_E)
	check(field.hero.driving,"no jumping out")
	field.hero.move_direction=Vector3.ZERO
	check(await until(func():return absf(fleet.speeds.get(10,0))<.1),"stopped")
	car.fuel=0.0
	d.life.parts=1
	field.key(KEY_E)
	check(fleet.drivers.get(10)==id and fleet.riders.is_empty(),"passenger takes wheel")
	check(fleet.nearby(field.hero).get("id")=="drive","driver outside can service occupied car")
	field.key(KEY_E)
	check(car.fuel==fleet.FULL and d.life.parts==0 and not field.hero.driving,"repair used one part")
	check(fleet.drivers.get(10)==id and fleet.riders.is_empty(),"repair preserves driver")
	check(fleet.nearby(field.hero).get("id")=="ride","ride available after repair")
	check(await until(func():return not other.driving),"guest left car")
	check(not field.hero.driving and fleet.drivers.is_empty(),"empty parked vehicle")
	var h:=Region.lot(9,-1,-1,0)
	field.hero.position=Vector3(h.at.x,.01,h.at.y)
	other.position=field.hero.position+Vector3.LEFT
	guest.life.hunger=.8
	d.life.hunger=.8
	d.life.water=1
	d.life.food=1
	await create_timer(.42).timeout
	field.key(KEY_I)
	check(field.panel.recipe.has("cook"),"kitchen menu")
	field.panel._pick("cook")
	field.panel.close()
	check(d.life.food==0 and d.life.water==0 and d.pots.has(h.id),"ingredients spent once")
	check(await until(func():return guest.life.hunger<.4),"guest ate")
	field.key(KEY_I)
	field.panel._pick("serve")
	field.panel.close()
	check(not d.pots.has(h.id) and d.life.hunger<.4,"host ate last portion")
	await create_timer(1.3).timeout
	room.leave()

func _guest()->void:
	field.shared.connect_room("join")
	if not await until(func():return room.online()):
		check(false,"join")
		return
	check(await until(func():return field.nearby(field.hero).get("id")=="ride"),"vehicle waiting")
	room.action("interact")
	check(await until(func():return field.hero.driving and not field.fleet.riders.is_empty()),"client in rider seat")
	check(await until(func():return field.fleet.drivers.get(10)==room.multiplayer.get_unique_id()),"client takes wheel")
	var mine:int=room.multiplayer.get_unique_id()
	field.shared.receive({"cars":field.fleet.packet(),"serial":0,"seats":{10:1},"riders":{mine:10},"speeds":{10:0.0}})
	check(field.fleet.drivers.get(10)==mine,"ignore stale seat state")
	room.action("interact")
	check(await until(func():return not field.hero.driving),"client exits vehicle")
	check(await until(func():return field.kitchen().has("wait")),"cooking in progress")
	field.key(KEY_I)
	check(await until(func():return field.panel.recipe.has("serve"),18),"shared pot ready")
	field.panel._pick("serve")
	check(await until(func():return house.district.life.hunger<.4),"meal confirmed")
	field.panel.close()
	check(await until(func():return not room.online()),"room closed")
