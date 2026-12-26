extends RefCounted
## 세계의 시간과 한 인물의 지식은 별도로 저장한다. 숫자는 103동 한 채에서 시험하는 값이다.

const Region := preload("res://src/world/region.gd")
const Medicine := preload("res://src/neighborhood/medicine.gd")
const PERIOD := 180.0
## 침입 부대가 한 층을 수색하는 시간. 1층부터 옥상까지 90초라 다음 습격 전에 반드시 끝난다.
const FLOOR_SECONDS := 15.0
## 습격 전에 경보가 울리는 시간. 그동안 위층에 남은 가족이 스스로 내려간다.
const WARNING_SECONDS := 25.0
## 가족이 한 층을 내려가는 시간. 5층에서 1층까지 24초라 경보가 끝나기 전에 도착한다.
const STAIR_SECONDS := 6.0
## 지혈하지 않은 상처로 1초마다 잃는 체력. 세계 시계가 멈춘 첫 진입 전에도 같은 값을 쓴다.
const BLEED_LOSS := 0.55
## 실내 상가의 층 번호. 유품의 층은 0이 바깥, 1~5가 각 층, 6이 옥상이다.
const ARCADE := 7
const SUPPLIES := ["food", "water", "bandage"]
const ITEMS := {"food": "통조림", "water": "식수", "bandage": "붕대"}
const GROUPS := ["자치회", "방위대", "구청"]
const PACTS := ["독립", "복속", "흡수"]
## 저장 형식 번호. SHAPES의 키나 형을 바꾸면 함께 올린다.
const SAVE_VERSION := 1
## 저장본에 반드시 있어야 하는 키. 값은 형을 알려 주는 견본이다.
const SHAPES := {
	"world":
	{
		"version": 0,
		"rng_seed": 0,
		"rng_state": 0,
		"people": [],
		"bodies": [],
		"rooms": {},
		"life": {},
		"party": {},
		"relations": {},
		"clock": 0.0,
		"attacks": 0,
		"integrity": 0,
		"history": []
	},
	"life":
	{
		"id": 0,
		"known": false,
		"food": 0,
		"water": 0,
		"bandage": 0,
		"hunger": 0.0,
		"thirst": 0.0,
		"fatigue": 0.0,
		"warmth": 0.0,
		"bleeding": false,
		"dead": false,
		"member": false
	},
	"person": {"owner": 0, "alive": false, "shelter": 0, "joined": false},
	"body": {"level": 0, "pos": Vector3.ZERO, "id": 0, "food": 0, "water": 0, "bandage": 0},
	"room": {"open": false, "taken": false},
	"party": {"active": false, "leader": 0, "members": 0, "stock": 0},
	"relations": {"방위대": "", "구청": ""},
}
const Inventory := preload("res://src/neighborhood/inventory.gd")
const Factions := preload("res://src/neighborhood/factions.gd")
const Roster := preload("res://src/net/roster.gd")
var roster := Roster.new()
const Campaign := preload("res://src/neighborhood/campaign.gd")
var campaign := Campaign.new()
var contested := false

func act(owner:int, command:String, zone:int, stock:Dictionary) -> String:
	var result := campaign.command(owner,command,zone,stock)
	if campaign.ACTIONS.has(command) and zone>=0 and zone<campaign.zones.size():
		journal.log_event(self,owner,campaign.ZONES[zone].name+" · "+campaign.ACTIONS[command]+"  "+result,command in ["found","absorb","claim","protect","free"])
	if campaign.players[owner-1].org >= 0:
		contested = true
	return result

var gates := [false,false,false,false,false,false,false,false]
const Fleet := preload("res://src/world/fleet.gd")
var cars := Fleet.initial()
const Kin:=preload("res://src/neighborhood/kin.gd")
var kinship:=Kin.new()
var city_doors := {}
var restock := {}
var kit := Inventory.new()
var factions := Factions.new()
## 이미 찾은 장소마다 남은 장비만 보관한다. 빈 사전도 다시 채우지 않는다.
var caches := {}
## 방에서 나간 인물의 물품은 시작 지점의 공용 공구함으로 보낸다.
var depot := {}
const MAX_BUNDLES := 96
const Remains:=preload("res://src/neighborhood/remains.gd")
var remains:={}
var journal:=preload("res://src/net/room_history.gd").new()
var pots:={}
const Kitchen:=preload("res://src/neighborhood/kitchen.gd")
var bundles := {}
var harvest := [0.0, 0.0, 0.0]
var relay := false


