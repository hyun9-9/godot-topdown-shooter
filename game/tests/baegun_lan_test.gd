extends "res://tests/baegun_community_test.gd"
## --loopback --test-dir=공유할빈폴더, 방장은 --host-test 추가. 서로 다른 HOME을 사용한다.
var path:=""
var room
var limit:int
var port:=24335


func signal_step(step:String) -> void:
	var file:=FileAccess.open(path.path_join(step),FileAccess.WRITE)
	file.store_string("ok")
	file.close()
	print("STEP ",step)
	if step=="listening":print("WAIT_GUEST")


func until(condition:Callable,why:String) -> void:
	limit=Time.get_ticks_msec()+55000
	while not condition.call():
		if Time.get_ticks_msec()>limit:
			printerr("FAIL 대기 시간 초과 ",why," ",s.toast.text," ",s.prompt.text," ",s.link._message)
			quit(1)
			await process_frame
			return
		await process_frame


func wait_step(step:String) -> void:
	await until(func():return FileAccess.file_exists(path.path_join(step)),step)


func connect_panel(op:String) -> void:
	await press(KEY_F11)
	check(s.panel.active() and s.panel._view=="lan","접속 패널 "+op)
	s.panel.port=port
	s.panel.address="127.0.0.1"
	s.panel.faction=0 if op=="host" else 1
	s.choose(op)


func run() -> void:
	var args:=OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--test-dir="):path=arg.trim_prefix("--test-dir=")
		if arg.begins_with("--port="):port=arg.trim_prefix("--port=").to_int()
	if path.is_empty() or not args.has("--loopback"):
		quit(2)
		return
	await start()
	room=s.link.room
	print("RPC ",room.get_path()," ",room.multiplayer==current_scene.multiplayer)
	if args.has("--host-test") or args.has("host"):
		await host()
	else:
		await guest()
	await wait_ticks(12)
	if not failed:print("PASS baegun LAN")
	quit(1 if failed else 0)


func host() -> void:
	await preset()
	await connect_panel("host")
	check(room.hosting(),"방 개설")
	signal_step("listening")
	await until(func():return s.link.guests.size()==1,"참가자")
	var m:Dictionary=s.link.guests.values()[0]
	m.stock.life.food=4
	m.stock.life.bandage=2
	m.stock.gear.bag["field_wire"]=1
	var initial_parts:int=m.stock.life.parts
	check(m.owner==2 and m.origin==1 and s.community.kin.current(2)==2,"참가자 출신과 가족")
	await wait_step("founded")
	# 위치와 키는 그대로 두고 일부 물품만 바뀌는 경우도 참가자에게 전달해야 한다.
	var key: String = s.storage.put(s.link.absolute(m.actor),"drop",{"bag":{"pipe":1,"medkit":1},"supplies":{}})
	s._refresh_drops()
	await wait_step("saw_items")
	s.storage.transfer(key,"drop","pipe")
	s._refresh_drops()
	await wait_step("saw_remaining")
	s.storage.transfer(key,"drop","medkit")
	s._refresh_drops()
	await wait_step("saw_empty")
	check(s.link.vehicles.values()[0].model==1,"방장의 첫 차종 선택 판정")
	check(m.stock.life.parts==initial_parts+2 and not m.stock.gear.bag.has("field_wire"),"야전 통신선 한 번만 분해")
	check(s.community.campaign.players[1].org>=0 and m.stock.life.food==3,"방장의 창설 판정")
	var before:Vector2=s.city_at(m.actor)
	check(w.jump(e.ORIGIN+e.access(10),true),"방장 원점 분리")
	await wait_ticks(6)
	check(before.distance_to(s.city_at(m.actor))<.15,"원점과 참가자 위치")
	signal_step("away")
	await wait_step("looted")
	check(m.interior.inside!=null and m.inspected!="" and s.storage.shelves.has(m.inspected),"참가자만 있는 실내")
	check(not s.book.opened.is_empty(),"현관 열림")
	var held:Dictionary=m.stock.gear.snapshot()
	var point:Vector2=s.city_at(m.actor)
	signal_step("can_leave")
	await until(func():return s.link.guests.is_empty(),"참가자 나감")
	check(w.visitors.is_empty() and s.link.records.size()==1,"캐릭터 퇴장과 장비 기록")
	signal_step("vacant")
	await until(func():return s.link.guests.size()==1,"재접속")
	m=s.link.guests.values()[0]
	check(m.owner==2 and m.stock.gear.snapshot()==held and s.city_at(m.actor).distance_to(point)<.4,"개인 장비와 원점 복원")
	await wait_step("back")
	# 재입장 인물을 가족 곁에 배치. 식량 증감과 신뢰는 실제 G 요청으로만 바뀐다.
	await until(func():return s.family._bodies.has(2),"방장의 가족 배치")
	var relative=s.family._bodies[2]
	var food:int=m.stock.life.food
	var trust:int=s.community.kin.records[2].trust
	m.actor.position=relative.position+Vector3(.85,.05,0)
	m.actor.reset_physics_interpolation()
	w.sync_visitors()
	room.send_world({"warp":m.actor.position+room.wire_origin},true,s.link.guests.keys()[0])
	await wait_step("fed")
	check(m.stock.life.food==food-1 and s.community.kin.records[2].trust==trust+8,"방장 쪽 식량과 신뢰")
	await connect_panel("leave")
	check(not room.online(),"방장 종료")
	check(s.load_game() and s.link.records.size()==1 and s.community.campaign.players[1].org>=0,"종료 시 방 저장")
	signal_step("closed")
	await wait_step("restored")


