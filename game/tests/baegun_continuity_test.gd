extends "res://tests/baegun_community_test.gd"
## 사용자 기록과 분리된 HOME에서 실행한다. 파일 쓰기는 이 검사 전용 경로만 쓴다.
const FILE := "user://continuity.dat"


func run() -> void:
	await start()
	await preset()
	await edge()
	await indicators()
	vehicle_geometry()
	await parking()
	await continuity()
	print("baegun_continuity_test: ","FAIL" if failed else "PASS")
	quit(int(failed))


# 예전에는 외벽이 옥상 위로 2.20 m 솟아 있던 23층 건물. 서서 쏘는 사선과 낮은 엄폐를 함께 검사한다.
func edge() -> void:
	var home:Dictionary={}
	var part
	for patch in w.blocks.values():
		for b in patch.entries:
			if b.entry.id=="999842829_33129":
				home=b
				part=patch
	check(not home.is_empty(),"23층 표본 건물")
	if home.is_empty():return
	var room=s.Interior.new()
	part.add_child(room)
	room.setup(part,home)
	room.level(room.hall.count)
	await wait_ticks(2)
	var height:float=room.hall.crown()
	var low:=0
	var high:=0
	var space:PhysicsDirectSpaceState3D=s.hero.get_world_3d().direct_space_state
	var ring:PackedVector2Array=room.rings[0]
	for i in ring.size():
		var normal:=ring[i-1].direction_to(ring[i]).orthogonal()
		var mid:=ring[i-1].lerp(ring[i],.5)
		if ring[i-1].distance_to(ring[i])<3.:continue
		if not room.inside(mid+normal*.4):normal=-normal
		for y in [.63,1.3]:
			var a:=mid+normal*.68
			var b:=mid-normal*.35
			var ray:=PhysicsRayQueryParameters3D.create(room.to_global(Vector3(a.x,height+y,a.y)),room.to_global(Vector3(b.x,height+y,b.y)),1)
			var hit:=space.intersect_ray(ray)
			if y<1. and not hit.is_empty():low+=1
			if y>1. and hit.is_empty():high+=1
	print("23층 외벽 높이차 ",home.top-height,"m · 낮은 엄폐 ",low," · 열린 사선 ",high)
	check(low>=3 and high>=3,"옥상 난간 뒤 엄폐와 서서 사격")
	room.free()


func indicators() -> void:
	check(not e.guide and not s.readout.visible and not s.combat._health.visible,"평상시 표시 최소화")
	await press(KEY_F1)
	check(e.guide and "F6" in e._help.text,"조작 안내")
	await press(KEY_F1)
	var kit=s.storage.gear
	kit.bag={"pistol":1,"9mm":12}
	kit.weapon="pistol"
	kit.loaded.pistol=6
	s._sync()
	s.field.passed_by.emit(s.hero.position+Vector3.RIGHT*.6,.6)
	check(s.combat._passes.size()==1 and not s.combat.is_hurting(),"스침만으로 피격되지 않음")
	s.hero.health.apply(32.,Vector3.LEFT)
	await wait_ticks(3)
	check(s.combat.is_hurting() and s.combat._health.visible and s.combat._hits.size()==1,"피격과 체력")
	check(s.readout.visible and s.readout._values==["pistol",6,12,15],"보유 탄과 잔탄")
	s.field.threat=0.
	check(s.save_game(FILE) and s.load_game(FILE),"피격 직후 저장과 복원")
	check(not s.combat.is_hurting() and s.combat._passes.is_empty() and s.combat._hits.is_empty(),"기록 복원 뒤 피격 연출은 재생하지 않음")
	s.hero.revive()
	s.storage.life.bleeding=false
	s.storage.gear.restore({})
	s._sync()
	await wait_ticks(5)


func vehicle_geometry() -> void:
	var a:=Transform3D.IDENTITY
	var b:=Transform3D(Basis(Vector3.UP,PI*.5),Vector3.RIGHT*2.9)
	check(e.drive._overlap(a,b).length()>.1,"직각 교차")
	check(e.drive._overlap(a,b).is_equal_approx(-e.drive._overlap(b,a)),"두 차에서 본 반대 충격 방향")
	check(e.drive._overlap(a,b.translated(Vector3.UP*3))==Vector2.ZERO,"다른 높이")
	check(e.drive._overlap(a,a.translated(Vector3.RIGHT*1.9))==Vector2.ZERO,"인접 차선 주행")
	check(e.drive._overlap(a,a.translated(Vector3.RIGHT*1.8))!=Vector2.ZERO,"평행 주행 접촉")
	check(e.drive._overlap(a,a.translated(Vector3.FORWARD*4.19))==Vector2.ZERO,"정면 직전")


