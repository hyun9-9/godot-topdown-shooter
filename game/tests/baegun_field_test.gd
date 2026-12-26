extends "res://tests/baegun_community_test.gd"
## 같은 실내에서 제작 성공, 장비 사용 중 실패, 여분만 사용한 성공을 검사한다.
const Stock := preload("res://src/baegun/stock.gd")
const Bench := preload("res://src/baegun/workbench.gd")
const Relay := preload("res://src/baegun/relay.gd")


func run() -> void:
	await start()
	await preset()
	_crowd()
	_exchange()
	await _rifle()
	await _door()
	if s.current:_workshop()
	print("baegun_field_test: ","FAIL" if failed else "PASS")
	quit(int(failed))


func _crowd() -> void:
	var stock:=Stock.new()
	for i in 42:
		stock.put(Vector3.RIGHT*(42-i),"drop",{"bag":{"knife":1},"supplies":{}})
	stock.shelves.bag41.bag.clear()
	var keys:=Relay.nearby_drops(stock,Vector3.ZERO)
	check(keys.size()==36 and keys[0]=="bag40" and not keys.has("bag0") and not keys.has("bag41"),"가까운 물자 우선")


func _exchange() -> void:
	var r=s.citylife.residents
	var war=s.community.campaign
	var kin=s.community.kin.records[1]
	kin.alive=true
	kin.food=0
	var seller:=-1
	for i in r.COUNT:
		if r._goods(i)[0]=="food":
			seller=i
			break
	check(seller>=0,"식료품 공급 주민")
	if seller<0:return
	var npc:Dictionary=r._people[seller]
	npc.stock=2
	kin.zone=r._zone(npc.site)
	var land:Dictionary=war.zones[kin.zone]
	land.owner=0
	land.unrest=3
	war.orgs[0].stock=5
	r._mutual_aid()
	check(kin.food==0 and war.orgs[0].stock==5,"소요 중 구호 보류")
	land.unrest=0
	r._mutual_aid()
	check(kin.food==1 and npc.stock==1 and war.orgs[0].stock==4,"주민과 세력 재고 차감")
	kin.food=0
	war.orgs[0].stock=3
	r._mutual_aid()
	check(kin.food==0 and war.orgs[0].stock==3,"세력 최소 비축량")


func _rifle() -> void:
	var kit=s.storage.gear
	kit.bag.merge({"rifle":1,"556":10})
	kit.equip("rifle")
	s._sync()
	await wait_ticks(20)
	var held=s.field.held
	var tip:Vector3=held.muzzle()
	s.field.guns.reload(s.hero,kit)
	var most:=0.
	for i in 116:
		await process_frame
		var next:Vector3=held.muzzle()
		most=maxf(most,tip.distance_to(next))
		tip=next
	print("장전 중 프레임당 총구 최대 이동 ",most," m")
	check(most<.12 and most>.0001 and held._load_blend<.01 and kit.loaded.rifle==10,"장전 동작과 탄창 복귀")
	check(s.field.guns.shoot(s.hero,kit,held),"실탄 사격")
	check(s.brass.shells.size()==1 and not s.field._shot_fx.rigid_casings,"한 발에 탄피 한 개")
	await wait_ticks(85)
	check(s.brass.contacts>0 and kit.loaded.rifle==9,"탄피 낙하와 탄약 소비")
	check(s.field.sound.counts.get(&"combat/brass",0)==1,"단단한 바닥에서 탄피음 한 번")
	for i in 50:s.brass.eject(s.hero.position+Vector3.UP,Vector3.FORWARD)
	check(s.brass.shells.size()==s.brass.CAP,"탄피 수 제한")
	s.brass.clear()
	check(not s.brass.visible and s.brass.shells.is_empty(),"탄피 정리")
	kit.equip("fist")
	s._sync()


func _door() -> void:
	Input.action_press("move_forward")
	await wait_ticks(154)
	Input.action_release("move_forward")
	await wait_ticks(10)
	await press(KEY_E)
	Input.action_press("move_forward")
	await wait_ticks(88)
	Input.action_release("move_forward")
	await wait_ticks(10)
	check(s.current!=null,"103동 진입")


func _workshop() -> void:
	var shop=s.citylife.work
	var stock=s.storage
	var gear=stock.gear
	stock.life.parts=8
	gear.bag["work_rag"]=1
	var hand:Dictionary=s.current.fittings.holders[0]
	stock.shelves[hand.id]={"supplies":{},"bag":{}}
	s.refresh_tags(s.current.fittings)
	check(s.current.fittings.tags[hand.id].seen==1,"빈 수납장")
	stock.shelves[hand.id].bag["pipe"]=1
	s.refresh_tags(s.current.fittings)
	check(s.current.fittings.tags[hand.id].seen==2,"다시 채운 수납장")
	var msg:String=shop.make("make_basic_gloves",s.current,s.hero,stock)
	check("완료" in msg and stock.life.parts==7 and not gear.bag.has("work_rag"),"면장갑 제작")
	check("실내" in shop.make("make_knife",s.current,s.hero,stock),"작업 장소 제한")
	gear.bag["pipe"]=1
	gear.bag["work_rag"]=1
	gear.equip("pipe")
	var before:Dictionary=gear.bag.duplicate()
	check(Bench.assemble("knife",stock)!="" and gear.bag==before,"장착품 보존")
	gear.bag.pipe=2
	check(Bench.assemble("knife",stock)=="" and gear.bag.pipe==1 and gear.weapon=="pipe" and gear.bag.knife==1,"여분만 소비")
	for product in Bench.SALVAGE:
		var sample:=Stock.new()
		for item in Bench.SALVAGE[product].items:
			sample.gear.bag[item]=2
		check(Bench.assemble(product,sample)=="" and sample.gear.bag.has(product),product)
