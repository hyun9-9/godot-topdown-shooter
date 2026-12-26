extends RefCounted
## 구역을 두고 겨루는 세력전. 호스트만 진행하고, 손님은 번호로 구분한다. 난수를 쓰지 않는다.
## 세력 칸 0..2는 기존 이웃 세력, 3..8은 플레이어가 세운 조직이다. members가 0이면 사라진 칸이다.

const SAVE_VERSION := 2
const OLD_ZONES := 7
const Region := preload("res://src/world/region.gd")
## 동시 4명과 별도로 방을 떠난 인물의 소속을 보존한다.
const PLAYERS := 100
const SLOTS := 9
const TRUCE_WAVES := 3
const GRACE := 3
const MAX_UNREST := 4
const MAX_GUARD := 5
const MAX_MEMBERS := 20
const NPC_MEMBERS := 10
const MAX_STOCK := 99
const LIMIT := 1000000000
const HOME := 0
const FUEL := 1
const FARM := 2
const TOWER := 3
const MARKET := 4
const WATER := 5
const RIDGE := 6
const ACTIONS := {
	"found": "창설·출마", "join": "합류", "recruit": "주민 동원",
	"claim": "장악·보강", "relief": "민심 구호", "pressure": "압박",
	"attack": "공격", "truce": "휴전", "absorb": "통합",
	"protect":"복속", "free":"독립", "supply":"보급 파견",
}
const ITEMS := {"food": "통조림", "water": "식수", "bandage": "붕대", "parts": "부품"}
const COSTS := {
	"elect": {"food": 1}, "join": {"food": 1}, "recruit": {"food": 1, "water": 1},
	"claim": {"parts": 1}, "relief": {"water": 1}, "pressure": {"food": 1},
	"attack": {"bandage": 1}, "truce": {"food": 1, "water": 1}, "absorb": {"food": 1, "water": 1},
}
const ORIGINS := [
	{"name": "살림회", "cost": {"food": 2}, "perk": "동원 +1 · 구호 두 배"},
	{"name": "경비대", "cost": {"food": 1, "bandage": 1}, "perk": "공격 +2 · 방어 +1"},
	{"name": "위원회", "cost": {"food": 1, "water": 1}, "perk": "압박 두 배 · 쉬운 휴전과 통합"},
]
const ZONES := [
	{"name": "103동", "perk": "동원 +1"},
	{"name": "주유소", "perk": "공격 +1"},
	{"name": "농촌", "perk": "식량 +2"},
	{"name": "전망대", "perk": "외부 방어 +1"},
	{"name": "동부 시가지", "perk": "식량 +1"},
	{"name": "저수지", "perk": "불만 진정"},
	{"name": "동부 산지", "perk": "구역 방어 +1 · 외부 방어 +1"},
	{"name": Region.NAMES[0], "perk": "시장 수입 +1"},
	{"name": Region.NAMES[1], "perk": "철물 보강 · 구역 방어 +1"},
	{"name": Region.NAMES[2], "perk": "응급 치료 · 승리 시 손실 감소"},
	{"name": Region.NAMES[3], "perk": "식당가 수입 +1"},
	{"name": Region.NAMES[4], "perk": "치안 · 외부 방어 +1"},
	{"name": Region.NAMES[5], "perk": "주택단지 · 동원 +1"},
	{"name": Region.NAMES[6], "perk": "약재 · 민심 안정"},
	{"name": Region.NAMES[7], "perk": "피복 · 구역 방어 +1"},
	{"name": Region.NAMES[8], "perk": "기동력 · 공격 +1"},
	{"name": Region.NAMES[9], "perk": "물류 수입 +1"},
]
const RIVALS := [
	{"name": "방위대", "origin": 1, "zone": TOWER, "members": 6},
	{"name": "구청", "origin": 2, "zone": MARKET, "members": 5},
	{"name": "상인회", "origin": 0, "zone": FUEL, "members": 5},
]
var waves := 0
var news := ""
var orgs: Array[Dictionary] = []
var zones: Array[Dictionary] = []
var players: Array[Dictionary] = []
## "작은 칸-큰 칸": 끝나는 습격 횟수. offers는 "제안한 칸-받은 칸" 순서다.
var truces := {}
var offers := {}
## 세력 번호 → 상위 세력. 흡수와 달리 원래 관할권과 대표가 남는다.
var patrons:={}
var shipments:={}
var veterans:=0
var deserters:=0
var resistance:=0
var front:=-1


func _init() -> void:
	_reset()


## 접속할 때마다 불러도 된다. 이미 소속된 조직의 성격은 바뀌지 않는다.
func register(id: int, origin: int) -> void:
	if id >= 1 and id <= PLAYERS:
		players[id - 1].origin = clampi(origin, 0, ORIGINS.size() - 1)


