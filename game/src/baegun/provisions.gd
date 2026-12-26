extends RefCounted
## 백운시의 먹거리와 위생. 밭·저장고·권역의 먹거리는 함께 쓰고, 보따리와 몸 상태는 인물마다 따로 둔다.
## tick(), act(), death()는 방장과 혼자 하는 사람만 부른다. 손님은 receive()로 받은 같은 형식의 기록으로 설명과 버튼을 만든다.
## 시각은 community.clock의 초, 위치는 전도와 같은 백운시 로컬 m다. 통조림·식수·붕대·부품은 life의 수량을 그대로 쓴다.

const Campaign := preload("res://src/neighborhood/campaign.gd")
const SAVE_VERSION := 1
const AREA := Rect2(0, 0, 20000, 20000)
## 방의 행동 목록에 그대로 더한다. 다른 기능의 이름과 겹치지 않게 모두 food_로 시작한다.
const OPS: Array[String] = [
	"food_till", "food_sow_lettuce", "food_sow_potato", "food_sow_bean",
	"food_irrigate", "food_weed", "food_compost", "food_harvest",
	"food_forage", "food_draw", "food_boil", "food_filter", "food_drink",
	"food_cook_soup", "food_cook_porridge", "food_cook_stew", "food_preserve",
	"food_store", "food_take", "food_dump",
	"food_eat_soup", "food_eat_porridge", "food_eat_stew", "food_eat_leaf",
	"food_wash", "food_treat_gut", "food_treat_skin", "food_deliver",
]
const LABELS := {
	"food_till": "텃밭 일구기",
	"food_sow_lettuce": "상추 심기",
	"food_sow_potato": "감자 심기",
	"food_sow_bean": "콩 심기",
	"food_irrigate": "물 주기",
	"food_weed": "김매기",
	"food_compost": "퇴비 주기",
	"food_harvest": "수확",
	"food_forage": "주변 먹거리 찾기",
	"food_draw": "물 긷기",
	"food_boil": "끓여 정수",
	"food_filter": "걸러 정수",
	"food_drink": "흐린 물 마시기   장염 위험",
	"food_cook_soup": "감자국 2인분",
	"food_cook_porridge": "콩죽 2인분",
	"food_cook_stew": "채소찌개 2인분",
	"food_preserve": "병조림 만들기",
	"food_store": "저장고에 넣기",
	"food_take": "저장고에서 꺼내기",
	"food_dump": "버리기",
	"food_eat_soup": "감자국 먹기",
	"food_eat_porridge": "콩죽 먹기",
	"food_eat_stew": "채소찌개 먹기",
	"food_eat_leaf": "잎채소 날로 먹기",
	"food_wash": "씻기",
	"food_treat_gut": "장염 치료",
	"food_treat_skin": "피부염 치료",
	"food_deliver": "납품",
}
const BED_OPS := [
	"food_sow_lettuce", "food_sow_potato", "food_sow_bean", "food_irrigate", "food_weed", "food_compost", "food_harvest",
]
const STOVE_OPS := ["food_boil", "food_cook_soup", "food_cook_porridge", "food_cook_stew", "food_preserve"]
const KITCHENS := ["home", "food", "barracks"]
const FULL := "보따리가 가득 찼다."

## 보따리 품목의 이름과 보존 시간(초). 0이면 상하지 않는다.
const GOODS := {
	"greens": {"name": "산나물", "keep": 420.0},
	"lettuce": {"name": "상추", "keep": 360.0},
	"potato": {"name": "감자", "keep": 2400.0},
	"bean": {"name": "콩", "keep": 4800.0},
	"soup": {"name": "감자국", "keep": 480.0},
	"porridge": {"name": "콩죽", "keep": 600.0},
	"stew": {"name": "채소찌개", "keep": 480.0},
	"seed": {"name": "상추씨", "keep": 0.0},
	"raw": {"name": "흐린 물", "keep": 0.0},
	"rot": {"name": "상한 음식", "keep": 0.0},
}
const STAPLES := {"food": "통조림", "water": "식수", "parts": "부품", "bandage": "붕대"}
## 서로 바꿔 쓸 수 있는 재료. 먼저 상할 것부터 쓴다.
const GROUPS := {"leaf": ["greens", "lettuce"], "crop": ["greens", "lettuce", "potato", "bean"]}
const GROUP_NAMES := {"leaf": "잎채소", "crop": "채소"}
## 심는 것, 다 자라는 시간(초), 땅심이 보통일 때의 수확량. 감자와 콩은 먹을지 심을지 골라야 한다.
const CROPS := {
	"lettuce": {"seed": "seed", "time": 240.0, "gain": 4},
	"potato": {"seed": "potato", "time": 540.0, "gain": 6},
	"bean": {"seed": "bean", "time": 420.0, "gain": 5},
}
const RECIPES := {
	"soup": {"potato": 1, "leaf": 1, "water": 1},
	"porridge": {"bean": 1, "potato": 1, "water": 1},
	"stew": {"food": 1, "leaf": 1, "water": 1},
}
## 한 번 먹을 때 줄어드는 허기와 갈증, 채워지는 영양
const MEALS := {
	"soup": {"hunger": 0.45, "thirst": 0.3, "vitamin": 0.35, "protein": 0.05},
	"porridge": {"hunger": 0.55, "thirst": 0.15, "vitamin": 0.05, "protein": 0.45},
	"stew": {"hunger": 0.5, "thirst": 0.2, "vitamin": 0.25, "protein": 0.25},
	"leaf": {"hunger": 0.12, "thirst": 0.05, "vitamin": 0.3, "protein": 0.0},
}
## 세력이 정세마다 하나씩 청하는 납품. 권역과 정세 번호로 정하므로 방장과 손님이 같은 것을 본다.
const ORDERS := [
	{"ask": {"food": 2}, "pay": {"parts": 2}},
	{"ask": {"water": 3}, "pay": {"bandage": 2}},
	{"ask": {"potato": 5}, "pay": {"parts": 2}},
	{"ask": {"bean": 4}, "pay": {"bandage": 2}},
	{"ask": {"leaf": 5}, "pay": {"food": 1, "bandage": 1}},
]
const TRADE_REACH := 60.0

