extends RefCounted
## 플레이어가 세운 조직과 이웃 세력의 전쟁·휴전·통합·분열. 자치회(world.party)는 건드리지 않는다.
## 조직을 세우기 전에는 world를 바꾸지 않는다. 난수도 쓰지 않아 기존 세계의 전개가 그대로 유지된다.

const SAVE_VERSION := 1
const LIMIT := 1000000
## 휴전이 이어지는 외부 습격 횟수와, 조직이 갈라지는 불만 수치.
const TRUCE_WAVES := 3
const MAX_UNREST := 4
const TRADERS := 2
const DEFECTORS := 3
const GONE := ["통합", "해산"]
const STATES := ["중립", "전쟁", "휴전", "통합", "해산"]
const ITEMS := {"food": "통조림", "water": "식수", "bandage": "붕대", "parts": "부품"}
const JOIN := {"food": 1}
const RECRUIT := {"food": 1, "water": 1}
const RAID := {"bandage": 1}
const MERGE := {"food": 1, "water": 1}
const REBUILD := {"parts": 2}
const ORIGINS := [
	{"kind": "민간", "name": "103동 살림회", "cost": {"food": 2}, "perk": "모집 때 한 명 더"},
	{"kind": "군사", "name": "옥상 경비대", "cost": {"food": 1, "bandage": 1}, "perk": "전력 +2"},
	{"kind": "정치", "name": "새벽 위원회", "cost": {"food": 1, "water": 1}, "perk": "쉬운 휴전·통합"},
]
const RIVALS := [
	{"name": "방위대", "members": 8, "guard": 2, "loss": "방어 인력이 사라져 외부 습격이 거세진다."},
	{"name": "구청", "members": 6, "guard": 0, "loss": "구호 행정이 멈추고 방어도 약해진다."},
	{"name": "상인회", "members": 5, "guard": 0, "loss": "유통이 끊겨 공동 식량이 더 빨리 준다."},
	{"name": "이탈파", "members": 0, "guard": 1, "loss": "갈라섰던 사람들이 흩어졌다."},
]
var origin := 0
var target := 0
## 조직을 세운 뒤 겪은 외부 습격 횟수. 휴전과 출격 간격은 이 값으로만 센다.
var waves := 0
## 비어 있으면 조직이 없다. leader는 인물 번호, NPC 대표면 -1. member는 소속된 플레이어의 번호다.
var group := {}
var rivals: Array[Dictionary] = []


func _init() -> void:
	_reset()


func command(world: RefCounted, action: String) -> String:
	_sync(world)
	var dead: bool = world.life.dead
	if dead:
		return "지금은 나설 수 없다."
	if action == "cycle":
		target = (target + 1) % rivals.size()
		if target == DEFECTORS and rivals[target].state in GONE:
			target = 0
		return _describe(target)
	if action == "next_origin":
		if not group.is_empty():
			return "이미 세운 조직의 성격은 바꿀 수 없다."
		origin = (origin + 1) % ORIGINS.size()
		return "%s   %s" % [ORIGINS[origin].name, ORIGINS[origin].perk]
	var searched: int = world.raid_level()
	if searched > 0:
		return "침입 중에는 사람들이 모이지 않는다."
	if action in ["found", "recruit"]:
		var shunned: bool = world.distrusted()
		if shunned:
			return "폭행을 본 사람들이 등을 돌렸다."
		return _found(world) if action == "found" else _recruit(world)
	if group.is_empty():
		return "먼저 조직을 세워야 한다."
	if not is_leader(world):
		return "조직 대표만 결정할 수 있다."
	if action == "rebuild":
		return _rebuild(world)
	if rivals[target].state in GONE:
		return "이미 사라진 조직이다."
	match action:
		"raid":
			return _raid(world)
		"truce":
			return _truce(world)
		"merge":
			return _merge(world)
	return "알 수 없는 지시다."


func is_leader(world: RefCounted) -> bool:
	var id: int = world.life.id
	return not group.is_empty() and group.leader == id