## 성공하면 supplies에서 물자를 뺀다. 거절되면 아무것도 바뀌지 않는다.
func choices(id:int,zone:int)->Dictionary:
	var mine:int=players[id-1].org
	var foe:int=zones[zone].owner
	var menu:={}
	if mine<0 or orgs[mine].leader==0:menu.found=ACTIONS.found
	if foe>=0 and foe!=mine:menu.join=ACTIONS.join
	if mine<0:return menu
	menu.recruit=ACTIONS.recruit
	menu.relief=ACTIONS.relief
	if foe>=0 and foe!=mine and not _at_peace(mine,foe):menu.pressure=ACTIONS.pressure
	if orgs[mine].leader!=id:return menu
	if foe<0 or foe==mine:menu.claim=ACTIONS.claim
	if (foe<0 or foe==mine) and _offer_to(mine)>=0:menu.truce="휴전 수락"
	if allied(mine,foe):menu.supply=ACTIONS.supply
	if patrons.has(mine) or patrons.get(foe,-1)==mine:menu.free=ACTIONS.free
	if foe>=0 and foe!=mine:
		if not _at_peace(mine,foe):
			menu.attack=ACTIONS.attack
			menu.truce=ACTIONS.truce
		elif not allied(mine,foe) and not patrons.has(mine) and orgs[foe].leader==0:
			menu.protect=ACTIONS.protect
		menu.absorb=ACTIONS.absorb
	return menu

func command(id: int, action: String, zone: int, supplies: Dictionary) -> String:
	if id < 1 or id > PLAYERS or zone < 0 or zone >= zones.size() or not ACTIONS.has(action):
		return "지금은 결정할 수 없다."
	var mine: int = players[id - 1].org
	match action:
		"found":
			return _found(id, zone, supplies) if mine < 0 else _elect(id, mine, supplies)
		"join":
			return _join(id, zone, supplies)
	if mine < 0:
		return "먼저 조직을 세우거나 합류해야 한다."
	match action:
		"recruit":
			return _recruit(id, mine, supplies)
		"relief":
			return _relief(id, mine, zone, supplies)
		"pressure":
			return _pressure(id, mine, zone, supplies)
	if orgs[mine].leader != id:
		return "조직 대표만 결정할 수 있다."
	match action:
		"claim":
			return _claim(mine, zone, supplies)
		"attack":
			return _attack(mine, zone, supplies)
		"truce":
			return _truce(mine, zone, supplies)
		"protect":return _protect(mine,zone,supplies)
		"free":return _free_org(mine,zone)
		"supply":return _supply(mine,zone,supplies)
	return _absorb(mine, zone, supplies)

func allied(a:int,b:int)->bool:
	if a<0 or b<0:return false
	return a==b or patrons.get(a,-1)==b or patrons.get(b,-1)==a

func _protect(mine:int,zone:int,goods:Dictionary)->String:
	var foe:int=zones[zone].owner
	if foe<0 or mine==foe or orgs[foe].leader!=0:return "다른 주민 조직의 구역에서 제안하자."
	if patrons.has(mine) or patrons.has(foe) or foe in patrons.values():return "이미 복속 관계에 있다."
	if not _at_peace(mine,foe) or orgs[mine].members<orgs[foe].members:return "휴전하고 상대만큼 대원을 모아야 한다."
	var lack:=_pay(goods,{"food":1,"water":1})
	if lack!="":return lack
	patrons[foe]=mine
	return _title(foe)+" 복속 · 경비와 대표 유지"

func _free_org(mine:int,zone:int)->String:
	var foe:int=zones[zone].owner
	var slot:=mine if patrons.has(mine) else foe
	if not patrons.has(slot) or (slot!=mine and patrons[slot]!=mine):return "해제할 복속 관계가 없다."
	patrons.erase(slot)
	return _title(slot)+" 독립"

func _supply(mine:int,zone:int,goods:Dictionary)->String:
	if not allied(mine,zones[zone].owner):return "아군 구역에서만 파견할 수 있다."
	if shipments.has(zone):return "보급대가 이미 이동 중이다."
	var lack:=_pay(goods,{"food":1,"parts":1})
	if lack!="":return lack
	shipments[zone]=mine
	return "다음 습격 전 보급대 도착"