const SERVINGS := 2
const JARS := 2
const BATCH := 4
const DRAW := 3
const BAG := 24
const CELLAR := 120
## 저장고에서는 남은 보존 시간이 네 배로 늘고, 꺼내면 다시 그만큼 줄어든다.
const COOL := 4.0

const REACH := 2.4
const ZONE_BEDS := 8
## 지면 종류별 처음 땅심. 맨땅, 숲, 농지, 주거지 화단, 공원만 일굴 수 있다.
const FERTILE := {1: 0.5, 2: 0.5, 3: 0.8, 4: 0.3, 6: 0.6}
const ROOF_SOIL := 0.5
const OPEN_WATER := 8
const DRY_TIME := 240.0
const WEED_TIME := 600.0
const WILT_TIME := 240.0
## 다 자란 작물을 밭에 두면 이 시간에 걸쳐 시든다.
const RIPE_TIME := 900.0

## 권역마다 찾을 수 있는 먹거리. 들녘과 산지, 나루리는 조금 넉넉하다.
const WILD := 7
const RICH := {2: 14, 3: 10, 6: 10, 12: 12}
const RICHEST := 14
const FOOD_TIME := 240.0
const TANK := 6
const RAIN_TIME := 120.0
const EXTRAS := ["seed", "potato", "bean"]

const NEEDS := ["vitamin", "protein"]
const BODY := ["wash", "vitamin", "protein", "gut", "skin"]
const SOIL := ["grown", "moist", "weed", "vigor", "soil"]
## 병은 확률이 아니라 쌓인 정도로 정한다. ONSET 전에는 위험으로 알려 미리 손쓸 수 있다.
const ONSET := 0.5
const SEVERE := 0.85
const TREATABLE := 0.2
const DIRTY := 0.25
const POOR := 0.2
const GRIME_TIME := 1500.0
const NEED_TIME := 2400.0
const RASH_TIME := 500.0
const MEND_TIME := 1200.0
## 중증 장염일 때 초당 잃는 체력
const DRAIN := 0.1

var s
## 인물 번호 → 보따리(stock 수량, due 상하는 시각)와 0~1의 몸 상태. gut은 장염, skin은 피부염이다.
var people := {}
## 밭 번호 → at(y는 고도), zone, roof, crop(빈 밭은 "")과 0~1의 성장 grown · 수분 moist · 잡초 weed · 생기 vigor · 땅심 soil.
var plots := {}
## 권역 → 남은 먹거리와 옥상 빗물, 각각 마지막으로 찬 시각, 지금까지 찾은 횟수
var wild := {}
## 건물 현관 번호 → 공동 저장고
var cellars := {}
## 권역 → 마지막으로 납품을 받은 정세 번호
var orders := {}
var _wait := 0.0


func setup(survival) -> void:
	s = survival


## 매 틱 불러도 1초마다 한 번 계산한다.
func tick(delta: float) -> void:
	_wait += delta
	if _wait < 1.0:
		return
	var left := _wait
	_wait = 0.0
	# 시간을 한꺼번에 건너뛰어도 마르고 시드는 순서가 지켜지게 나눈다.
	while left > 0.0:
		var part := minf(left, 5.0)
		left -= part
		for bed: Dictionary in plots.values():
			_grow(bed, part)
		for member: Array in _members():
			_live(member[0], member[1], member[2], part)
	var now := _now()
	for row: Dictionary in people.values() + cellars.values():
		_spoil(row, now)


func report(slot: int, actor, life: Dictionary) -> String:
	if slot < 1 or slot > Campaign.PLAYERS or life.dead:
		return ""
	var v := _view(slot, actor, life)
	var me: Dictionary = v.me
	var bed: Dictionary = plots.get(v.bed, {})
	var lines := PackedStringArray([_condition(me)])
	lines.append("보따리 %d/%d   %s" % [_weight(me), BAG, _contents(me)])
	if not bed.is_empty():
		lines.append(_describe(bed))
	if v.indoor:
		var box := _cellar(v)
		lines.append("공동 저장고 %d/%d   %s" % [_weight(box), CELLAR, _contents(box)])
	if v.stove:
		var dishes := PackedStringArray()
		for dish: String in RECIPES:
			dishes.append("%s(%s)" % [_title(dish), _bill(RECIPES[dish])])
		lines.append("부엌   " + "   ".join(dishes))
	if v.zone >= 0:
		lines.append(_surroundings(v))
		var holder: int = s.community.campaign.zones[v.zone].owner
		if holder >= 0:
			var order := _order(v.zone)
			var buyer: String = s.community._localize(s.community.campaign._title(holder))
			var why := _trade(v)
			if why.is_empty():
				why = "여기서 낼 수 있다."
			lines.append("%s 납품   %s → %s   %s" % [buyer, _bill(order.ask), _bill(order.pay), why])
	return "\n".join(lines)


## 지금 자리에서 바로 할 수 있는 일만 돌려준다. 재료가 모자란 조리법은 report()에 나온다.
func choices(slot: int, actor, life: Dictionary) -> Dictionary:
	var menu := {}
	if slot < 1 or slot > Campaign.PLAYERS:
		return menu
	var v := _view(slot, actor, life)
	for op in OPS:
		if _refusal(op, v).is_empty():
			menu[op] = _label(op, v)
	return menu


