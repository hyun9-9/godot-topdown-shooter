extends SceneTree
## 전국 탐방 데이터, 이동, 원래 게임으로 복귀. 실패 시 1로 종료한다.

const Atlas := preload("res://src/korea/atlas.gd")
var failed := false


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, reason: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL ", reason)


func press(code: Key) -> void:
	for state in [true,false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.pressed = state
		root.push_input(event)
		await process_frame


func run() -> void:
	var atlas := Atlas.new()
	check(Atlas.project(37.5665,126.978).distance_to(Vector2(253901.2,147967.9)) < .2,"좌표 투영")
	check(not Atlas.project(0,0).is_finite(),"범위 밖 좌표 거부")
	check(not atlas.landing(Vector2(609000,330000)).is_finite(),"바다에 출발하지 않음")
	for s in atlas.cities:
		var start := atlas.city(s)
		var landed := atlas.landing(start)
		check(landed.is_finite() and start.distance_to(landed) <= 1601 and atlas.clear_at(landed),s)
	check(atlas.cities.size() >= 105,"전국 출발지 누락")
	print("출발 위치 검사 ",atlas.cities.size())
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	await physics_frame
	var main := current_scene
	var original: Vector3 = main.get_node("Characters/Civilian01").position
	await press(KEY_P)
	var explorer := main.get_node_or_null("KoreaExplorer")
	if not explorer:
		printerr("FAIL P")
		quit(1)
		return
	var w = explorer.walk
	check(main.process_mode == Node.PROCESS_MODE_DISABLED and w.active, "원래 세계 정지")
	check(w.get_world_3d() != main.get_world_3d(),"물리 분리")
	await press(KEY_M)
	check(explorer.panel.visible and explorer.list.item_count==atlas.cities.size(),"전국 지도와 지명 목록")
	explorer._populate("부산")
	check(explorer.list.item_count == 1, "지명 검색")
	explorer._select("37.5629, 126.9851")
	await physics_frame
	check(not explorer.panel.visible and w.at().distance_to(Atlas.project(37.5629,126.9851)) < 60, "위경도 검색")
	await press(KEY_TAB)
	check(explorer.local.visible and w.get_node("LocalPlayer").ui_blocked,"상세 지도 열기")
	await press(KEY_TAB)
	check(not explorer.local.visible and not w.get_node("LocalPlayer").ui_blocked,"상세 지도 닫기")
	var wall := false
	var named := false
	for block in w.blocks.values():
		for road in block.source.roads:
			if not road.label.is_empty():
				named = true
		if block.source.buildings.is_empty() or wall:
			continue
		var ring: PackedVector2Array = block.source.buildings[0].rings[0]
		for j in ring.size():
			if ring[j-1].distance_to(ring[j]) < 2:
				continue
			var mid := (ring[j-1]+ring[j])*.5
			var edge := ring[j]-ring[j-1]
			var point: Vector3 = Vector3(mid.x,.65,mid.y) + block.position
			var normal := Vector3(edge.y,0,-edge.x).normalized()
			var ray := PhysicsRayQueryParameters3D.create(point-normal,point+normal,1)
			var hit: Dictionary = w.get_world_3d().direct_space_state.intersect_ray(ray)
			if hit.get("collider") == block:
				wall = true
				break
	check(wall and named,"벽 충돌과 도로명")
	var start_pos: Vector3 = w.hero.position
	Input.action_press("move_right")
	for i in 58:
		await physics_frame
	Input.action_release("move_right")
	check(start_pos.distance_to(w.hero.position) > .75 and w.hero.is_on_floor(), "보행")
	check(w.get_node("Steps").steps>0,"걸음 효과음")
	for s in ["서울","인천","수원","춘천","대전","세종","청주","홍성","대구","안동","부산","울산","창원","전주","목포","광주","제주"]:
		explorer._select(s)
		await physics_frame
		check(explorer.title == s and w.at().distance_to(atlas.city(s))<1601,s+" 이동")
		check(w.land_at(w.at()) > 0, s+" 지표")
		check(not w.road_surface(w.hero.position).is_empty(),s+" 도로")
		check(w.blocks.size()<=25,s+" 구역 해제")
	check(original.distance_to(main.get_node("Characters/Civilian01").position)<.05,"기존 인물 위치 유지")
	await press(KEY_P)
	check(not main.has_node("KoreaExplorer") and main.can_process() and not root.disable_3d,"게임 복귀")
	print("korea_test: ","FAIL" if failed else "PASS")
	quit(int(failed))
