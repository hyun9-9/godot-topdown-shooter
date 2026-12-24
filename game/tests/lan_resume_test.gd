extends SceneTree
## 서로 다른 로컬 저장 폴더에서 -- --loopback host, guest로 실행한다.
var game
var house
var room
var field
var fail := 0


func _initialize():
	run.call_deferred()


func until(test: Callable, timeout := 15.0) -> bool:
	var deadline := Time.get_ticks_msec()+int(timeout*1000)
	while not test.call() and Time.get_ticks_msec()<deadline:
		await physics_frame
	return test.call()


func check(ok: bool, label: String):
	print(label," ",ok)
	if not ok:
		fail+=1


func run():
	var args := OS.get_cmdline_user_args()
	if not "--loopback" in args:
		print("use -- --loopback host or guest")
		quit()
		return
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	game=current_scene
	field=game.field
	room=game.room
	house=game.building
	house.save_path="user://resume_test.save"
	field.panel.port=30771
	for turn in 2:
		if "host" in args:
			field.shared.connect_room("host")
			house.district.people.back().alive=true
			house._sync_family(0.0,true)
			print("WAIT_GUEST")
			if await until(func():return room.avatars.size()==2,28):
				var id=field.shared.guests.keys()[0]
				var remote=room.avatars[id]
				var record = field.shared.guests[id]
				if turn==0:
					remote.position=field.START+Vector3.RIGHT*0.3
					check(await until(func():return record.kit.weapon=="pipe"),"pipe equipped")
					record.life.food=2
					record.life.bandage=1
					remote.position=Vector3(7.02,0,26)
					check(await until(func():return house.district.gates[0]),"open door from peer")
					check(await until(func():return house.district.contested),"guest founded regional faction")
					remote.health.current=73.0
					record.life.water=4
					remote.position=Vector3(-1.7,0,21.5)
				else:
					check(record.kit.weapon=="pipe" and record.kit.bag.pipe==1 and record.life.water==4 and remote.health.current==73.0,"single character restored")
					check(house.district.campaign.players[1].org>=0,"restored guest membership")
					check(room.factions[id]==1 and record.owner==2,"origin and identity")
					check(remote.position.distance_to(Vector3(-1.7,0,21.5))<0.4,"position")
				await create_timer(1.4).timeout
				check(room.leave(),"host closes")
				check(house.read_slot() and house.district.roster.records.size()==1,"record kept")
				house._apply_slot()
				check(house.district.depot.is_empty() and not field.remaining("start"),"no copies in locker")
				await create_timer(0.55).timeout
			else:
				check(false,"guest timeout")
				break
		else:
			field.panel.faction=1 if turn==0 else 2
			field.shared.connect_room("join")
			if not await until(func():return room.online()):
				check(false,"join")
				break
			if turn==0:
				check(await until(func():return house.resident.position.distance_to(field.START)<0.9),"reached crate")
				room.action("interact")
				check(await until(func():return house.district.kit.bag.has("pipe")),"looted")
				room.action("use_pipe")
				check(await until(func():return house.resident.position.distance_to(Vector3(7.02,0,26))<0.6),"at market")
				check(house._residents.size()>0,"family streamed")
				room.action("interact")
				check(await until(func():return house.district.gates[0]),"door replicated")
				field.key(KEY_M)
				field.select("found")
				check(await until(func():return field.shared.region.contains("대표")),"rank visible on guest map")
				field.panel.close()
			else:
				check(await until(func():return field.hand.equipped=="pipe" and house.district.life.water==4 and house.resident.health.current==73.0),"guest restored")
			check(await until(func():return not room.online()),"peer gone")
			check(house.district.kit.bag.is_empty(),"solo preserved")
			await create_timer(1.4).timeout
	if room.online(): room._end()
	game.queue_free()
	for i in 8: await physics_frame
	print("lan_resume_test ", "PASS" if fail==0 else "FAIL")
	quit(1 if fail else 0)