func deposit(gear: Inventory, supplies: Dictionary) -> void:
	var items: Dictionary = gear.bag.duplicate()
	for gun: String in gear.loaded:
		var ammo: String = Inventory.GUNS[gun].ammo
		items[ammo] = items.get(ammo, 0) + gear.loaded[gun]
	for key in ["food","water","bandage","parts"]:
		items[key] = supplies.get(key, 0)
	for key in items:
		if items[key] > 0:
			depot[key] = depot.get(key, 0) + items[key]


func collect_depot(gear: Inventory, supplies: Dictionary) -> String:
	var count := 0
	for key in ["food","water","bandage","parts"]:
		count += int(depot.get(key,0))
		supplies[key] += depot.get(key,0)
		depot.erase(key)
	var text := gear.recover({"bag":depot}) if not depot.is_empty() else ""
	return "공동 물자 %d  " % count + text if count else text

var arrivals := preload("res://src/neighborhood/arrivals.gd").new()
var roll := RandomNumberGenerator.new()
var people: Array[Dictionary] = []
var bodies: Array[Dictionary] = []
var rooms := {}
## 세탁소·약국·청과점의 다음 입고 시각. 현관을 몇 번 드나들어도 같은 재고다.
var stocks := [0.0, 0.0, 0.0]
## 실내 상가 세 점포에서 부품을 다시 구할 수 있는 시각. stocks와 따로 센다.
var parts_due := [0.0, 0.0, 0.0]
var life := {}
var party := {"active": false, "leader": 0, "members": 0, "stock": 0}
var relations := {"방위대": "독립", "구청": "독립"}
var clock := 0.0
## 시간당 식수·식사·피로 소모 배율. 한기와 피해의 초당 수치는 그대로 둔다.
var metabolic_rate := 1.0
var attacks := 0
var integrity := 3
## 방어선이 마지막으로 뚫린 습격의 번호. 0이면 뚫린 적이 없다.
var last_breach := 0
var history: Array[String] = []


func start(world_seed: int) -> void:
	roll.seed = world_seed
	for level in range(1, 6):
		rooms[level] = {"open": false, "taken": false}
	rebirth()


func rebirth() -> void:
	var id := people.size() + 1
	people.append({"owner": id, "alive": roll.randf() < 0.7, "shelter": 3, "joined": false})
	life = {
		"id": id,
		"known": false,
		"food": 0,
		"water": 0,
		"bandage": 0,
		"parts": 0,
		"hunger": 0.0,
		"thirst": 0.0,
		"fatigue": 0.0,
		"warmth": 1.0,
		"bleeding": false,
		"dead": false,
		"member": false
	}


func die(level: int, at: Vector3) -> void:
	if life.dead:
		return
	life.dead = true
	factions.succession(self)
	campaign.death(1)
	var remains := {"kit": kit.snapshot(), "level": level, "pos": at, "id": life.id}
	# 부품은 직접 쓰는 물건이 아니라 SUPPLIES에 없지만, 유품에는 함께 남긴다.
	for item: String in SUPPLIES + ["parts"]:
		remains[item] = life[item]
		life[item] = 0
	bodies.append(remains)
	kit = Inventory.new()
	if life.member:
		party.members -= 1
	if party.leader == life.id:
		party.leader = -1 if party.members > 0 else 0
		party.active = party.members > 0
		note("주민들이 자치회를 이어받았다." if party.active else "자치회가 해산했다.")


func search(level: int) -> String:
	if rooms[level].taken:
		return "이미 비어 있다."
	rooms[level].taken = true
	kit.loot("flat", roll.seed + level)
	life.water += 1
	life.food += 1
	life.bandage += 1
	return "식수  ·  통조림  ·  붕대"


## 실내 상가 점포(0~2)에서 수리 부품 하나를 챙긴다. 같은 점포는 300초 뒤에 다시 구할 수 있다.
func salvage(index: int) -> String:
	if life.dead or index < 0 or index >= parts_due.size() or clock < parts_due[index]:
		return "쓸 만한 부품이 없다."
	parts_due[index] = clock + 300.0
	life.parts += 1
	kit.loot("store", hash([roll.seed, index, clock]))
	return "수리 부품  %d" % life.parts