func guest() -> void:
	s.storage.life.food=7
	var initial:Dictionary=s.community.kin.records.duplicate(true)
	await wait_step("listening")
	await connect_panel("join")
	await until(func():return room.online() and s.link.relay._ready and s.storage.life.food==4,"최초 동기화")
	check(s.link.owner==2 and s.community.kin.current(2)==2,"참가자 가족")
	check(s.community.campaign.players[1].origin==1 and room.avatars.size()==2,"동시 접속")
	await until(func():return s.family.actors.size()==2,"양쪽 가족의 실물 배치")
	check(not s.community.kin.records[1].active and s.community.kin.records[1].food==0,"다른 가족의 사적 정보")
	await press(KEY_F11)
	await picture("lan")
	s.panel.close()
	await press(KEY_F5)
	s.choose("region_found")
	await until(func():return s.community.campaign.players[1].org>=0,"군인 세력 창설")
	await picture("guest")
	s.panel.close()
	room.action("city4_vehicle")
	await until(func():return e.drive.model==1,"해치백 선택 동기화")
	var parts:int=s.storage.life.parts
	room.action("use_field_wire")
	await until(func():return not s.storage.gear.bag.has("field_wire") and s.storage.life.parts==parts+2,"정비 부품 동기화")
	signal_step("founded")
	await until(func():return s.markers.size()==1,"바닥 물건 수신")
	var floor_items = s.markers.values()[0]
	check(floor_items.pieces.has("pipe") and floor_items.pieces.has("medkit"),"두 물건의 실물")
	signal_step("saw_items")
	await until(func():return floor_items.pieces.size()==1,"같은 자리의 일부 회수")
	check(floor_items.pieces.has("medkit"),"구급상자만 남음")
	signal_step("saw_remaining")
	await until(func():return s.markers.is_empty(),"마지막 회수")
	signal_step("saw_empty")
	await wait_step("away")
	Input.action_press("move_forward")
	# 원점을 옮긴 직후 예측 위치와 방장의 판정이 한두 틱 어긋날 수 있다.
	# 이동한 틱 수로 추정하지 않고 실제 현관 앞까지 걸어간 뒤 조작한다.
	await until(func():
		var entry:Dictionary=s.near_door
		return not entry.is_empty() and entry.d.site==0 and w.at().distance_to(entry.patch.nw+entry.d.at)<1.15,
		"103동 현관 1.15 m 안으로 접근")
	Input.action_release("move_forward")
	await wait_ticks(10)
	print("DOOR ",s.prompt.text," ",s.board.here())
	await press(KEY_E)
	await until(func():return not s.book.opened.is_empty(),"참가자 현관")
	Input.action_press("move_forward")
	await until(func():return is_instance_valid(s.current) and not s.target.is_empty(),"실내 보관함")
	await wait_ticks(5)
	Input.action_release("move_forward")
	await wait_ticks(10)
	await press(KEY_F)
	await until(func():return s.panel.active() and s.panel._view=="shelf","보관함 조사")
	await wait_ticks(10)
	s.choose("all")
	await wait_ticks(28)
	await picture("shelf")
	s.panel.close()
	signal_step("looted")
	await wait_step("can_leave")
	room.mark_combat(.5)
	check(not room.leave(),"전투 이탈 방지")
	await until(func():return not room.in_combat(room.multiplayer.get_unique_id()),"교전 해제")
	await connect_panel("leave")
	await wait_step("vacant")
	check(s.storage.life.food==7 and s.community.kin.records==initial,"개인 기록으로 복귀")
	await connect_panel("join")
	await until(func():return room.online() and s.link.relay._ready and s.current!=null,"실내 재입장")
	check(s.link.owner==2 and s.community.campaign.players[1].org>=0,"같은 인물로 재접속")
	check(e.drive.model==1 and not s.storage.gear.bag.has("field_wire"),"재접속 후 차종과 사용 물품 보존")
	signal_step("back")
	await until(func():return s.family.near(2,s.hero),"참가자의 가족 접근")
	var trust:int=s.community.kin.records[2].trust
	await press(KEY_G)
	await until(func():return s.community.kin.records[2].trust==trust+8,"참가자의 가족 지원")
	await picture("share")
	signal_step("fed")
	await wait_step("closed")
	await until(func():return not room.online() and not s.link.visiting,"방장 퇴장")
	check(s.storage.life.food==7 and s.community.kin.records==initial,"방이 닫혀도 개인 세계 보존")
	signal_step("restored")
