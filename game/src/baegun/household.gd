extends RefCounted
## 백운시 건물에 남은 생활품. 이름과 무게는 inventory.gd가, 효과와 나오는 곳은 이 파일이 맡는다.
## 효과는 life에 이미 있는 값만 바꾸므로 인물 기록의 형식은 그대로다.

const Kit := preload("res://src/neighborhood/inventory.gd")
const Medicine := preload("res://src/neighborhood/medicine.gd")

## 이로운 효과의 합 가운데 이만큼도 쓰지 못하면 아껴 둔다. 조금 출출할 때 큰 끼니를 버리지 않는다.
const WORTH: float = 1.0 / 3.0
const GAUGES: Dictionary = {"hunger": "허기", "thirst": "갈증", "fatigue": "피로", "warmth": "온기", "infection": "감염"}
const STAPLES: Dictionary = {"water": "식수", "bandage": "붕대", "parts": "부품"}
const IDLE: Dictionary = {
	"hunger": "아직 배가 부르다.",
	"thirst": "아직 목이 마르지 않다.",
	"fatigue": "아직 지치지 않았다.",
	"warmth": "몸이 아직 따뜻하다.",
	"infection": "상처가 덧날 정도는 아니다.",
}

## hunger·thirst·fatigue·infection은 줄어야, warmth는 늘어야 이롭다. infection과 analgesia(초)는 life.medical의 값이다.
## needs는 함께 쓰는 물자, gives는 물건이 바뀌어 남는 물자다. 그림은 assets/items/icons.gd에서 물품 ID로 찾는다.
## 통조림(허기 -65%)과 식수(갈증 -70%)는 무게가 없으므로, 무게가 나가는 생활품 한 개는 그보다 약하거나 물을 함께 쓴다.
const ITEMS: Dictionary = {
	"cup_ramen": {"hunger": -0.38, "thirst": 0.06, "warmth": 0.08,
		"text": "국물까지 마시면 몸이 데워진다. 짜서 목이 조금 마르다."},
	"instant_rice": {"hunger": -0.42,
		"text": "데우지 않아도 먹을 수 있다."},
	"tuna_can": {"hunger": -0.32, "fatigue": -0.03,
		"text": "기름까지 먹으면 든든하다."},
	"seaweed": {"hunger": -0.1, "thirst": 0.02,
		"text": "가볍다. 허기를 잠깐 달랜다."},
	"choco_pie": {"hunger": -0.16, "fatigue": -0.05,
		"text": "단맛에 기운이 조금 난다."},
	"hardtack": {"hunger": -0.3, "thirst": 0.1,
		"text": "오래 두고 먹는다. 목이 멘다."},
	"ration": {"hunger": -0.6, "warmth": 0.15,
		"text": "발열팩이 든 한 끼. 무겁지만 든든하다."},
	"misugaru": {"needs": {"water": 1}, "hunger": -0.35, "thirst": -0.6,
		"text": "물에 타 마시는 곡물 가루."},
	"barley_tea": {"thirst": -0.5,
		"text": "끓여 식힌 보리차 한 병."},
	"soy_milk": {"hunger": -0.14, "thirst": -0.25,
		"text": "한 팩으로 허기와 갈증을 조금씩 던다."},
	"rehydration": {"needs": {"water": 1}, "thirst": -1.0, "fatigue": -0.1,
		"text": "물에 타면 맹물보다 갈증이 잘 풀린다."},
	"coffee_mix": {"fatigue": -0.16, "thirst": 0.04,
		"text": "봉지째 털어 넣고 잠을 쫓는다."},
	"red_ginseng": {"fatigue": -0.2,
		"text": "명절 선물로 들어온 홍삼. 피로를 던다."},
	"heat_pad": {"warmth": 0.35,
		"text": "흔들어 품에 넣는다. 한 번 쓰면 식는다."},
	"foil_blanket": {"warmth": 0.6,
		"text": "몸에 두르는 얇은 은박. 한 번 쓰면 찢어진다."},
	"thick_socks": {"warmth": 0.2, "fatigue": -0.03,
		"text": "젖은 양말을 벗고 갈아 신는다."},
	"butane": {"warmth": 0.45,
		"text": "불을 피워 몸을 녹인다. 한 통을 다 쓴다."},
	"wet_wipes": {"infection": -0.12, "fatigue": -0.08,
		"text": "얼굴과 상처 둘레를 닦는다."},
	"soap": {"needs": {"water": 1}, "infection": -0.25, "fatigue": -0.14,
		"text": "물로 손과 상처 둘레를 씻는다."},
	"alcohol_swab": {"infection": -0.3,
		"text": "상처를 닦는다. 소독약보다 약하다."},
	"pain_patch": {"analgesia": 60.0, "fatigue": -0.04,
		"text": "붙인 동안 통증을 누른다. 진통제보다 짧다."},
	"towel": {"gives": {"bandage": 1},
		"text": "길게 찢어 붕대로 쓴다."},
	"batteries": {"gives": {"parts": 1},
		"text": "전극과 단자를 떼어 부품으로 쓴다."},
	"power_strip": {"gives": {"parts": 1},
		"text": "전선과 단자를 뜯어 부품으로 쓴다."},
	"water_tablet": {"gives": {"water": 1},
		"text": "받아 둔 빗물을 마실 물로 바꾼다."},
	"work_rag": {"gives": {"bandage": 1}, "text": "깨끗한 면을 잘라 응급 붕대로 쓴다."},
	"extension": {"gives": {"parts": 1}, "text": "선과 연결부를 분리해 부품으로 쓴다."},
	"scarf": {"warmth": 0.3, "text": "목을 감싸 한기를 던다."},
	"wash_kit": {"needs": {"water": 1}, "fatigue": -0.16, "infection": -0.21, "text": "물을 써서 씻고 피로를 던다."},
	"peach": {"hunger": -0.23, "thirst": -0.24, "text": "과육과 시럽으로 허기와 갈증을 함께 던다."},
	"porridge": {"hunger": -0.33, "thirst": -0.12, "text": "한 봉지를 짜서 먹는다."},
	"dried_squid": {"hunger": -0.22, "thirst": 0.07, "text": "가볍고 짭짤한 간식. 물이 당긴다."},
	"plum_juice": {"thirst": -0.34, "fatigue": -0.06, "text": "달고 새콤한 한 병. 목을 축이고 기운을 낸다."},
	"gauze": {"gives": {"bandage": 1}, "text": "포장을 뜯어 지혈용 붕대로 준비한다."},
	"saline": {"infection": -0.36, "text": "지혈한 뒤 상처를 씻는다."},
	"cold_pack": {"analgesia": 45.0, "text": "아픈 곳에 잠시 대고 통증을 가라앉힌다."},
	"surgical_tape": {"gives": {"bandage": 1}, "text": "패드와 고정용 테이프를 꺼내 붕대로 쓴다."},
	"field_stew": {"hunger": -0.48, "thirst": 0.07, "warmth": 0.2, "text": "발열팩으로 데워 먹는다. 조금 짜다."},
	"canteen": {"gives": {"water": 1}, "text": "봉인된 수통의 물을 식수로 옮긴다."},
	"field_dressing": {"gives": {"bandage": 1}, "text": "밀봉된 지혈 패드를 풀어 붕대로 준비한다."},
	"field_wire": {"gives": {"parts": 2}, "text": "피복을 벗겨 정비 부품을 얻는다."},
}

