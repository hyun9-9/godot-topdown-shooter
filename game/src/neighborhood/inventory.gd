extends RefCounted
## 한 인물의 장비 가방. 식량·식수·붕대·부품은 district.life가 따로 센다.
## bag이 소유한 물건 전부이고 weapon과 worn은 그중 쓰는 것을 가리킬 뿐이라 장착해도 수량이 변하지 않는다.
## 탄창에 든 탄(loaded)만 bag에서 빠져나와 있다.

const LABELS := {
	"fist": "맨손",
	"pipe": "쇠파이프",
	"knife": "칼",
	"pistol": "권총",
	"rifle": "소총",
	"grenade": "수류탄",
	"9mm": "9mm탄",
	"556": "5.56탄",
	"basic_shirt": "셔츠",
	"basic_pants": "바지",
	"basic_boots": "신발",
	"basic_gloves": "면장갑",
	"uniform_jacket": "전투복 상의",
	"cargo_trousers": "전투복 바지",
	"boots": "전투화",
	"gloves": "전술장갑",
	"belt": "벨트",
	"carrier_vest": "방탄조끼",
	"pouches": "탄입대",
	"pack": "배낭",
	"helmet": "방탄모",
	"disinfectant": "소독약",
	"painkiller": "진통제",
	"splint": "부목",
	"medkit": "구급상자",
	# 백운시 생활품. 효과와 나오는 곳은 baegun/household.gd에 있다.
	"cup_ramen": "컵라면",
	"instant_rice": "즉석밥",
	"tuna_can": "참치캔",
	"seaweed": "도시락김",
	"choco_pie": "초코파이",
	"hardtack": "건빵",
	"ration": "전투식량",
	"misugaru": "미숫가루",
	"barley_tea": "보리차",
	"soy_milk": "두유",
	"rehydration": "경구수액 분말",
	"coffee_mix": "커피믹스",
	"red_ginseng": "홍삼스틱",
	"heat_pad": "핫팩",
	"foil_blanket": "은박 보온포",
	"thick_socks": "두꺼운 양말",
	"butane": "부탄가스",
	"wet_wipes": "물티슈",
	"soap": "비누",
	"alcohol_swab": "알코올솜",
	"pain_patch": "파스",
	"towel": "수건",
	"batteries": "건전지",
	"power_strip": "멀티탭",
	"water_tablet": "정수알약",
	"work_rag": "면행주",
	"extension": "충전 케이블",
	"scarf": "털목도리",
	"wash_kit": "세면도구",
	"peach": "황도 통조림",
	"porridge": "단호박죽",
	"dried_squid": "마른오징어",
	"plum_juice": "매실 음료",
	"gauze": "멸균 거즈",
	"saline": "세척용 식염수",
	"cold_pack": "냉찜질팩",
	"surgical_tape": "의료용 반창고",
	"field_stew": "전투식량 육개장",
	"canteen": "예비 수통",
	"field_dressing": "개인 압박붕대",
	"field_wire": "야전 통신선",
}
## 개당 무게(g). 정수로 계산해 한도 근처의 반올림 오차를 없앤다.
const GRAMS := {
	"pipe": 1200, "knife": 200, "pistol": 900, "rifle": 3400, "grenade": 400, "9mm": 12, "556": 12,
	"basic_shirt": 250, "basic_pants": 500, "basic_boots": 900, "basic_gloves": 100,
	"uniform_jacket": 1100, "cargo_trousers": 700, "boots": 1200, "gloves": 150, "belt": 300,
	"carrier_vest": 3500, "pouches": 500, "pack": 1500, "helmet": 1400,
	"disinfectant": 250, "painkiller": 50, "splint": 400, "medkit": 900,
	"cup_ramen": 110, "instant_rice": 210, "tuna_can": 150, "seaweed": 15, "choco_pie": 40, "hardtack": 90,
	"ration": 500, "misugaru": 80, "barley_tea": 500, "soy_milk": 200, "rehydration": 20,
	"coffee_mix": 12, "red_ginseng": 10, "heat_pad": 40, "foil_blanket": 60, "thick_socks": 80, "butane": 330,
	"wet_wipes": 300, "soap": 100, "alcohol_swab": 40, "pain_patch": 30,
	"towel": 150, "batteries": 100, "power_strip": 450, "water_tablet": 10,
	"work_rag": 75,
	"extension": 65,
	"scarf": 170,
	"wash_kit": 190,
	"peach": 310,
	"porridge": 280,
	"dried_squid": 60,
	"plum_juice": 250,
	"gauze": 35,
	"saline": 250,
	"cold_pack": 155,
	"surgical_tape": 40,
	"field_stew": 380,
	"canteen": 650,
	"field_dressing": 100,
	"field_wire": 340,
}
## catalog.tres의 슬롯과 같다.
const SLOT_OF := {
	"basic_shirt": "top", "basic_pants": "bottom", "basic_boots": "shoes", "basic_gloves": "gloves",
	"uniform_jacket": "top", "cargo_trousers": "bottom", "boots": "shoes", "gloves": "gloves",
	"belt": "belt", "carrier_vest": "vest", "pouches": "pouches", "pack": "back", "helmet": "head",
}
const WEAPONS := ["pipe", "knife", "pistol", "rifle"]
## 쓰면 없어지는 물건. 약을 써도 되는지는 medicine.gd가 먼저 판정한다.
const CONSUMABLES := ["grenade", "disinfectant", "painkiller", "splint", "medkit"]
const GUNS := {"pistol": {"ammo": "9mm", "mag": 15}, "rifle": {"ammo": "556", "mag": 30}}
## 기본 한도와, 착용했을 때만 늘어나는 한도(g).
const BASE_LIMIT := 14000
const CARRY := {"pack": 10000, "pouches": 2000, "belt": 1000}
## 모두 입으면 합이 0.55다.
const ARMOR := {
	"carrier_vest": 0.25, "helmet": 0.15, "uniform_jacket": 0.06, "cargo_trousers": 0.04,
	"boots": 0.03, "gloves": 0.02, "basic_gloves": 0.01,
}
## [물건, 확률, 최소, 최대]. 총과 방탄 장비는 무장 인력이 있던 곳에서만 드물게 나온다.
## 앞에서부터 차례로 난수를 뽑는다. 같은 시드의 기존 물건이 바뀌지 않게 새 물건은 각 표의 끝에 붙인다.
const TABLES := {
	"start": [["pipe", 1.0, 1, 1], ["gloves", 1.0, 1, 1], ["grenade", 1.0, 1, 1]],
	"flat": [["basic_shirt", 0.28, 1, 1], ["basic_pants", 0.24, 1, 1], ["basic_boots", 0.19, 1, 1],
		["knife", 0.18, 1, 1], ["basic_gloves", 0.2, 1, 1], ["belt", 0.1, 1, 1],
		["pack", 0.05, 1, 1], ["9mm", 0.06, 2, 4],
		["painkiller", 0.16, 1, 1], ["disinfectant", 0.14, 1, 1], ["medkit", 0.03, 1, 1]],
	"store": [["pipe", 0.15, 1, 1], ["knife", 0.15, 1, 1], ["basic_gloves", 0.15, 1, 1],
		["belt", 0.12, 1, 1], ["pack", 0.1, 1, 1],
		["disinfectant", 0.2, 1, 1], ["painkiller", 0.18, 1, 1], ["medkit", 0.04, 1, 1]],
	"city": [["pistol", 0.06, 1, 1], ["9mm", 0.18, 3, 8], ["uniform_jacket", 0.07, 1, 1],
		["cargo_trousers", 0.08, 1, 1], ["boots", 0.08, 1, 1], ["pouches", 0.04, 1, 1],
		["helmet", 0.04, 1, 1],
		["disinfectant", 0.14, 1, 1], ["painkiller", 0.12, 1, 1], ["medkit", 0.06, 1, 1]],
	"farm": [["pipe", 0.35, 1, 1], ["knife", 0.25, 1, 1], ["gloves", 0.15, 1, 1],
		["boots", 0.12, 1, 1], ["pack", 0.08, 1, 1], ["556", 0.05, 2, 5],
		["splint", 0.16, 1, 1], ["disinfectant", 0.1, 1, 1]],
	"peak": [["556", 0.35, 4, 10], ["9mm", 0.2, 3, 8], ["helmet", 0.15, 1, 1],
		["pack", 0.12, 1, 1], ["carrier_vest", 0.1, 1, 1], ["pouches", 0.1, 1, 1],
		["grenade", 0.08, 1, 1], ["rifle", 0.05, 1, 1],
		["splint", 0.16, 1, 1], ["painkiller", 0.16, 1, 1], ["medkit", 0.12, 1, 1]],
	"guard": [["rifle", 1.0, 1, 1], ["556", 1.0, 8, 18], ["helmet", 0.35, 1, 1],
		["uniform_jacket", 0.25, 1, 1], ["carrier_vest", 0.2, 1, 1], ["boots", 0.2, 1, 1],
		["pouches", 0.15, 1, 1], ["grenade", 0.12, 1, 1],
		["painkiller", 0.2, 1, 1], ["splint", 0.1, 1, 1], ["medkit", 0.08, 1, 1]],
	"worker": [["pipe", 0.4, 1, 1], ["gloves", 0.35, 1, 1], ["boots", 0.2, 1, 1],
		["belt", 0.2, 1, 1], ["cargo_trousers", 0.15, 1, 1],
		["splint", 0.14, 1, 1], ["disinfectant", 0.12, 1, 1]],
}

