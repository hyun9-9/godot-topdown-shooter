extends "res://tests/walkthrough_test.gd"
## 같은 문으로 정면과 옆에서 서로 다른 범위가 보이고, 근접해도 벽 뒤 인물은 보이지 않는다.


func pause_view(n := 22) -> void:
	for i in n:
		await physics_frame


func run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	scene = current_scene
	house = scene.building
	hero = house.resident
	eye = scene.get_node("QuarterCamera")
	scene.practice("walk")
	scene.map.patrol.watch(null)
	scene.get_node("LocalPlayer").set_physics_process(false)
	house.show_floor(3, Vector3(2.47, 0, 1.40))
	hero.look_direction = Vector3.FORWARD
	await pause_view()
	last = hero.position
	var view := house.view
	var room := house.landing
	var ahead := room.to_global(Vector3(2.47, 0, -1.52))
	var right := room.to_global(Vector3(5.60, 0, -1.52))
	var near := room.to_global(Vector3(2.47, 0, 0.10))
	verify(view.light_at(near) < 0.1 and not view.sees(near), "closed door occludes even nearby")
	verify(view.light_at(ahead) < 0.1 and not view.sees(ahead), "closed room")
	key(KEY_E)
	await pause_view()
	verify(view.light_at(ahead) > 0.85 and view.sees(ahead), "open door clear")
	verify(view.light_at(right) < 0.1 and not view.sees(right), "solid jamb hides corner")
	await walk(room.to_global(Vector3(1.40, 0, 1.4)), false)
	hero.look_direction = Vector3(1, 0, -1).normalized()
	await pause_view()
	verify(view.light_at(ahead) < 0.1 and not view.sees(ahead), "different angle hides centre")
	verify(view.light_at(right) > 0.8 and view.sees(right), "different angle reveals corner")
	hero.look_direction = Vector3.BACK
	await pause_view(36)
	verify(view.light_at(right) < 0.65 and not view.sees(right), "rear hides characters")
	await walk(room.to_global(Vector3(2.47, 0, 1.4)), false)
	hero.look_direction = Vector3.FORWARD
	key(KEY_E)
	await pause_view()
	verify(view.light_at(ahead) < 0.1 and not room.room_visible, "closing door restores occlusion")
	var family: Node3D = house._family[0]
	hero.look_direction = Vector3.RIGHT
	await pause_view()
	verify(family.visible, "relative in corridor")
	hero.look_direction = Vector3.LEFT
	await pause_view(36)
	verify(not family.visible, "no NPC silhouette behind observer")
	key(KEY_E)
	await walk(room.to_global(Vector3(2.47, 0, -1.41)), false)
	hero.look_direction = (family.position - hero.position).normalized()
	await pause_view(36)
	verify(not family.visible, "open doorway hides family behind wall")
	var shop: Arcade = scene.first_stores.arcade
	var front := shop.to_global(Arcade.center(1) + Arcade.DOOR)
	house.show_floor(1, Vector3(0, 0, 3))
	hero.position = front + Vector3.RIGHT * 1.17
	hero.look_direction = Vector3.LEFT
	await pause_view(36)
	key(KEY_E)
	await pause_view()
	var middle := shop.to_global(Arcade.center(1) + Vector3(2.46, 0, 1.6))
	var next := shop.to_global(Arcade.center(0) + Vector3(2.46, 0, 1.6))
	verify(shop.view != null and shop.view.sees(middle), "view into middle store")
	verify(shop.view != null and not shop.view.sees(next), "store partition blocks adjacent shop")
	print("indoor_view_test ", "PASS" if failed == 0 else "FAIL")
	quit(0 if failed == 0 else 1)