## 가구마다 [물건, 확률, 최소, 최대]. 개수를 생략하면 하나다. 가구 하나의 생활품을 모두 챙겨도 4kg을 넘지 않는다.
const SHELVES: Dictionary = {
	"pantry": [["cup_ramen", 0.3, 1, 2], ["instant_rice", 0.24, 1, 2], ["tuna_can", 0.2, 1, 2], ["seaweed", 0.26, 1, 2],
		["misugaru", 0.12], ["barley_tea", 0.2], ["coffee_mix", 0.3, 1, 4], ["butane", 0.18], ["wet_wipes", 0.12]],
	"grocery": [["cup_ramen", 0.4, 1, 3], ["instant_rice", 0.26, 1, 2], ["tuna_can", 0.28, 1, 3], ["choco_pie", 0.36, 1, 4],
		["soy_milk", 0.3, 1, 2], ["barley_tea", 0.26, 1, 2], ["seaweed", 0.2, 1, 3], ["coffee_mix", 0.22, 2, 5],
		["heat_pad", 0.2, 1, 2], ["batteries", 0.18], ["butane", 0.16], ["wet_wipes", 0.2], ["soap", 0.2]],
	"medicine": [["alcohol_swab", 0.45, 1, 2], ["pain_patch", 0.42, 1, 2], ["rehydration", 0.32, 1, 2],
		["wet_wipes", 0.24], ["soap", 0.18], ["red_ginseng", 0.16, 1, 2], ["foil_blanket", 0.12]],
	"wardrobe": [["towel", 0.4, 1, 2], ["thick_socks", 0.4], ["heat_pad", 0.26, 1, 2], ["foil_blanket", 0.05]],
	"tools": [["batteries", 0.36, 1, 2], ["power_strip", 0.32], ["butane", 0.24], ["heat_pad", 0.18],
		["wet_wipes", 0.14], ["coffee_mix", 0.2, 1, 3]],
	"desk": [["coffee_mix", 0.45, 1, 4], ["choco_pie", 0.28, 1, 2], ["red_ginseng", 0.18, 1, 2], ["power_strip", 0.22],
		["batteries", 0.18], ["pain_patch", 0.16], ["wet_wipes", 0.14]],
	"locker": [["choco_pie", 0.3, 1, 3], ["heat_pad", 0.32, 1, 2], ["towel", 0.28], ["thick_socks", 0.28],
		["coffee_mix", 0.24, 1, 3], ["hardtack", 0.2], ["pain_patch", 0.18]],
	"arms": [["ration", 0.34, 1, 2], ["hardtack", 0.38, 1, 2], ["heat_pad", 0.28, 1, 3], ["batteries", 0.3, 1, 2],
		["water_tablet", 0.28, 1, 2], ["foil_blanket", 0.2]],
	"guard": [["hardtack", 0.32], ["choco_pie", 0.28, 1, 2], ["heat_pad", 0.28], ["ration", 0.2], ["water_tablet", 0.16]],
}
## 군부대에서는 같은 가구도 보급품으로 채운다. 여기 없는 가구는 SHELVES를 쓴다.
const BASE: Dictionary = {
	"pantry": [["ration", 0.55, 1, 2], ["hardtack", 0.6, 1, 3], ["choco_pie", 0.4, 1, 3], ["coffee_mix", 0.4, 2, 5],
		["seaweed", 0.24, 1, 3]],
	"wardrobe": [["thick_socks", 0.5, 1, 2], ["towel", 0.45, 1, 2], ["heat_pad", 0.45, 1, 3], ["foil_blanket", 0.18]],
	"medicine": [["rehydration", 0.5, 1, 2], ["alcohol_swab", 0.5, 1, 2], ["pain_patch", 0.4, 1, 2],
		["foil_blanket", 0.3], ["water_tablet", 0.3, 1, 2]],
}
## 주택에 놓이는 가구. habitat.gd의 사연은 여기에만 붙인다.
const ROOMS: Array[String] = ["pantry", "wardrobe", "desk", "medicine"]
## 살던 사람에 따라 SHELVES의 확률에 곱하는 값과, 그 집에만 더 있는 물건
const RATES: Dictionary = {"single": 0.8, "family": 1.15, "looted": 0.25}
const HOMES: Dictionary = {
	"single": {
		"pantry": [["cup_ramen", 0.5, 1, 2], ["instant_rice", 0.32, 1, 2], ["coffee_mix", 0.4, 2, 4]],
		"wardrobe": [["heat_pad", 0.25]],
		"desk": [["coffee_mix", 0.35, 1, 3], ["pain_patch", 0.25]],
	},
	"family": {
		"pantry": [["misugaru", 0.4, 1, 2], ["soy_milk", 0.42, 1, 3], ["choco_pie", 0.36, 2, 4], ["barley_tea", 0.25]],
		"wardrobe": [["towel", 0.36, 1, 2], ["thick_socks", 0.4, 1, 2]],
		"medicine": [["wet_wipes", 0.45], ["red_ginseng", 0.32, 1, 3]],
		"desk": [["choco_pie", 0.3, 1, 2], ["batteries", 0.28]],
	},
	"prepper": {
		"pantry": [["hardtack", 0.75, 1, 3], ["ration", 0.4], ["butane", 0.45, 1, 2], ["water_tablet", 0.45, 1, 2]],
		"wardrobe": [["foil_blanket", 0.55], ["heat_pad", 0.6, 1, 3]],
		"medicine": [["rehydration", 0.5, 1, 2], ["alcohol_swab", 0.45], ["soap", 0.4]],
		"desk": [["batteries", 0.55, 1, 3], ["water_tablet", 0.28]],
	},
}
## 보관함을 살펴볼 때 물건 위에 한 줄로 보인다. 평범한 집은 비워 두어 눈에 띄는 집만 말을 건다.
const NOTES: Dictionary = {
	"pantry": {
		"single": "1인분씩 사 둔 봉지가 한쪽에 몰려 있다.",
		"family": "아이 키를 표시한 눈금 옆에 간식이 모여 있다.",
		"prepper": "유통기한을 적은 이름표가 줄 맞춰 붙어 있다.",
		"looted": "누가 급히 뒤졌다. 구석에 남은 것뿐이다.",
		"base": "취사 당번표가 지난주에서 멈춰 있다.",
	},
	"wardrobe": {
		"single": "계절이 뒤섞인 옷 몇 벌이 걸려 있다.",
		"family": "크기가 다른 옷이 식구 순서대로 걸려 있다.",
		"prepper": "압축 봉투마다 물품 목록이 적혀 있다.",
		"looted": "옷걸이가 바닥에 떨어져 있다. 아래 칸은 닫힌 채다.",
		"base": "모포와 옷가지가 각을 맞춰 개어 있다.",
	},
	"medicine": {
		"single": "먹다 남긴 감기약이 낱알로 굴러다닌다.",
		"family": "복용 시간을 적은 쪽지가 문 안쪽에 붙어 있다.",
		"prepper": "품목마다 수량을 적어 두었다.",
		"looted": "빈 약갑이 바닥에 흩어져 있다. 안쪽 칸은 그대로다.",
		"base": "위생병이 쓴 인계장이 끼워져 있다.",
	},
	"desk": {
		"single": "마시다 만 컵 옆에 구직 서류가 쌓여 있다.",
		"family": "가족사진 뒤에 비상 연락처가 적혀 있다.",
		"prepper": "대피로를 표시한 동네 지도가 깔려 있다.",
		"looted": "서랍이 모두 열려 있다.",
		"base": "근무 일지가 같은 날짜에 펼쳐져 있다.",
	},
}


