extends "res://tests/baegun_lan_test.gd"
## 실제 2개 프로세스. 이동·입력은 LAN으로 전달하고 검사 순서만 시험 디렉터리로 맞춘다.
func host() -> void:
	await preset()
	await connect_panel("host")
	signal_step("listening")
	await until(func():return s.link.guests.size()==1,"참가자")
	var peer:int=s.link.guests.keys()[0]
	var m:Dictionary=s.link.guests[peer]
	var a=m.actor
	var city=s.citylife
	m.stock.life.bandage=3
	m.stock.life.parts=4
	await wait_step("joined")
	await until(func():return m.get("torch",false) and a.has_node("HandLamp"),"참가자 손전등")
	# 창문에 닿지 못하는 곳에서 파손 요청을 보내도 아무것도 바뀌지 않는다.
	await wait_step("denied")
	check(s.book.alterations.is_empty(),"원거리 파손 거절")
	s.hero.health.current=18.
	s.hero.bleeding=true
	s.storage.life.bleeding=true
	a.position=s.hero.position+Vector3.LEFT*.93
	room.send_world({"warp":a.position+room.wire_origin},true,peer)
	await wait_ticks(22)
	signal_step("wounded")
	await until(func():return m.stock.life.bandage==2 and not s.storage.life.bleeding,"동료 응급처치")
	signal_step("helped")
	await until(func():return s.hero.carried_by==peer and a.passenger==1,"방장 구조")
	signal_step("lifted")
	await wait_step("walking")
	check(s.hero.position.distance_to(a.position)<1.6,"업고 이동")
	signal_step("release")
	await until(func():return s.hero.carried_by==0 and a.passenger==0,"내려놓기")
	s.hero.health.current=100.
	var rec:Dictionary={}
	for b in s.doors:
		if b.d.site==0:rec=b
	check(not rec.is_empty() and rec.d.has("window"),"103동 창 있음")
	var exterior:Vector2=rec.patch.nw+rec.d.window+rec.d.out*1.3
	a.position=city.front.local(exterior-e.ORIGIN)
	room.send_world({"warp":a.position+room.wire_origin},true,peer)
	await wait_ticks(24)
	signal_step("outside")
	await until(func():return s.book.alterations.get(rec.d.id,{}).has("glass"),"서버 창문 파손")
	signal_step("broken")
	await wait_step("seen")
	var van=s.link.vehicles[peer]
	await road_test(van,peer)
	van.restore({"p":exterior-e.ORIGIN,"fuel":1200.,"hp":67.,"yaw":.7})
	signal_step("van")
	await wait_step("parked")
	var pos:Vector2=rec.patch.nw+rec.d.at-rec.d.out*1.55
	s.hero.position=city.front.local(pos-e.ORIGIN)
	a.position=s.hero.position+Vector3.RIGHT*.85
	room.send_world({"warp":a.position+room.wire_origin},true,peer)
	await wait_ticks(38)
	signal_step("inside")
	await until(func():return a.sleep_left>0.,"참가자 수면")
	check(city.partners.time_scale()==1.,"혼자 자면 세계시간 유지")
	city.perform(1,"city3_sleep")
	await wait_ticks(4)
	check(city.partners.time_scale()==8.,"전원 취침")
	signal_step("asleep")
	await wait_step("slept")
	city.partners.remove(1)
	city.partners.remove(peer)
	city.front.alert(10)
	await wait_step("alert")
	a.health.apply(150.,Vector3.UP)
	await until(func():return m.stock.life.dead,"손님 사망")
	var families:int=s.community.kin.records.size()
	var bodies:int=s.storage.drops.size()
	signal_step("dead")
	await until(func():return s.link.guests.is_empty(),"사망 후 퇴장")
	signal_step("vacant")
	await until(func():return s.link.guests.size()==1,"사망한 인물로 재접속")
	var back:Dictionary=s.link.guests.values()[0]
	check(back.stock.life.dead and not back.actor.health.is_alive(),"출발지 선택 대기 유지")
	check(s.storage.drops.size()==bodies and s.community.kin.records.size()==families,"재접속 시 유품과 가족 유지")
	signal_step("returned")
	await until(func():return not back.stock.life.dead and s.city_at(back.actor).distance_to(e.ORIGIN+e.access(1))<2.,"시청에서 재시작")
	check(back.origin==2 and s.community.kin.records.size()==families+1,"손님이 선택한 세력과 새 가족")
	await wait_step("reborn")
	await connect_panel("leave")
	check(s.load_game(),"세계 복구")
	check(s.book.alterations.get(rec.d.id,{}).has("glass"),"건물 기록 복원")
	check(s.link.records.values()[0].car.hp==67.,"손님 차량 복원")
	signal_step("closed")
	await wait_step("restored")


