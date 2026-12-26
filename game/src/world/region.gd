extends RefCounted
## 도로와 지번은 서버, 지도, 거리의 공통 자료다. 좌표 단위는 m.
const South:=preload("res://src/world/south.gd")
const Geography := preload("res://src/world/geography.gd")
const HEIGHT := 3.6
const STAIR_X := 1.94
const START_Z := 3.70
const END_Z := -3.05
const NAMES := ["해솔시","금강시","남천시","도원시","백운시","서림시","은호시","다온시","청람시","하진시"]
const KINDS := ["주택","식료품점","약국","의원","정비소","철물점","치안센터","의류점","식당","물류창고"]
const SPECIAL := [1,5,3,8,6,0,2,7,4,9]
const PROFILE := ["시장 거리","공구 상가","의료 지구","식당가","행정 지구","전원 주택단지","약재 시장","섬유 상가","자동차 거리","물류단지"]
const DISTRICTS := Rect2(281.0,16.0,4096.0,3472.0)
const COUNT := South.START+South.WIDTH*12
const BLOCK := 48.0
const DENSITY := [86,71,84,77,76,58,70,91,62,54]
const SHELVES := [
	[{"basic_shirt":1,"basic_pants":1},{"knife":1}], [{"pack":1},{"basic_gloves":1}],
	[{"disinfectant":2},{"painkiller":2}], [{"medkit":1},{"splint":1,"disinfectant":1}],
	[{"gloves":1,"pipe":1},{"boots":1}], [{"pipe":1},{"belt":1,"gloves":1}],
	[{"pistol":1,"9mm":8},{"helmet":1}], [{"cargo_trousers":1,"uniform_jacket":1},{"pack":1,"basic_boots":1}],
	[{"knife":1},{"basic_gloves":1}], [{"556":12},{"pouches":1,"carrier_vest":1}]
]
const SUPPLY := [["food","water"],["water","food"],["bandage","water"],["bandage","bandage"],["parts","parts"],["parts","parts"],["bandage","parts"],["water","food"],["food","water"],["parts","food"]]
const DISPLAY := {"food":"식량","water":"식수","bandage":"붕대","parts":"부품"}
const SHELF_LABELS := [["옷장","찬장"],["계산대","상품 진열대"],["약장","조제대"],["응급 보관함","처치대"],["공구함","부품 선반"],["철재 보관함","작업대"],["무기함","장비함"],["옷걸이","재고함"],["식자재 선반","냉장고"],["화물 상자","보급 선반"]]

# 기존 1층 번호는 고정하고 2층은 별도 이름으로 기록한다.
const UP_LABELS := [
	["침실 옷장","거실 수납장"],["창고 상자","사무용 서랍"],["비상 약품함","야간 당직함"],
	["병동 의료함","간호사 서랍"],["정비 부품함","사무실 책상"],["작업복 사물함","자재 상자"],
	["지휘실 보관함","당직자 사물함"],["피복 보관함","재봉 도구함"],["직원 사물함","비상식량 상자"],["화물 상자","운송 장비함"]
]
const UP_LOOT := [
	[{"basic_boots":1},{"pack":1}], [{"knife":1},{"basic_shirt":1}],
	[{"medkit":1},{"disinfectant":1,"splint":1}], [{"medkit":1,"painkiller":1},{"splint":1,"disinfectant":2}],
	[{"pipe":1},{"belt":1}], [{"gloves":1},{"knife":1}],
	[{"556":12},{"uniform_jacket":1,"9mm":6}], [{"cargo_trousers":1},{"basic_gloves":1}],
	[{"basic_pants":1},{"knife":1}], [{"pouches":1},{"boots":1}]
]

static func upstairs(h:Dictionary) -> bool:
	if h.is_empty(): return false
	if h.kind in [3,6]: return true
	if h.kind==0: return h.variant<2 or h.city==5
	if h.kind==9: return h.city==9 or h.variant==0
	return h.variant==1 or h.kind==SPECIAL[h.city]

static func local_point(h:Dictionary, p:Vector2) -> Vector2:
	return (p-h.at)*(-1.0 if h.id%4<2 else 1.0)

static func level_y(local:Vector2) -> float:
	return HEIGHT*clampf((START_Z-local.y)/(START_Z-END_Z),0,1)

static func center(city: int) -> Vector2:
	return Vector2(696 + 816 * (city % 5), 450 + 864 * (city / 5))

static func city_at(p: Vector2) -> int:
	if not DISTRICTS.has_point(p):
		return -1
	return clampi(roundi((p.x - 696) / 816.0), 0, 4) + (5 if p.y >= 882.0 else 0)