## 추가 물품은 기존 추첨이 끝난 뒤 한 종류만 넣는다. 약탈된 집에는 일절 보충하지 않는다.
const LOCAL := {
	"pantry": ["work_rag","peach","porridge","plum_juice"],
	"wardrobe": ["scarf","wash_kit","work_rag"],
	"desk": ["extension","plum_juice"],
	"tools": ["extension","work_rag"],
	"grocery": ["peach","porridge","dried_squid","plum_juice"],
	"medicine": ["gauze","saline","cold_pack","surgical_tape"],
	"arms": ["field_wire","canteen","field_stew","field_dressing"],
	"locker": ["field_dressing","canteen","field_wire","wash_kit"],
	"guard": ["field_dressing","canteen","field_stew"],
}
const SUPPLY := {
	"medicine": ["field_dressing","gauze","saline","cold_pack"],
	"tools": ["field_wire","extension"],
	"pantry": ["field_stew","canteen","dried_squid"],
	"wardrobe": ["field_dressing","wash_kit","scarf"],
}


## 새 보관함에 생활품을 더한다. 호출자가 기존 물자를 뽑은 rng를 이어서 넘기므로 같은 세계의 기존 물자는 바뀌지 않는다.
static func fill(bag: Dictionary, kind: String, profile: String, rng: RandomNumberGenerator) -> void:
	var rows: Array = SHELVES.get(kind, [])
	if profile == "base":
		rows = BASE.get(kind, rows)
	var rate: float = RATES.get(profile, 1.0)
	for row: Array in rows:
		_roll(bag, row, rate, rng)
	var extras: Dictionary = HOMES.get(profile, {})
	for row: Array in extras.get(kind, []):
		_roll(bag, row, 1.0, rng)

	var options: Array = LOCAL.get(kind, [])
	if profile == "base":
		options = SUPPLY.get(kind, options)
	if profile != "looted" and not options.is_empty() and rng.randf() < (0.58 if profile == "base" else 0.38):
		var choice: String = options[rng.randi_range(0,options.size()-1)]
		var grams := Kit.GRAMS[choice] as int
		for id: String in bag:
			if ITEMS.has(id):grams += Kit.GRAMS[id]*bag[id]
		if grams <= 4000:bag[choice] = 1


