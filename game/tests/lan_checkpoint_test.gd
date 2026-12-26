extends "res://tests/lan_resume_test.gd"
## 서로 다른 로컬 저장 폴더에서 -- --loopback host, guest로 실행한다.
const Checkpoint := preload("res://src/patrol/checkpoint.gd")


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
	house.save_path = "user://checkpoint_test.save"
	field.panel.port = 30772
	if "host" in args:
		await _host()
	else:
		await _guest()
	if room.online():
		room._end()
	game.queue_free()
	for i in 8:
		await physics_frame
	print("lan_checkpoint_test ", "PASS" if fail == 0 else "FAIL")
	quit(int(fail > 0))


func _host() -> void:
	var patrol = game.map.patrol
	patrol.guards[0].route = [{"at": Vector2(0, -2), "looks": [180.0]}]
	patrol.guards[1].route = [{"at": Vector2(11, -9), "looks": [0.0]}]
	patrol.reset()
	var order: Checkpoint = patrol.checkpoint
	field.shared.connect_room("host")
	print("WAIT_GUEST")
	if not await until(func(): return room.avatars.size() == 2, 28):
		check(false, "guest timeout")
		return
	var id: int = field.shared.guests.keys()[0]
	var other = room.avatars[id]
	var kit = field.shared.guests[id].kit
	kit.bag = {"pistol":1, "9mm":9, "pipe":1}
	kit.loaded.pistol = 4
	field.shared.publish(id)
	check(await until(func(): return other.held_weapon == "pistol"), "guest equipped")
	other.position = Vector3(0, 0, 4)
	check(await until(func(): return order.accepts_stow(other)), "host sees armed guest")
	check(not field.stopped(field.hero) and not game._shop_prompt.text.contains("무기"), "no host prompt")
	field.key(KEY_I)
	check(field.panel.active(), "host bag available")
	field.panel.close()
	field.shared.handle(id, "use_drop_pistol")
	field.shared.handle(id, "use_pipe")
	check(kit.weapon == "pistol" and kit.loaded.pistol == 4, "server blocks drop and swap")
	check(await until(func(): return other.get_node("Model").hands_up), "hands up on host")
	check(await until(func(): return order.is_cleared(other)), "host clears guest")
	check(kit.weapon == "fist" and kit.bag.pistol == 1 and kit.loaded.pistol == 4 and kit.bag["9mm"] == 9, "host kit intact")
	check(other.health.current == 100.0, "guest unharmed")
	await create_timer(0.55).timeout
	field.hero.position = Vector3(1, 0, 5)
	check(await until(func(): return order.is_cleared(field.hero)), "second player inspected")
	check(order.is_cleared(other), "first clearance preserved")
	check(not order.accepts_stow(other) and field.hero.health.current == 100.0, "no cross targeting")
	await create_timer(1.0).timeout
	room.leave()


func _guest() -> void:
	var order: Checkpoint = game.map.patrol.checkpoint
	field.shared.connect_room("join")
	if not await until(func(): return room.online()):
		check(false, "join")
		return
	check(await until(func(): return house.district.kit.bag.has("pistol")), "received kit")
	room.action("use_pistol")
	check(await until(func(): return order.accepts_stow(field.hero) and game._shop_prompt.text.contains("무기")), "guest sees E")
	check(game._alert_hud._has_order(), "guest ring")
	field.key(KEY_I)
	check(not field.panel.active(), "guest bag blocked")
	field.key(KEY_E)
	check(await until(func(): return field.hero.get_node("Model").hands_up), "hands up on guest")
	check(await until(func(): return order.is_cleared(field.hero)), "guest sees clear")
	var kit = house.district.kit
	check(field.hand.equipped == "fist" and kit.loaded.pistol == 4 and kit.bag.pistol == 1, "guest kit intact")
	check(await until(func(): return order.is_cleared(room.avatars.get(1))), "guest sees host pass")
	check(order.is_cleared(field.hero) and not game._alert_hud._has_order(), "guest remains cleared")
	check(await until(func(): return not room.online()), "room closed")
