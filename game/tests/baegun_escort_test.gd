extends "res://tests/baegun_community_test.gd"
## 103동에서 실제 동행 명령, 출입, 계단, 대기와 복원을 한 번에 검사한다.
const SLOT:="user://escort-roundtrip.dat"
var last:=Vector3.INF
var largest:=0.
var track:=false


func observe()->void:
	if not track or not s.family._bodies.has(1):return
	var at:Vector3=s.family._bodies[1].position
	if last.is_finite():largest=maxf(largest,last.distance_to(at))
	last=at


func motion(action:String,ticks:int)->void:
	Input.action_press(action)
	await wait_ticks(ticks)
	Input.action_release(action)
	await wait_ticks(10)


func order(label:String)->void:
	await press(KEY_F6)
	if s.citylife.page!=3:await select_button("동행")
	await select_button(label)
	await wait_ticks(6)
	s.panel.close()
	await wait_ticks(3)


func log_place(tag:String)->void:
	print(tag," hero ",s.hero.position," kin ",last," step ",largest," floor ",s.current.active if s.current else -1)


func run()->void:
	await start()
	await preset()
	var origin:Vector3=s.hero.position
	await approach_family(1)
	check(s.family.near(1,s.hero),"현관 밖에서 가족과 만남")
	await order("가족과 함께 이동")
	check(s.family.following(1),"동행 명령")
	track=true
	physics_frame.connect(observe)
	# 검사용 시작점으로 플레이어만 옮긴다. 가족의 위치나 경로는 조작하지 않는다.
	s.hero.position=origin
	await wait_ticks(14)
	await motion("move_forward",154)
	log_place("closed")
	check(s.current==null and s.near_door.get("d",{}).get("site")==0,"닫힌 현관")
	await picture("entry")
	await press(KEY_E)
	await motion("move_forward",88)
	var r=s.current
	check(is_instance_valid(r),"현관 통과")
	if r==null:quit(1);return
	await wait_ticks(160)
	log_place("entry")
	check(s.family.near(1,s.hero),"가족의 현관 통과")
	await picture("home")
	var foot:Vector2=r.hall.foot-Vector2(.9,0)
	s.hero.position=r.to_global(Vector3(foot.x,r.height_at(foot)+.06,foot.y))
	await wait_ticks(130)
	log_place("foot")
	await motion("move_right",130)
	log_place("stairs")
	await picture("stairs")
	await motion("move_right",96)
	await wait_ticks(260)
	log_place("upper")
	check(r.active==1 and s.family.near(1,s.hero) and absf(last.y-s.hero.position.y)<.65,"가족과 2층 도착")
	check(largest<.28,"한 프레임에 층간 이동 금지")
	await picture("upper")
	await order("가족에게 여기서 기다리기 요청")
	check(not s.family.following(1),"대기 명령")
	var spot:=last
	await motion("move_left",226)
	check(r.active==0 and last.distance_to(spot)<.03,"플레이어만 아래층")
	track=false
	check(s.save_game(SLOT) and s.load_game(SLOT),"동행 저장 복원")
	await wait_ticks(38)
	check(s.family._bodies.has(1) and s.family._bodies[1].position.distance_to(spot)<.08,"불러와도 가족의 층 유지")
	if not failed:print("PASS baegun escort")
	quit(1 if failed else 0)
