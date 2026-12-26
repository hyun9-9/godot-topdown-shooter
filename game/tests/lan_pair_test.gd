extends SceneTree
## 서로 다른 HOME에서 -- --loopback host 와 -- --loopback guest 로 실행한다.
var game
var failures := 0
var room
var house

func _initialize():
	run.call_deferred()

func verify(ok: bool, title: String):
	print(title," ",ok)
	if not ok:
		failures += 1

func ticks(times: int):
	for i in times:
		await physics_frame

func until(condition: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + int(seconds*1000)
	while not condition.call() and Time.get_ticks_msec() < end:
		await physics_frame
	return condition.call()

## 같은 보급함을 세 명이 동시에 열어도 장비는 한 번만 지급한다.
func full_room(host: bool) -> void:
	var panel = game.field.panel
	panel.port=30752
	panel.keep_survivor=false
	panel.faction=1 if host else 2
	var observed := {}
	room.world_received.connect(func(data):
		for key in ["arc","blast","npc","shot","impact","swing","contact"]:
			if data.has(key): observed[key]=true)
	game.field.shared.connect_room("host" if host else "join")
	if host: print("WAIT_GUEST")
	verify(await until(func():return room.online() and room.avatars.size()==4,32),"four members")
	if room.avatars.size()!=4:
		return
	if host:
		var i := 0
		for id in game.field.shared.guests:
			room.avatars[id].position=Vector3(0.45+0.78*i,0,14.13)
			i+=1
		await until(func():return not game.field.remaining("start"),8)
		await ticks(56)
		var received := 0
		for guest in game.field.shared.guests.values():
			received+=int(guest.kit.bag.has("pipe"))
		verify(received==1,"one winner")
		# 실제 휘두르기와 접촉, 발사와 탄착, 수류탄 궤적과 폭발을 전달한다.
		var hero=house.resident
		hero.position=Vector3(0,0,28)
		hero.rotation.y=-PI/2
		var foe=game.field.watch.guards[0]
		foe.set_physics_process(false)
		foe.position=Vector3(0.73,0,28)
		game.field.fire()
		await ticks(32)
		verify(foe.trauma.hp<100,"host punch")
		var bag=house.district.kit
		bag.recover({"bag":{"grenade":1,"pistol":1,"9mm":1}})
		bag.equip("pistol")
		bag.reload()
		game.field.fire()
		await ticks(27)
		verify(bag.loaded.pistol==0,"host shot")
		game.field.key(KEY_H)
		await ticks(170)
		# 테스트에서만 서버를 강제 종료해 클라이언트 정리를 본다.
		room._end("test end")
		verify(house.district.depot.get("pipe")==1,"shared depot once")
	else:
		verify(await until(func():return house.resident.position.z>13.93 and house.resident.position.distance_to(game.field.START)<1.22,9),"in reach")
		room.action("interact")
		verify(await until(func():return not game.field.remaining("start"),8),"empty case")
		verify(await until(func():return observed.has("blast"),13),"blast arrived")
		print("events ",observed)
		verify(observed.has_all(["arc","blast","npc","shot","impact","swing","contact"]),"combat events")
		verify(await until(func():return not room.online(),16),"end room")
		verify(room.avatars.size()==1,"local game restored")


func run():
	var args := OS.get_cmdline_user_args()
	if not "--loopback" in args or not ("host" in args or "guest" in args):
		print("lan_pair_test requires -- --loopback host or guest")
		quit()
		return
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	await ticks(4)
	game=current_scene
	room=game.room
	house=game.building
	house.save_path="user://lan_pair_%d.save"%OS.get_process_id()
	var panel = game.field.panel
	panel.port=30746
	panel.keep_survivor=false
	if "full" in args:
		await full_room("host" in args)
	elif "host" in args:
		panel.faction=1
		game.field.shared.connect_room("host")
		verify(room.hosting(),"host")
		print("WAIT_GUEST")
		if await until(func():return room.avatars.size()==2,24):
			var id: int = game.field.shared.guests.keys()[0]
			verify(room.factions[id]==2 and room.factions[1]==1,"peer origin")
			var guest = game.field.shared.guests[id]
			var actor = room.avatars[id]
			actor.position=Vector3(1.12,0,13.61)
			var claimed := await until(func():return guest.kit.bag.has("pipe"),10)
			verify(claimed,"host allocated tool case")
			verify(not game.field.remaining("start") and not house.district.kit.bag.has("pipe"),"one allocation")
			verify(await until(func():return guest.kit.weapon=="pipe",6),"remote equip")
			verify(await until(func():return actor.position.distance_to(Vector3(1.12,0,13.61))>0.6,6),"remote movement")
			verify(await until(func():return house.district.bundles.size()==1,6),"remote drop")
			if not house.district.bundles.is_empty():
				house.resident.position=house.district.bundles.keys()[0]+Vector3.RIGHT*0.60
				game.field.key(KEY_E)
				verify(house.district.kit.bag.get("gloves")==1 and not guest.kit.bag.has("gloves"),"guest to host handover")
			await ticks(40)
			var started:=Time.get_ticks_msec()
			room.mark_combat(1.0)
			verify(not room.leave() and room.online(),"leave blocked")
			game._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
			verify(room.online() and not auto_accept_quit,"window close blocked")
			# 전투 잠금은 실제 시간으로 잰다. 피격됐다면 마지막 피격부터 다시 센다.
			verify(await until(func():return not room.in_combat(1),10),"combat ended")
			verify(Time.get_ticks_msec()-started>=1000,"full combat lock")
			verify(room.leave() and auto_accept_quit,"host ends")
			verify(house.district.depot.get("pipe")==1,"equipment returned")
			verify(FileAccess.file_exists(house.save_path) and house.read_slot() and house.district.depot.get("pipe")==1,"host saved including guest bag")
		else:
			verify(false,"no client")
	else:
		panel.faction=2
		game.field.shared.connect_room("join")
		verify(await until(func():return room.online() and room.avatars.size()==2,12),"connected")
		if room.online():
			verify(await until(func():return house.resident.position.distance_to(Vector3(1.12,0,13.61))<0.37,5),"server correction")
			room.action("interact")
			verify(await until(func():return house.district.kit.bag.has("pipe"),7),"received loot")
			room.action("use_pipe")
			verify(await until(func():return house.district.kit.weapon=="pipe",5),"equip")
			Input.action_press("move_back")
			await ticks(38)
			Input.action_release("move_back")
			room.action("use_drop_gloves")
			verify(await until(func():return not house.district.kit.bag.has("gloves"),6),"gloves gone")
			verify(await until(func():return not room.online(),15),"host disconnect")
			verify(room.avatars.size()==1,"standalone")
	if room.online():room._end()
	game.queue_free()
	await ticks(8)
	print("lan_pair_test ","PASS" if not failures else "FAIL")
	quit(1 if failures else 0)