static func note(kind: String, profile: String) -> String:
	var lines: Dictionary = NOTES.get(kind, {})
	return lines.get(profile, "")


## 가방이나 보관함에서 마우스를 올리면 보이는 설명. 수치를 ITEMS에서 만들어 실제 효과와 어긋나지 않는다.
static func describe(id: String) -> String:
	if not ITEMS.has(id):
		return ""
	var item: Dictionary = ITEMS[id]
	var facts: PackedStringArray = _staples(item.get("needs", {}), -1)
	for gauge: String in GAUGES:
		if item.has(gauge):
			facts.append(_change(gauge, item[gauge]))
	if item.has("analgesia"):
		facts.append("진통 %d초" % item.analgesia)
	facts.append_array(_staples(item.get("gives", {}), 1))
	return "%s\n%s   %d g" % [item.text, " · ".join(facts), Kit.GRAMS[id]]


## 하나를 쓰고 실제로 달라진 만큼을 돌려준다. 거절하면 물건과 몸 상태가 그대로다.
static func use(hero: Object, life: Dictionary, gear: RefCounted, id: String) -> String:
	var label: String = Kit.LABELS.get(id, id)
	if not ITEMS.has(id) or gear.bag.get(id, 0) < 1:
		return "%s 없음" % label
	var item: Dictionary = ITEMS[id]
	var why: String = _refusal(hero, life, item)
	if not why.is_empty():
		return why
	gear._add(id, -1)
	var needs: Dictionary = item.get("needs", {})
	for need: String in needs:
		life[need] -= needs[need]
	var facts: PackedStringArray = _staples(needs, -1)
	# medical은 다른 기록과 얕게 공유될 수 있어 고치지 않고 새 사전으로 바꾼다.
	var medical: Dictionary = Medicine._state(life)
	for gauge: String in GAUGES:
		if not item.has(gauge):
			continue
		var before: float = _level(life, gauge)
		var after: float = clampf(before + item[gauge], 0.0, 1.0)
		if gauge == "infection":
			medical.infection = after
		else:
			life[gauge] = after
		if absf(after - before) >= 0.005:
			facts.append(_change(gauge, after - before))
	if item.has("analgesia"):
		medical.analgesia = item.analgesia
		hero.pain = minf(hero.pain, Medicine.TRIVIAL)
		facts.append("진통 %d초" % item.analgesia)
	if item.has("infection") or item.has("analgesia"):
		life["medical"] = medical
	var gives: Dictionary = item.get("gives", {})
	for gift: String in gives:
		life[gift] += gives[gift]
	facts.append_array(_staples(gives, 1))
	return "%s 사용   %s" % [label, " · ".join(facts)]


