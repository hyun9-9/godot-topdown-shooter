extends "res://tests/city_stock_test.gd"
## 먹거리·유품·치료·가족·세력의 상태가 한 번의 저장과 재개를 거쳐 이어진다.
const Wounds:=preload("res://src/neighborhood/wounds.gd")

func run()->void:
	var d:=District.new()
	d.start(79)
	var home:=Region.lot(5,-1,-1,0)
	var at:=Vector3(home.at.x,0,home.at.y)
	var local:={"id":"room_0","source":"flat","site":0,"slot":0}
	check(Region.stock(d,local).supplies.food==2 and d.caches.is_empty(),"read-only store")
	Region.search(d,d.kit,d.life,local,"food")
	check(d.life.food==1 and Region.stock(d,local).supplies.food==1,"single tin")
	Region.deposit(d,d.kit,d.life,local,"food")
	check(d.life.food==0 and Region.stock(d,local).supplies.food==2,"local deposit")
	Region.search(d,d.kit,d.life,local)
	d.restock["room_0"]=30.0
	check(Region.stock(d,local).supplies.is_empty(),"no refill before due")
	Region.deposit(d,d.kit,d.life,local,"food")
	d.clock=37
	check(Region.stock(d,local).supplies.food==1,"no restock on stored items")
	d.life.water=1
	d.Kitchen.act(d,d.life,at,"cook")
	d.Kitchen.act(d,d.life,at,"cook")
	check(d.Kitchen.menu(d,at).has("wait") and d.life.food==0,"no double cook")
	check(d.Kitchen.menu(d,at+Vector3.UP*3.6).is_empty(),"same floor only")
	for part:String in Wounds.PARTS:
		Wounds.hit(d.life,part,52 if part=="foot" else 21)
	Wounds.treat(d.life,"splint")
	Wounds.treat(d.life,"bandage")
	check(d.life.wounds.foot.splint and d.life.wounds.foot.bandage,"worst injury first")
	var old:Dictionary=d.life.duplicate(true)
	Wounds.tick(d.life,10,true)
	check(d.life.wounds.foot.severity<old.wounds.foot.severity and Wounds.valid(d.life),"wound healing")
	d.kinship.arrive(2,7,d.roll.seed)
	var prev:int=d.kinship.current(2)
	d.kinship.orphan(2)
	d.kinship.arrive(2,11,d.roll.seed)
	d.kinship.advance(1,d.campaign.zones,d.campaign.players)
	d.Remains.leave(d,at,d.kit,{"water":2})
	d.kit.restore({})
	var bag:={"food":99,"parts":99,"water":99,"bandage":99}
	var c=d.campaign
	c.command(1,"found",0,bag)
	for i in 4:c.command(1,"recruit",0,bag)
	c.command(1,"claim",7,bag)
	c.command(1,"truce",3,bag)
	check(c.choices(1,3).has("protect"),"offer protection on truce")
	c.command(1,"protect",3,bag)
	check(c.allied(c.players[0].org,c.zones[3].owner),"protection")
	c.command(1,"supply",7,bag)
	var spare:int=bag.food
	c.command(1,"supply",7,bag)
	check(spare==bag.food and c.shipments.has(7),"no double dispatch")
	var copy:=District.new()
	check(copy.restore(bytes_to_var(var_to_bytes(d.snapshot()))),"complete save")
	if not failures:
		check(copy.kinship.current(2)!=prev and not copy.kinship.records[prev].active,"old family")
		check(copy.life.wounds==d.life.wounds and copy.caches==d.caches,"care and stock")
		copy.clock+=10
		copy.life.hunger=.8
		copy.Kitchen.act(copy,copy.life,at,"serve")
		check(copy.life.hunger<.3 and copy.pots[home.id].count==1,"fresh meal")
		copy.clock+=500
		check(copy.Kitchen.menu(copy,at).has("cook"),"spoiled meal")
		copy.Remains.recover(copy,at,copy.kit,copy.life)
		copy.Remains.recover(copy,at,copy.kit,copy.life)
		check(copy.life.water==2 and copy.remains.is_empty(),"one recovery")
		c=copy.campaign
		var guard:int=c.zones[7].guard
		c.wave()
		check(c.shipments.is_empty() and c.zones[7].guard>guard,"supply delivered")
		c.truces.clear()
		check(c.report(1,3).contains("공동 방위"),"relationship remains after pact")
		c.command(1,"free",3,bag)
		check(c.patrons.is_empty(),"independent")
		c.zones[7].guard=0
		c.zones[7].unrest=3
		c.waves=3
		c.resistance=2
		c._warfront(PackedStringArray())
		check(c.front==7 and c.zones[7].owner<0,"external breach")
		for i in 60:
			c.wave()
			for zone in c.zones.size():
				check(c.choices(1,zone).size()<=9,"situational orders")
			check(d.campaign.restore(c.snapshot()),"long war save "+str(i))
	var invalid:=d.snapshot().duplicate(true)
	invalid.life.wounds.foot.severity=NAN
	check(not District.new().restore(invalid),"corrupt injury refused")
	print("world_continuity_test ", "PASS" if not failures else "FAIL")
	quit(int(failures>0))