var bag: Dictionary = {}
var weapon: String = "fist"
## 슬롯 => 물건. 기본 옷은 넣지 않는다.
var worn: Dictionary = {}
var loaded: Dictionary = {"pistol": 0, "rifle": 0}
## 마지막 수색에서 무거워 두고 온 물건. recover(left)로 다시 챙길 수 있고 저장하지 않는다.
var left: Dictionary = {}


## 같은 장소와 시드는 늘 같은 결과다. 이미 뒤진 곳인지는 세계 상태를 가진 호출자가 막는다.
func loot(source: String, seed_value: int) -> String:
	var roll := RandomNumberGenerator.new()
	roll.seed = hash([source, seed_value])
	var pile := {}
	for entry: Array in TABLES.get(source, []):
		if entry[1] >= 1.0 or roll.randf() < entry[1]:
			pile[entry[0]] = roll.randi_range(entry[2], entry[3])
	left = {"bag": pile}
	var text := _pick(pile)
	return "쓸 만한 장비가 없다." if text.is_empty() else text


## 무기나 옷을 장착하고, 이미 쓰는 것이면 해제한다.
func equip(id: String) -> String:
	if id == "fist" or id == weapon:
		weapon = "fist"
		return LABELS.fist
	if not bag.has(id):
		return "%s 없음" % LABELS.get(id, id)
	if id in WEAPONS:
		weapon = id
		return "%s 장착" % LABELS[id]
	if not SLOT_OF.has(id):
		return "장착하는 물건이 아니다."
	var slot: String = SLOT_OF[id]
	var removing: bool = worn.get(slot, "") == id
	if slot == "pouches" and not removing and not worn.has("vest"):
		return "방탄조끼를 먼저 입어야 한다."
	var next := _without(slot) if removing else worn.duplicate()
	if not removing:
		next[slot] = id
	var excess := _excess(next, _grams())
	if excess > 0:
		return "해제하려면 짐을 %s 줄이자." % mass_label(excess)
	worn = next
	return "%s %s" % [LABELS[id], "해제" if removing else "착용"]


