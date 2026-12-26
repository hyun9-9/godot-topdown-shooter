extends "res://tests/baegun_community_test.gd"
## godot --headless --path game --fixed-fps 60 --script res://tests/ground_items_test.gd
const Ground := preload("res://src/neighborhood/ground_items.gd")
const FILE := "user://ground-items-test.dat"


func run() -> void:
	await start()
	var stock = s.storage
	var kit = stock.gear
	kit.bag = {"pipe": 1}
	s._use("drop_pipe")
	await wait_ticks(2)
	check(s.markers.size() == 1 and kit.bag.is_empty(), "실물 생성")
	await press(KEY_E)
	await wait_ticks(2)
	check(kit.bag == {"pipe":1} and s.markers.is_empty(), "정상 회수")
	kit.bag = {"ration":27}
	var pos: Vector3 = s.absolute()
	var key: String = stock.put(pos, "drop", {"bag":{"pipe":1,"rifle":1}, "supplies":{}})
	s._refresh_drops()
	await wait_ticks(2)
	var pile: Ground = s.markers[pos]
	var rifle: MeshInstance3D = pile.pieces.rifle
	var pose := rifle.global_transform
	check(rifle.mesh.resource_name == "rifle" and pile.pieces.pipe.mesh.resource_name == "pipe", "물품별 모델")
	await press(KEY_E)
	await wait_ticks(2)
	check(kit.bag == {"ration":27} and stock.shelves[key].bag.size() == 2, "초과 시 물품 보존")
	check(pile.pieces.size() == 2 and rifle == pile.pieces.rifle, "거부 시 표시 유지")
	kit.bag = {"ration":24, "knife":4}
	await press(KEY_E)
	await wait_ticks(2)
	check(kit.weight() == 14.0 and stock.shelves[key].bag == {"rifle":1}, "한도에 맞춰 한 종류만 획득")
	check(pile.pieces.keys() == ["rifle"] and rifle == pile.pieces.rifle and
			pose.is_equal_approx(rifle.global_transform), "남은 물품의 실물과 자세 유지")
	check(s.save_game(FILE), "소총이 남은 상태 저장")
	kit.bag = {}
	await press(KEY_E)
	await wait_ticks(2)
	check(s.markers.is_empty() and kit.bag == {"rifle":1}, "마지막 회수")
	check(s.load_game(FILE), "소총이 남은 저장 복원")
	await wait_ticks(5)
	check(s.markers.has(pos) and s.markers[pos].pieces.keys() == ["rifle"], "저장 후 남은 종류 복원")
	s.storage.put(pos, "body", {"bag":{"boots":1}, "supplies":{"food":1, "bandage":2}})
	s._refresh_drops()
	check(s.markers.size() == 1 and s.markers[pos].pieces.size() == 4, "한 자리 유품과 드롭, 같은 종류는 하나")
	_catalog()
	print("ground_items_test: ", "FAIL" if failed else "PASS")
	quit(int(failed))


func _catalog() -> void:
	var marker := Ground.new()
	root.add_child(marker)
	var stock := {}
	for id: String in s.storage.Kit.GRAMS:
		marker.show_items({id: 1})
		check(marker.pieces.size() == 1 and marker.pieces[id].mesh.resource_name == id, "단품 " + id)
		stock[id] = 1
	marker.show_items(stock)
	check(marker.pieces.size() == Ground.LIMIT + 1 and marker.pieces.has("parcel"), "대량 유품")
	marker.show_items({"rifle":1, "medkit":1, "helmet":1, "canteen":1, "pack":1, "pipe":1})
	var footprints := []
	for part: MeshInstance3D in marker.pieces.values():
		var box := part.transform * part.mesh.get_aabb()
		var rect := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		for other: Rect2 in footprints:
			check(not rect.intersects(other), "긴 물건과 이웃 물건의 간격")
		footprints.append(rect)
	var second := Ground.new()
	root.add_child(second)
	second.position.x = 0.08
	second.show_items({"pistol":1}, {Vector3.ZERO:marker})
	var pistol: MeshInstance3D = second.pieces.pistol
	var pistol_box := pistol.global_transform * pistol.mesh.get_aabb()
	var pistol_rect := Rect2(pistol_box.position.x, pistol_box.position.z, pistol_box.size.x, pistol_box.size.z)
	for rect: Rect2 in footprints:
		check(not rect.intersects(pistol_rect), "바로 옆 묶음과의 간격")
	second.free()
	marker.show_items({"unknown":1})
	check(marker.pieces.unknown.mesh.resource_name == "parcel", "미등록 물품")
	marker.free()