static func has_loot(body: Dictionary) -> bool:
	return not body.get("kit", {}).get("bag", {}).is_empty() or body.food + body.bandage + body.water + body.get("parts", 0) > 0


func recover(body: Dictionary) -> String:
	var found := false
	for item: String in SUPPLIES + ["parts"]:
		found = found or body[item] > 0
		life[item] += body[item]
		body[item] = 0
	if not body.get("kit", {}).get("bag", {}).is_empty():
		return kit.recover(body.kit)
	return "남은 소지품을 챙겼다." if found else "남은 물건이 없다."


func family_note() -> String:
	life.known = true
	var kin := people.back() as Dictionary
	if not kin.alive:
		return "관리실 사망자 명단에 가족의 이름이 있다."
	if kin.joined:
		return "대피 명단에 가족이 있다. 지금은 주민 자치회 소속이다."
	return "가족이 남긴 메모   “%d층 대피소에서 기다릴게.”" % kin.shelter


func use(item: String) -> String:
	if life[item] == 0:
		return "%s 없음" % ITEMS[item]
	match item:
		"food":
			if life.hunger < 0.03:
				return "아직 배가 부르다."
			life.hunger = maxf(life.hunger - 0.65, 0.0)
		"water":
			if life.thirst < 0.03:
				return "아직 목이 마르지 않다."
			life.thirst = maxf(life.thirst - 0.7, 0.0)
		"bandage":
			if not life.bleeding:
				return "지혈할 상처가 없다."
			life.bleeding = false
	life[item] -= 1
	return "%s 사용" % ITEMS[item]


## 방문자는 owner가 0이다. 이전 인물의 가족도 같은 세계에 한 명만 존재한다.
func assault_resident(owner_id: int, killed: bool, witnessed: bool) -> void:
	if witnessed:
		if not distrusted():
			note("주민이 폭행을 목격했다. 당분간 자치회가 협조를 거부한다.")
		life.distrust_until = clock + 60.0
	if not killed:
		return
	if owner_id == 0:
		arrivals.pending = 0
		note("방문한 피난민 사망")
		return
	var kin := people[owner_id - 1]
	if not kin.alive:
		return
	kin.alive = false
	if kin.joined:
		kin.joined = false
		party.members = maxi(0, party.members - 1)
	if owner_id == life.id:
		life.known = true
		note("가족 사망")
	else:
		note("이전 가족 사망")


func distrusted() -> bool:
	return clock < life.get("distrust_until", 0.0)


func organize() -> String:
	if distrusted():
		return "폭행을 목격한 주민들이 회의를 거부한다."
	if life.member:
		if life.food <= 0:
			return "나눌 식량이 없다."
		if party.leader == -1:
			life.food -= 1
			party.stock += 1
			party.leader = life.id
			return "주민들이 새 대표로 뽑아 주었다."
		life.food -= 1
		party.stock += 1
		return "공동 식량  %d" % party.stock
	if not life.known or life.food == 0:
		return "301호의 메모와 나눌 식량이 필요하다."
	life.food -= 1
	party.stock += 1
	life.member = true
	if party.active:
		party.members += 1
		return "자치회 합류   식량을 더 내면 대표 선거에 출마한다."
	# 안전가옥을 확인한 인물과 대피소의 두 주민이 시작 인원이다.
	party.active = true
	party.members = 3
	party.leader = life.id
	return "주민 둘과 103동 자치회를 세웠다."


func negotiate(group: String, absorb: bool) -> String:
	if distrusted():
		return "주민들이 대표 권한을 보류했다."
	if not party.active or party.leader != life.id:
		return "자치회 대표만 협상할 수 있다."
	if relations[group] != "독립":
		return "이미 맺은 협정이 있다."
	relations[group] = "흡수" if absorb else "복속"
	if absorb:
		party.members += 2
		party.stock += 2
		return group + " 해산   주민과 물자를 받아들였다."
	return group + " 복속   기존 임무를 유지한다."


