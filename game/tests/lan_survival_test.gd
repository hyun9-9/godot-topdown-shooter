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
	house.save_path = "user://survival_test.save"
	field.panel.port = 30784
	if "host" in args:
		await _host()
	else:
		await _guest()
	if room.online():
		room._end()
	game.queue_free()
	for i in 8:
		await physics_frame
	print("lan_survival_test ", "PASS" if fail == 0 else "FAIL")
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
	var client:Dictionary=field.shared.guests[id]
	var old:int=d.kinship.current(client.owner)
	var h:=Region.lot(9,-1,-1,3)
	field.hero.position=Vector3(h.at.x-.86,.01,h.at.y)
	other.position=field.hero.position+Vector3.RIGHT
	d.life.fatigue=.7
	client.life.fatigue=.6
	client.life.food=2
	client.kit.bag["knife"]=1
	check(await until(func():return other.sleep_left>0),"guest sleeps")
	check(field.shared.care.pace==1,"one awake, normal speed")
	field.key(KEY_N)
	check(await until(func():return field.shared.care.pace==8 and d.life.fatigue<.65),"sleep together")
	await create_timer(.82).timeout
	field.shared.blast(other.position)
	check(other.sleep_left==0 and field.hero.sleep_left==0 and field.shared.care.pace==1,"blast wakes both")
	other.health.apply(77,Vector3.RIGHT)
	d.life.bandage=1
	check(client.life.bleeding,"injured guest")
	field.key(KEY_B)
	check(d.life.bandage==0 and not client.life.bleeding,"one bandage for teammate")
	field.key(KEY_V)
	check(other.carried_by==1 and field.hero.passenger==id and other.collision_layer==0,"picked up")
	var base:Vector3=field.hero.position
	await create_timer(1.3).timeout
	check(other.position.distance_to(field.hero.position)<.2,"carried to same place")
	check(field.hero.position.distance_to(base)<.14,"no collision drift")
	field.key(KEY_V)
	check(other.position.distance_to(field.hero.position)>.65 and other.collision_layer==2,"safe drop")
	check(not other.carried_by and not field.hero.passenger,"put down")
	other.health.apply(200,Vector3.ZERO,false)
	check(await until(func():return d.remains.size()==1),"dropped backpack")
	check(await until(func():return other.health.is_alive() and client.origin==1),"guest chose another origin")
	check(client.kit.bag.is_empty() and client.life.food==0 and other.position.x>3800,"empty handed in Baegun")
	check(not d.kinship.records[old].active and d.kinship.current(client.owner)!=old,"family succession")
	check(d.remains.size()==1 and d.remains.values()[0].bag.knife==1,"only one drop")
	await create_timer(1.65).timeout
	room.mark_peer_combat(id,3)
	field.shared.publish(id,"drop")
	check(await until(func():return room._stranded.has(id)),"combat quit leaves avatar")
	check(room.avatars.has(id),"not invulnerable")
	check(await until(func():return not room.avatars.has(id)),"departed after lock")
	room.leave()

func _guest()->void:
	field.shared.connect_room("join")
	if not await until(func():return room.online()):
		check(false,"join")
		return
	check(await until(func():return field.indoors(field.hero.position) and house.district.life.food==2),"guest reached clinic")
	field.key(KEY_N)
	check(await until(func():return field.shared.care.pace==8),"shared sleep clock")
	check(await until(func():return field.hero.carried_by==1),"patient state")
	check(await until(func():return not field.hero.health.is_alive()),"death")
	field.key(KEY_2)
	check(await until(func():return field.hero.health.is_alive() and field.hero.position.x>3800 and house.district.factions.origin==1),"new military life")
	await create_timer(1.9).timeout
	room._end()
