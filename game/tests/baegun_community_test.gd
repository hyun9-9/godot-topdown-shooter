extends "res://tests/baegun_test.gd"
## 103동 앞에서 가족 지원, 창설, 사망과 계승, 저장 복원. 실행 때마다 분리된 HOME을 쓴다.
var e
var s
var w


func start() -> void:
	root.size=Vector2i(1280,720)
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	await physics_frame
	await press(KEY_O)
	e=current_scene.get_node("KoreaExplorer")
	w=e.walk
	s=e.survival
	await wait_ticks(10)


func preset() -> void:
	s.community.kin.records.clear()
	s.community.seed=10320003
	s.community.arrive(1,0)
	s.storage.life.food=4
	s.family.setup(s,s.community)
	await wait_ticks(24)


func picture(_label:String) -> void:
	pass


func select_button(label:String) -> void:
	await wait_ticks(3)
	for child in s.panel.find_children("*","Button",true,false):
		if child.text==label and child.is_visible_in_tree() and not child.disabled:
			await click(child.get_global_rect().get_center())
			return
	check(false,"버튼 "+label)


func approach_family(id:int) -> void:
	var right:Vector3=w.camera.global_basis.x
	var down:Vector3=right.cross(Vector3.UP)
	var actions:=["move_forward","move_back","move_left","move_right"]
	for i in 150:
		var v:Vector2=s.family.position_in_city(id)-s.board.here()
		if v.length()<1.7:break
		var to:=Vector3(v.x,0,v.y).normalized()
		var strengths:=[-to.dot(down),to.dot(down),-to.dot(right),to.dot(right)]
		for n in 4:Input.action_press(actions[n],maxf(0.,strengths[n]))
		await physics_frame
	for action in actions:Input.action_release(action)
	await wait_ticks(8)


func run() -> void:
	await start()
	await preset()
	var c=s.community
	var id:int=c.kin.current(1)
	check(id==1 and c.kin.records[id].alive and s.family.actors.size()==1,"가족 등장")
	var trust:int=c.kin.records[id].trust
	await press(KEY_F5)
	check(s.panel.active() and s.panel._view=="neighbors","F5 현황")
	await picture("report")
	await select_button("길 찾기")
	await wait_ticks(4)
	check(e.city.chosen==0,"가족 경로")
	if e.city.visible:await press(KEY_M)
	await approach_family(id)
	check(s.family.near(1,s.hero),"지원 거리")
	await press(KEY_G)
	check(c.kin.records[id].trust==trust+8 and s.storage.life.food==3,"식량 전달")
	await picture("kin")
	await press(KEY_F5)
	await select_button("창설·출마")
	var org:int=c.campaign.players[0].org
	check(org>=0 and s.storage.life.food==1,"창설 비용")
	await picture("found")
	s.panel.close()
	await press(KEY_M)
	await picture("map")
	check(e.city.claims.size()==19 and e.city.haven==0,"전도 관할")
	await press(KEY_M)
	await wait_ticks(5)
	s.hero.health.apply(175.,Vector3.LEFT)
	await wait_ticks(4)
	check(s.storage.life.dead and not c.kin.records[id].active and c.kin.records[id].alive,"사망과 가족")
	check(org>=0 and c.campaign.orgs[org].members>0,"주민의 조직 계승")
	await press(KEY_3)
	await wait_ticks(6)
	check(c.campaign.players[0].origin==2 and c.kin.current(1)!=id and c.kin.records.size()==2,"새 인물과 옛 가족")
	c.tick(180.)
	check(c.campaign.waves==1 and c.kin.records[id].alive,"세계 시간과 가족 자율 행동")
	# 보관하지 않은 참가자의 관계는 저장을 읽을 때만 정리한다.
	c.arrive(2,1)
	var unclaimed:int=c.kin.current(2)
	var path:="user://baegun-community-test.dat"
	check(s.save_game(path),"저장")
	c.death(2)
	var saved:Dictionary=c.snapshot()
	c.kin.records.clear()
	check(s.load_game(path) and s.community.snapshot()==saved,"복원")
	check(not s.community.kin.records[unclaimed].active and not s.community.kin.current(2),"비보관 인물의 가족을 다음 손님이 이어받지 않음")
	var data=FileAccess.open(path,FileAccess.READ).get_var()
	data.format=1
	data.erase("society")
	data.erase("visitors")
	var file:=FileAccess.open(path,FileAccess.WRITE)
	file.store_var(data)
	file.close()
	check(s.load_game(path) and s.community.kin.current(1)>0,"구버전 호환")
	await press(KEY_O)
	await wait_ticks(5)
	check(current_scene.can_process(),"원래 세계 복귀")
	if not failed:print("PASS baegun community")
	quit(1 if failed else 0)