## 부품 하나로 방어선을 한 단계 고친다. 101호 식탁 앞인지는 호출자가 확인한다.
func fortify() -> String:
	if raid_level() > 0:
		return "침입 중에는 고칠 수 없다."
	if integrity >= 3:
		return "방어선은 온전하다."
	if life.dead or life.parts < 1:
		return "수리 부품이 없다."
	life.parts -= 1
	integrity += 1
	return "방어선 보수  %d/3" % integrity


## 흡수한 조직을 복속으로 되살린다.
## 둘 다 흡수하면 새 자치회를 세워도 습격을 막지 못하므로 되돌릴 길을 둔다.
func rebuild(group: String) -> String:
	if life.dead or not party.active or party.leader != life.id:
		return "자치회 대표만 재건할 수 있다."
	if relations.get(group, "") != "흡수":
		return "흡수한 조직만 재건할 수 있다."
	if raid_level() > 0:
		return "침입 중에는 재건할 수 없다."
	if life.parts < 2 or party.stock < 1:
		return "부품 둘과 공동 식량 하나가 필요하다."
	life.parts -= 2
	party.stock -= 1
	relations[group] = "복속"
	return group + " 재건   임무를 다시 맡는다."


func note(message: String) -> void:
	history.append(message)
	if history.size() > 10:
		history.pop_front()


## 방장이 사망 화면에 있어도 가족과 전황은 전진한다.
func absent(seconds:float)->void:
	if not life.dead:return
	var before:=clock
	clock+=seconds
	while clock>=(attacks+1)*PERIOD:
		_evacuate(before)
		attacks+=1
		factions.wave(self)
		_assault(false)
		arrivals.after_attack(self)
	_evacuate(before)

## 생존 상태는 공유하고 각 지역의 습격과 시계는 해당 세계가 관리한다.
func needs(seconds: float, outside: bool, running: bool, exposure: float) -> float:
	var rate := metabolic_rate * (1.6 if running else 1.0)
	var work := seconds * rate
	var safe_seconds := minf((1.0 - life.hunger) * 520.0, (1.0 - life.thirst) * 360.0) / rate
	safe_seconds = minf(safe_seconds, (1.0 - life.fatigue) * 570.0 / rate)
	if outside:
		safe_seconds = minf(safe_seconds, life.warmth * 180.0 / maxf(0.1, exposure))
	life.hunger = minf(1.0, life.hunger + work / 520.0)
	life.thirst = minf(1.0, life.thirst + work / 360.0)
	life.fatigue = minf(1.0, life.fatigue + work / 570.0)
	life.warmth = move_toward(life.warmth, 0.0 if outside else 1.0, seconds / 180.0 * (exposure if outside else 1.0))
	return maxf(0.0, seconds - safe_seconds) * 0.7


func advance(seconds: float, outside: bool, running: bool, exposure := 1.0) -> float:
	if life.dead:
		return 0.0
	var before := clock
	clock += seconds
	var loss := needs(seconds,outside,running,exposure)
	var bleeding_since: float = clock - seconds if life.bleeding else INF
	while clock >= (attacks + 1) * PERIOD:
		_evacuate(before)
		attacks += 1
		factions.wave(self)
		loss += _assault(outside)
		arrivals.after_attack(self)
		if life.bleeding:
			bleeding_since = minf(bleeding_since, attacks * PERIOD)
	_evacuate(before)
	loss += maxf(0.0, clock - bleeding_since) * BLEED_LOSS
	return loss


## 침입 부대가 지금 수색하는 층. 1~5는 각 층, 6은 옥상, 0은 침입 없음이다.
## 뚫린 습격의 시각과 세계 시계로만 계산하므로 시간을 건너뛰거나 저장본을 불러와도 이어진다.
func raid_level() -> int:
	var elapsed := clock - last_breach * PERIOD
	if last_breach == 0 or elapsed >= FLOOR_SECONDS * 6:
		return 0
	return int(elapsed / FLOOR_SECONDS) + 1


## 지금 수색하는 층에 부대가 더 머무를 시간(초). 침입이 없으면 0이다.
func raid_remaining() -> float:
	var level := raid_level()
	if level == 0:
		return 0.0
	return last_breach * PERIOD + level * FLOOR_SECONDS - clock