func guest() -> void:
	s.storage.life.food=9
	await wait_step("listening")
	await connect_panel("join")
	await until(func():return room.online() and s.link.relay._ready and s.storage.life.bandage==3,"접속 완료")
	await press(KEY_T)
	await until(func():return s.citylife.flashlight,"손전등 토글 동기화")
	signal_step("joined")
	room.action("city0_glass")
	await until(func():return "가까이" in s.toast.text,"원거리 파손 거부 안내")
	signal_step("denied")
	await wait_step("wounded")
	await wait_ticks(12)
	room.action("city3_assist")
	await wait_step("helped")
	await until(func():return s.storage.life.bandage==2,"치료비 반영")
	await wait_ticks(20)
	room.action("city3_carry")
	await wait_step("lifted")
	await until(func():return s.hero.passenger==1,"구조 자세")
	Input.action_press("move_back")
	await wait_ticks(18)
	Input.action_release("move_back")
	signal_step("walking")
	await wait_step("release")
	room.action("city3_carry")
	await wait_step("outside")
	await wait_ticks(12)
	room.action("city0_glass")
	await wait_step("broken")
	await until(func():return not s.book.alterations.is_empty(),"파손 복제")
	signal_step("seen")
	await wait_step("oncoming")
	await until(func():return s.hero.driving and e.drive.hp<99. and s.link.vehicles[1].hp==e.drive.hp,"두 차량 손상 복제")
	check(e.drive.hp>65. and e.drive.speed==0.,"운전자 정지와 단일 피해")
	signal_step("crash_seen")
	await wait_step("van")
	await until(func():return e.drive.hp==67.,"차량 상태 복제")
	signal_step("parked")
	await wait_step("inside")
	room.action("city3_sleep")
	await wait_step("asleep")
	await until(func():return s.citylife.partners.time_scale()==8.,"공동 수면")
	signal_step("slept")
	await until(func():return s.citylife.front.incoming==10,"공습 경보 전달")
	signal_step("alert")
	await wait_step("dead")
	await until(func():return s.storage.life.dead and not s.hero.health.is_alive(),"사망 기록")
	# 개인 기록과 교전 표시는 서로 다른 채널로 온다. 첫 교전 표시 전의 빈 틈을 종료로 오인하지 않는다.
	await until(func():return room.in_combat(room.multiplayer.get_unique_id()),"마지막 피격의 교전 상태")
	check(not s.link.leave_room() and room.online(),"교전 중 퇴장 차단")
	# 호스트의 전투 종료 표시가 오기 전에 스냅숏 수신이 잠깐 끊어진 경우
	multiplayer_poll=false
	var resume_at:=Time.get_ticks_msec()+650
	while Time.get_ticks_msec()<resume_at:await process_frame
	check(room.in_combat(room.multiplayer.get_unique_id()),"650ms 수신 중단 중 교전 유지")
	multiplayer_poll=true
	await until(func():return not room.in_combat(room.multiplayer.get_unique_id()),"교전 종료")
	await connect_panel("leave")
	check(not room.online(),"교전 종료 뒤 퇴장")
	await wait_step("vacant")
	await until(func():return not room.online() and not s.link.visiting,"개인 세계로 복귀")
	await connect_panel("join")
	await wait_step("returned")
	await until(func():return s.storage.life.dead and not s.hero.health.is_alive() and s.link.relay._ready,"재접속 후 사망 화면")
	await press(KEY_RIGHT)
	await press(KEY_3)
	await until(func():return not s.storage.life.dead and (w.at()-e.ORIGIN).distance_to(e.access(1))<2.,"손님 새 인물")
	signal_step("reborn")
	await wait_step("closed")
	await until(func():return not room.online() and not s.link.visiting,"개인 기록 복원")
	check(s.book.alterations.is_empty() and e.drive.snapshot().is_empty() and s.storage.life.food==9,"개인 세계 격리")
	signal_step("restored")


# 실제 길 위에 두 운전자를 서로 마주보게 놓는다. 속도만 지정하고 충돌은 물리 틱에 맡긴다.
func road_test(van,peer:int) -> void:
	var car=e.drive
	var start:Vector2=e.ORIGIN+e.access(0)
	var dir:Vector2=car._lane(start)
	var yaw:=atan2(-dir.x,-dir.y)
	var poses:=[]
	for offset:float in [0.,2.,-2.,5.,-5.,9.,-9.]:
		var at:=start+dir*offset
		var to:=at+dir*4.65
		var first:Transform3D=car._pose(at,yaw)
		var second:Transform3D=van._pose(to,yaw+PI)
		if car._passable(at,first) and van._passable(to,second):
			poses=[first,second]
			break
	check(not poses.is_empty(),"103동 도로 위 두 대의 출발 위치")
	if poses.is_empty():return
	for i in 2:
		var vehicle=[car,van][i]
		vehicle.hero.position=poses[i].origin
		vehicle._yaw=yaw+PI*i
		vehicle._spot=vehicle._here()
		vehicle._board(poses[i].basis)
	room.send_world({"warp":van.hero.position+room.wire_origin},true,peer)
	await wait_ticks(16)
	check(car.hp==100. and van.hp==100.,"정지한 차량끼리 피해 없음")
	car.speed=10.
	van.speed=10.
	await wait_ticks(6)
	var gap:Vector3=van.hero.position-s.hero.position
	print("정면충돌 거리 ",Vector2(gap.x,gap.z).length()," 내구도 ",car.hp," ",van.hp)
	check(car.hp<85. and car.hp>65. and car.hp==van.hp,"정면충돌 피해 공유")
	check(Vector2(gap.x,gap.z).length()>=4.17 and car.speed==0. and van.speed==0.,"서로 통과하지 않고 정지")
	signal_step("oncoming")
	await wait_step("crash_seen")
	car.speed=-3.
	await wait_ticks(6)
	check(van.hero.position.distance_to(s.hero.position)>gap.length()+.15 and car.hp==van.hp,"충돌 후 후진")
	car.restore({})
	van.restore({})