## 하나를 버린다. 마지막 총을 버리면 탄창의 탄은 가방에 남는다.
func drop(id: String) -> String:
	if not bag.has(id):
		return "%s 없음" % LABELS.get(id, id)
	if bag[id] == 1:
		var slot: String = SLOT_OF.get(id, "")
		if worn.get(slot, "") == id:
			var next := _without(slot)
			var excess := _excess(next, _grams() - GRAMS[id])
			if excess > 0:
				return "다른 짐을 %s 먼저 내려놓자." % mass_label(excess)
			worn = next
		if weapon == id:
			weapon = "fist"
		if loaded.get(id, 0) > 0:
			_add(GUNS[id].ammo, loaded[id])
			loaded[id] = 0
	_add(id, -1)
	return "%s 내려놓음" % LABELS[id]


## 기본 옷으로 되돌린 뒤 worn을 입힌다. 바뀐 슬롯만 건드려 메시를 다시 만들지 않는다.
func apply_to(wardrobe: RefCounted) -> void:
	var next: Dictionary = wardrobe.CIVILIAN.duplicate()
	next.merge(worn, true)
	for slot: String in wardrobe.worn.keys():
		if not next.has(slot):
			wardrobe.take_off(slot)
	# 탄입대는 조끼가 있어야 입을 수 있으므로 조끼를 먼저 입힌다.
	for slot: String in ["vest"] + next.keys():
		if next.has(slot) and wardrobe.worn.get(slot, "") != next[slot]:
			wardrobe.wear(next[slot])