static func valid(at: Vector3) -> bool:
	var p:=Vector2(at.x,at.z)
	if not at.is_finite() or not DISTRICTS.has_point(p): return false
	if absf(at.y)<.5: return true
	var house:=closest(p)
	if not contains(house,p) or not upstairs(house): return false
	var local:=local_point(house,p)
	if absf(local.x-STAIR_X)<1.0 and local.y>=END_Z and local.y<=START_Z:
		return absf(at.y-level_y(local))<.35
	return absf(at.y-HEIGHT)<.3

## 구버전의 계단 자리에 서 있었으면 통로 쪽으로 비킨다.
static func safe_spawn(at:Vector3) -> Vector3:
	if at.x<281: return at
	var p:=Geography.dry(Vector2(at.x,at.z),.38)
	var h:=closest(p)
	if contains(h,p) and upstairs(h) and absf(at.y)<.01:
		var local:=local_point(h,p)
		if absf(local.x-STAIR_X)<1.28 and local.y>END_Z-.46 and local.y<START_Z-.12:
			p.x=h.at.x
	return Vector3(p.x,at.y,p.y)

static func block_at(city: int, b: Vector2i) -> Vector2:
	return center(city) + Vector2(b) * BLOCK + Vector2(24,24)

static func lot(city: int, bx: int, bz: int, slot: int) -> Dictionary:
	if city < 0 or city >= 10 or bx < -5 or bx > 4 or bz < -5 or bz > 4 or slot < 0 or slot > 3:
		return {}
	var code := city*400 + (bz+5)*40 + (bx+5)*4 + slot
	var block := Vector2i(bx,bz)
	var roll := absi(hash(Vector3i(city+170,bx,bz)))
	var pick := absi(hash(Vector2i(5579,code)))
	var central := bx in [-1,0] and bz in [-1,0]
	# 각 중심 교차로에서 응급·식료·정비와 지역 특산품을 모두 구할 수 있다.
	var kind := 0
	if central:
		var i := (bz+1)*8 + (bx+1)*4 + slot
		kind = [0,1,2,3,4,5,6,7,8,9,0,1,SPECIAL[city],SPECIAL[city],2,3][i]
	else:
		if roll % 13 == 0 or pick % 100 >= DENSITY[city]:
			return {}
		var belt := maxi(absi(bx), absi(bz))
		if (bx == 0 or bz == -1 or roll % 4 == 0) and pick % 3 != 0:
			kind = SPECIAL[city]
		elif belt >= 3:
			kind = [0,0,0,0,4,5,9,1,8][(pick / 13) % 9]
		else:
			kind = (pick / 41) % 10
	var at := block_at(city,block) + Vector2(-9 if slot%2 == 0 else 9,-9 if slot<2 else 9)
	return {"at":at, "kind":kind, "id":code, "city":city, "variant":(pick/17)%4}

static func lookup(code:int) -> Dictionary:
	if code>=4000: return South.lookup(code)
	if code<0:
		return {}
	return lot(code / 400, (code/4)%10-5, (code/40)%10-5, code%4)

static func closest(p:Vector2) -> Dictionary:
	var city := city_at(p)
	if city < 0:
		return {}
	if p.y>=1760:
		for h in South.around(p,10):
			return h
		return {}
	var b := Vector2i(((p - center(city))/BLOCK).floor())
	var local := p - block_at(city,b)
	return lot(city,b.x,b.y,int(local.x>0) + int(local.y>0)*2)

static func contains(house:Dictionary, p:Vector2) -> bool:
	if house.is_empty(): return false
	var rel:Vector2 = (p-house.at).abs()
	return rel.x < 7.0 and rel.y < 6.0

static func indoor(at:Vector3) -> bool:
	if at.x<281.0: return false
	var p := Vector2(at.x,at.z)
	return contains(closest(p),p)

static func number(house:Dictionary)->int:
	if house.has("village"):return ((house.id-South.START)/2)%68+1
	return house.id%400+1