func _warfront(events:PackedStringArray)->void:
	for zone:int in shipments:
		var sender:int=shipments[zone]
		var holder:int=zones[zone].owner
		if allied(sender,holder):
			zones[zone].guard=mini(MAX_GUARD,zones[zone].guard+2)
			_store(holder,2)
			events.append(ZONES[zone].name+" 보급 도착")
		else:events.append(ZONES[zone].name+" 보급로 단절")
	shipments.clear()
	for slot:int in patrons.keys():
		var patron:int=patrons[slot]
		if orgs[slot].stock>1 and orgs[patron].stock<MAX_STOCK:
			_store(slot,-1)
			_store(patron,1)
		if orgs[slot].members>orgs[patron].members*2 or orgs[slot].stock==0:
			patrons.erase(slot)
			events.append(_title(slot)+" 독립")
	front=-1
	if waves%3!=0:return
	front=weakest_city()
	if front<0:return
	var f:=zones[front]
	var pressure:=2+int(resistance>0)
	if f.guard+_shield()>=pressure:
		f.guard=maxi(0,f.guard-1)
		events.append(ZONES[front].name+" 외부군 격퇴")
	else:
		var lost:int=f.owner
		f.merge({"guard":0,"unrest":3,"owner":-1},true)
		if _lands(lost).is_empty():_collapse(lost)
		events.append(ZONES[front].name+" 함락")
	resistance=maxi(0,resistance-1)


func weakest_city()->int:
	var target:=-1
	# 북쪽과 남쪽 경계부터 방비가 얇은 점령지를 노린다.
	var weakness:=-1000
	for i in range(7,zones.size()):
		var land:=zones[i]
		if land.owner<0:continue
		var weight:int=land.unrest*2-land.guard+int(i in [7,11,12,16])
		if weight>weakness:
			weakness=weight
			target=i
	return target

## 공개된 전선과 자기 조직의 보급만 보낸다. 사람 위치는 이 표에 포함하지 않는다.
func intelligence(id:int)->Dictionary:
	var mine:int=players[id-1].org
	var routes:=[]
	for zone:int in shipments:
		var sender:int=shipments[zone]
		if allied(mine,sender):
			routes.append([orgs[sender].base,zone])
	return {"routes":routes,"threat":weakest_city() if waves%3==2 else -1,"front":front}

func flags() -> Array:
	var markers := []
	for area in zones:
		markers.append(-1 if area.owner<0 else orgs[area.owner].origin)
	return markers

func report(id: int, zone: int) -> String:
	if id < 1 or id > PLAYERS or zone < 0 or zone >= zones.size():
		return ""
	var land := zones[zone]
	var holder: int = land.owner
	var mine: int = players[id - 1].org
	var place := [ZONES[zone].name, "빈 구역" if holder < 0 else _title(holder), land.guard, land.unrest, MAX_UNREST, ZONES[zone].perk]
	var lines := PackedStringArray(["%s   %s · 방비 %d · 불만 %d/%d   %s" % place])
	if mine < 0:
		var plan: Dictionary = ORIGINS[players[id - 1].origin]
		lines.append("%s 창설 %s   %s" % [plan.name, _bill(plan.cost), plan.perk])
	else:
		var org := orgs[mine]
		var role := "대표" if org.leader == id else "공헌 %d/2" % players[id - 1].merit
		lines.append("%s   %s · 대원 %d · 식량 %d · 구역 %d" % [_title(mine), role, org.members, org.stock, _lands(mine).size()])
	if holder >= 0 and mine >= 0 and holder != mine:
		if allied(mine,holder):
			lines.append("공동 방위 · 상호 통행")
		elif _at_peace(mine, holder):
			lines.append("휴전   외부 습격 %d번 남음" % (truces[_pair(mine, holder)] - waves))
		else:
			lines.append("공격 %d   방어 %d   이겨야 구역을 얻는다" % [_force(mine), _hold(zone)])
	elif mine >= 0 and _offer_to(mine) >= 0:
		lines.append("%s 휴전 제안   휴전을 고르면 받아들인다" % _title(_offer_to(mine)))
	if patrons.has(holder):lines.append(_title(patrons[holder])+" 산하 · 자치 경비")
	if shipments.has(zone) and allied(mine,shipments[zone]):lines.append("보급대 이동 중")
	if waves%3==2:
		var risk:=weakest_city()
		if risk>=0:lines.append("외부군 접근   "+ZONES[risk].name+" 방비 필요")
	if veterans+deserters+resistance>0:lines.append("편입 %d  탈영 %d  저항 %d"%[veterans,deserters,resistance])
	lines.append("외부 방어 %+d%s" % [_shield(), "" if news.is_empty() else "   " + news])
	return "\n".join(lines)


## 외부 습격마다 한 번. 세력과 민심을 움직인 뒤 방어 보정(-1..2)을 돌려준다.
func wave() -> int:
	waves += 1
	var events := PackedStringArray()
	_warfront(events)
	for table: Dictionary in [truces, offers]:
		for key: String in table.keys():
			if table[key] <= waves:
				table.erase(key)
	for slot in SLOTS:
		if orgs[slot].members > 0:
			_upkeep(slot, events)
	for slot in SLOTS:
		if orgs[slot].members > 0 and orgs[slot].leader == 0:
			_npc(slot, events)
	for zone in zones.size():
		_settle(zone, events)
	# 사라진 이웃 세력도 빈 구역이 남아 있으면 언젠가 다시 모인다.
	var vacant := _vacant()
	if waves % 4 == 0 and vacant >= 0:
		_rise(vacant, events)
	news = " · ".join(events.slice(0, 4))
	return _shield()


