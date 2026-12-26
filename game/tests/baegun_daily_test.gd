extends "res://tests/baegun_community_test.gd"
const House:=preload("res://src/baegun/household.gd")
const Habitat:=preload("res://src/baegun/habitat.gd")
const Stock:=preload("res://src/baegun/stock.gd")


func run()->void:
	await start()
	var one=Stock.new()
	var two=Stock.new()
	var profiles:={}
	var sampled:={}
	for i in 500:
		var key:="380_6/%d/%d"%[i/16,i%16]
		var kind:String=["pantry","wardrobe","desk","medicine"][i%4]
		var data:Dictionary=one.inventory(key,kind)
		var story:=Habitat.profile("380_6",i/16,i%16)
		profiles[story]=true
		check(Stock._profile(key,kind)==story,"가구와 파밍의 세대 일치")
		check(data==two.inventory(key,kind),"생성 순서에 무관한 물자")
		if story=="looted":
			check(Stock._profile(key,kind,"med")=="public","비주택에 세대 흔적 제외")
			var left:=0
			for amount in data.bag.values()+data.supplies.values():left+=int(amount)
			check(left<=2,"약탈된 집 잔여 물품 수량")
		for name in data.bag:
			if name in House.ITEMS:sampled[name]=true
		data.bag.clear()
		check(one.inventory(key,kind).bag.is_empty(),"빈 가구 보존")
	check(profiles.size()==5 and sampled.size()>=12,"세대별 다양성")
	for id in House.ITEMS:
		check(House.Kit.GRAMS.get(id,0)>0 and House.Kit.LABELS.has(id),"무게와 이름 "+id)
	var stock=s.storage
	stock.life.hunger=.78
	stock.life.thirst=.85
	stock.life.water=0
	stock.gear.bag={"misugaru":1,"towel":1}
	stock.use(s.hero,"misugaru",Vector3.ZERO)
	check(stock.gear.bag.get("misugaru")==1,"물 없으면 미숫가루 보존")
	stock.life.water=1
	stock.use(s.hero,"misugaru",Vector3.ZERO)
	check(stock.life.water==0 and stock.life.hunger<.5 and stock.life.thirst<.3 and not stock.gear.bag.has("misugaru"),"물과 미숫가루 소모")
	var before:int=stock.life.bandage
	for i in 2:stock.use(s.hero,"towel",Vector3.ZERO)
	check(stock.life.bandage==before+1,"수건 한 장으로 한 번만 붕대 제작")
	stock.gear.bag["cup_ramen"]=1
	check(s.save_game("user://diet.dat") and s.load_game("user://diet.dat") and s.storage.gear.bag.get("cup_ramen")==1,"생활품 저장")
	print("profiles ",profiles.size()," items ",House.ITEMS.size()," found in homes ",sampled.size())
	if not failed:print("PASS baegun daily")
	quit(1 if failed else 0)