static func street_name(at:Vector3) -> String:
	var p := Vector2(at.x,at.z)
	var city := city_at(p)
	if city<0: return ""
	var house := closest(p)
	if contains(house,p):
		var story:=""
		if upstairs(house):
			story="  2층" if at.y>HEIGHT-.2 else ("  계단" if at.y>.25 else "  1층")
		return "%s   %s  %03d%s" % [South.VILLAGES[house.village] if house.has("village") else NAMES[city],KINDS[house.kind],number(house),story]
	if p.y>=1760:return South.VILLAGES[South.district(p)]+"  ·  "+["농경지","산림길","고갯길"][South.district(p)/5]
	if p.x>=696 and p.x<=3960 and absf(p.y-Geography.riverside(p.x))<4.4: return "솔내강  ·  강변도로"
	if absf(p.y-Geography.river(p.x))<32:
		var i:=Geography.crossing(p.x)
		return Geography.BRIDGES[i] if absf(p.x-Geography.bridge_x(i))<5.5 else "솔내강"
	var d := (p-center(city)).abs()
	if maxf(d.x,d.y)>245: return NAMES[city]+" 외곽"
	return NAMES[city]+"  ·  "+PROFILE[city]

static func door(code:int) -> Vector2:
	var entry := lookup(code)
	return entry.at + Vector2(0, -6 if code%4<2 else 6)

static func shelf(house:Dictionary, index:int) -> Vector2:
	var side := -1.0 if house.id%4<2 else 1.0
	return house.at + Vector2(-4.7 if index%2==0 else 4.7,-2)*side

static func key(code:int,slot:int) -> String:
	return ("city_upper_%d" if slot>=2 else "city_%d") % (code*2+slot%2)

static func taken(world, code:int,slot:int) -> bool:
	var pile:Dictionary = world.caches.get(key(code,slot),{})
	return pile.has("bag") and pile.bag.is_empty() and pile.get("supplies",{}).is_empty()

static func nearby(at:Vector3, world, include_empty:=false) -> Dictionary:
	var p := Vector2(at.x,at.z)
	var h := closest(p)
	if h.is_empty(): return {}
	if absf(at.y)<.45 and p.distance_to(door(h.id))<1.88:
		return {"id":"town_door","code":h.id,"title": KINDS[h.kind]+(" 닫기" if world.city_doors.has(h.id) else " 열기")}
	if not contains(h,p): return {}
	var high:=absf(at.y-HEIGHT)<.26 and upstairs(h)
	if not high and absf(at.y)>.35: return {}
	for index in 2:
		var i:=index+(2 if high else 0)
		if p.distance_to(shelf(h,i))<1.94 and (include_empty or not taken(world,h.id,i)):
			var label:String=UP_LABELS[h.kind][index] if high else SHELF_LABELS[h.kind][index]
			return {"id":key(h.id,i),"code":h.id,"slot":i,"title":label+" 조사"}
	return {}

## 열어 보기만 했을 때는 세계를 바꾸지 않는다. 서버와 손님이 같은 지번·시드로 재고를 계산한다.
static func _local_stock(world,source:Dictionary)->Dictionary:
	if world.caches.has(source.id):
		var existing:Dictionary=world.caches[source.id]
		if not existing.bag.is_empty() or not existing.get("supplies",{}).is_empty() or world.clock<world.restock.get(source.id,INF):
			return existing
	var preview:=preload("res://src/neighborhood/inventory.gd").new()
	preview.loot(source.source,hash([world.roll.seed,source.id]))
	var pile:=preview.snapshot()
	pile.supplies={}
	if source.has("site") or source.has("east"):
		var site:int = source.get("site",-1)
		var supply:String = ["food","water","bandage","food","parts","water","parts","food"][site] if site>=0 else ["food","water","bandage","parts"][source.east%4]
		var amount := 2 if site in [0,2,3,6] else 1
		pile.supplies[supply]=amount
		if site>=0:
			var bonus: String = ["pack","basic_shirt","basic_gloves","knife","belt","basic_pants","pipe","boots"][site]
			pile.bag[bonus]=1
		elif source.east%4==0:
			pile.bag["556"]=8
	if source.has("index"):
		pile.supplies={"water":1,"food":1,"bandage":1,"parts":1}
		match int(source.index):
			0: pile.bag.merge({"pistol":1, "9mm":12},true)
			1: pile.bag.merge({"belt":1, "knife":1},true)
			2: pile.bag.merge({"pack":1},true)
			3: pile.bag.merge({"uniform_jacket":1, "cargo_trousers":1},true)
			4: pile.bag.merge({"boots":1,"basic_gloves":1},true)
			5: pile.bag.merge({"carrier_vest":1, "pouches":1},true)
			6: pile.bag.merge({"helmet":1,"grenade":1},true)
			7: pile.bag.merge({"rifle":1,"556":18},true)
			_: pile.bag.merge({"556":8,"9mm":6},true)
	return pile