func reload() -> String:
	if not GUNS.has(weapon):
		return "장전할 총이 없다."
	var ammo: String = GUNS[weapon].ammo
	var need: int = GUNS[weapon].mag - loaded[weapon]
	if need <= 0:
		return "탄창이 가득 찼다."
	var count := mini(need, bag.get(ammo, 0))
	if count == 0:
		return "%s 없음" % LABELS[ammo]
	_add(ammo, -count)
	loaded[weapon] += count
	return "%s 장전  %d / %d" % [LABELS[weapon], loaded[weapon], bag.get(ammo, 0)]


## 쓰면 없어지는 물건만 쓴다. 총이나 옷이 장착된 채 사라지지 않게 한다.
func consume(id: String) -> bool:
	if id not in CONSUMABLES or not bag.has(id):
		return false
	_add(id, -1)
	return true


func shoot() -> bool:
	if loaded.get(weapon, 0) <= 0:
		return false
	loaded[weapon] -= 1
	return true


## 날씨의 영향을 줄이는 옷은 실제 착용 중이어야 한다. 가방 안에 넣어 둔 옷은 빼고 센다.
func chill(rain:float, wind:float) -> float:
	var insulation := 0.0
	for item in worn.values():
		insulation += {"uniform_jacket":.26, "cargo_trousers":.14, "boots":.09,
			"gloves":.05, "basic_gloves":.03, "carrier_vest":.05}.get(item,0.0)
	return (1.0 + clampf(rain,0,1)*(.36+.18*clampf(wind,0,1))) * (1.0 - insulation)

func protection() -> float:
	var total := 0.0
	for id: String in worn.values():
		total += ARMOR.get(id, 0.0)
	return clampf(total, 0.0, 0.55)


## 가방, 입은 옷, 탄창의 탄을 모두 더한 무게(kg).
func weight() -> float:
	return _grams() / 1000.0


func capacity() -> float:
	return _limit(worn) / 1000.0


func snapshot() -> Dictionary:
	return {"bag": bag, "weapon": weapon, "worn": worn, "loaded": loaded}.duplicate(true)


## 장비가 없던 이전 저장본의 {}는 빈 가방으로 받는다. 잘못된 값이면 아무것도 바꾸지 않는다.
func restore(data: Variant) -> bool:
	if not _usable(data):
		return false
	bag = data.get("bag", {}).duplicate()
	weapon = data.get("weapon", "fist")
	worn = data.get("worn", {}).duplicate()
	loaded = {"pistol": 0, "rifle": 0}
	loaded.merge(data.get("loaded", {}), true)
	left = {}
	return true


## 이전 인물의 snapshot()에서 들 수 있는 만큼 옮긴다. 챙긴 수량은 data에서 바로 빠지므로
## 호출자는 사본이 아니라 유품에 저장된 사전을 넘겨야 한다.
func recover(data: Dictionary) -> String:
	if not _usable(data):
		return "챙길 수 없는 물건이다."
	var pile: Dictionary = data.get("bag", {})
	var rounds: Dictionary = data.get("loaded", {})
	for gun: String in rounds.keys():
		if rounds[gun] > 0:
			var ammo: String = GUNS[gun].ammo
			pile[ammo] = pile.get(ammo, 0) + rounds[gun]
			rounds[gun] = 0
	data["weapon"] = "fist"
	data["worn"] = {}
	var text := _pick(pile)
	return "남은 장비가 없다." if text.is_empty() else text