## 두 번 불러도 한 번만 처리한다. 대표가 죽으면 주민이 잇고, 남은 대원이 없으면 해산한다.
func death(id: int) -> void:
	if id >= 1 and id <= PLAYERS:
		_leave(id)


func snapshot() -> Dictionary:
	return {
		"version": SAVE_VERSION, "waves": waves, "news": news, "orgs": orgs,
		"patrons":patrons,"shipments":shipments,"veterans":veterans,"deserters":deserters,"resistance":resistance,"front":front,
		"zones": zones, "players": players, "truces": truces, "offers": offers,
	}.duplicate(true)


## 빈 사전은 새 판이다. 잘못된 값이면 false를 돌려주고 아무것도 바꾸지 않는다.
func restore(data: Dictionary) -> bool:
	if data.is_empty():
		_reset()
		return true
	if not _usable(data):
		return false
	var state := data.duplicate(true)
	waves = state.waves
	news = state.news
	orgs.assign(state.orgs)
	zones.assign(state.zones)
	while zones.size() < ZONES.size():
		zones.append({"owner": -1, "guard": 0, "unrest": 0})
	players.assign(state.players)
	truces = state.truces
	offers = state.offers
	patrons=state.get("patrons",{})
	shipments=state.get("shipments",{})
	veterans=state.get("veterans",0)
	deserters=state.get("deserters",0)
	resistance=state.get("resistance",0)
	front=state.get("front",-1)
	return true


func _reset() -> void:
	waves = 0
	news = ""
	truces = {}
	offers = {}
	patrons.clear()
	shipments.clear()
	veterans=0
	deserters=0
	resistance=0
	front=-1
	orgs.clear()
	zones.clear()
	players.clear()
	for index in PLAYERS:
		players.append({"origin": 0, "org": -1, "merit": 0})
	for index in ZONES.size():
		zones.append({"owner": -1, "guard": 0, "unrest": 0})
	for slot in SLOTS:
		if slot < RIVALS.size():
			var plan: Dictionary = RIVALS[slot]
			orgs.append(_org(plan.origin, plan.zone, 0, plan.members, 3))
			_take(slot, plan.zone, 0)
		else:
			orgs.append(_org(0, 0, 0, 0, 0))


func _org(origin: int, base: int, leader: int, members: int, stock: int) -> Dictionary:
	return {"origin": origin, "base": base, "leader": leader, "members": members, "stock": stock, "generation": 1, "acted": -1, "born": waves}


func _found(id: int, zone: int, supplies: Dictionary) -> String:
	var origin: int = players[id - 1].origin
	var slot := -1
	for index in range(RIVALS.size(), SLOTS):
		if orgs[index].members == 0:
			slot = index if slot < 0 else slot
		elif orgs[index].origin == origin and orgs[index].base == zone:
			return "%s   이미 있다. 합류하거나 다른 곳에서 세워야 한다." % _title(index)
	if slot < 0:
		return "세력이 너무 많다. 있는 조직에 합류해야 한다."
	var lack := _pay(supplies, ORIGINS[origin].cost)
	if lack != "":
		return lack
	orgs[slot] = _org(origin, zone, id, 3, 2)
	players[id - 1].org = slot
	players[id - 1].merit = 1
	if zones[zone].owner < 0:
		_take(slot, zone, 0)
		return "%s 창설   주민 둘과 구역을 맡았다." % _title(slot)
	return "%s 창설   구역을 얻지 못하면 대원이 흩어진다." % _title(slot)


func _elect(id: int, mine: int, supplies: Dictionary) -> String:
	if orgs[mine].leader == id:
		return "이미 대표를 맡고 있다."
	if orgs[mine].leader != 0:
		return "다른 생존자가 대표를 맡고 있다."
	if players[id - 1].merit < 2:
		return "아직 지지가 모자란다. 동원이나 구호로 공헌해야 한다."
	var lack := _pay(supplies, COSTS.elect)
	if lack != "":
		return lack
	orgs[mine].leader = id
	orgs[mine].generation += 1
	return "%s   %d대 대표로 뽑혔다." % [_title(mine), orgs[mine].generation]


func _join(id: int, zone: int, supplies: Dictionary) -> String:
	var holder: int = zones[zone].owner
	if holder < 0:
		return "이 구역에는 합류할 조직이 없다."
	if holder == players[id - 1].org:
		return "이미 함께하는 조직이다."
	if orgs[holder].members >= MAX_MEMBERS:
		return "더 받을 자리가 없다."
	var lack := _pay(supplies, COSTS.join)
	if lack != "":
		return lack
	_leave(id)
	players[id - 1].org = holder
	players[id - 1].merit = 1
	orgs[holder].members += 1
	_store(holder, 1)
	return "%s 합류   가져온 식량을 나눴다." % _title(holder)