func parking() -> void:
	await press(KEY_V)
	await wait_ticks(5)
	check(s.hero.driving and s.readout.visible and s.readout._values[0]=="car","차도에서 탑승과 연료계")
	if not s.hero.driving:return
	check(s.save_game(FILE),"운전 중 저장")
	await press(KEY_V)
	await wait_ticks(6)
	var car=e.drive._car
	var pose:Transform3D=car.global_transform
	var ray:=PhysicsRayQueryParameters3D.create(pose*Vector3(1.4,.69,0),pose*Vector3(-1.4,.69,0),1)
	ray.exclude=[s.hero.get_rid()]
	var hit:Dictionary=s.hero.get_world_3d().direct_space_state.intersect_ray(ray)
	check(hit.get("collider")==car._solid,"주차 차량의 금속 엄폐")
	var where:Vector3=s.hero.position
	# 이 위치는 경사면이다. 수평으로 한 번만 검사하면 차보다 바닥이 먼저 닿는다.
	var toward:Vector3=w.camera.global_basis.inverse()*(pose.origin-where)
	var action:="move_forward" if toward.y>0. else "move_back"
	var touched:=false
	Input.action_press(action)
	for tick in 32:
		await physics_frame
		for i in s.hero.get_slide_collision_count():
			if s.hero.get_slide_collision(i).get_collider()==car._solid:touched=true
	Input.action_release(action)
	await wait_ticks(6)
	var side:float=absf(car.to_local(s.hero.position).x)
	check(touched and side>1.15 and side<1.32,"차 옆에서 걸으면 차체에 막힘")
	check(e.drive._body_mesh.material_override!=null and car._solid.collision_layer!=0,"시야 가림과 차량 엄폐 분리")
	s.hero.position=pose.origin+Vector3.UP*4
	e.drive.fuel=5.
	s.storage.life.parts=2
	e.drive.service("fuel",s.storage.life)
	check(s.storage.life.parts==2 and e.drive.fuel==5.,"위층에서 급유 차단")
	s.hero.position=where
	check(s.load_game(FILE),"운전 기록 불러오기")
	await wait_ticks(10)
	var p:Vector3=car.to_local(s.hero.position)
	check(not s.hero.driving and (absf(p.x)>1.22 or absf(p.z)>2.35),"운전 중 저장 후 안전한 하차")
	await press(KEY_V)
	await wait_ticks(4)
	check(s.hero.driving and not car._solid.collision_layer and e.drive._body_mesh.material_override==null,"복원한 차에 재탑승")
	e.drive.stop()
	e.drive.restore({})
	await wait_ticks(5)


func continuity() -> void:
	s.storage.life.parts=11
	check(s.save_game(FILE),"첫 저장")
	var before:Dictionary=FileAccess.open(FILE,FileAccess.READ).get_var(false)
	s.storage.life.parts=-4
	check(not s.save_game(FILE),"잘못된 상태 저장 차단")
	var after:Dictionary=FileAccess.open(FILE,FileAccess.READ).get_var(false)
	check(before==after,"거부 후 정상 기록 보존")
	s.storage.life.parts=14
	check(s.save_game(FILE),"다음 저장")
	check(s.load_game(FILE+".bak") and s.storage.life.parts==11,"이전 백업 복구")
	check(s.load_game(FILE) and s.storage.life.parts==14,"최근 기록 유지")
	var file:=FileAccess.open(FILE,FileAccess.WRITE)
	file.store_32(255)
	file.store_32(0)
	file.close()
	check(not s.load_game(FILE) and s.storage.life.parts==14,"잘린 저장본으로 현재 세계를 바꾸지 않음")
	check(s.load_game(FILE,true) and s.storage.life.parts==11 and "백업" in s.toast.text,"잘린 주 기록에서 백업 복구")
	s.storage.life.parts=14
	check(s.save_game(FILE),"복구 뒤 다시 저장")
	check(s.Slot.read(FILE+".bak",w.relief,e.city.sites).data.life.parts==11,"손상본이 정상 백업을 덮지 않음")
	var who:int=s.community.kin.current(1)
	var serial:int=s.storage.life.id
	s.hero.health.apply(150.,Vector3.LEFT)
	await wait_ticks(5)
	check(not s.toast.visible and not s.status.visible,"사망 시 붕대 표시 정리")
	check(s.storage.life.dead and s.save_game(FILE,true),"사망 중 방장 종료 저장")
	var family_size:int=s.community.kin.records.size()
	check(s.load_game(FILE),"사망 화면 복구")
	await wait_ticks(6)
	check(s.storage.life.dead and not s.hero.health.is_alive() and s.community.kin.records.size()==family_size,"재시작 선택 전에 인물 생성 금지")
	check(s.storage.drops.size()==1 and not s.community.kin.records[who].active,"유품과 이전 가족 유지")
	await press(KEY_RIGHT)
	await press(KEY_3)
	await wait_ticks(10)
	check(not s.storage.life.dead and s.storage.life.id==serial+1 and s.storage.life.parts==0,"새 인물 한 명만 맨손으로 시작")
	check(s.community.campaign.players[0].origin==2 and w.at().distance_to(e.ORIGIN+e.access(1))<2.,"시청과 정치 출신 선택")
	check(s.storage.drops.size()==1 and s.community.kin.records.size()==family_size+1,"가족과 유품 중복 없음")
