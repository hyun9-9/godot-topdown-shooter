extends "res://tests/baegun_lan_test.gd"
## 방장 외 3개 프로세스. 테스트 시작 배치만 방장이 지정하고 이후는 실제 군인 AI와 플레이어의 입력을 쓴다.
const Base := preload("res://src/baegun/addresses.gd")


func host() -> void:
	await preset()
	s.panel.pvp=false
	s.panel.family_damage=false
	await connect_panel("host")
	signal_step("listening")
	await until(func():return s.link.guests.size()==3,"4인 입장")
	await wait_ticks(8)
	for peer in s.link.guests:
		var m:Dictionary=s.link.guests[peer]
		var i:int=m.owner-2
		var point:Vector2=Base.center(i)+Vector2(0,24)
		var pos:=Vector3(point.x,w.relief.altitude(e.ORIGIN+point)+.06,point.y)
		m.actor.position=pos-room.wire_origin
		m.actor.reset_physics_interpolation()
		room.send_world({"warp":pos},true,peer)
	w.sync_visitors()
	await wait_ticks(12)
	check(s.field.soldiers().size()==9,"세 부대 동시 연산")
	# 방장이 교전 중인 0번 부대의 가시 범위에 들어갔다가 멀리 떠나도 같은 경비병이다.
	var soldier=s.field.outposts[0].guards[0]
	var remembered:Vector2=s.city_at(soldier)
	w.jump(e.ORIGIN+Base.center(0)+Vector2(0,89),true)
	await wait_ticks(3)
	check(is_instance_valid(soldier) and soldier in s.field.soldiers() and remembered.distance_to(s.city_at(soldier))<1.,"경비 객체와 좌표 유지")
	w.jump(e.ORIGIN+SITE,true)
	await wait_ticks(3)
	check(is_instance_valid(soldier) and soldier in s.field.soldiers(),"원점 복귀와 경비 유지")
	for i in range(2,5):await wait_step("new%d"%i)
	check(s.community.kin.records.size()==7 and s.storage.drops.size()==3,"이전 가족과 유품 보존")
	for i in range(2,5):check(s.community.campaign.players[i-1].origin==2,"출신 변경")
	await connect_panel("leave")
	check(not room.online() and s.load_game() and s.link.records.size()==3,"4인 저장과 복원")
	for i in range(2,5):await wait_step("left%d"%i)


func guest() -> void:
	await wait_step("listening")
	await connect_panel("join")
	await until(func():return s.link.relay._ready and room.avatars.size()==4,"4인 동기화")
	var slot:int=s.link.owner
	check(not room.family_damage and not room.pvp,"방 설정")
	var before:int=s.community.kin.current(slot)
	await until(func():return s.field.number==slot-2 and s.link.relay._rows.has(slot-2),"경비병 동기화")
	print("POST ",slot," ",s.board.here())
	await until(func():return s.storage.life.dead and not s.hero.health.is_alive(),"보초 사격으로 사망")
	await press(KEY_3)
	await until(func():return not s.storage.life.dead and s.hero.health.is_alive() and s.community.kin.current(slot)>before,"정치 출신 재시작")
	await wait_ticks(15)
	check(s.board.here().distance_to(SITE)<4,"103동 귀환")
	signal_step("new%d"%slot)
	await until(func():return not room.online() and not s.link.visiting,"방장 퇴장")
	signal_step("left%d"%slot)
