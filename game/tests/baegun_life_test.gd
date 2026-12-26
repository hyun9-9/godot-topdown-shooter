extends "res://tests/baegun_city_test.gd"
## 시민, 가족, 식생활, 옥상, 전선과 옛 저장 형식을 함께 검사한다.
func run() -> void:
	await start()
	await preset()
	city=s.citylife
	player=s.hero
	s.storage.life.merge({"food":7,"water":9,"parts":9,"bandage":5},true)
	await neighbors()
	await domestic()
	await rooftop()
	await campaign()
	print("baegun_life_test: ","FAIL" if failed else "PASS")
	quit(int(failed))


func neighbors() -> void:
	var res=city.residents
	await approach_family(s.community.kin.current(1))
	await press(KEY_F6)
	if city.page!=1:await select_button("이웃")
	await wait_ticks(4)
	var rec:Dictionary=s.community.kin.records[1]
	var trust:int=rec.trust
	await select_button("가족과 이야기")
	await wait_ticks(4)
	check(rec.trust==trust+3,"가족 대화 신뢰")
	await picture("kin_work")
	s.choose("city1_kin_job")
	check(res._task(1)[0]<0,"주민 추천 전 가족 일자리 보류")
	s.panel.close()
	check(res.actors.size()==3,"거점 시민 3명")
	if res.actors.is_empty():return
	var nearby=false
	for body in res.actors:
		for dir in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
			var pt:Vector3=body.position+dir*1.18
			if not w.atlas.clear_at(w.origin+Vector2(pt.x,pt.z)):continue
			player.position=pt+Vector3.UP*.05
			await wait_ticks(5)
			if res.choices(1,player).has("talk"):
				nearby=true
				break
		if nearby:break
	check(nearby,"시민 접근")
	if nearby:
		var id:int=res._nearest(player)
		var before:int=res._standing(id,1)
		await press(KEY_F6)
		if city.page!=1:await select_button("이웃")
		await select_button("이야기하기")
		await wait_ticks(4)
		check(res._standing(id,1)>before,"대화와 관계")
		check(not res.choices(1,player).has("talk"),"대화 보상 중복 방지")
		await picture("civilian")
		if res.choices(1,player).has("trade"):
			var life:Dictionary=s.storage.life.duplicate()
			s.choose("city1_trade")
			check(life!=s.storage.life,"물물교환")
		s.choose("city1_gift")
		check(res._sponsor(1,0)>=0,"주민 추천")
		s.panel.close()
		await approach_family(1)
		if not s.family.near(1,player):
			player.position=s.family._bodies[1].position+Vector3.RIGHT
			await wait_ticks(5)
		print(city.perform(1,"city1_kin_job"))
		check(res._task(1)[0]==0,"가족 일자리")
	var snap:Dictionary=res.snapshot()
	check(res.valid(snap) and var_to_bytes(snap).size()<16384,"주민 저장 및 전송 크기")
	check(s.save_game(FILE) and s.load_game(FILE),"주민 정보 복원")
	await wait_ticks(15)
	check(res._task(1)[0]==0 and not res._ties.is_empty(),"가족과 주민 관계 복원")
	print("가족과 주민 완료")


func domestic() -> void:
	s.leave()
	w.jump(e.ORIGIN+e.access(0),true)
	await wait_ticks(12)
	await move("move_forward",154)
	await press(KEY_E)
	await move("move_forward",71)
	check(s.current!=null,"주택 진입")
	if not is_instance_valid(s.current):return
	var food=city.food
	var life:Dictionary=s.storage.life
	var me:Dictionary=food._person(1)
	food._gather(me,{"potato":2,"greens":2,"seed":2,"raw":2})
	var water:int=life.water
	print("물 끓이기 ",city.perform(1,"city2_food_boil"))
	check(life.water>water and not me.stock.has("raw"),"끓여 정수")
	print("조리 ",city.perform(1,"city2_food_cook_soup"))
	check(me.stock.get("soup",0)==2,"실내 조리")
	life.hunger=.7
	city.perform(1,"city2_food_eat_soup")
	check(life.hunger<.4 and me.stock.get("soup",0)==1,"먹고 회복")
	city.perform(1,"city2_food_store")
	check(not food.cellars.is_empty(),"공용 저장고")
	city.perform(1,"city2_food_take")
	var parts:int=life.parts
	city.perform(1,"city6_make_pack")
	check(life.parts==parts-4 and s.storage.gear.bag.has("pack"),"실내 제작")
	var earlier:Dictionary=me.duplicate(true)
	food._spoil(earlier,s.community.clock+10000.)
	check(earlier.stock.has("rot") and not earlier.stock.has("soup"),"부패")
	await press(KEY_F6)
	if city.page!=2:await select_button("생활")
	await wait_ticks(3)
	await picture("kitchen")
	s.panel.close()
	check(food.valid(food.snapshot()),"식량 저장")
	check(s.link.room._is_plain({"food":food.public_state(1)}),"식량 전송 형식")
	var old:float=s.community.clock
	city.perform(1,"city3_sleep")
	await wait_ticks(20)
	check(s.community.clock>old+1.6,"수면 시간 가속")
	Input.action_press("move_back")
	await wait_ticks(3)
	Input.action_release("move_back")
	await wait_ticks(10)
	check(player.sleep_left==0. and city.partners.time_scale()==1.,"이동하면 기상")
	print("주택 생활 완료")


