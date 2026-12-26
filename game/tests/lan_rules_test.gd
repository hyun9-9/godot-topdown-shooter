extends "res://tests/lan_resume_test.gd"
## 서로 다른 로컬 저장 폴더에서 -- --loopback host, guest로 실행한다.
const Relative := preload("res://src/neighborhood/relative.gd")
var duel := false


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
	house.save_path = "user://rules_test.save"
	field.panel.port = 30789
	duel = "duel" in args
	if "host" in args:
		await _host()
	else:
		await _guest()
	if room.online():
		room._end()
	game.queue_free()
	for i in 8:
		await physics_frame
	print("lan_rules_test ", "PASS" if fail == 0 else "FAIL")
	quit(int(fail > 0))


func _host() -> void:
	field.panel.open_lan(field.shared.status(),false)
	field.panel.pvp=duel
	field.panel.family_damage=not duel
	field.shared.connect_room("host")
	print("WAIT_GUEST")
	if not await until(func():return room.avatars.size()==2,28):
		check(false,"guest timeout")
		return
	check(room.pvp==duel and room.family_damage!=duel,"independent rules")
	var other=room.avatars[field.shared.guests.keys()[0]]
	var hero=field.hero
	await remote_family(other)
	hero.position=Vector3(0,0,28)
	hero.rotation.y=-PI/2
	other.position=hero.position+Vector3.RIGHT*.87
	await create_timer(.45).timeout
	check(not other.health.safe,"guest can take damage")
	var start:float=other.health.current
	field.fire()
	await create_timer(.42).timeout
	check((other.health.current<start)==duel,"melee rule")
	var kin=Relative.new()
	game.add_child(kin)
	kin.settle(hero.position+Vector3.BACK*2,1)
	var nobody:Array[Node3D]=[]
	game.fight.resolve(hero,kin,house,nobody,"shot",14.0)
	check((kin.trauma.hp<100)!=duel,"relative protection")
	kin.queue_free()
	start=other.health.current
	var origin:Vector3=hero.position+Vector3.UP*1.1
	game.map.bullets.fire(hero,origin,origin+Vector3.RIGHT*.25,Vector3.RIGHT,80.0,13.0)
	await create_timer(.44).timeout
	check((other.health.current<start)==duel,"firearm rule")
	start=other.health.current
	hero.position=Vector3(0,0,18)
	field.guns.detonate(other.position+Vector3.RIGHT,hero)
	check((other.health.current<start)==duel,"blast rule")
	await create_timer(1.3).timeout
	room._end("검사 종료")


func _guest() -> void:
	# 방장 옵션과 반대로 설정해 참가자 설정이 방의 규칙에 영향을 주지 않는지 본다.
	field.panel.pvp=not duel
	field.panel.family_damage=duel
	field.shared.connect_room("join")
	check(await until(func():return room.online() and room.pvp==duel and room.family_damage!=duel),"received rules")
	check(field.shared.status().contains("PvP 허용" if duel else "PvP 금지"),"room display")
	check(await until(func():return field.hero.position.x>3800 and not field.contacts.is_empty()),"distant family visible")
	if not duel:
		check(await until(func():return field.contacts.values().any(func(kin):return kin.trauma.down())),"knockout replicated")
		check(await until(func():return field.contacts.is_empty()),"death replicated")
	check(await until(func():return not room.online()),"room closed")


func remote_family(other)->void:
	var d=house.district
	var peer=room.avatars.find_key(other)
	var family=d.kinship
	var id:int=family.current(field.shared.guests[peer].owner)
	var row:Dictionary=family.records[id]
	var residents=d.people.duplicate(true)
	row.merge({"zone":16,"health":70,"alive":true},true)
	var at:Vector3=family.point(id)
	other.position=at-Vector3.RIGHT*.87
	check(await until(func():return field.contacts.has(id)),"target streams around guest")
	if not field.contacts.has(id):return
	await create_timer(1.1).timeout
	var relative=field.contacts[id]
	other.rotation.y=-PI/2
	var actors:Array[Node3D]=field.guns.people()
	check(actors.has(relative) and not relative.visible,"host cannot see remote target")
	check(game.fight.punch._nearest(other,actors,false)==relative,"target in reach")
	game.fight.resolve(other,relative,house,actors,"fist")
	check(row.health==(70 if duel else 36),"guest family melee damage")
	var start:Vector3=other.position+Vector3.UP*1.1
	game.map.bullets.fire(other,start,start+Vector3.RIGHT*.17,Vector3.RIGHT,80.0,11.0)
	await create_timer(.31).timeout
	check(row.health==(70 if duel else 25),"guest family bullet damage")
	game.fight.resolve(other,relative,house,actors,"fist")
	check(row.has("fall")!=duel,"family knocked down")
	var saved=preload("res://src/neighborhood/kin.gd").new()
	check(saved.restore(bytes_to_var(var_to_bytes(family.records))),"family trauma saved")
	if not duel:
		check(saved.records[id].has("fall"),"still unconscious")
		saved.tick(9)
		check(not saved.records[id].has("fall") and saved.records[id].alive,"recovers later")
	await create_timer(1.8).timeout
	other.position=at+Vector3.RIGHT*10
	field.guns.detonate(at+Vector3.UP*.6,other)
	check(row.alive==duel and (row.health>0)==duel,"guest family grenade rule")
	check(saved.restore(family.records) and saved.records[id].alive==duel,"death persists")
	for i in residents.size():check(d.people[i].alive==residents[i].alive,"103 family unaffected")
	await create_timer(.9).timeout