func _recruit(id: int, mine: int, supplies: Dictionary) -> String:
	var org := orgs[mine]
	if org.members >= MAX_MEMBERS:
		return "더 먹여 살릴 수 없다."
	var lack := _pay(supplies, COSTS.recruit)
	if lack != "":
		return lack
	org.members = mini(MAX_MEMBERS, org.members + 1 + int(org.origin == 0) + int(_owns(mine, HOME)) + int(_owns(mine, 12)))
	_store(mine, 1)
	players[id - 1].merit = mini(MAX_STOCK, players[id - 1].merit + 1)
	return "주민이 모였다.   대원 %d명" % org.members


func _relief(id: int, mine: int, zone: int, supplies: Dictionary) -> String:
	var land := zones[zone]
	if land.owner != mine:
		return "우리 구역에서만 도울 수 있다."
	if land.unrest == 0:
		return "이곳 주민들은 우리를 믿고 있다."
	var lack := _pay(supplies, COSTS.relief)
	if lack != "":
		return lack
	land.unrest = maxi(0, land.unrest - (2 if orgs[mine].origin == 0 else 1))
	players[id - 1].merit = mini(MAX_STOCK, players[id - 1].merit + 1)
	return "물을 나눴다.   불만 %d/%d" % [land.unrest, MAX_UNREST]


func _pressure(id: int, mine: int, zone: int, supplies: Dictionary) -> String:
	var lack := _blocked(mine, zone)
	if lack == "":
		lack = _pay(supplies, COSTS.pressure)
	if lack != "":
		return lack
	var land := zones[zone]
	var weight := 2 if orgs[mine].origin == 2 else 1
	orgs[mine].acted = waves
	players[id - 1].merit = mini(MAX_STOCK, players[id - 1].merit + 1)
	land.guard = maxi(0, land.guard - weight)
	land.unrest = mini(MAX_UNREST, land.unrest + weight)
	if land.guard == 0 and land.unrest == MAX_UNREST:
		_take(mine, zone, 1)
		return "%s   주민들이 우리 편으로 돌아섰다." % ZONES[zone].name
	return "주민을 설득했다.   방비 %d · 불만 %d/%d" % [land.guard, land.unrest, MAX_UNREST]


func _claim(mine: int, zone: int, supplies: Dictionary) -> String:
	var land := zones[zone]
	if land.owner >= 0 and land.owner != mine:
		return "%s 구역이다. 압박하거나 공격해야 한다." % _title(land.owner)
	if land.owner == mine and land.guard >= MAX_GUARD:
		return "더 보강할 곳이 없다."
	var needed := (_lands(mine).size() + 1) * 2
	if land.owner < 0 and orgs[mine].members < needed:
		return "구역마다 대원 둘이 필요하다.   %d/%d" % [orgs[mine].members, needed]
	var lack := _pay(supplies, COSTS.claim)
	if lack != "":
		return lack
	if land.owner == mine:
		land.guard += 1
		return "바리케이드를 보강했다.   방비 %d" % land.guard
	_take(mine, zone, land.unrest)
	return "%s 장악   %s" % [ZONES[zone].name, ZONES[zone].perk]


func _attack(mine: int, zone: int, supplies: Dictionary) -> String:
	var lack := _blocked(mine, zone)
	if lack == "" and orgs[mine].members < 2:
		lack = "함께 나설 대원이 없다."
	if lack == "":
		lack = _pay(supplies, COSTS.attack)
	if lack != "":
		return lack
	if _battle(mine, zone):
		return "%s 점령   주민 불만이 크다. 구호가 필요하다." % ZONES[zone].name
	return "공격 실패   대원을 잃었지만 상대 방비도 줄었다."


## 사람이 이끄는 조직과는 상대가 응답해야 휴전이 된다. 자기 구역에서도 제안을 받을 수 있다.
func _truce(mine: int, zone: int, supplies: Dictionary) -> String:
	var foe: int = zones[zone].owner
	if foe < 0 or foe == mine:
		foe = _offer_to(mine)
	if foe < 0:
		return "상대 구역에서 제안해야 한다."
	if _at_peace(mine, foe):
		return "이미 휴전 중이다."
	var reply := "%d-%d" % [foe, mine]
	var ask := "%d-%d" % [mine, foe]
	var waiting: bool = orgs[foe].leader > 0 and not offers.has(reply)
	if waiting and offers.has(ask):
		return "상대의 답을 기다리고 있다."
	if not offers.has(reply):
		if not waiting and orgs[mine].origin != 2 and orgs[foe].members > orgs[mine].members * 2:
			return "상대가 우리를 얕본다. 대원을 더 모아야 한다."
		var lack := _pay(supplies, {"water": 1} if orgs[mine].origin == 2 else COSTS.truce)
		if lack != "":
			return lack
	if waiting:
		offers[ask] = waves + TRUCE_WAVES
		return "%s에 휴전을 제안했다." % _title(foe)
	offers.erase(reply)
	offers.erase(ask)
	truces[_pair(mine, foe)] = waves + TRUCE_WAVES
	return "%s 휴전   외부 습격 %d번 동안 싸우지 않는다." % [_title(foe), TRUCE_WAVES]


