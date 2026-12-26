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
	house.save_path = "user://city_test.save"
	field.panel.port = 30780
	if "host" in args:
		await _host()
	else:
		await _guest()
	if room.online():
		room._end()
	game.queue_free()
	for i in 8:
		await physics_frame
	print("lan_city_test ", "PASS" if fail == 0 else "FAIL")
	quit(int(fail > 0))


func _host() -> void:
	field.shared.connect_room("host")
	print("WAIT_GUEST")
	if not await until(func(): return room.avatars.size()==2,28):
		check(false,"guest timeout")
		return
	var id:int=field.shared.guests.keys()[0]
	var other=room.avatars[id]
	var kit=field.shared.guests[id].kit
	var h:=Region.lot(9,-1,-1,2)
	var p:=Region.door(h.id)
	other.position=Vector3(p.x,.01,p.y+1.25)
	var d=house.district
	check(await until(func(): return d.city_doors.has(h.id)), "guest opened pharmacy")
	p=Region.shelf(h,0)
	other.position=Vector3(p.x,.01,p.y+1.33)
	check(await until(func(): return kit.bag.has("disinfectant")), "guest searched shelf")
	var key:=Region.key(h.id,0)
	check(kit.bag.get("disinfectant",0)==1 and d.caches[key].bag.get("disinfectant")==1,"guest picked one")
	field.hero.position=Vector3(p.x,.01,p.y-1.32)
	field.key(KEY_E)
	await create_timer(1.0).timeout
	check(kit.bag.get("disinfectant",0)==1 and d.kit.bag.get("disinfectant",0)==1, "shared last item without duplicate")
	check(Region.taken(d,h.id,0) and not Region.taken(d,h.id,1),"independent shelf")
	check(await until(func(): return d.caches[key].bag.get("disinfectant")==1 and not kit.bag.has("disinfectant")),"guest deposited")
	field.key(KEY_E)
	check(d.kit.bag.get("disinfectant")==2 and Region.taken(d,h.id,0),"host retrieved guest deposit")
	# 같은 X/Z에서 층이 다른 두 사람의 수색 권한은 다르다.
	var clinic:=Region.lot(9,-1,-1,3)
	var q:=Region.shelf(clinic,0)+Vector2(0,1.33)
	field.hero.position=Vector3(q.x,.02,q.y)
	other.position=Vector3(q.x,Region.HEIGHT+.02,q.y)
	check(await until(func(): return Region.taken(d,clinic.id,2)),"guest searched upstairs")
	check(not Region.taken(d,clinic.id,0) and field.nearby(field.hero).get("id")==Region.key(clinic.id,0),"lower shelf separate")
	field.key(KEY_E)
	check(Region.taken(d,clinic.id,0) and d.kit.bag.has("medkit"),"host searched below")
	await create_timer(1.0).timeout
	var car:Dictionary=d.cars[10]
	other.position=Vector3(car.p.x,.01,car.p.y-1.62)
	check(await until(func(): return other.driving),"guest entered")
	check(await until(func(): return not other.driving),"guest exited")
	await create_timer(.65).timeout
	room.leave()


func _guest() -> void:
	field.shared.connect_room("join")
	if not await until(func(): return room.online()):
		check(false,"join")
		return
	var h:=Region.lot(9,-1,-1,2)
	var d=house.district
	check(await until(func(): return field.nearby(field.hero).get("id")=="town_door"),"guest sees door")
	room.action("interact")
	check(await until(func(): return d.city_doors.has(h.id) and field.nearby(field.hero).get("id")==Region.key(h.id,0)),"door and shelf")
	field.key(KEY_F)
	check(field.panel.active() and field.panel._view=="shelf","guest previews")
	field.panel._pick("disinfectant")
	check(await until(func(): return Region.taken(d,h.id,0) and d.kit.bag.get("disinfectant",0)==1 and not field.panel.active()),"host emptied shared shelf")
	room.action("shelf_disinfectant")
	await create_timer(1.35).timeout
	field.key(KEY_F)
	check(field.panel.active() and field.storing,"guest opens empty shelf")
	field.panel._pick("disinfectant")
	check(await until(func(): return not d.kit.bag.has("disinfectant")),"deposit synced")
	field.panel.close()
	var clinic:=Region.lot(9,-1,-1,3)
	check(await until(func(): return field.nearby(field.hero).get("id")==Region.key(clinic.id,2)),"upstairs prompt")
	room.action("interact")
	check(await until(func(): return Region.taken(d,clinic.id,0) and Region.taken(d,clinic.id,2) and d.kit.bag.has("medkit")),"shared shelves across floors")
	check(await until(func(): return field.nearby(field.hero).get("id")=="drive"),"vehicle prompt")
	room.action("interact")
	check(await until(func(): return field.hero.driving),"entered")
	room.action("interact")
	check(await until(func(): return not field.hero.driving),"exited")
	check(await until(func(): return not room.online()),"closed")
