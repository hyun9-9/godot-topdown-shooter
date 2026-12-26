extends "res://tests/baegun_community_test.gd"
## --fixed-fps 60. 시험용 HOME에서 열어야 한다.
const FILE:="user://city-systems.dat"
var city
var player


func run() -> void:
	await start()
	await preset()
	city=s.citylife
	player=s.hero
	await entry()
	await military()
	await stations()
	await invasion()
	await respawn()
	print("baegun_city_test: ","FAIL" if failed else "PASS")
	quit(int(failed))


func move(action:String,ticks:int) -> void:
	Input.action_press(action)
	await wait_ticks(ticks)
	Input.action_release(action)
	await wait_ticks(9)


func entry() -> void:
	await move("move_forward",154)
	var door:Dictionary=s.near_door
	check(not door.is_empty(),"현관 접근")
	if door.is_empty():return
	var id:String=door.d.id
	print("103동 ",door.d.at," ",door.d.get("window","-"))
	await press(KEY_E)
	await move("move_forward",56)
	var inside=s.current
	check(is_instance_valid(inside),"안쪽 현관")
	if not is_instance_valid(inside):return
	var here:=Vector2(0,-1.65)
	player.position=inside.to_global(Vector3(0,inside.height_at(here)+.07,here.y))
	await wait_ticks(7)
	s.toggle()
	await wait_ticks(5)
	check(not s.book.opened.has(id),"안에서 문 닫기")
	await press(KEY_F6)
	check(s.panel.active() and s.panel._view=="city","현장 메뉴")
	await select_button("안에서 잠그기")
	await wait_ticks(4)
	check(city.estate.status(id)=="잠긴 문" and not s.operate_door(player,door).is_empty(),"출입 잠금")
	await picture("lock")
	await select_button("가구로 막기")
	await wait_ticks(6)
	var data:Dictionary=s.book.alterations.get(id,{})
	check(data.has("board"),"가구 이동")
	if data.has("board"):
		var key:String=inside.fittings.holders[data.board].id
		check(is_equal_approx(inside.fittings.holders[data.board].pos.z,-.48),"가구가 문 바로 뒤에 위치")
		await picture("barricade")
		await select_button("가구 되돌리기")
		await wait_ticks(4)
		check(inside.fittings.holders[data.board].id==key and not s.book.alterations[id].has("board"),"보관함 번호 유지")
	s.panel.close()
	check(s.save_game(FILE) and s.load_game(FILE),"집 변경 저장")
	await wait_ticks(6)
	check(city.estate.status(id)=="잠긴 문","집 잠금 복원")
	check(s.current!=null,"안쪽 저장 위치")
	await press(KEY_F6)
	await select_button("잠금 풀기")
	s.panel.close()
	s.storage.life.parts=8
	check(city.estate.act("break",player,s.storage.life).contains("완료") and s.book.opened.has(id),"파손된 문은 열린 상태")
	await wait_ticks(3)
	check(city.estate.act("fix",player,s.storage.life).contains("완료") and s.storage.life.parts==6,"현관 수리")
	if not door.d.has("window"):return
	var out:Vector2=door.d.out
	var at:Vector2=door.patch.nw+door.d.window
	w.jump(at+out*1.27,true)
	await wait_ticks(8)
	await move("move_forward",44)
	check((w.at()-at).dot(out)>.12,"유리 충돌")
	await press(KEY_F6)
	await select_button("유리 깨기")
	await wait_ticks(4)
	s.panel.close()
	check(s.book.alterations.get(id,{}).has("glass"),"창 깨기")
	await move("move_forward",48)
	print("유리 통과 후 ",(w.at()-at).dot(out))
	check((w.at()-at).dot(out)<-.55 and is_instance_valid(s.current),"창문을 통해 보행")
	await picture("through")
	check(city.estate.act("glaze",player,s.storage.life).contains("완료"),"유리 수리")
	check(not city.estate.valid({id:{"board":-4}}),"손상된 가구 거부")
	print("건물 상호작용 완료")


