extends RefCounted
## 새로 찾은 서랍만 시드로 채운다. 빈 사전은 비어 있는 채로 저장된다.
const District := preload("res://src/neighborhood/district.gd")
const Kit := preload("res://src/neighborhood/inventory.gd")
const Medicine := preload("res://src/neighborhood/medicine.gd")
const Household := preload("res://src/baegun/household.gd")
const Habitat := preload("res://src/baegun/habitat.gd")
const LABEL := {"pantry":"주방 수납장","wardrobe":"옷장","tools":"공구대","medicine":"약품장","grocery":"식품 매대","desk":"사무용 책상","arms":"무기함","locker":"사물함","guard":"군인 소지품","drop":"꾸러미","body":"유품"}
const TABLE := {
	"pantry":[["water",1.,1,2],["food",1.,1,3],["knife",.29],["bandage",.22]],
	"grocery":[["food",1.,1,4],["water",.88,1,3],["bandage",.16],["knife",.19]],
	"medicine":[["bandage",1.,1,3],["disinfectant",.8],["painkiller",.7],["splint",.41],["medkit",.48]],
	"wardrobe":[["basic_shirt",.8],["basic_pants",.6],["basic_boots",.5],["pack",.21],["belt",.37],["basic_gloves",.74]],
	"tools":[["parts",1.,1,4],["pipe",.78],["gloves",.48],["pack",.26],["knife",.3],["boots",.32]],
	"desk":[["water",.52],["bandage",.4],["painkiller",.28],["parts",.46],["belt",.16]],
	"locker":[["uniform_jacket",.7],["cargo_trousers",.68],["gloves",.65],["boots",.38],["pack",.63],["pouches",.29],["helmet",.38],["carrier_vest",.49]],
	"arms":[["rifle",.63],["556",1.,12,38],["pistol",.81],["9mm",1.,8,24],["grenade",.43],["carrier_vest",.4]],
	"guard":[["rifle",1.],["556",1.,6,24],["uniform_jacket",.55],["helmet",.52],["boots",.38],["carrier_vest",.35],["bandage",.48]]}
const FOOD := ["food","water","parts","bandage"]
const NAMED := 6 # 모두 챙겼을 때 알림에 이름을 적는 가짓수
var district := District.new()
var shelves := {}
var drops := {}
var gear: RefCounted:
	get:return district.kit
var life: Dictionary:
	get:return district.life


func _init() -> void:
	district.start(10320000)
	district.metabolic_rate=.5


# 같은 규칙을 개인 저장과 방에 다시 들어올 인물에 적용한다.
static func valid_life(data: Variant) -> bool:
	if not data is Dictionary or not Medicine.valid(data):return false
	for key in District.SHAPES.life:
		if typeof(data.get(key))!=typeof(District.SHAPES.life[key]):return false
	if data.id<1:return false
	for item in FOOD:
		if not data.get(item) is int or data[item]<0:return false
	for gauge in ["hunger","thirst","fatigue","warmth"]:
		if not (data[gauge]>=0. and data[gauge]<=1.):return false
	return true


func inventory(key: String, kind: String, role:="home") -> Dictionary:
	if not shelves.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed=hash([key,kind,district.roll.seed])
		var data := {"supplies":{},"bag":{}}
		for row in TABLE.get(kind,[]):
			if rng.randf()>row[1]:continue
			var group: Dictionary=data.supplies if row[0] in FOOD else data.bag
			group[row[0]]=rng.randi_range(row[2],row[3]) if row.size()==4 else 1
		# 생활품은 기존 물품을 먼저 뽑은 다음 결정한다. 약탈 흔적이 있으면 남은 수량도 제한한다.
		var profile: String=_profile(key,kind,role)
		Household.fill(data.bag,kind,profile,rng)
		if profile=="looted":
			var keys:Array=data.bag.keys()+data.supplies.keys()
			while keys.size()>2:
				var removed:String=keys.pop_at(rng.randi_range(0,keys.size()-1))
				data.bag.erase(removed)
				data.supplies.erase(removed)
			for goods in [data.bag,data.supplies]:
				for item in goods:goods[item]=1
		var note: String=Household.note(kind,profile)
		if not note.is_empty():data["note"]=note
		shelves[key]=data
	return shelves[key]


# 열쇠는 "건물/층/보관함 순번"이고 부대 건물만 주소 뒷자리가 음수다(addresses.gd). 야적장과 병사의 열쇠에는 층이 없다.
static func _profile(key: String, kind: String, role:="home") -> String:
	var part: PackedStringArray=key.split("/")
	if part.size()!=3 or part[0].contains("_-"):return "base"
	if part[1]=="-1" or role!="home" or not kind in Household.ROOMS:return "public"
	return Habitat.profile(part[0],part[1].to_int(),part[2].to_int())