## 쓸 이유가 없으면 그 까닭을, 써도 되면 빈 문자열을 돌려준다.
static func _refusal(hero: Object, life: Dictionary, item: Dictionary) -> String:
	if life.dead or not hero.health.is_alive():
		return "지금은 쓸 수 없다."
	var needs: Dictionary = item.get("needs", {})
	for need: String in needs:
		if life[need] < needs[need]:
			return "%s %d개가 필요하다." % [STAPLES[need], needs[need]]
	if item.has("infection") and life.bleeding:
		return "지혈부터 해야 한다."
	if item.has("analgesia"):
		if Medicine._state(life).analgesia > 0.0:
			return "진통 효과가 남아 있다."
		return "약을 쓸 만큼 아프지 않다." if hero.pain <= Medicine.TRIVIAL else ""
	if item.has("gives"):
		return ""
	var total: float = 0.0
	var useful: float = 0.0
	var most: float = 0.0
	var aim: String = "hunger"
	for gauge: String in GAUGES:
		var amount: float = item.get(gauge, 0.0)
		# 목이 마르는 것 같은 부작용은 쓸 이유로 치지 않는다.
		if amount == 0.0 or (amount > 0.0) != (gauge == "warmth"):
			continue
		var level: float = _level(life, gauge)
		var room: float = 1.0 - level if gauge == "warmth" else level
		total += absf(amount)
		useful += minf(absf(amount), room)
		if absf(amount) > most:
			most = absf(amount)
			aim = gauge
	return IDLE[aim] if useful < total * WORTH else ""


static func _level(life: Dictionary, gauge: String) -> float:
	if gauge == "infection":
		return Medicine._state(life).infection
	return life[gauge]


## 감염은 가방의 몸 상태 줄과 같은 눈금(발열이 시작될 때 100%)으로 적는다.
static func _change(gauge: String, amount: float) -> String:
	var share: float = amount / Medicine.SYMPTOMS if gauge == "infection" else amount
	return "%s %+d%%" % [GAUGES[gauge], roundi(share * 100.0)]


static func _staples(goods: Dictionary, direction: int) -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for item: String in goods:
		lines.append("%s %+d" % [STAPLES[item], goods[item] * direction])
	return lines


static func _roll(bag: Dictionary, row: Array, rate: float, rng: RandomNumberGenerator) -> void:
	if rng.randf() > row[1] * rate:
		return
	var count: int = rng.randi_range(row[2], row[3]) if row.size() == 4 else 1
	bag[row[0]] = bag.get(row[0], 0) + count
