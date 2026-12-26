extends "res://tests/korea_test.gd"
## 20 km 경계, 19개 거점, 지도 조작, 실제 입력으로 이동과 교량 주행을 확인한다.
const Relief := preload("res://src/baegun/relief.gd")
const SITE := Vector2(9418.9,7727.7)


func wait_ticks(count: int) -> void:
	for i in count:
		await physics_frame


func click(point: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.pressed = down
		root.push_input(event,true)
		await process_frame


func run() -> void:
	root.size = Vector2i(1280,720)
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	await physics_frame
	var main := current_scene
	var saved: Vector3 = main.get_node("Characters/Civilian01").position
	await press(KEY_O)
	var e = main.get_node_or_null("KoreaExplorer")
	if not e:
		printerr("FAIL 백운시 O 진입")
		quit(1)
		return
	var w = e.walk
	var r = e.relief
	var start: Vector2 = w.at()
	check(w.active and start.distance_to(Relief.START+SITE)<.2 and not main.can_process(),"103동 시작")
	check(r.data.size()==2*Relief.WIDTH*Relief.WIDTH and r.plan.size==20000,"고도와 범위")
	check(r.contains(Relief.START) and r.contains(Relief.LIMIT-Vector2.ONE*.1),"모서리 포함")
	check(not w.jump(Relief.LIMIT) and not w.jump(Relief.START-Vector2.ONE) and w.at()==start,"경계")
	check(not e.route.load_graph(PackedByteArray([1,2])),"그래프 오류 시 거부")
	check(e.city.sites.size()==19,"거점 수")
	await press(KEY_M)
	check(e.city.visible and w.get_node("LocalPlayer").ui_blocked,"전도")
	await wait_ticks(4)
	if e.city._picks.size()!=19:
		printerr("FAIL 전도 거점 목록")
		quit(1)
		return
	await click(e.city._picks[10].get_center())
	check(e.city.chosen==10,"거점 목록 클릭")
	await click(e.city._window.get_center(),MOUSE_BUTTON_RIGHT)
	check(e.city.chosen<0 and e.city.track.is_empty(),"해제")
	var location: Vector2 = e.city.screen(Vector2(11187,12258))
	await click(location,MOUSE_BUTTON_WHEEL_UP)
	check(e.city._zoom>1,"지도 확대")
	await click(location)
	check(e.city.chosen==10,"확대 후 마커 선택")
	await click(e.city._back.get_center())
	check(not e.city.visible and e._direction.visible,"방향 안내")
	await press(KEY_M)
	check(e.city.track.size()>100 and e.city.summary.contains("10.53 km"),"병원 길찾기 "+e.city.summary)
	var walked_path: float = e._travelled[0]
	var pin: Vector2 = e.city.target
	var ui = e.city
	check(ui.metric(ui.screen(pin)).distance_to(pin)<.02,"표시 좌표 변환")
	await press(KEY_TAB)
	check(e.chart.visible and not e.city.visible and e.chart.trail.size()==e.city.track.size(),"상세도 연결")
	await press(KEY_M)
	await click(ui._enter.get_center())
	check(not ui.visible and w.at().distance_to(Relief.START+pin)<.1,"목적지로 출발지 변경")
	for i in e.city.sites.size():
		var target: Vector2 = e.access(i)
		var path: PackedVector2Array = e.route.path(SITE,target)
		check(not path.is_empty() and path[-1].distance_to(target)<.12,"도보 경로 %d"%i)
		check(e._spawn(target),"거점 도착 %d"%i)
		await wait_ticks(12)
		check(w.hero.is_on_floor() and absf(w.hero.position.y-r.altitude(w.at()))<.14,"지형 접지 %d"%i)
		check(w.atlas.clear_at(w.at()) and not w.road_surface(w.hero.position).is_empty(),"건물 밖 노면 %d"%i)
		var found := false
		for patch in w.blocks.values():
			if patch.has_node("Site%d"%(i+1)):
				found = true
		if i<16:check(found,"거점 표지판 %d"%i)
		else:check(e.survival.field.guards.size()==3,"부대 경계 %d"%i)
		check(w.blocks.size()<=25,"이전 구역 해제 %d"%i)
	for edge in [Vector2(0,0),Vector2(19999,0),Vector2(0,19999),Vector2(19999,19999)]:
		var path: PackedVector2Array = e.route.path(SITE,edge)
		check(not path.is_empty() and path[-1].distance_to(edge)<150,"지도 끝 "+str(edge))
		check(w.jump(Relief.START+path[-1],true),"모서리 구역 불러오기")
		await wait_ticks(14)
		check(w.hero.is_on_floor(),"모서리 지면")
	print("도보 19곳과 네 모서리 검사 완료")
	check(e._spawn(SITE),"복귀")
	await wait_ticks(12)
	await press(KEY_V)
	await wait_ticks(4)
	check(w.hero.driving,"차량 모드 "+e.drive.notice)
	if w.hero.driving:
		# 동일한 도로를 로컬 원점에서 두 셀 더 멀리 둔 뒤 주행 중 재정렬을 확인한다.
		var before: Vector2 = w.at()
		w.origin.x -= 512
		w.hero.position.x += 512
		w._dry.x += 512
		w._stream(true)
		await wait_ticks(3)
		check(w.at().distance_to(before)<.05 and w.hero.position.x<256,"운전 중 원점 이동")
		check(w.hero.position.distance_to(e.drive._car.global_position)<.1,"차량과 운전자 동기화")
		for i in ui.sites.size():
			var path: PackedVector2Array = e.drive.route.path(SITE,e.access(i))
			check(not path.is_empty() and path[-1].distance_to(e.access(i))<200,"차량 경로 %d"%i)
		for point in e.survival.citylife.stops.STOPS:
			var path:PackedVector2Array=e.drive.route.path(SITE,point[1])
			check(not path.is_empty() and path[-1].distance_to(point[1])<.25,"외곽 차도 "+point[0])
		e.select(10)
		check(ui.summary.contains("차량") and absf(e._travelled[0]-walked_path)>1,"차도 전용 길찾기")
		print("강남종합병원 ",ui.summary)
		e.select(-1)
		Input.action_press("move_forward")
		await wait_ticks(110)
		Input.action_release("move_forward")
		check(e.drive.speed>5 and start.distance_to(w.at())>5,"가속")
		await press(KEY_V)
		check(w.hero.driving,"주행 중 전환 차단")
		Input.action_press("run")
		await wait_ticks(60)
		Input.action_release("run")
		check(is_zero_approx(e.drive.speed),"제동")
		await press(KEY_V)
		await wait_ticks(10)
		check(not w.hero.driving and w.hero.is_on_floor(),"보행 재개")
		check(e.drive.fuel<e.drive.FULL and not e.drive.snapshot().is_empty(),"연료 소비와 주차")
		e.drive.fuel=10.
		e.drive.hp=40.
		e.survival.storage.life.parts=3
		e.survival.citylife.perform(1,"city4_fuel")
		e.survival.citylife.perform(1,"city4_repair")
		check(e.drive.fuel>10. and e.drive.hp>40. and e.survival.storage.life.parts==0,"현장 급유와 수리")
		var recorded:Dictionary=e.drive.snapshot()
		check(e.survival.save_game("user://test-car.dat") and e.survival.load_game("user://test-car.dat"),"주차 저장")
		check(e.drive.snapshot()==recorded and not w.hero.driving,"차량 상태 복원")
		await wait_ticks(8)
		await press(KEY_V)
		check(w.hero.driving,"주차한 차량 재탑승")
		await press(KEY_V)
	var bridge := Relief.START+Vector2(8950.3,10558.5)
	check(w.jump(bridge,true),"다리 이동")
	await wait_ticks(12)
	check(w.land_at(w.at())==8 and not w.road_surface(w.hero.position).is_empty(),"다리 아래 강")
	var old:Dictionary=e.drive.snapshot()
	await press(KEY_V)
	check(not w.hero.driving and old==e.drive.snapshot(),"먼 곳에서 차량 소환 차단")
	# 교량 주행은 차량이 없는 별도 출발 상태로 검사한다.
	e.drive.restore({})
	await press(KEY_V)
	check(w.hero.driving,"교량 위 운전")
	var key := Atlas.key_of(w.at())
	Input.action_press("move_forward")
	await wait_ticks(392)
	Input.action_release("move_forward")
	print("교량 이동 ",w.at().distance_to(bridge)," m")
	check(w.at().distance_to(bridge)>85 and key!=Atlas.key_of(w.at()),"교량 구역 경계 연속 주행")
	await press(KEY_M)
	var parked: Vector2 = w.at()
	await wait_ticks(10)
	check(w.at()==parked,"지도 열면 정지")
	e.select(0)
	await press(KEY_ENTER)
	await wait_ticks(10)
	check(not w.hero.driving and w.at().distance_to(start)<.2,"출발지 바꾸면 도보")
	Input.action_press("move_right")
	await wait_ticks(58)
	Input.action_release("move_right")
	check(w.at().distance_to(start)>.75 and w.hero.is_on_floor() and w.get_node("Steps").steps>0,"보행과 발소리")
	check(saved.distance_to(main.get_node("Characters/Civilian01").position)<.05,"원래 캐릭터 보존")
	await press(KEY_O)
	check(not main.has_node("KoreaExplorer") and main.can_process() and not root.disable_3d,"원래 게임 복귀")
	print("baegun_test: ","FAIL" if failed else "PASS")
	quit(int(failed))