## 외부 습격마다 _assault() 직전에 한 번 부른다. 여기서 사라진 조직은 바로 그 습격의 방어에서 빠진다.
func wave(world: RefCounted) -> void:
	_sync(world)
	if group.is_empty():
		return
	waves += 1
	var events := PackedStringArray()
	var stock: int = group.stock
	var upkeep := 1 + int(rivals[TRADERS].state in GONE)
	group.stock = maxi(0, stock - upkeep)
	_stir(-1 if stock >= upkeep else 1)
	if stock < upkeep:
		events.append("공동 식량 부족")
	for index in rivals.size():
		var rival := rivals[index]
		var label: String = RIVALS[index].name
		var ours := _power()
		var theirs := _rival_power(index)
		var until: int = rival.until
		if rival.resist > 0:
			rival.resist -= 1
			_stir(1)
			events.append("%s 출신 저항" % label)
		if rival.state == "휴전" and waves >= until:
			rival.state = "전쟁" if theirs > ours else "중립"
			rival.until = 0
			events.append("%s 휴전 종료" % label)
		elif rival.state == "전쟁":
			# 후임 NPC 대표는 불리한 전쟁을 공동 식량으로 멈춘다.
			if group.leader == -1 and theirs >= ours and group.stock > 0:
				group.stock -= 1
				_pause(rival)
				events.append("후임 대표가 %s 측과 휴전" % label)
			else:
				events.append(_clash(world, index, 1 + int(theirs > ours), 1 + int(ours > theirs)))
	if group.unrest >= MAX_UNREST and group.members > 1:
		events.append(_fracture())
	if not events.is_empty():
		world.note("  ·  ".join(events))


## 플레이어가 죽은 뒤 rebirth() 전에 부른다. 두 번 불러도 한 번만 처리한다.
func succession(world: RefCounted) -> void:
	if group.is_empty() or group.member == 0:
		return
	var led: bool = group.leader == group.member
	group.member = 0
	group.merit = 0
	group.members -= 1
	if group.members <= 0:
		world.note("%s 해산   이어받을 사람이 없다." % _title())
		group = {}
		for rival in rivals:
			rival.resist = 0
			rival.until = 0
			if rival.state not in GONE:
				rival.state = "중립"
	elif led:
		group.leader = -1
		group.generation += 1
		_stir(1)
		world.note("%s   %d대 대표가 뒤를 이었다." % [_title(), group.generation])


func report(world: RefCounted) -> String:
	_sync(world)
	if group.is_empty():
		var plan: Dictionary = ORIGINS[origin]
		var intro := "%s 조직 · %s   %s" % [plan.kind, plan.name, plan.perk]
		return "%s\n창설   %s\n%s" % [intro, _bill(plan.cost), _describe(target)]
	var lines := PackedStringArray()
	var status := [_title(), group.members, group.stock, group.unrest, MAX_UNREST]
	lines.append("%s   %d명 · 공동 식량 %d · 불만 %d/%d" % status)
	var id: int = world.life.id
	if group.member != id:
		lines.append("%d대 대표가 이끈다   합류 %s" % [group.generation, _bill(JOIN)])
	elif not is_leader(world):
		lines.append("출마 %s · 공헌 %d/2   모집 %s" % [_bill(JOIN), group.merit, _bill(RECRUIT)])
	else:
		lines.append("%d대 대표는 당신   모집 %s" % [group.generation, _bill(RECRUIT)])
	lines.append(_describe(target))
	if rivals[target].state not in GONE:
		var prices := [_bill(RAID), _bill(_truce_cost()), _bill(MERGE)]
		lines.append("교전 %s   휴전 %s   통합 %s" % prices)
	elif target != DEFECTORS:
		lines.append("재건 %s · 공동 식량 1 · 대원 2" % _bill(REBUILD))
	return "\n".join(lines)


func snapshot() -> Dictionary:
	var state := {
		"version": SAVE_VERSION,
		"origin": origin,
		"target": target,
		"waves": waves,
		"group": group,
		"rivals": rivals
	}
	return state.duplicate(true)