## 가족을 아래층으로 보낸다. shelter는 바로 목적지가 되고, 실제 층은 family_floor()로 확인한다.
## 지금 있는 층보다 위로는 보내지 않는다. 이동 중에 다시 지시하면 가던 길에서 목적지만 바뀐다.
func order_evacuation(kin: Dictionary, destination: int) -> void:
	var goal := clampi(destination, 1, family_floor(kin))
	if kin.alive and goal != kin.shelter:
		_descend(kin, goal, clock)


## 가족이 지금 실제로 있는 층. 도착 시각과 세계 시계로만 계산하므로 화면 밖에서도 이동이 이어진다.
func family_floor(kin: Dictionary) -> int:
	var remaining: float = kin.get("arrival", 0.0) - clock
	# 시계의 반올림 오차 때문에 한 층 위로 올림되지 않도록 아주 조금 뺀다.
	return kin.shelter + maxi(0, ceili(remaining / STAIR_SECONDS - 0.00001))


## 내려가는 중에는 출발 후 지난 층 수, 도착 직후에는 대기석까지 남은 구간을 음수로 반환한다.
func family_progress(kin: Dictionary) -> float:
	if not kin.has("arrival"):
		return 0.0
	var remaining: float = (kin.arrival - clock) / STAIR_SECONDS
	if remaining <= 0.00001:
		return clampf(-1.0 - remaining, -1.0, 0.0)
	var start: int = kin.get("origin", 3)
	return maxf(0.0, float(start - kin.shelter) - remaining + 0.00001)


func family_moving(kin: Dictionary) -> bool:
	return kin.alive and family_floor(kin) > kin.shelter


## arrival은 shelter에 닿는 세계 시각이다. 이동 중이면 start 대신 원래 도착 시각에서 이어 계산한다.
func _descend(kin: Dictionary, goal: int, start: float) -> void:
	if kin.get("arrival", 0.0) <= start:
		kin.origin = kin.shelter
	kin.arrival = maxf(kin.get("arrival", 0.0), start) + (kin.shelter - goal) * STAIR_SECONDS
	kin.shelter = goal


## 경보 중에 서 있는 생존자를 대피시킨다. 이동 중인 가족은 도착한 뒤에 다시 판단한다.
## 경보 시작과 before 중 늦은 때에 출발시켜, 시간을 건너뛰어도 잘게 진행한 결과와 같다.
func _evacuate(before: float) -> void:
	var attack := (attacks + 1) * PERIOD
	var warning := attack - WARNING_SECONDS
	if clock < warning:
		return
	var refuge := 1 if integrity > 1 else 2
	for kin in people:
		if kin.alive and kin.shelter > refuge and kin.get("arrival", 0.0) <= minf(clock, attack):
			_descend(kin, refuge, maxf(before, warning))


func _assault(outside: bool) -> float:
	var strength := int(relations["방위대"] != "흡수") + int(relations["구청"] != "흡수")
	var defence := campaign.wave()
	kinship.advance(attacks,campaign.zones,campaign.players)
	if contested:
		strength += defence
	if relay:
		strength += 1
		relay = false
		note("산길 송신탑의 조기 경보  ·  방어력 +1")
	if party.active and party.stock > 0:
		party.stock -= 1
		strength += 1
	for kin in people:
		if kin.alive and not kin.joined and party.active and strength >= 2:
			kin.joined = true
			party.members += 1
	var needed := 2 if attacks % 2 == 1 else 3
	var aid := strength == needed - 1 and _family_aid()
	if aid:
		strength += 1
	var breached := strength < needed
	if breached:
		last_breach = attacks
		integrity = maxi(0, integrity - 1)
		var lost := ""
		if integrity == 0:
			# 붕괴 때 한 명이 희생될 수 있다. 전 세대의 가족도 대상에 포함한다.
			for kin in people:
				if kin.alive and roll.randf() < 0.35:
					kin.alive = false
					lost = "  ·  가족 사망" if kin.owner == life.id and life.known else "  ·  주민 사망"
					break
			party.active = false
			party.members = 0
			party.leader = 0
			party.stock = 0
			life.member = false
			for kin in people:
				kin.joined = false
		note("방어선 붕괴  ·  외부군 진입" + lost if integrity == 0 else "외부군 침투  ·  방어선 피해")
	else:
		integrity = mini(3, integrity + 1)
		var report := "이전 가족이 남긴 식량으로 방어 성공" if aid else "외부군 격퇴"
		# 행정이 남아 있어야 격퇴 직후 구호품이 한 세대에 들어온다.
		if relations["구청"] != "흡수":
			for level in range(1, 6):
				if rooms[level].taken:
					rooms[level].taken = false
					report += "  ·  %d01호 구호품 도착" % level
					break
		note(report)
	# 여기서는 옥상 포격만 계산한다. 실내 피해는 침입 부대의 실제 사격으로 호출자가 처리한다.
	if outside:
		life.bleeding = true
		return 18.0
	return 0.0