func rooftop() -> void:
	if not is_instance_valid(s.current):return
	var r=s.current
	var start:Vector2=r.hall.foot-Vector2(.9,0)
	var top:int=r.hall.count-1
	player.position=r.to_global(Vector3(start.x,r.hall.y0+top*r.hall.RISE+.05,start.y))
	await wait_ticks(15)
	check(r.active==top,"최상층")
	await move("move_right",226)
	check(r.is_roof() and player.is_on_floor(),"계단으로 옥상 진입")
	if not r.is_roof():return
	await picture("roof")
	var food=city.food
	var me:Dictionary=food._person(1)
	food._gather(me,{"seed":1})
	print(city.perform(1,"city2_food_till"))
	check(food.plots.size()==1,"옥상 경작")
	if food.plots.is_empty():return
	city.perform(1,"city2_food_sow_lettuce")
	city.perform(1,"city2_food_irrigate")
	var bed:Dictionary=food.plots[1]
	check(bed.crop=="lettuce" and bed.moist>.9,"상추 파종과 관수")
	for i in 4:
		food._grow(bed,110.)
		city.perform(1,"city2_food_irrigate")
		city.perform(1,"city2_food_weed")
	await wait_ticks(26)
	check(bed.grown>=1. and city.work._beds.has(1),"작물 성장")
	await picture("lettuce")
	check(s.save_game(FILE) and s.load_game(FILE),"옥상 저장")
	await wait_ticks(19)
	check(s.current!=null and s.current.is_roof() and player.is_on_floor(),"옥상 불러오기")
	city.perform(1,"city2_food_harvest")
	check(food._person(1).stock.has("lettuce") and food.plots[1].crop=="","수확물과 빈 밭")
	await move("move_left",226)
	check(s.current!=null and s.current.active==top and player.is_on_floor(),"옥상에서 최상층 하행")
	print("옥상 왕복과 텃밭 완료")


func campaign() -> void:
	s.leave()
	w.jump(e.ORIGIN+e.access(0),true)
	await wait_ticks(10)
	var c=s.community.campaign
	var life:Dictionary=s.storage.life
	life.food=9
	life.water=9
	life.parts=9
	var pos:Vector2=e.access(0)
	city.front.order(1,pos,"found",life)
	var org:int=c.players[0].org
	check(org>=0,"세력 창설")
	if org<0:return
	city.front.order(1,pos,"supply",life)
	await wait_ticks(5)
	check(city.front._routes.has(0) and city.front._routes[0].has("pos"),"보급 이동")
	c.orgs[org].members=12
	var point:Vector2=e.access(18)
	city.front.order(1,point,"absorb",life)
	check(c.zones[3].owner==org and city.front.roster.size()==3,"방위대 병합")
	w.jump(e.ORIGIN+point,true)
	await wait_ticks(8)
	var g=s.field.guards
	check(g.size()==3 and g[0].target==null and g[1].target==player and g[2].target==null,"전향·저항·이탈")
	s.field.threat=0.
	check(s.save_game(FILE),"세력 저장")
	var file:=FileAccess.open(FILE,FileAccess.READ)
	var data:Dictionary=file.get_var(false)
	file.close()
	var broken:=data.duplicate(true)
	broken.citylife.front.count=INF
	file=FileAccess.open(FILE,FileAccess.WRITE)
	file.store_var(broken)
	file.close()
	var previous=s.community
	check(not s.load_game(FILE) and previous==s.community,"손상된 기록 거부")
	data.format=2
	data.erase("citylife")
	file=FileAccess.open(FILE,FileAccess.WRITE)
	file.store_var(data)
	file.close()
	check(s.load_game(FILE) and city.food.plots.is_empty(),"형식 2 이관")
	print("보급과 병합 검사 완료")
