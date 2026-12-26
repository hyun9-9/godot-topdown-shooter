extends "res://tests/baegun_test.gd"
## 외부→아파트→군부대→사망→새 인물까지 같은 생존 기록을 따라간다.
const FILE := "user://baegun-integration-test.dat"
const POSTS := preload("res://src/baegun/addresses.gd")
var layer
var city_walk
var survival
var hero
var enemy_shots := 0
var player_shots := 0


func motion(action: String, ticks: int) -> void:
	Input.action_press(action)
	await wait_ticks(ticks)
	Input.action_release(action)
	await wait_ticks(10)


func run() -> void:
	root.size=Vector2i(1280,720)
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	await physics_frame
	await press(KEY_O)
	layer=current_scene.get_node("KoreaExplorer")
	city_walk=layer.walk
	survival=layer.survival
	hero=city_walk.hero
	await wait_ticks(15)
	await apartment()
	if not failed:
		await compounds()
	if not failed:
		await firefight()
	if not failed:
		await restart()
	if FileAccess.file_exists(FILE):DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	print("baegun_survival_test: ","FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func apartment() -> void:
	await motion("move_forward",154)
	check(survival.current==null and survival.near_door.get("d",{}).get("site")==0,"보행 중 닫힌 현관 충돌")
	await press(KEY_E)
	await motion("move_forward",88)
	var r=survival.current
	check(r!=null and city_walk.inside_surface==&"wood","103동 출입")
	if r==null:return
	check(r.hall.count==10 and r.fittings.holders.size()>4,"아파트 계단과 가구")
	var start: Vector2=r.hall.foot-Vector2(.9,0)
	hero.position=r.to_global(Vector3(start.x,r.height_at(start)+.06,start.y))
	await wait_ticks(12)
	await motion("move_right",226)
	check(r.active==1 and hero.is_on_floor(),"2층 계단 도착")
	var second: String=r.fittings.holders[0].id
	check(survival.save_game(FILE) and survival.load_game(FILE),"2층 저장과 복원")
	await wait_ticks(10)
	r=survival.current
	check(r.active==1 and hero.is_on_floor(),"불러온 층에서 추락하지 않음")
	await motion("move_left",226)
	check(r.active==0 and hero.is_on_floor(),"1층 복귀")
	var pantry: Dictionary=r.fittings.holders[0]
	check(pantry.kind=="pantry" and second!=pantry.id,"층별 보관함 식별")
	hero.position=r.to_global(pantry.pos+Vector3(-1.30,.16,0))
	await wait_ticks(15)
	await press(KEY_F)
	check(survival.panel.active() and survival.target.get("id")==pantry.id,"조사 창")
	if failed:return
	var stock=survival.storage
	var food: int=stock.shelves[pantry.id].supplies.food
	survival.choose("all")
	check(stock.life.food==food and stock.life.water>0,"모두 챙기기")
	survival.choose("switch")
	survival.choose("food")
	await press(KEY_F)
	check(stock.life.food==food-1 and stock.shelves[pantry.id].supplies.food==1,"물품 보관")
	check(survival.save_game(FILE),"물자 저장")
	await press(KEY_E)
	check(stock.life.food==food,"빠른 수집")
	check(survival.load_game(FILE),"보관함 불러오기")
	await wait_ticks(12)
	stock=survival.storage
	check(stock.life.food==food-1 and stock.shelves[pantry.id].supplies.food==1,"보관함 위치와 수량 복원")
	await press(KEY_E)
	await press(KEY_E)
	check(stock.life.food==food and stock.shelves[pantry.id].supplies.is_empty(),"빈 수납장 재생성 방지")
	stock.shelves.test={"bag":{"rifle":15,"556":20},"supplies":{}}
	stock.transfer("test","arms","rifle")
	check(stock.gear.bag.get("rifle")==1 and stock.shelves.test.bag.rifle==14,"하나만 옮기기")
	stock.transfer("test","arms","all")
	check(stock.gear.weight()<=stock.gear.capacity() and stock.gear.bag.rifle+stock.shelves.test.bag.rifle==15,"초과 장비 보존")
	survival.leave()
	print("103동 1·2층, 입출고, 저장 복원 검사 완료")


func compounds() -> void:
	for i in 3:
		city_walk.jump(layer.ORIGIN+layer.access(16+i),true)
		await wait_ticks(6)
		var field=survival.field
		check(field.guards.size()==3 and field.number==i,"군부대 경비 인원")
		var guard=field.guards[1]
		var start: Vector3=guard.position
		await wait_ticks(15)
		check(start.distance_to(guard.position)>.01,"초소 내부 순찰")
		if i==0:
			check(survival.save_game(FILE+".camp") and survival.load_game(FILE+".camp"),"외곽 빈 지형 구역 복원")
			await wait_ticks(6)
			DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE+".camp"))
		for soldier in field.guards:field.strike(soldier,200.,true)
		var outside: Dictionary=field.camp.holders[0]
		hero.position=field.camp.to_global(outside.pos+Vector3(0,.1,1.32))
		await wait_ticks(8)
		await press(KEY_F)
		check(survival.panel.active() and survival.target.get("id")==outside.id,"부대 야외 물자 조사")
		survival.panel.close()
		for row in POSTS.POSTS:
			var pos := POSTS.center(i)+Vector2(row[0],row[1]+row[3]*.5+1.22)
			city_walk.jump(layer.ORIGIN+pos,true)
			await wait_ticks(6)
			await press(KEY_E)
			await wait_ticks(3)
			var r=survival.current
			check(r!=null and r.entry.role==row[4],"군 시설 현관 "+row[5])
			if not r:return
			var preferred: String=r.BOOK[row[4]][0]
			check(r.fittings.holders.any(func(h):return h.kind==preferred),"용도별 배치 "+row[5])
			for h in r.fittings.holders:
				var loot: Dictionary=survival.storage.inventory(h.id,h.kind)
				if h.kind=="arms":check(loot.bag.has("556"),"보급고 탄약")
				if h.kind=="medicine":check(loot.supplies.has("bandage"),"의무실 붕대")
	survival.field.threat=0
	check(survival.load_game(FILE),"전투 전 저장 복원")
	await wait_ticks(7)
	print("주둔지 3곳과 건물 9동 검사 완료")