## 방어가 한 몫 모자라면 합류한 이전 가족이 고인의 유품에서 식량 하나를 내놓는다.
## 새 인물이 먼저 회수하면 줄 것이 없으므로, 챙길지 남겨 둘지가 선택이 된다.
func _family_aid() -> bool:
	for body in bodies:
		if body.food > 0 and people[body.id - 1].alive and people[body.id - 1].joined:
			body.food -= 1
			return true
	return false


## 진행 중인 상태와 배열·사전을 공유하지 않는 사본. store_var()로 그대로 저장한다.
func snapshot() -> Dictionary:
	var state := {
		"version": SAVE_VERSION,
		"roster": roster.records, "kinship":kinship.records,
		"arrivals": arrivals.snapshot(),
		"kit": kit.snapshot(),
		"factions": factions.snapshot(),
		"campaign": campaign.snapshot(), "contested": contested,
		"cars":cars, "city_doors":city_doors, "gates": gates, "restock": restock,
		"caches": caches,
		"depot": depot,
		"bundles": bundles, "journal":journal.rows.duplicate(),"remains":remains,"pots":pots,
		"harvest": harvest,
		"relay": relay,
		"rng_seed": roll.seed,
		"rng_state": roll.state,
		"people": people,
		"bodies": bodies,
		"rooms": rooms,
		"stocks": stocks,
		"parts_due": parts_due,
		"life": life,
		"party": party,
		"relations": relations,
		"clock": clock,
		"attacks": attacks,
		"integrity": integrity,
		"last_breach": last_breach,
		"history": history
	}
	return state.duplicate(true)