func _absorb(mine: int, zone: int, supplies: Dictionary) -> String:
	var foe: int = zones[zone].owner
	if foe < 0 or foe == mine:
		return "통합할 상대가 없다."
	var agreed := _at_peace(mine, foe)
	if agreed and orgs[foe].leader > 0:
		return "휴전 중인 생존자의 조직은 억지로 합칠 수 없다."
	if _lands(foe).size() > 1:
		return "상대의 구역이 하나만 남아야 한다."
	var theirs: int = orgs[foe].members
	var needed := theirs + 1 if orgs[mine].origin == 2 else theirs * 2
	if orgs[mine].members < needed:
		return "상대가 아직 강하다.   대원 %d/%d" % [orgs[mine].members, needed]
	var lack := _pay(supplies, COSTS.absorb)
	if lack != "":
		return lack
	var label := _title(foe)
	var accepted:=mini(MAX_MEMBERS-orgs[mine].members,theirs if agreed else floori(theirs/2.0))
	if orgs[foe].origin==1:
		var rebel:=0 if agreed else ceili((theirs-accepted)/2.0)
		veterans+=accepted
		resistance+=rebel
		deserters+=theirs-accepted-rebel
	orgs[mine].members+=accepted
	for player in players:
		if player.org == foe:
			player.org = mine
			player.merit = 1
	_take(mine, zone, 0 if agreed else 2)
	_collapse(foe)
	return "%s %s   외부 방어 %+d" % [label, "합의 통합" if agreed else "강제 병합", _shield()]


func _blocked(mine: int, zone: int) -> String:
	var foe: int = zones[zone].owner
	if foe < 0:
		return "빈 구역이다. 바로 장악할 수 있다."
	if foe == mine:
		return "우리 구역이다."
	if _at_peace(mine, foe):
		return "휴전 중이다."
	return "대원들이 지쳤다. 다음 외부 습격 뒤에 나설 수 있다." if orgs[mine].acted == waves else ""


func _battle(slot: int, zone: int) -> bool:
	var foe: int = zones[zone].owner
	var won := _force(slot) > _hold(zone)
	orgs[slot].acted = waves
	orgs[slot].members = maxi(1, orgs[slot].members - (int(not _owns(slot,9)) if won else 2))
	orgs[foe].members = maxi(0 if won else 1, orgs[foe].members - (2 if won else 1))
	if won:
		_take(slot, zone, 2)
		if orgs[foe].members == 0:
			_collapse(foe)
	else:
		zones[zone].guard = maxi(0, zones[zone].guard - 1)
	return won


func _upkeep(slot: int, events: PackedStringArray) -> void:
	var org := orgs[slot]
	var lands := _lands(slot)
	var income := int(not lands.is_empty()) + 2 * int(FARM in lands) + int(MARKET in lands)
	income += mini(2, int(7 in lands)+int(10 in lands)+int(16 in lands))
	var left: int = org.stock + income - floori(org.members / 4.0)
	org.stock = clampi(left, 0, MAX_STOCK)
	if left >= 0 and not lands.is_empty():
		return
	org.members -= 1
	for zone in lands:
		zones[zone].unrest = mini(MAX_UNREST, zones[zone].unrest + 1)
	if org.members == 0:
		events.append("%s 소멸" % _title(slot))
		_collapse(slot)


## NPC가 이끄는 조직은 불만을 달래고, 빈 구역을 넓히고, 약한 상대를 친다.
func _npc(slot: int, events: PackedStringArray) -> void:
	var org := orgs[slot]
	var lands := _lands(slot)
	var vacant := _vacant()
	if lands.is_empty():
		if vacant >= 0:
			_take(slot, vacant, 1)
			events.append("%s, %s에 정착" % [_title(slot), ZONES[vacant].name])
		return
	for zone in lands:
		if zones[zone].unrest >= 3 and org.stock > 0:
			org.stock -= 1
			zones[zone].unrest -= 1
			return
	if (waves + slot) % 3 != 0 or org.stock < 2:
		return
	org.stock -= 1
	var prey := _prey(slot)
	if vacant >= 0 and org.members >= (lands.size() + 1) * 2:
		_take(slot, vacant, 1)
		events.append("%s, %s 장악" % [_title(slot), ZONES[vacant].name])
	elif prey >= 0:
		var foe := _title(zones[prey].owner)
		_battle(slot, prey)
		events.append("%s, %s의 %s 점령" % [_title(slot), foe, ZONES[prey].name])
	elif org.members < NPC_MEMBERS:
		org.members += 1