## pile에서 한도까지 가방으로 옮긴다. 못 든 수량은 pile에 남는다.
func _pick(pile: Dictionary) -> String:
	var got := PackedStringArray()
	var rest := PackedStringArray()
	for id: String in pile.keys():
		var room := maxi(0, _limit(worn) - _grams())
		var count := mini(pile[id], room / GRAMS[id])
		if count > 0:
			_add(id, count)
			pile[id] -= count
			got.append(_named(id, count))
		if pile[id] > 0:
			rest.append(_named(id, pile[id]))
		else:
			pile.erase(id)
	var text := "  ·  ".join(got)
	if not rest.is_empty():
		text += ("" if got.is_empty() else "   ") + "무거워서 남김: " + ", ".join(rest)
	return text


func _named(id: String, count: int) -> String:
	return LABELS[id] if count == 1 else "%s %d" % [LABELS[id], count]


func _add(id: String, count: int) -> void:
	bag[id] = bag.get(id, 0) + count
	if bag[id] <= 0:
		bag.erase(id)


## 조끼를 벗으면 거기 달린 탄입대도 함께 벗는다.
func _without(slot: String) -> Dictionary:
	var next := worn.duplicate()
	next.erase(slot)
	if slot == "vest":
		next.erase("pouches")
	return next


func _grams() -> int:
	var total := 0
	for id: String in bag:
		total += GRAMS[id] * bag[id]
	for gun: String in loaded:
		total += GRAMS[GUNS[gun].ammo] * loaded[gun]
	return total


func _limit(outfit: Dictionary) -> int:
	var total := BASE_LIMIT
	for id: String in outfit.values():
		total += CARRY.get(id, 0)
	return total


## 배낭을 채운 뒤 벗어서 한도를 넘기는 것을 막는다.
func _excess(outfit: Dictionary, grams: int) -> int:
	var limit := _limit(outfit)
	return maxi(0, grams - limit) if limit < _limit(worn) else 0


## 벗어도 소지품에 남는다. 조끼와 함께 풀리는 탄입대, 장전된 탄도 실제 판정과 같이 센다.
func removal_excess(id: String) -> int:
	var slot: String = SLOT_OF.get(id, "")
	if worn.get(slot) != id:
		return 0
	return _excess(_without(slot), _grams())


static func mass_label(grams: int) -> String:
	return "%dg" % grams if grams < 1000 else String.num(grams / 1000.0, 3) + "kg"


## 형을 먼저 확인하고 값을 본다. 가방에 없는 물건을 장착하거나 장전한 저장본은 거부한다.
func _usable(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var items: Variant = data.get("bag", {})
	var outfit: Variant = data.get("worn", {})
	var rounds: Variant = data.get("loaded", {})
	var held: Variant = data.get("weapon", "fist")
	if not (items is Dictionary and outfit is Dictionary and rounds is Dictionary and held is String):
		return false
	for id: Variant in items:
		if not id is String or not GRAMS.has(id):
			return false
		if not items[id] is int or items[id] < 1 or items[id] > 9999:
			return false
	if held != "fist" and not (held in WEAPONS and items.has(held)):
		return false
	for slot: Variant in outfit:
		var id: Variant = outfit[slot]
		if not slot is String or not id is String or not items.has(id) or SLOT_OF.get(id, "") != slot:
			return false
	if outfit.has("pouches") and not outfit.has("vest"):
		return false
	for gun: Variant in rounds:
		if not gun is String or not GUNS.has(gun) or not rounds[gun] is int:
			return false
		if rounds[gun] < 0 or rounds[gun] > GUNS[gun].mag or (rounds[gun] > 0 and not items.has(gun)):
			return false
	return true