## 이어서 진행할 수 없는 저장본이면 아무것도 바꾸지 않고 false를 돌려준다.
## 성공하면 life·rooms·bodies 등의 사전이 새것으로 바뀌니 호출자는 잡아 둔 참조를 다시 읽어야 한다.
func restore(data: Dictionary) -> bool:
	if not _usable(data):
		return false
	var visitors := preload("res://src/neighborhood/arrivals.gd").new()
	if not visitors.restore(data.get("arrivals", {}), data.attacks):
		return false
	if visitors.settled > data.party.members or (not data.party.active and visitors.settled > 0):
		return false
	var survivors := Roster.new()
	if not survivors.restore(data.get("roster",{})):
		return false
	var regions := Campaign.new()
	if not data.get("campaign",{}) is Dictionary or not regions.restore(data.get("campaign",{})) or not data.get("contested",false) is bool:
		return false
	var doors: Variant = data.get("gates",[false,false,false,false,false,false,false,false])
	if not doors is Array or doors.size()!=8:
		return false
	for opened in doors:
		if not opened is bool: return false
	var vehicles: Variant = data.get("cars",Fleet.initial())
	if not Fleet.valid(vehicles): return false
	var new_doors:Variant = data.get("city_doors",{})
	if not new_doors is Dictionary or new_doors.size()>Region.COUNT: return false
	for key in new_doors:
		if not key is int or Region.lookup(key).is_empty() or not new_doors[key] is bool or not new_doors[key]:
			return false
	if not Medicine.valid(data.life): return false
	var timers: Variant = data.get("restock",{})
	if not timers is Dictionary or timers.size()>512: return false
	for key in timers:
		if not key is String or not timers[key] is float or not is_finite(timers[key]) or timers[key] < 0.0: return false
	var equipment := Inventory.new()
	var groups := Factions.new()
	if not equipment.restore(data.get("kit", {})) or not groups.restore(data.get("factions", {})):
		return false
	var piles: Variant = data.get("caches", {})
	if not piles is Dictionary or piles.size() > Region.COUNT*4+1024:
		return false
	for key in piles:
		if not key is String or not equipment._usable(piles[key]):
			return false
		var supplies:Variant = piles[key].get("supplies",{})
		if not supplies is Dictionary: return false
		if key.begins_with("city_"):
			if not piles[key].has("bag") or supplies.size()+piles[key].bag.size()>Region.MAX_TYPES: return false
			for count in piles[key].bag.values():
				if count>Region.MAX_STACK: return false
		for item in supplies:
			if not Region.DISPLAY.has(item) or not supplies[item] is int or supplies[item]<1 or supplies[item]>Region.MAX_STACK:
				return false
	for body in data.bodies:
		if not equipment._usable(body.get("kit", {})):
			return false
	if not Remains.valid(data.get("remains",{})):return false
	var dropped: Variant = data.get("bundles", {})
	if not dropped is Dictionary or dropped.size() > MAX_BUNDLES:
		return false
	for at in dropped:
		if not at is Vector3 or not at.is_finite() or (at.length() > 330 and not Region.valid(at)):
			return false
		if not dropped[at] is Dictionary or dropped[at].is_empty() or not equipment._usable({"bag":dropped[at]}):
			return false
	var stores: Variant = data.get("depot", {})
	var plots: Variant = data.get("harvest", [0.0, 0.0, 0.0])
	if not stores is Dictionary or not plots is Array or plots.size() != 3 or not data.get("relay",false) is bool:
		return false
	for key in stores:
		if not key is String or not (key in Inventory.GRAMS or key in ["food","water","bandage","parts"]):
			return false
		if not stores[key] is int or stores[key] < 1 or stores[key] > 9999:
			return false
	for deadline in plots:
		if not deadline is float or not is_finite(deadline) or deadline < 0.0:
			return false
	if not Kitchen.valid(data.get("pots",{})):return false
	var families:=Kin.new()
	if not families.restore(data.get("kinship",{})):return false
	if not journal.restore(data.get("journal",[])):return false
	kinship=families
	pots=data.get("pots",{}).duplicate(true)
	roster = survivors
	campaign = regions
	contested = data.get("contested",false)
	gates = doors.duplicate()
	cars = vehicles.duplicate(true)
	for car in cars: car.p=Region.Geography.dry(car.p,2.3)
	city_doors = new_doors.duplicate()
	restock = timers.duplicate()
	bundles = dropped.duplicate(true)
	remains=data.get("remains",{}).duplicate(true)
	depot = stores.duplicate()
	harvest = plots.duplicate()
	relay = data.get("relay",false)
	kit = equipment
	factions = groups
	caches = piles.duplicate(true)
	arrivals = visitors
	var state := data.duplicate(true)
	for holder: Dictionary in [state.life] + state.bodies:
		holder.get_or_add("parts", 0)
	# seed를 넣으면 state가 초기화되므로 순서를 바꾸지 않는다.
	roll.seed = state.rng_seed
	roll.state = state.rng_state
	# 불러온 배열에는 원소 형이 없을 수 있어 대입 대신 assign을 쓴다.
	people.assign(state.people)
	bodies.assign(state.bodies)
	history.assign(state.history)
	rooms = state.rooms
	stocks = state.get("stocks", [0.0, 0.0, 0.0])
	parts_due = state.get("parts_due", [0.0, 0.0, 0.0])
	life = state.life
	party = state.party
	relations = state.relations
	clock = state.clock
	attacks = state.attacks
	integrity = state.integrity
	last_breach = state.get("last_breach", 0)
	return true