## 불만이 가득한 구역은 다음 습격 때 봉기한다. 그 전에 구호하면 막을 수 있다.
func _settle(zone: int, events: PackedStringArray) -> void:
	var land := zones[zone]
	var holder: int = land.owner
	if holder < 0:
		return
	if land.unrest >= MAX_UNREST:
		events.append("%s 봉기, %s 축출" % [ZONES[zone].name, _title(holder)])
		land.owner = -1
		land.guard = 0
		land.unrest = 1
		_rise(zone, events)
		return
	var lands := _lands(holder)
	if lands.size() > 3 and zone == lands.back():
		land.unrest += 1
	elif land.unrest > 0 and (orgs[holder].origin == 0 or WATER in lands or 13 in lands or orgs[holder].stock >= 3):
		land.unrest -= 1
	if land.unrest <= 1 and land.guard < 3:
		land.guard += 1


func _rise(zone: int, events: PackedStringArray) -> void:
	for slot in RIVALS.size():
		if orgs[slot].members == 0:
			var generation: int = orgs[slot].generation
			orgs[slot] = _org(RIVALS[slot].origin, zone, 0, 4, 3)
			orgs[slot].generation = generation + 1
			_take(slot, zone, 0)
			events.append("%s 재건" % _title(slot))
			return


func _prey(slot: int) -> int:
	var best := -1
	for zone in zones.size():
		var foe: int = zones[zone].owner
		if foe < 0 or foe == slot or _at_peace(slot, foe):
			continue
		if foe >= RIVALS.size() and waves - orgs[foe].born < GRACE:
			continue
		if _force(slot) > _hold(zone) + 1 and (best < 0 or _hold(zone) < _hold(best)):
			best = zone
	return best


func _leave(id: int) -> void:
	var slot: int = players[id - 1].org
	if slot < 0:
		return
	var org := orgs[slot]
	players[id - 1].org = -1
	players[id - 1].merit = 0
	org.members -= 1
	if org.members <= 0:
		_collapse(slot)
	elif org.leader == id:
		org.leader = 0
		org.generation += 1
		for zone in _lands(slot):
			zones[zone].unrest = mini(MAX_UNREST, zones[zone].unrest + 1)


func _collapse(slot: int) -> void:
	patrons.erase(slot)
	for child:int in patrons.keys():
		if patrons[child]==slot:patrons.erase(child)
	for zone:int in shipments.keys():
		if shipments[zone]==slot:shipments.erase(zone)
	orgs[slot].merge({"members": 0, "leader": 0, "stock": 0}, true)
	for zone in _lands(slot):
		zones[zone].owner = -1
		zones[zone].guard = 0
	for player in players:
		if player.org == slot:
			player.org = -1
			player.merit = 0
	for table: Dictionary in [truces, offers]:
		for key: String in table.keys():
			if str(slot) in key.split("-"):
				table.erase(key)


func _take(slot: int, zone: int, unrest: int) -> void:
	zones[zone].merge({"owner": slot, "guard": 1, "unrest": unrest}, true)


## 군사·민간·정치 가운데 땅을 지닌 조직이 없는 쪽마다 -1. 전망대와 산지는 안정돼야 +1.
func _shield() -> int:
	var present := [false, false, false]
	for slot in SLOTS:
		if not _lands(slot).is_empty():
			present[orgs[slot].origin] = true
	var score := -present.count(false)
	for zone: int in [TOWER, RIDGE, 11]:
		var land := zones[zone]
		score += int(land.owner >= 0 and land.guard >= 2 and land.unrest <= 1)
	return clampi(score, -1, 2)


func _force(slot: int) -> int:
	return orgs[slot].members + 2 * int(orgs[slot].origin == 1) + int(_owns(slot, FUEL)) + int(_owns(slot,15))


## 넓게 퍼질수록 구역마다 지키는 사람이 준다.
func _hold(zone: int) -> int:
	var slot: int = zones[zone].owner
	if slot < 0:
		return 0
	var spread := ceili(orgs[slot].members / float(_lands(slot).size()))
	return spread + zones[zone].guard + int(orgs[slot].origin == 1) + int(_owns(slot, RIDGE)) + int(_owns(slot,8)) + int(_owns(slot,14))


func _lands(slot: int) -> Array[int]:
	var held: Array[int] = []
	for zone in zones.size():
		if zones[zone].owner == slot:
			held.append(zone)
	return held


func _owns(slot: int, zone: int) -> bool:
	return zones[zone].owner == slot


## NPC가 들어갈 빈 구역. 103동은 주민 몫으로 남긴다.
func _vacant() -> int:
	for zone in range(HOME + 1, zones.size()):
		if zones[zone].owner < 0:
			return zone
	return -1