## 손님이 보낸 요청도 방장이 자리와 물자를 처음부터 다시 판정한다. 거절하면 아무것도 바뀌지 않는다.
func act(op: String, slot: int, actor, life: Dictionary) -> String:
	if op not in OPS or slot < 1 or slot > Campaign.PLAYERS:
		return "지금은 할 수 없다."
	var v := _view(slot, actor, life)
	var why := _refusal(op, v)
	if not why.is_empty():
		return why
	var me: Dictionary = v.me
	var bed: Dictionary = plots.get(v.bed, {})
	var cost := _cost(op, v)
	_spend(v, cost)
	match op:
		"food_till":
			var number := 1
			for key: int in plots:
				number = maxi(number, key + 1)
			plots[number] = {
				"at": v.get("plot_at",Vector3(v.at.x,actor.position.y,v.at.y)), "zone": v.zone, "roof": v.roof, "crop": "",
				"grown": 0.0, "moist": 0.3, "weed": 0.0, "vigor": 1.0, "soil": v.soil,
			}
			_toil(v, 0.06, 0.15)
			return "밭을 만들었다. 누구나 함께 쓴다."
		"food_sow_lettuce", "food_sow_potato", "food_sow_bean":
			bed.crop = op.trim_prefix("food_sow_")
			bed.grown = 0.0
			bed.vigor = 1.0
			_toil(v, 0.02, 0.08)
			return "%s 파종   흙이 마르면 시든다." % [_title(bed.crop)]
		"food_irrigate":
			bed.moist = 1.0
			return "밭에 물을 주었다."
		"food_weed":
			bed.weed = 0.0
			_toil(v, 0.03, 0.08)
			return "잡초를 뽑았다."
		"food_compost":
			bed.soil = minf(1.0, bed.soil + 0.12 * cost.rot)
			_toil(v, 0.02, 0.1)
			return "퇴비를 섞었다.   땅심 %d%%" % [roundi(bed.soil * 100.0)]
		"food_harvest":
			var crops := _harvest(bed)
			_gather(me, crops)
			# 콩은 땅을 살리고 다른 작물은 땅심을 쓴다.
			bed.soil = clampf(bed.soil + (0.1 if bed.crop == "bean" else -0.2), 0.1, 1.0)
			bed.crop = ""
			bed.grown = 0.0
			bed.vigor = 1.0
			_toil(v, 0.04, 0.1)
			return "수확   " + _bill(crops)
		"food_forage":
			var land := _land(v.zone)
			var found := {"greens": 2}
			found[EXTRAS[land.found % EXTRAS.size()]] = 1
			land.food -= 1
			land.found += 1
			_gather(me, found)
			_toil(v, 0.03, 0.06)
			return "%s   이 근처에 %d번 더 찾을 만큼 남았다." % [_bill(found), land.food]
		"food_draw":
			if v.water == "tank":
				var roof := _land(v.zone)
				roof.rain -= 1
			_gather(me, {"raw": DRAW})
			return "흐린 물 %d   마시기 전에 끓이거나 거른다." % [DRAW]
		"food_boil", "food_filter":
			life.water += cost.raw
			return "정수   식수 %d" % [life.water]
		"food_drink":
			life.thirst = maxf(0.0, life.thirst - 0.55)
			_infect(me, 0.34)
			return "흐린 물을 마셨다.   " + _condition(me)
		"food_cook_soup", "food_cook_porridge", "food_cook_stew":
			var dish := op.trim_prefix("food_cook_")
			_gather(me, {dish: SERVINGS})
			return "%s %d인분을 만들었다." % [_title(dish), SERVINGS]
		"food_preserve":
			life.food += JARS
			return "병조림 %d개를 만들었다. 통조림과 같이 쓴다." % [JARS]
		"food_store":
			var shelf := _cellar(v)
			cellars[v.house.entry.id] = shelf
			return "저장고에 넣음   " + _bill(_move(me, shelf, me.due.keys(), CELLAR - _weight(shelf), COOL))
		"food_take":
			var store := _cellar(v)
			var taken := _move(store, me, store.stock.keys(), BAG - _weight(me), 1.0 / COOL)
			if store.stock.is_empty():
				cellars.erase(v.house.entry.id)
			return "저장고에서 꺼냄   " + _bill(taken)
		"food_dump":
			return "상한 음식을 버렸다."
		"food_eat_soup", "food_eat_porridge", "food_eat_stew", "food_eat_leaf":
			return _eat(v, op.trim_prefix("food_eat_"))
		"food_wash":
			me.wash = 1.0 if cost.has("water") else 0.85
			return "손과 몸을 씻었다."
		"food_treat_gut":
			me.gut = maxf(0.0, me.gut - 0.4)
			life.thirst = maxf(0.0, life.thirst - 0.3)
			return "물을 조금씩 나눠 마셨다.   " + _condition(me)
		"food_treat_skin":
			me.skin = maxf(0.0, me.skin - 0.5)
			return "덧난 곳을 감쌌다.   " + _condition(me)
		"food_deliver":
			return _deliver(v)
	return "지금은 할 수 없다."


## 새 인물은 빈 보따리와 처음 몸 상태로 시작한다. 밭과 저장고, 권역에 남은 먹거리는 그대로다.
func death(slot: int) -> void:
	people.erase(slot)


func snapshot() -> Dictionary:
	return {
		"version": SAVE_VERSION, "people": people, "plots": plots, "wild": wild, "cellars": cellars, "orders": orders,
	}.duplicate(true)


