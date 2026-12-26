extends SceneTree
## 수색 기록이 가득 찬 세계의 저장과 근거리 전송, 개인 물건 보관을 확인한다.
const District := preload("res://src/neighborhood/district.gd")
const Region := preload("res://src/world/region.gd")
var failures:=0

func _initialize()->void:
	run.call_deferred()

func check(ok:bool,label:String)->void:
	if not ok:
		printerr("FAIL ",label)
		failures+=1

func run()->void:
	var d:=District.new()
	d.start(712)
	var h:=Region.lot(2,-1,-1,3)
	var source:={"code":h.id,"slot":2}
	var name:=Region.key(h.id,2)
	# 기존 저장의 소모품은 이미 지급했다.
	d.caches[name]={"bag":{"medkit":1}}
	Region.search(d,d.kit,d.life,source)
	check(d.life.bandage==0 and d.kit.bag.get("medkit")==1,"no legacy refill")
	check(d.kit.restore({"bag":{"rifle":1,"boots":1,"knife":1},"weapon":"rifle","worn":{"shoes":"boots"}}),"equip")
	for held:String in ["rifle","boots","medkit"]:
		check(Region.deposit(d,d.kit,d.life,source,held)=="","not spare "+held)
	Region.deposit(d,d.kit,d.life,source,"knife")
	check(not d.kit.bag.has("knife") and d.caches[name].bag.get("knife")==1,"spare weapon")
	d.life.water=100
	for i in 100:
		Region.deposit(d,d.kit,d.life,source,"water")
	check(d.life.water==1 and d.caches[name].supplies.get("water")==99,"full cabinet")
	d.caches[name].supplies.water=100
	check(not District.new().restore(d.snapshot()),"oversize rejected")
	d.caches.clear()
	d.kit.restore({"bag":{"rifle":10}})
	Region.search(d,d.kit,d.life,source,"medkit")
	check(d.caches[name].bag.get("medkit")==1 and not d.kit.bag.has("medkit"),"overweight leaves item")
	d.kit.restore({})
	d.caches.clear()
	for i in Region.COUNT:
		var house:=Region.lookup(i)
		if house.is_empty(): continue
		d.city_doors[i]=true
		for slot in (4 if Region.upstairs(house) else 2):
			var k:=Region.key(i,slot)
			d.caches[k]=Region.stock(d,{"code":i,"slot":slot})
	print("capacity ",d.caches.size()," places ",d.city_doors.size())
	check(d.caches.size()==9800 and d.city_doors.size()==3113,"full city records")
	var raw:=var_to_bytes(d.snapshot())
	var restored:=District.new()
	check(restored.restore(bytes_to_var(raw)),"restore all")
	check(restored.caches==d.caches and restored.city_doors==d.city_doors,"same stock and doors")
	var local:=Region.local_state(Vector3(h.at.x,Region.HEIGHT,h.at.y),restored)
	check(local.caches.size()<=144 and local.caches.has(name) and local.doors.size()<=36,"bounded sync")
	print("save bytes ",raw.size()," nearby records ",local.caches.size()," bytes ",var_to_bytes(local).size())
	print("city_stock_test ", "PASS" if not failures else "FAIL")
	quit(int(failures>0))