## 빈 사전은 이 기능이 없던 저장본이라 처음 상태로 받는다. 잘못된 값이면 아무것도 바꾸지 않는다.
func restore(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	var source: Dictionary = data
	if source.is_empty():
		_reset()
		return true
	if not _usable(source):
		return false
	var state := source.duplicate(true)
	origin = state.origin
	target = state.target
	waves = state.waves
	group = state.group
	rivals.assign(state.rivals)
	return true


func _reset() -> void:
	origin = 0
	target = 0
	waves = 0
	group = {}
	rivals.clear()
	for plan: Dictionary in RIVALS:
		var state := "중립" if plan.members > 0 else "해산"
		rivals.append({"members": plan.members, "state": state, "until": 0, "resist": 0})


## 조직이 있으면 대표 선거 출마로 쓴다. 다시 태어난 인물도 합류하고 공헌하면 대표가 될 수 있다.
func _found(world: RefCounted) -> String:
	var id: int = world.life.id
	if group.is_empty():
		var plan: Dictionary = ORIGINS[origin]
		if not _pay(world, plan.cost):
			return "창설에 필요한 물자   %s" % _bill(plan.cost)
		group = {
			"origin": origin,
			"leader": id,
			"member": id,
			"merit": 1,
			"members": 3,
			"stock": 1,
			"unrest": 0,
			"generation": 1,
			"raided": -1
		}
		world.note("%s 창설" % _title())
		return "%s 창설   주민 둘이 따라나섰다." % _title()
	if group.leader == id:
		return "이미 대표를 맡고 있다."
	if group.member != id:
		return "합류한 사람만 출마할 수 있다."
	if group.merit < 2:
		return "아직 지지가 모자란다. 사람을 한 번 더 모아야 한다."
	if not _pay(world, JOIN):
		return "출마에 필요한 물자   %s" % _bill(JOIN)
	group.leader = id
	group.generation += 1
	_stir(-1)
	return "%s   %d대 대표로 뽑혔다." % [_title(), group.generation]


func _recruit(world: RefCounted) -> String:
	if group.is_empty():
		return "먼저 조직을 세워야 한다."
	var id: int = world.life.id
	var joining: bool = group.member != id
	var cost := JOIN if joining else RECRUIT
	if not _pay(world, cost):
		return "%s에 필요한 물자   %s" % ["합류" if joining else "모집", _bill(cost)]
	group.member = id
	group.merit += 1
	group.stock += 1
	group.members += 1 if joining or group.origin != 0 else 2
	if joining:
		return "%s 합류   가져온 식량을 나눴다." % _title()
	return "새 대원이 들어왔다.   %d명" % group.members


func _raid(world: RefCounted) -> String:
	var rival := rivals[target]
	if rival.state == "휴전":
		return "휴전 중이다. 외부 습격 %d번 뒤에 끝난다." % (rival.until - waves)
	if group.raided == waves:
		return "대원들이 지쳤다. 다음 외부 습격 뒤에 나설 수 있다."
	if group.members < 2:
		return "함께 나설 대원이 없다."
	if not _pay(world, RAID):
		return "교전에 필요한 물자   %s" % _bill(RAID)
	group.raided = waves
	rival.state = "전쟁"
	var ours := _power()
	var theirs := _rival_power(target)
	if ours >= theirs:
		group.stock += 1
	var our_loss := maxi(1, floori(theirs / 4.0))
	return _clash(world, target, our_loss, maxi(1, floori(ours / 3.0)))


func _truce(world: RefCounted) -> String:
	var rival := rivals[target]
	if rival.state == "휴전":
		return "이미 휴전 중이다."
	if not _pay(world, _truce_cost()):
		return "휴전에 필요한 물자   %s" % _bill(_truce_cost())
	_pause(rival)
	return "%s 휴전   외부 습격 %d번 동안 싸우지 않는다." % [RIVALS[target].name, TRUCE_WAVES]


## 휴전 중이면 합의 통합, 아니면 강제 병합이다. 강제로 삼키면 불만과 저항이 오래간다.
func _merge(world: RefCounted) -> String:
	var rival := rivals[target]
	var ours: int = group.members
	var theirs: int = rival.members
	var needed := theirs + 1 if group.origin == 2 else theirs * 2
	if ours < needed:
		return "상대가 아직 강하다.   대원 %d/%d" % [ours, needed]
	if not _pay(world, MERGE):
		return "통합에 필요한 물자   %s" % _bill(MERGE)
	var agreed: bool = rival.state == "휴전"
	_remove(world, target, "통합")
	rival.resist = 1 if agreed else 3
	group.members += theirs
	_stir(0 if agreed else 2)
	var method := "합의 통합" if agreed else "강제 병합"
	return "%s %s   %s" % [RIVALS[target].name, method, RIVALS[target].loss]


func _rebuild(world: RefCounted) -> String:
	var rival := rivals[target]
	if target == DEFECTORS or rival.state not in GONE:
		return "재건할 조직이 아니다."
	if group.members < 4 or group.stock < 1:
		return "대원 넷과 공동 식량 하나가 있어야 한다."
	if not _pay(world, REBUILD):
		return "재건에 필요한 물자   %s" % _bill(REBUILD)
	group.members -= 2
	group.stock -= 1
	_revive(rival)
	_pause(rival)
	_stir(-1)
	var relations: Dictionary = world.relations
	if relations.has(RIVALS[target].name):
		relations[RIVALS[target].name] = "복속"
	return "%s 재건   대원 둘을 보내 임무를 되살렸다." % RIVALS[target].name


## 양쪽이 함께 잃는다. 우리 조직은 전투만으로 사라지지 않고 마지막 한 명이 남는다.
func _clash(world: RefCounted, index: int, our_loss: int, their_loss: int) -> String:
	var rival := rivals[index]
	var ours: int = group.members
	var theirs: int = rival.members
	var fallen := mini(our_loss, ours - 1)
	var beaten := mini(their_loss, theirs)
	group.members = ours - fallen
	rival.members = theirs - beaten
	var label: String = RIVALS[index].name
	if rival.members > 0:
		return "%s 교전   우리 -%d · 상대 -%d" % [label, fallen, beaten]
	_remove(world, index, "해산")
	group.stock += 2
	return "%s 궤멸   우리 -%d   %s" % [label, fallen, RIVALS[index].loss]


## 불만이 한계에 이르면 셋 중 하나가 이탈파로 갈라져 곧바로 적이 된다.
func _fracture() -> String:
	var members: int = group.members
	group.unrest = 1
	if members < 4:
		group.members = members - 1
		return "불만을 품은 한 명이 떠났다"
	var leaving := floori(members / 3.0)
	group.members = members - leaving
	var rival := rivals[DEFECTORS]
	rival.members += leaving
	rival.state = "전쟁"
	rival.until = 0
	rival.resist = 0
	return "분열   %d명이 이탈파로 돌아섰다" % leaving


## 자치회 협상으로 바뀐 방위대·구청의 상태를 따라가고, 놓친 대표 승계를 처리한다.
func _sync(world: RefCounted) -> void:
	var relations: Dictionary = world.relations
	for index in rivals.size():
		if not relations.has(RIVALS[index].name):
			continue
		var lost: bool = relations[RIVALS[index].name] == "흡수"
		var gone: bool = rivals[index].state in GONE
		if lost and not gone:
			_remove(world, index, "해산")
		elif gone and not lost:
			_revive(rivals[index])
	var id: int = world.life.id
	if not group.is_empty() and group.member not in [0, id]:
		succession(world)


## 방위대와 구청은 "흡수"로 남겨 _assault()의 방어 전력에서 빠지게 한다.
func _remove(world: RefCounted, index: int, state: String) -> void:
	rivals[index].merge({"members": 0, "state": state, "until": 0, "resist": 0}, true)
	var relations: Dictionary = world.relations
	if relations.has(RIVALS[index].name):
		relations[RIVALS[index].name] = "흡수"


func _revive(rival: Dictionary) -> void:
	rival.merge({"members": 3, "state": "중립", "until": 0, "resist": 0}, true)


func _pause(rival: Dictionary) -> void:
	rival.state = "휴전"
	rival.until = waves + TRUCE_WAVES


func _stir(amount: int) -> void:
	group.unrest = clampi(group.unrest + amount, 0, MAX_UNREST)


func _power() -> int:
	return group.members + (2 if group.origin == 1 else 0)


func _rival_power(index: int) -> int:
	return rivals[index].members + RIVALS[index].guard


func _truce_cost() -> Dictionary:
	return {"water": 1} if group.origin == 2 else {"food": 1, "water": 1}


func _title() -> String:
	return ORIGINS[group.origin].name


func _describe(index: int) -> String:
	var rival := rivals[index]
	if rival.state in GONE:
		return "상대 %s   %s" % [RIVALS[index].name, rival.state]
	return "상대 %s   %s · %d명" % [RIVALS[index].name, rival.state, rival.members]


func _bill(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for item: String in cost:
		parts.append("%s %d" % [ITEMS[item], cost[item]])
	return " · ".join(parts)


## 하나라도 모자라면 아무것도 쓰지 않는다.
func _pay(world: RefCounted, cost: Dictionary) -> bool:
	var life: Dictionary = world.life
	for item: String in cost:
		var held: int = life.get(item, 0)
		if held < cost[item]:
			return false
	for item: String in cost:
		life[item] -= cost[item]
	return true


func _usable(data: Dictionary) -> bool:
	if not _within(data, "version", SAVE_VERSION, SAVE_VERSION):
		return false
	if not _within(data, "origin", 0, ORIGINS.size() - 1) or not _within(data, "waves", 0, LIMIT):
		return false
	if not _within(data, "target", 0, RIVALS.size() - 1):
		return false
	var crew: Variant = data.get("group")
	var rows: Variant = data.get("rivals")
	if not crew is Dictionary or not rows is Array or rows.size() != RIVALS.size():
		return false
	var now: int = data.waves
	if not crew.is_empty() and not _crew_usable(crew, now):
		return false
	for row: Variant in rows:
		if not row is Dictionary or not _row_usable(row, now, crew.is_empty()):
			return false
	return true


func _crew_usable(crew: Dictionary, now: int) -> bool:
	var lows := {"member": 0, "merit": 0, "members": 1, "stock": 0, "generation": 1}
	for key: String in lows:
		if not _within(crew, key, lows[key], LIMIT):
			return false
	if not _within(crew, "origin", 0, ORIGINS.size() - 1) or not _within(crew, "raided", -1, now):
		return false
	if not _within(crew, "unrest", 0, MAX_UNREST) or not _within(crew, "leader", -1, LIMIT):
		return false
	# 대표는 NPC이거나 지금 소속된 플레이어다. 소속이 없으면 공헌도 없다.
	var led: bool = crew.leader == -1 or (crew.leader > 0 and crew.leader == crew.member)
	return led and (crew.member > 0) == (crew.merit > 0)


func _row_usable(row: Dictionary, now: int, idle: bool) -> bool:
	var state: Variant = row.get("state")
	if not state is String or state not in STATES or not _within(row, "members", 0, LIMIT):
		return false
	if not _within(row, "until", 0, now + TRUCE_WAVES) or not _within(row, "resist", 0, 3):
		return false
	if (state in GONE) != (row.members == 0) or (state == "휴전") != (row.until > now):
		return false
	if (state != "휴전" and row.until != 0) or (state != "통합" and row.resist != 0):
		return false
	return not idle or (state not in ["전쟁", "휴전"] and row.resist == 0)


func _within(source: Dictionary, key: String, low: int, high: int) -> bool:
	var value: Variant = source.get(key)
	return value is int and value >= low and value <= high