## 형을 확인한 뒤에만 값을 비교한다. 형이 다른 값끼리 비교하면 런타임 오류가 난다.
func _usable(data: Dictionary) -> bool:
	if not _fits(data, SHAPES.world) or data.version != SAVE_VERSION:
		return false
	# 이 키가 없는 이전 저장본도 받아야 하므로 SHAPES에 넣지 않고, 없으면 0으로 본다.
	var until: Variant = data.life.get("distrust_until", 0.0)
	if not until is float or not (until >= 0 and until <= data.clock + 60.0):
		return false
	var breach: Variant = data.get("last_breach", 0)
	if not breach is int or breach < 0 or breach > data.attacks:
		return false
	for key: String in ["stocks", "parts_due"]:
		var stock: Variant = data.get(key, [0.0, 0.0, 0.0])
		if not stock is Array or stock.size() != 3:
			return false
		for due in stock:
			if not due is float or not is_finite(due) or due < 0.0 or due > data.clock + 300.01:
				return false
	for part: String in ["life", "party", "relations"]:
		if not _fits(data[part], SHAPES[part]):
			return false
	for group: String in SHAPES.relations:
		if data.relations[group] not in PACTS:
			return false
	for level in range(1, 6):
		if not _fits(data.rooms.get(level), SHAPES.room):
			return false
	var count: int = data.people.size()
	for index in count:
		var kin: Variant = data.people[index]
		if not _fits(kin, SHAPES.person) or kin.owner != index + 1 or not data.rooms.has(kin.shelter):
			return false
		# arrival이 없는 이전 저장본은 서 있는 것으로 본다. 5층보다 위에서 내려오는 값은 거부한다.
		var arrival: Variant = kin.get("arrival", 0.0)
		var origin: Variant = kin.get("origin", 5)
		if not origin is int or origin < kin.shelter or origin > 5:
			return false
		var limit: float = data.clock + (origin - kin.shelter) * STAIR_SECONDS + 0.0001
		if not arrival is float or not (arrival >= 0.0 and arrival <= limit):
			return false
	if data.bodies.size() != count - (0 if data.life.dead else 1):
		return false
	for index in data.bodies.size():
		var body: Variant = data.bodies[index]
		if not _fits(body, SHAPES.body) or body.id != index + 1:
			return false
		if body.level < 0 or body.level > ARCADE:
			return false
		var bounds := Vector2(19, 17) if body.level == 0 else Vector2(6.8, 4.4)
		if body.level == 0 and Region.valid(body.pos):
			bounds = Region.DISTRICTS.end
		elif body.level == 0 and body.pos.z >= 16.4:
			bounds = Vector2(281 if body.pos.x>41 else 41, 158)
		if body.level == ARCADE:
			bounds = Vector2(13.5, 3.7)
		var stair: bool = body.level >= 1 and body.level <= 6 and body.pos.x < -1.0 and body.pos.z < 0.0
		var height := 3.25 if stair else 0.5
		if body.level==0 and body.pos.x>41 and body.pos.z>=17: height=18.0
		if (
			not body.pos.is_finite()
			or absf(body.pos.x) > bounds.x
			or absf(body.pos.z) > bounds.y
			or absf(body.pos.y) > height
		):
			return false
	# 부품이 없던 이전 저장본의 인물과 유품은 0개로 본다.
	for holder: Dictionary in [data.life] + data.bodies:
		var parts: Variant = holder.get("parts", 0)
		if not parts is int or parts < 0:
			return false
	for meter in ["hunger", "thirst", "fatigue", "warmth"]:
		if data.life[meter] < 0.0 or data.life[meter] > 1.0:
			return false
	for line: Variant in data.history:
		if not line is String:
			return false
	# 시계가 다음 습격 시각을 지나 있으면 advance()가 밀린 습격을 한꺼번에 치르므로 거부한다.
	return (
		count > 0
		and data.life.id == count
		and data.attacks >= 0
		and data.clock >= data.attacks * PERIOD
		and data.clock < (data.attacks + 1) * PERIOD
		and data.integrity >= 0
		and data.integrity <= 3
		and data.party.leader >= -1
		and data.party.leader <= count
		and data.party.members >= 0
		and data.party.stock >= 0
	)


## 견본의 키가 모두 있고 형이 같은지 본다. 여분의 키는 문제 삼지 않는다.
func _fits(value: Variant, shape: Dictionary) -> bool:
	if not value is Dictionary:
		return false
	for key: String in shape:
		var field: Variant = value.get(key)
		# life는 형 없는 사전이라 호출자가 게이지에 정수를 넣을 수 있다.
		if typeof(field) != typeof(shape[key]) and not (field is int and shape[key] is float):
			return false
		if (field is float and not is_finite(field)) or (field is Vector3 and not field.is_finite()):
			return false
		if key in SUPPLIES and field < 0:
			return false
	return true