func military() -> void:
	s.leave()
	var c=s.community.campaign
	w.jump(e.ORIGIN+e.access(18),true)
	await wait_ticks(6)
	check(s.field.guards.size()==3,"부대 도착")
	if s.field.guards.is_empty():return
	var guard=s.field.guards[0]
	c.players[0].org=0
	await wait_ticks(3)
	check(guard.target==null,"아군 통행")
	c.players[0].org=1
	c.truces[c._pair(0,1)]=c.waves+2
	await wait_ticks(3)
	check(guard.target==null,"휴전 통행")
	c.truces.clear()
	await wait_ticks(3)
	check(guard.target==player,"적군 경계")
	c.players[0].org=-1
	s.field.threat=0.
	print("우호와 휴전 판정 완료")


func stations() -> void:
	var st=city.stops
	for i in st.STOPS.size():
		var stop:Array=st.STOPS[i]
		var path:PackedVector2Array=e.route.path(e.access(0),stop[1])
		check(not path.is_empty() and path[-1].distance_to(stop[1])<.25,"보행로 "+stop[0])
		check(w.jump(e.ORIGIN+stop[1],true),"길목 진입 "+stop[0])
		await wait_ticks(24)
		check(player.is_on_floor() and st.nearest(player)==i and st.active.has(i),"보급함 접근 "+stop[0])
		if st.nearest(player)!=i:continue
		var item:String=stop[3]
		var before:int=s.storage.life[item]
		await press(KEY_F6)
		await select_button("보급품 받기")
		await wait_ticks(6)
		st.take(player,s.storage.life)
		check(s.storage.life[item]==before+2 and st.refill(i)>0,"보급과 중복 수령 방지 "+stop[0])
		if i==0:await picture("station")
		s.panel.close()
	check(s.save_game(FILE) and s.load_game(FILE),"보급 상태 저장")
	await wait_ticks(6)
	for i in st.STOPS.size():
		check(st.refill(i)>0,"보급 대기 시간 복원 "+st.STOPS[i][0])
	check(city.perform(1,"city4_collect").contains("보급"),"재보급 표시")
	print("보급로 12개 완료")


func invasion() -> void:
	w.jump(e.ORIGIN+e.access(0),true)
	await wait_ticks(15)
	var front=city.front
	s.community.clock=13.*90.
	await press(KEY_T)
	await wait_ticks(30)
	check(city.flashlight,"손전등")
	await picture("night")
	front.alert(0)
	await wait_ticks(35)
	await picture("alarm")
	check(front.countdown>3. and front.occupation==0,"대피 시간")
	var p:Vector3=front.local(e.access(0))
	player.position=p+Vector3.RIGHT*6.8
	await wait_ticks(4)
	var hp:float=player.health.current
	front.countdown=.04
	await wait_ticks(6)
	await picture("blast")
	check(player.health.current<hp,"포격 실피해")
	check(front.blackout>0 and s.field.outposts.has(100),"정전과 외부군")
	await wait_ticks(14)
	await picture("debris")
	check(s.field.soldiers().size()==2,"외부군 현장 진입")
	var parts:int=s.storage.life.parts
	check(front.act("restore_power",1,player,s.storage.life)=="전력 복구" and s.storage.life.parts==parts-2,"전기 복구")
	front.occupation=0.
	await wait_ticks(4)
	check(not s.field.outposts.has(100),"외부군 철수")
	print("폭격과 정전 완료")


func respawn() -> void:
	player.health.apply(190.,Vector3.LEFT)
	await wait_ticks(5)
	await press(KEY_RIGHT)
	await press(KEY_2)
	await wait_ticks(8)
	check((w.at()-e.ORIGIN).distance_to(e.access(1))<1.,"시청 재시작")
	check(s.community.campaign.players[0].origin==1,"군인 출신")
	print("다른 권역 재시작 완료")