static func stock(world, source:Dictionary) -> Dictionary:
	if not source.has("code"):return _local_stock(world,source)
	var h := lookup(source.code)
	var slot:int = source.slot
	var id := key(h.id,slot)
	if world.caches.has(id): return world.caches[id]
	var bag:Dictionary = (UP_LOOT[h.kind][slot%2] if slot>=2 else SHELVES[h.kind][slot]).duplicate()
	var value := absi(hash([world.roll.seed,id]))
	if h.kind == 6 and slot == 1 and value%4 == 0:
		bag.merge({"rifle":1, "556":12})
	if value % 7 == 0: bag["grenade" if h.kind==6 else "painkiller"] = 1
	if h.kind == 0 and slot == 0 and value%2 == 0: bag["basic_boots"] = 1
	var supplies := {}
	supplies[SUPPLY[h.kind][slot%2]] = 1 + int(value%3==0) + int(h.kind==SPECIAL[h.city])
	return {"bag":bag, "supplies":supplies}

static func _remove_one(items:Dictionary, item:String) -> void:
	items[item] -= 1
	if items[item] == 0: items.erase(item)

## 차고 있는 장비 한 벌과 손에 든 물건은 보관 대상에서 제외한다.
static func spare(gear, life:Dictionary) -> Dictionary:
	var items:Dictionary=gear.bag.duplicate()
	for held:String in gear.worn.values()+[gear.weapon]:
		if items.has(held): _remove_one(items,held)
	for item:String in DISPLAY:
		if life.get(item,0)>0: items[item]=life[item]
	return items

const MAX_TYPES:=12
const MAX_STACK:=99

static func deposit(world, gear, life:Dictionary, source:Dictionary, item:String) -> String:
	if not spare(gear,life).has(item): return ""
	var pile:=stock(world,source)
	var supplies:Dictionary=pile.get("supplies",{})
	var target:Dictionary=supplies if DISPLAY.has(item) else pile.bag
	if target.get(item,0)>=MAX_STACK or (not target.has(item) and pile.bag.size()+supplies.size()>=MAX_TYPES):
		return "보관할 자리가 없다."
	if DISPLAY.has(item):
		life[item]-=1
	else:
		var before:int=gear.bag[item]
		gear.drop(item)
		if gear.bag.get(item,0)!=before-1: return ""
	target[item]=target.get(item,0)+1
	pile["supplies"]=supplies
	world.caches[key(source.code,source.slot) if source.has("code") else source.id]=pile
	return str(DISPLAY.get(item,gear.LABELS.get(item)))+" 보관"

static func search(world, gear, life:Dictionary, source:Dictionary, pick:String="all") -> String:
	var pile := stock(world,source)
	# 구버전의 가구는 첫 수색 때 소모품을 전부 옮긴 상태다.
	var supplies:Dictionary = pile.get("supplies",{})
	if pick!="all" and not supplies.has(pick) and not pile.bag.has(pick): return ""
	world.caches[key(source.code,source.slot) if source.has("code") else source.id] = pile
	if pick=="all":
		var result := ""
		for item:String in supplies:
			life[item] += supplies[item]
			result += "%s +%d   "%[DISPLAY[item],supplies[item]]
		supplies.clear()
		if not pile.bag.is_empty(): result += gear.recover(pile)
		return result.strip_edges()
	if supplies.has(pick):
		life[pick] += 1
		_remove_one(supplies,pick)
		return DISPLAY[pick]+" +1"
	var single := {"bag":{}}
	single.bag[pick] = 1
	var message:String = gear.recover(single)
	if single.bag.is_empty(): _remove_one(pile.bag,pick)
	return message

static func local_state(at:Vector3,world) -> Dictionary:
	var piles := {}
	var doors := {}
	for id:String in world.caches:
		if not id.begins_with("city_"): piles[id]=world.caches[id]
	var p := Vector2(at.x,at.z)
	var city := city_at(p)
	if p.y>=1760:
		for h in South.around(p,96):
			if world.city_doors.has(h.id): doors[h.id]=true
			for i in 4:
				var name:=key(h.id,i)
				if world.caches.has(name): piles[name]=world.caches[name]
	elif city>=0:
		var b := Vector2i(((p-center(city))/BLOCK).floor())
		for bx in range(maxi(-5,b.x-1),mini(5,b.x+2)):
			for bz in range(maxi(-5,b.y-1),mini(5,b.y+2)):
				for slot in 4:
					var code := city*400+(bz+5)*40+(bx+5)*4+slot
					if world.city_doors.has(code): doors[code]=true
					for i in 4:
						var name := key(code,i)
						if world.caches.has(name): piles[name]=world.caches[name]
	return {"doors":doors,"caches":piles}