func _pair(first: int, second: int) -> String:
	return "%d-%d" % [mini(first, second), maxi(first, second)]


func _at_peace(first: int, second: int) -> bool:
	return allied(first,second) or truces.has(_pair(first, second))


func _offer_to(slot: int) -> int:
	for key: String in offers:
		if key.get_slice("-", 1).to_int() == slot:
			return key.get_slice("-", 0).to_int()
	return -1


func _store(slot: int, amount: int) -> void:
	orgs[slot].stock = clampi(orgs[slot].stock + amount, 0, MAX_STOCK)


func _title(slot: int) -> String:
	if slot < RIVALS.size():
		return RIVALS[slot].name
	return "%s %s" % [ZONES[orgs[slot].base].name, ORIGINS[orgs[slot].origin].name]


func _bill(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for item: String in cost:
		parts.append("%s %d" % [ITEMS[item], cost[item]])
	return " · ".join(parts)


## 모두 있으면 쓰고 빈 문자열을, 모자라면 쓰지 않고 필요한 물자를 돌려준다.
func _pay(supplies: Dictionary, cost: Dictionary) -> String:
	for item: String in cost:
		var held: int = supplies.get(item, 0)
		if held < cost[item]:
			return "필요한 물자   %s" % _bill(cost)
	for item: String in cost:
		supplies[item] -= cost[item]
	return ""


func _usable(data: Dictionary) -> bool:
	if not _within(data, "version", 1, SAVE_VERSION) or not _within(data, "waves", 0, LIMIT):
		return false
	if not data.get("news") is String:
		return false
	for key in ["veterans","resistance","deserters"]:
		if data.has(key) and not _within(data,key,0,LIMIT):return false
	if data.has("front") and not _within(data,"front",-1,ZONES.size()-1):return false
	var now: int = data.waves
	var count := OLD_ZONES if data.version == 1 else ZONES.size()
	var org_high := {"origin": 2, "base": count - 1, "leader": PLAYERS, "members": MAX_MEMBERS, "stock": MAX_STOCK, "generation": LIMIT, "acted": now, "born": now}
	if not _rows(data.get("orgs"), SLOTS, org_high, {"acted": -1, "generation": 1}):
		return false
	if not _rows(data.get("zones"), count, {"owner": SLOTS - 1, "guard": MAX_GUARD, "unrest": MAX_UNREST}, {"owner": -1}):
		return false
	if not _rows(data.get("players"), PLAYERS, {"origin": 2, "org": SLOTS - 1, "merit": MAX_STOCK}, {"org": -1}):
		return false
	for key in ["patrons","shipments"]:
		var table:Variant=data.get(key,{})
		if not table is Dictionary:return false
		for k in table:
			var v:Variant=table[k]
			if not k is int or k<0 or k>=(SLOTS if key=="patrons" else count):return false
			if not v is int or v<0 or v>=SLOTS or data.orgs[v].members==0:return false
			if key=="patrons" and (table.has(v) or data.orgs[k].members==0):return false
	# 구역 주인과 소속은 살아 있는 조직이어야 하고, 대표는 그 조직 사람이어야 한다.
	for land: Dictionary in data.zones:
		if land.owner >= 0 and data.orgs[land.owner].members == 0:
			return false
	for player: Dictionary in data.players:
		if player.org >= 0 and data.orgs[player.org].members == 0:
			return false
	for slot in SLOTS:
		var leader: int = data.orgs[slot].leader
		if leader > 0 and (data.orgs[slot].members == 0 or data.players[leader - 1].org != slot):
			return false
	return _pacts(data, "truces", now) and _pacts(data, "offers", now)


func _rows(value: Variant, count: int, highs: Dictionary, lows: Dictionary) -> bool:
	if not value is Array or value.size() != count:
		return false
	for row: Variant in value:
		if not row is Dictionary:
			return false
		for key: String in highs:
			var low: int = lows.get(key, 0)
			var high: int = highs[key]
			if not _within(row, key, low, high):
				return false
	return true


func _pacts(data: Dictionary, field: String, now: int) -> bool:
	var value: Variant = data.get(field)
	if not value is Dictionary:
		return false
	var table: Dictionary = value
	for key: Variant in table:
		if not key is String or not _within(table, key, now + 1, now + TRUCE_WAVES):
			return false
		var text: String = key
		var first := text.get_slice("-", 0).to_int()
		var second := text.get_slice("-", 1).to_int()
		if text != "%d-%d" % [first, second] or first == second or mini(first, second) < 0 or maxi(first, second) >= SLOTS:
			return false
		if data.orgs[first].members == 0 or data.orgs[second].members == 0 or (field == "truces" and first > second):
			return false
	return true


func _within(source: Dictionary, key: String, low: int, high: int) -> bool:
	var value: Variant = source.get(key)
	return value is int and value >= low and value <= high