func firefight() -> void:
	var field=survival.field
	var stock=survival.storage
	stock.gear._pick({"rifle":1,"556":20,"helmet":1})
	survival._use("rifle")
	survival._use("helmet")
	await press(KEY_R)
	await wait_ticks(98)
	check(hero.armor>0 and stock.gear.loaded.rifle>1,"착용·장전")
	field.bullets.fired.connect(func(_point,_direction,shooter):
		if shooter==hero:player_shots+=1
		else:enemy_shots+=1)
	var gate: Vector2=layer.ORIGIN+POSTS.center(0)+Vector2(0,24)
	city_walk.jump(gate,true)
	await wait_ticks(248)
	var guard=field.guards[0]
	check(enemy_shots>0 and hero.health.current<100 and stock.life.bleeding,"보초 발각·사격·피격")
	check(not survival.save_game(FILE),"교전 중 저장 거부")
	await press(KEY_M)
	check(not layer.city.visible,"전투 중 이동 차단")
	stock.life.bandage=1
	await press(KEY_B)
	check(not stock.life.bleeding and stock.life.bandage==0,"붕대 지혈")
	# 병사 바로 앞에서 총구 방향을 고정해 관통과 피해 판정을 확인한다.
	hero.position=guard.position+Vector3(0,.04,2.15)
	for i in 4:
		hero.rotation.y=0
		hero.look_direction=Vector3.FORWARD
		field.primary=true
		await wait_ticks(9)
		if guard.trauma.dead():break
	check(player_shots>=2 and guard.trauma.dead(),"플레이어 실탄으로 초병 제압")
	if failed:return
	hero.position=guard.position+Vector3(0,.06,1.14)
	await wait_ticks(3)
	await press(KEY_E)
	check(stock.shelves.has("unit0-0") and stock.gear.bag.rifle==2,"군인 소지품 획득")
	city_walk.jump(layer.ORIGIN+layer.access(17),true)
	await wait_ticks(10)
	city_walk.jump(gate,true)
	await wait_ticks(7)
	check(field.guards[0].trauma.dead(),"구역 복귀 후 전사자 유지")
	print("쌍방 실탄 사격 ",enemy_shots," / ",player_shots)


func restart() -> void:
	var stock=survival.storage
	var serial: int=stock.life.id
	hero.health.apply(175.,Vector3.LEFT)
	await wait_ticks(5)
	check(stock.life.dead and stock.drops.size()==1 and stock.gear.bag.is_empty(),"사망 유품")
	await press(KEY_ENTER)
	await wait_ticks(6)
	check(stock.life.id==serial+1 and not stock.life.dead and hero.health.is_alive(),"새 생존자")
	check(stock.shelves.bag0.bag.rifle==2 and stock.shelves.bag0.bag.has("556"),"사망한 인물의 장비")
	check(survival.save_game(FILE) and survival.load_game(FILE),"사망 후 갱신된 전투 기록")
	await press(KEY_O)
	await wait_ticks(3)
	await press(KEY_O)
	await wait_ticks(6)
	var session=current_scene.get_node("KoreaExplorer").survival
	check(session.storage.life.id==serial+1 and session.storage.drops.size()==1,"O 재진입 후 인물과 유품 유지")