## 색상만 계산한다. 열어 보지 않은 가구를 미리 채우지 않는다.
func tag(key: String) -> int:
	if not shelves.has(key):return 0
	var pile:Dictionary=shelves[key]
	return 1 if pile.bag.is_empty() and pile.supplies.is_empty() else 2


func spare() -> Dictionary:
	var result: Dictionary=gear.bag.duplicate()
	for k in [gear.weapon]+gear.worn.values():
		if result.has(k):
			result[k]-=1
			if result[k]<=0:result.erase(k)
	for item in FOOD:
		if life[item]>0:result[item]=life[item]
	return result


func transfer(key: String, kind: String, id: String, storing := false, role:="home") -> String:
	var data := inventory(key,kind,role)
	if storing:
		if not spare().has(id):return "착용 중인 물건"
		var dst: Dictionary=data.supplies if id in FOOD else data.bag
		if id in FOOD:life[id]-=1
		else:gear.drop(id)
		dst[id]=dst.get(id,0)+1
		return "보관함에 넣음"
	var labels := PackedStringArray()
	for item in data.supplies.keys():
		if id!="all" and item!=id:continue
		var n: int=data.supplies[item] if id=="all" else 1
		life[item]+=n
		data.supplies[item]-=n
		if data.supplies[item]<=0:data.supplies.erase(item)
		labels.append("%s ×%d"%[District.ITEMS.get(item,"부품"),n])
	if not data.bag.is_empty():
		if id=="all":
			labels.append(_collect(data.bag))
		elif data.bag.has(id):
			var one := {id:1}
			labels.append(gear._pick(one))
			if one.is_empty():
				data.bag[id]-=1
				if data.bag[id]<=0:data.bag.erase(id)
	return "비어 있음" if labels.is_empty() else "  ·  ".join(labels)


# 들 수 있는 만큼 옮긴다. 생활품까지 모두 적으면 알림이 화면보다 길어져 이름은 앞의 몇 가지만 적는다.
func _collect(pile: Dictionary) -> String:
	var before: Dictionary=pile.duplicate()
	gear._pick(pile)
	var got: PackedStringArray=PackedStringArray()
	var left: PackedStringArray=PackedStringArray()
	for item: String in before:
		var rest: int=pile.get(item,0)
		var taken: int=before[item]-rest
		if taken>0:got.append(gear._named(item,taken))
		if rest>0:left.append(gear._named(item,rest))
	var text: String=_brief(got,"  ·  ")
	if not left.is_empty():text+=("" if got.is_empty() else "   ")+"무거워서 남김: "+_brief(left,", ")
	return text


static func _brief(names: PackedStringArray, gap: String) -> String:
	var text: String=gap.join(names.slice(0,NAMED))
	return text if names.size()<=NAMED else text+" 외 %d종"%(names.size()-NAMED)


func put(at: Vector3, kind: String, data: Dictionary) -> String:
	var key := "bag%d"%drops.size()
	drops[key]={"point":at,"kind":kind}
	shelves[key]=data
	return key


func die(at: Vector3) -> void:
	var saved := {"supplies":{},"bag":gear.bag.duplicate()}
	for gun in gear.loaded:
		var ammo: String=Kit.GUNS[gun].ammo
		if gear.loaded[gun]>0:saved.bag[ammo]=saved.bag.get(ammo,0)+gear.loaded[gun]
	for item in FOOD:
		if life[item]>0:saved.supplies[item]=life[item]
	put(at,"body",saved)
	district.kit=Kit.new()
	life.dead=true
	for item in FOOD:life[item]=0


func use(hero, id: String, at: Vector3) -> String:
	if id.begins_with("drop_"):
		var item := id.trim_prefix("drop_")
		var before: int=gear.bag.get(item,0)
		var text: String=gear.drop(item)
		if before>gear.bag.get(item,0):put(at,"drop",{"supplies":{},"bag":{item:1}})
		return text
	if id in District.SUPPLIES:
		var before: int=life[id]
		var msg := district.use(id)
		if id=="bandage" and life[id]<before:
			Medicine.Wounds.treat(life,id)
			hero.health.current=minf(hero.health.maximum,hero.health.current+8)
		return msg
	if id in Medicine.ITEMS:return Medicine.use(hero,life,gear,id)
	if Household.ITEMS.has(id):return Household.use(hero,life,gear,id)
	if id=="parts":return "수리용 부품"
	return gear.equip(id)


func tick(hero, delta: float, outside: bool) -> void:
	if life.dead:return
	var loss := district.needs(delta,outside,hero.sprinting or hero.wants_run,gear.chill(0,0))
	district.clock+=delta
	if life.bleeding:loss+=delta*District.BLEED_LOSS
	hero.thirst=life.thirst
	hero.fatigue=life.fatigue
	Medicine.tick(hero,life,delta)
	if loss>0:hero.health.apply(loss,Vector3.ZERO,false)