## 이 기능이 없던 저장본은 빈 사전으로 받는다. 모르는 품목과 범위 밖의 값은 거부한다.
static func valid(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	if data.size() != 6 or not _between(data.get("version"), SAVE_VERSION, SAVE_VERSION):
		return false
	for table: String in ["people", "plots", "wild", "cellars", "orders"]:
		if not data.get(table) is Dictionary:
			return false
	var last: int = Campaign.ZONES.size() - 1
	for slot: Variant in data.people:
		var me: Variant = data.people[slot]
		if not _between(slot, 1, Campaign.PLAYERS) or not me is Dictionary or me.size() != BODY.size() + 2:
			return false
		if not _shares(me, BODY) or not _stocked(me):
			return false
	for id: Variant in data.plots:
		var bed: Variant = data.plots[id]
		if not _between(id, 1, Campaign.LIMIT) or not bed is Dictionary or bed.size() != SOIL.size() + 4:
			return false
		if not _shares(bed, SOIL) or not _in_city(bed.get("at")) or not _between(bed.get("zone"), 0, last):
			return false
		if not bed.get("roof") is bool or not bed.get("crop") is String:
			return false
		if bed.crop != "" and not CROPS.has(bed.crop):
			return false
	for zone: Variant in data.wild:
		var land: Variant = data.wild[zone]
		if not _between(zone, 0, last) or not land is Dictionary or land.size() != 5:
			return false
		if not _between(land.get("food"), 0, RICHEST) or not _between(land.get("rain"), 0, TANK):
			return false
		if not _between(land.get("found"), 0, Campaign.LIMIT) or not _moment(land.get("food_at")) or not _moment(land.get("rain_at")):
			return false
	for key: Variant in data.cellars:
		var box: Variant = data.cellars[key]
		if not key is String or key.is_empty() or not box is Dictionary or box.size() != 2 or not _stocked(box):
			return false
	for zone: Variant in data.orders:
		if not _between(zone, 0, last) or not _between(data.orders[zone], 0, Campaign.LIMIT):
			return false
	return true


## valid()를 통과한 기록만 받는다. 빈 사전이면 새 판이다.
func restore(data: Dictionary) -> void:
	var state := data.duplicate(true)
	people = state.get("people", {})
	plots = state.get("plots", {})
	wild = state.get("wild", {})
	cellars = state.get("cellars", {})
	orders = state.get("orders", {})
	_wait = 0.0


## 한 참가자가 알 수 있는 것만 snapshot()과 같은 형식으로 추린다. 본인의 상태, 지금 권역과 가까운 밭, 들어와 있는 건물의 저장고다.
func public_state(slot: int) -> Dictionary:
	var actor = _actor(slot)
	if actor == null:
		return {}
	var at: Vector2 = s.city_at(actor) - s.scene.ORIGIN
	var zone: int = s.community.zone(at)
	var house = _house(slot, actor)
	var near := {}
	for id: int in plots:
		var spot: Vector3 = plots[id].at
		if plots[id].zone == zone or at.distance_to(Vector2(spot.x, spot.z)) < 160.0:
			near[id] = plots[id]
	var state := {
		"version": SAVE_VERSION, "people": {slot: _person(slot)}, "plots": near, "wild": {}, "cellars": {}, "orders": {},
	}
	if zone >= 0:
		state.wild[zone] = _land(zone)
		if orders.has(zone):
			state.orders[zone] = orders[zone]
	if house != null and cellars.has(house.entry.id):
		state.cellars[house.entry.id] = cellars[house.entry.id]
	return state.duplicate(true)


func receive(data: Dictionary) -> void:
	if not data.is_empty() and valid(data):
		restore(data)


# ── 자리와 인물 ──


func _now() -> float:
	return s.community.clock


func _person(slot: int) -> Dictionary:
	if not people.has(slot):
		people[slot] = {"stock": {}, "due": {}, "wash": 1.0, "vitamin": 0.7, "protein": 0.7, "gut": 0.0, "skin": 0.0}
	return people[slot]


func _peer(slot: int) -> int:
	if slot == s.link.owner:
		return s.link.room.multiplayer.get_unique_id()
	for id: int in s.link.guests:
		if s.link.guests[id].owner == slot:
			return id
	return 0


func _actor(slot: int):
	if slot == s.link.owner:
		return s.hero
	var guest: Dictionary = s.link.guests.get(_peer(slot), {})
	return guest.get("actor")


func _members() -> Array:
	var list := [[s.link.owner, s.hero, s.storage.life]]
	for guest: Dictionary in s.link.guests.values():
		list.append([guest.owner, guest.actor, guest.stock.life])
	return list


## 인물이 외곽선 안에 서 있는 건물. 열린 문 앞에서도 실내가 만들어지므로 발밑을 다시 본다.
func _house(slot: int, actor):
	var place = null
	if slot == s.link.owner:
		place = s.current
	else:
		var guest: Dictionary = s.link.guests.get(_peer(slot), {})
		if not guest.is_empty():
			place = guest.interior.inside
	if not is_instance_valid(place) or not place.is_inside_tree():
		return null
	var spot: Vector3 = place.to_local(actor.position)
	return place if place.inside(Vector2(spot.x, spot.z)) else null


## 판정에 쓰는 지금 자리. 방장과 손님이 같은 함수로 만든다.
func _view(slot: int, actor, life: Dictionary) -> Dictionary:
	var at: Vector2 = s.city_at(actor) - s.scene.ORIGIN
	var house = _house(slot, actor)
	var roof: bool = house != null and house.active == house.hall.count
	var indoor: bool = house != null and not roof
	var stove: bool = indoor and house.entry.role in KITCHENS
	var v := {
		"slot": slot, "actor": actor, "life": life, "me": _person(slot), "at": at, "zone": s.community.zone(at),
		"house": house, "roof": roof, "indoor": indoor, "stove": stove, "bed": _bed_at(at, actor.position.y),
	}
	v["soil"] = _fertility(v)
	v["water"] = _source(v)
	return v


func _bed_at(at: Vector2, height: float) -> int:
	var best := 0
	var reach := REACH
	for id: int in plots:
		var spot: Vector3 = plots[id].at
		var gap := at.distance_to(Vector2(spot.x, spot.z))
		if gap < reach and absf(spot.y - height) < 1.6:
			best = id
			reach = gap
	return best


func _beds(zone: int) -> Array:
	return plots.values().filter(func(bed: Dictionary) -> bool: return bed.zone == zone)


## 일굴 수 없는 자리는 0이다. 도로와 군부대, 포장된 땅은 뺀다.
func _fertility(v: Dictionary) -> float:
	if v.roof:
		return ROOF_SOIL
	if v.house != null or s.walk.relief.addresses.plot(v.at) >= 0 or not s.walk.road_surface(v.actor.position).is_empty():
		return 0.0
	return FERTILE.get(s.walk.land_at(s.city_at(v.actor)), 0.0)


## 하천은 마르지 않지만, 옥상 물탱크에는 권역마다 정해진 만큼만 고인다.
func _source(v: Dictionary) -> String:
	if v.roof:
		return "tank"
	if v.house == null:
		var here: Vector2 = s.city_at(v.actor)
		for turn in 8:
			var way := Vector2.from_angle(turn * TAU / 8.0)
			if s.walk.land_at(here + way * 4.0) == OPEN_WATER or s.walk.land_at(here + way * 9.0) == OPEN_WATER:
				return "river"
	return ""


func _fighting(slot: int) -> bool:
	return s.link.room.in_combat(_peer(slot)) or (slot == s.link.owner and s.field.threat > 0.0)


func _cellar(v: Dictionary) -> Dictionary:
	return cellars.get(v.house.entry.id, {"stock": {}, "due": {}})


# ── 판정 ──


## 할 수 있으면 빈 문자열을, 아니면 까닭을 돌려준다. 버튼과 실행이 이 판정을 함께 쓴다.
func _refusal(op: String, v: Dictionary) -> String:
	if v.life.dead or v.actor.driving:
		return "지금은 할 수 없다."
	if _fighting(v.slot):
		return "교전 중에는 할 수 없다."
	var why := _obstacle(op, v)
	if not why.is_empty():
		return why
	var cost := _cost(op, v)
	var space := BAG - _weight(v.me)
	for id: String in cost:
		var need: int = cost[id]
		if _held(v, id) < need:
			return "필요한 물자   " + _bill(cost)
		if not STAPLES.has(id):
			space += need
	var gain := _gain(op, v)
	return FULL if gain > 0 and gain > space else ""


func _obstacle(op: String, v: Dictionary) -> String:
	var me: Dictionary = v.me
	var bed: Dictionary = plots.get(v.bed, {})
	if op in BED_OPS and bed.is_empty():
		return "밭 곁에서 할 수 있다."
	if op in STOVE_OPS and not v.stove:
		return "주택이나 식당, 생활관의 부엌에서 할 수 있다."
	if op.begins_with("food_eat_") and v.life.hunger < 0.05:
		return "지금은 배가 부르다."
	match op:
		"food_till":
			if not bed.is_empty():
				return "이미 밭 곁이다."
			if v.zone < 0 or v.soil <= 0.0:
				return "흙이 드러난 땅이나 옥상에서 일굴 수 있다."
			if v.roof:
				v.plot_at=_roof_location(v)
				if not v.plot_at.is_finite():return "계단에서 떨어진 빈 옥상으로 이동"
			if _beds(v.zone).size() >= ZONE_BEDS:
				return "이 권역에는 밭을 더 둘 수 없다. 있는 밭을 함께 쓴다."
		"food_sow_lettuce", "food_sow_potato", "food_sow_bean":
			if bed.crop != "":
				return "이미 심은 밭이다."
		"food_irrigate":
			if bed.moist > 0.8:
				return "흙이 아직 촉촉하다."
		"food_weed":
			if bed.weed < 0.15:
				return "뽑을 잡초가 없다."
		"food_compost":
			if bed.soil > 0.9:
				return "땅심이 충분하다."
		"food_harvest":
			if bed.crop == "" or bed.grown < 1.0:
				return "아직 거둘 것이 없다."
		"food_forage":
			if v.zone < 0 or v.roof or v.soil <= 0.0:
				return "흙이 드러난 땅에서 찾을 수 있다."
			var land := _land(v.zone)
			if land.food < 1:
				return "이 근처의 먹거리는 바닥났다."
		"food_draw":
			if v.water == "":
				return "물가나 옥상 물탱크에서 길을 수 있다."
			if v.water == "tank" and (v.zone < 0 or _land(v.zone).rain < 1):
				return "물탱크가 비었다."
		"food_drink":
			if v.life.thirst < 0.05:
				return "아직 목이 마르지 않다."
		"food_store":
			if not v.indoor:
				return "실내에 저장할 수 있다."
			if me.due.is_empty():
				return "넣을 식품이 없다."
			if _weight(_cellar(v)) >= CELLAR:
				return "저장고가 가득 찼다."
		"food_take":
			if not v.indoor or _cellar(v).stock.is_empty():
				return "꺼낼 식품이 없다."
			if _weight(me) >= BAG:
				return FULL
		"food_wash":
			if me.wash > 0.8:
				return "아직 깨끗하다."
		"food_treat_gut":
			if me.gut < TREATABLE:
				return "속이 편안하다."
		"food_treat_skin":
			if me.skin < TREATABLE:
				return "덧난 곳이 없다."
			if me.wash < DIRTY:
				return "먼저 씻어야 한다."
		"food_deliver":
			return _trade(v)
	return ""


func _cost(op: String, v: Dictionary) -> Dictionary:
	var raw: int = v.me.stock.get("raw", 0)
	var rot: int = v.me.stock.get("rot", 0)
	match op:
		"food_till":
			return {"parts": 1} if v.roof else {}
		"food_sow_lettuce", "food_sow_potato", "food_sow_bean":
			var kernel: String = CROPS[op.trim_prefix("food_sow_")].seed
			return {kernel: 1}
		"food_irrigate", "food_wash":
			return {"raw": 1} if raw > 0 else {"water": 1}
		"food_compost":
			return {"rot": clampi(rot, 1, 3)}
		"food_dump":
			return {"rot": maxi(rot, 1)}
		"food_boil":
			return {"raw": clampi(raw, 1, BATCH)}
		"food_filter":
			return {"raw": clampi(raw, 1, BATCH), "bandage": 1}
		"food_drink":
			return {"raw": 1}
		"food_cook_soup", "food_cook_porridge", "food_cook_stew":
			return RECIPES[op.trim_prefix("food_cook_")]
		"food_preserve":
			return {"crop": 4, "parts": 1}
		"food_eat_soup", "food_eat_porridge", "food_eat_stew", "food_eat_leaf":
			var meal := op.trim_prefix("food_eat_")
			return {meal: 1}
		"food_treat_gut":
			return {"water": 1}
		"food_treat_skin":
			return {"bandage": 1}
		"food_deliver":
			return _order(v.zone).ask
	return {}


## 보따리에 새로 들어올 개수. 저장고에서 꺼낼 때는 빈자리만큼만 옮기므로 세지 않는다.
func _gain(op: String, v: Dictionary) -> int:
	match op:
		"food_forage":
			return 3
		"food_draw":
			return DRAW
		"food_cook_soup", "food_cook_porridge", "food_cook_stew":
			return SERVINGS
		"food_harvest":
			var total := 0
			for n: int in _harvest(plots[v.bed]).values():
				total += n
			return total
	return 0


func _label(op: String, v: Dictionary) -> String:
	var text: String = LABELS[op]
	var cost := _cost(op, v)
	if op == "food_deliver":
		return "%s   %s → %s" % [text, _bill(cost), _bill(_order(v.zone).pay)]
	if cost.is_empty() or op == "food_drink" or op.begins_with("food_eat_"):
		return text
	return "%s   %s" % [text, _bill(cost)]


# ── 납품 ──


func _order(zone: int) -> Dictionary:
	return ORDERS[hash([zone, s.community.campaign.waves]) % ORDERS.size()]


## 소속이 없으면 어느 세력과도 거래한다. 조직에 들었다면 그 조직과 휴전하거나 손잡은 세력이어야 한다.
func _trade(v: Dictionary) -> String:
	var war = s.community.campaign
	var holder: int = war.zones[v.zone].owner if v.zone >= 0 else -1
	if holder < 0:
		return "납품받을 세력이 없다."
	var mine: int = war.players[v.slot - 1].org
	if mine >= 0 and not war._at_peace(mine, holder):
		return "휴전부터 맺어야 거래한다."
	if orders.get(v.zone, -1) == war.waves:
		return "이번 납품은 끝났다."
	var spot: int = s.community.site(v.zone)
	if v.at.distance_to(s.scene.access(spot)) > TRADE_REACH:
		return "%s 앞에서 납품한다." % [s.community.sites[spot][0]]
	return ""


## 물자는 act()에서 이미 냈다. 세력의 비축과 민심이 나아지고, 자기 조직이면 공헌으로도 친다.
func _deliver(v: Dictionary) -> String:
	var war = s.community.campaign
	var land: Dictionary = war.zones[v.zone]
	var pay: Dictionary = _order(v.zone).pay
	for item: String in pay:
		v.life[item] += pay[item]
	war._store(land.owner, 2)
	land.unrest = maxi(0, land.unrest - 1)
	var member: Dictionary = war.players[v.slot - 1]
	if member.org == land.owner:
		member.merit = mini(Campaign.MAX_STOCK, member.merit + 1)
	orders[v.zone] = war.waves
	return "납품 완료   " + _bill(pay)


# ── 흐르는 시간 ──


static func _grow(bed: Dictionary, seconds: float) -> void:
	var wet: float = minf(seconds, bed.moist * DRY_TIME)
	bed.moist = maxf(0.0, bed.moist - seconds / DRY_TIME)
	bed.weed = minf(1.0, bed.weed + seconds / WEED_TIME)
	if bed.crop == "":
		return
	if bed.grown < 1.0:
		var pace: float = (0.6 + 0.4 * bed.soil) * (0.5 if bed.weed > 0.5 else 1.0)
		bed.grown = minf(1.0, bed.grown + wet * pace / CROPS[bed.crop].time)
		bed.vigor = clampf(bed.vigor + (wet * 0.5 - (seconds - wet)) / WILT_TIME, 0.0, 1.0)
	else:
		bed.vigor = maxf(0.0, bed.vigor - seconds / RIPE_TIME)
	if bed.vigor <= 0.0:
		bed.crop = ""
		bed.grown = 0.0
		bed.vigor = 1.0


## 허기·갈증·피로는 life에 더하고, 여기서 숨지면 health의 died 신호가 death()까지 이어진다.
func _live(slot: int, actor, life: Dictionary, seconds: float) -> void:
	if life.dead:
		return
	var me := _person(slot)
	me.wash = maxf(0.0, me.wash - seconds / GRIME_TIME)
	for need: String in NEEDS:
		me[need] = maxf(0.0, me[need] - seconds / NEED_TIME)
	var weak := _weak(me)
	var mend := seconds / (MEND_TIME * (2.0 if weak else 1.0))
	me.gut = maxf(0.0, me.gut - mend)
	if me.wash < DIRTY:
		me.skin = minf(1.0, me.skin + seconds / RASH_TIME)
	else:
		me.skin = maxf(0.0, me.skin - mend)
	if me.gut >= ONSET:
		life.thirst = minf(1.0, life.thirst + seconds / 500.0)
		life.hunger = minf(1.0, life.hunger + seconds / 900.0)
	if weak or me.skin >= ONSET:
		life.fatigue = minf(1.0, life.fatigue + seconds / 1000.0)
	if me.gut >= SEVERE:
		actor.health.apply(seconds * DRAIN, Vector3.ZERO, false)


## 상하면 절반이 퇴비로 쓸 상한 음식으로 남는다.
static func _spoil(row: Dictionary, now: float) -> void:
	for id: String in row.due.keys():
		if now >= row.due[id]:
			row.stock["rot"] = row.stock.get("rot", 0) + ceili(row.stock[id] * 0.5)
			row.stock.erase(id)
			row.due.erase(id)


## 권역의 남은 먹거리와 빗물. 지난번에 본 뒤로 자란 만큼 채워서 돌려준다.
func _land(zone: int) -> Dictionary:
	var now := _now()
	if not wild.has(zone):
		wild[zone] = {"food": _plenty(zone), "food_at": now, "rain": TANK, "rain_at": now, "found": 0}
	var land: Dictionary = wild[zone]
	_refill(land, "food", _plenty(zone), FOOD_TIME, now)
	_refill(land, "rain", TANK, RAIN_TIME, now)
	return land


static func _refill(land: Dictionary, what: String, most: int, time: float, now: float) -> void:
	var stamp := what + "_at"
	if land[what] >= most:
		land[stamp] = now
		return
	var grown := floori((now - land[stamp]) / time)
	if grown > 0:
		land[what] = mini(most, land[what] + grown)
		land[stamp] += grown * time


static func _plenty(zone: int) -> int:
	return RICH.get(zone, WILD)


# ── 몸 ──


static func _weak(me: Dictionary) -> bool:
	return minf(me.vitamin, me.protein) < POOR


static func _infect(me: Dictionary, dose: float) -> void:
	me.gut = clampf(me.gut + dose * (1.5 if _weak(me) else 1.0), 0.0, 1.0)


## 몸을 쓰는 일은 피로와 때를 남기고 가까운 사람에게 들린다.
static func _toil(v: Dictionary, tired: float, grime: float) -> void:
	v.life.fatigue = minf(1.0, v.life.fatigue + tired)
	v.me.wash = maxf(0.0, v.me.wash - grime)
	v.actor.disturbance.emit(v.actor.position, 5.0)


static func _eat(v: Dictionary, meal: String) -> String:
	var me: Dictionary = v.me
	var plate: Dictionary = MEALS[meal]
	v.life.hunger = maxf(0.0, v.life.hunger - plate.hunger)
	v.life.thirst = maxf(0.0, v.life.thirst - plate.thirst)
	for need: String in NEEDS:
		me[need] = minf(1.0, me[need] + plate[need])
	# 더러운 손으로 먹을수록 탈이 난다. 익히지 않은 잎은 더 위험하다.
	var cooked := meal != "leaf"
	_infect(me, (1.0 - me.wash) * (0.12 if cooked else 0.3))
	if cooked:
		v.life.warmth = minf(1.0, v.life.warmth + 0.2)
	return "%s 먹음   %s" % [_title(meal), _condition(me)]


# ── 보따리와 저장고 ──


## 한 품목은 한 묶음으로 들고, 상하는 시각은 개수로 평균한다.
static func _add(row: Dictionary, id: String, n: int, due: float) -> void:
	var held: int = row.stock.get(id, 0)
	if GOODS[id].keep > 0.0:
		var old: float = row.due.get(id, due)
		row.due[id] = (old * held + due * n) / (held + n)
	row.stock[id] = held + n


static func _drop(row: Dictionary, id: String, n: int) -> void:
	row.stock[id] -= n
	if row.stock[id] < 1:
		row.stock.erase(id)
		row.due.erase(id)


func _gather(row: Dictionary, goods: Dictionary) -> void:
	for id: String in goods:
		_add(row, id, goods[id], _now() + GOODS[id].keep)


## 먼저 상할 것부터 space개까지 옮긴다. 남은 보존 시간은 stretch배가 된다.
func _move(from: Dictionary, to: Dictionary, ids: Array, space: int, stretch: float) -> Dictionary:
	var now := _now()
	var moved := {}
	ids.sort_custom(func(a: String, b: String) -> bool: return from.due.get(a, INF) < from.due.get(b, INF))
	for id: String in ids:
		var held: int = from.stock[id]
		var n := mini(space, held)
		if n < 1:
			break
		var rest: float = from.due.get(id, now) - now
		_add(to, id, n, maxf(0.0, now + rest * stretch))
		_drop(from, id, n)
		space -= n
		moved[id] = n
	return moved


static func _weight(row: Dictionary) -> int:
	var total := 0
	for n: int in row.stock.values():
		total += n
	return total


static func _held(v: Dictionary, id: String) -> int:
	if STAPLES.has(id):
		return v.life.get(id, 0)
	var total := 0
	for item: String in GROUPS.get(id, [id]):
		var n: int = v.me.stock.get(item, 0)
		total += n
	return total


static func _spend(v: Dictionary, cost: Dictionary) -> void:
	for id: String in cost:
		var count: int = cost[id]
		if STAPLES.has(id):
			v.life[id] -= count
			continue
		for unit in count:
			_drop(v.me, _oldest(v.me, GROUPS.get(id, [id])), 1)


static func _oldest(row: Dictionary, items: Array) -> String:
	var pick := ""
	for id: String in items:
		if row.stock.has(id) and (pick.is_empty() or row.due.get(id, INF) < row.due.get(pick, INF)):
			pick = id
	return pick


static func _harvest(bed: Dictionary) -> Dictionary:
	var crop: String = bed.crop
	var n := maxi(1, roundi(CROPS[crop].gain * (0.4 + 0.6 * bed.vigor) * (0.7 + 0.6 * bed.soil)))
	var goods := {crop: n}
	if crop == "lettuce":
		goods["seed"] = 2
	return goods


# ── 설명 ──


static func _title(id: String) -> String:
	if GOODS.has(id):
		return GOODS[id].name
	return STAPLES.get(id, GROUP_NAMES.get(id, id))


static func _bill(goods: Dictionary) -> String:
	var parts := PackedStringArray()
	for id: String in goods:
		parts.append("%s %d" % [_title(id), goods[id]])
	return " · ".join(parts)


static func _condition(me: Dictionary) -> String:
	var parts := PackedStringArray()
	parts.append("위생 %d%% · 비타민 %d%% · 단백질 %d%%" % [
		roundi(me.wash * 100.0), roundi(me.vitamin * 100.0), roundi(me.protein * 100.0)])
	if _weak(me):
		parts.append("영양 결핍(피로 증가·더딘 회복)")
	if me.gut >= SEVERE:
		parts.append("중증 장염(체력 감소)")
	elif me.gut >= ONSET:
		parts.append("장염(갈증·허기 증가)")
	elif me.gut > 0.05:
		parts.append("장염 위험 %d%%" % [roundi(me.gut / ONSET * 100.0)])
	if me.skin >= ONSET:
		parts.append("피부염(피로 증가)")
	elif me.skin > 0.05:
		parts.append("피부염 위험 %d%%" % [roundi(me.skin / ONSET * 100.0)])
	return "   ".join(parts)


## 괄호 안은 상하기까지 남은 시간이다.
func _contents(row: Dictionary) -> String:
	var parts := PackedStringArray()
	for id: String in GOODS:
		if not row.stock.has(id):
			continue
		var text := "%s %d" % [GOODS[id].name, row.stock[id]]
		if row.due.has(id):
			text += "(%d분)" % [maxi(0, ceili((row.due[id] - _now()) / 60.0))]
		parts.append(text)
	return "비어 있음" if parts.is_empty() else " · ".join(parts)


static func _describe(bed: Dictionary) -> String:
	var state := "빈 밭"
	if bed.crop != "":
		state = "%s 수확 가능" % [_title(bed.crop)]
		if bed.grown < 1.0:
			state = "%s %d%%" % [_title(bed.crop), floori(bed.grown * 100.0)]
			if bed.moist <= 0.0:
				state += " · 시드는 중"
	return "%s   수분 %d%% · 잡초 %d%% · 땅심 %d%%" % [
		state, roundi(bed.moist * 100.0), roundi(bed.weed * 100.0), roundi(bed.soil * 100.0)]


func _surroundings(v: Dictionary) -> String:
	var land := _land(v.zone)
	var beds := _beds(v.zone)
	var text := "주변 먹거리 %d/%d · 옥상 빗물 %d/%d · 공동 밭 %d/%d" % [
		land.food, _plenty(v.zone), land.rain, TANK, beds.size(), ZONE_BEDS]
	if v.bed == 0 and not beds.is_empty():
		var gaps := beds.map(func(bed: Dictionary) -> float: return v.at.distance_to(Vector2(bed.at.x, bed.at.z)))
		text += " · 가까운 밭 %d m" % [roundi(gaps.min())]
	return text


# ── 저장본 검사 ──


static func _between(value: Variant, low: int, high: int) -> bool:
	return value is int and value >= low and value <= high


## NaN은 모든 비교가 거짓이라 함께 걸러진다.
static func _moment(value: Variant) -> bool:
	return value is float and value >= 0.0 and value <= Campaign.LIMIT * 2.0


static func _shares(row: Dictionary, keys: Array) -> bool:
	for key: String in keys:
		var value: Variant = row.get(key)
		if not value is float or not (value >= 0.0 and value <= 1.0):
			return false
	return true


static func _in_city(at: Variant) -> bool:
	return at is Vector3 and at.is_finite() and AREA.has_point(Vector2(at.x, at.z)) and absf(at.y) < 2000.0


## 상하는 품목에만 상하는 시각이 있어야 한다.
static func _stocked(row: Dictionary) -> bool:
	var stock: Variant = row.get("stock")
	var due: Variant = row.get("due")
	if not stock is Dictionary or not due is Dictionary:
		return false
	var perishable := 0
	for id: Variant in stock:
		if not id is String or not GOODS.has(id) or not _between(stock[id], 1, 9999):
			return false
		if GOODS[id].keep > 0.0:
			perishable += 1
			if not _moment(due.get(id)):
				return false
	return due.size() == perishable


## 사람이 서 있는 자리와 계단참, 옥상 소품의 동선을 비우고 손이 닿는 곳에 상자를 놓는다.
func _roof_location(v:Dictionary) -> Vector3:
	var room=v.house
	var root:Vector3=room.to_local(v.actor.position)
	for radius:float in [1.62,2.15]:
		for n in 16:
			var at:=Vector2(root.x,root.z)+Vector2.RIGHT.rotated(TAU*n/16.)*radius
			var area:=Rect2(at-Vector2.ONE*.92,Vector2.ONE*1.84)
			if not room.hall.clear_space(area) or not room.fits(area):continue
			if room.fittings._taken.any(func(r):return r.grow(.36).intersects(area)):continue
			var point:Vector3=room.to_global(Vector3(at.x,room.hall.crown(),at.y))
			var p:Vector2=s.walk.origin-s.scene.ORIGIN+Vector2(point.x,point.z)
			if _bed_at(p,point.y)!=0:continue
			if not s._visible(v.actor,point+Vector3.UP*.45):continue
			return Vector3(p.x,point.y,p.y)
	return Vector3.INF
