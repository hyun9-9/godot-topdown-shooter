extends RefCounted
## Autonomous family history. Records outlive the player life that created them.

const Trauma := preload("res://src/combat/trauma.gd")
const MAX_FOOD: int = 20
const LIMITS: Dictionary = {"owner": Vector2i(1, 100), "zone": Vector2i(0, 16),
	"food": Vector2i(0, MAX_FOOD), "health": Vector2i(0, 100), "trust": Vector2i(0, 100)}
var records: Dictionary = {}

func current(owner: int) -> int:
	for id: int in records:
		var rec: Dictionary = records[id]
		if rec["active"] and rec["owner"] == owner: return id
	return 0

func arrive(owner: int, zone: int, seed_value: int) -> void:
	if owner < 1 or owner > 100 or zone < 0 or zone > 16 or current(owner) != 0: return
	var id: int = 1
	for key: int in records: id = maxi(id, key + 1)
	var alive: bool = _roll([seed_value, owner, id, 1], 100) < 70
	records[id] = {"owner": owner, "alive": alive, "zone": zone, "active": true,
		"food": 3 + _roll([seed_value, owner, id, 2], 4) if alive else 0,
		"health": 60 + _roll([seed_value, owner, id, 3], 31) if alive else 0,
		"trust": 40 + _roll([seed_value, owner, id, 4], 21),
		"note": "살아 있다는 소식이 닿았다." if alive else "재난 초기에 숨졌다."}

func orphan(owner: int) -> void:
	var rec: Dictionary = records.get(current(owner), {})
	if not rec.is_empty(): rec["active"] = false

func advance(wave: int, zones: Array, players:Array=[]) -> void:
	for id: int in records:
		var rec: Dictionary = records[id]
		if not rec["alive"]: continue
		var zone: int = rec["zone"]
		var food: int = rec["food"]
		var health: int = rec["health"]
		var trust: int = rec["trust"]
		var place: Dictionary = zones[zone] if zone < zones.size() else {}
		var unrest: int = place.get("unrest", 0)
		var org:int=players[rec.owner-1].org if rec.owner<=players.size() else -1
		var guarded:bool=rec.active and org>=0 and place.get("owner",-1)==org
		var risk: int = unrest * 12 - (12 if guarded else 0) - (6 if trust >= 60 else 0)
		if _roll([id, wave, 1], 100) < 65 - unrest * 10: food += 2
		var fed: bool = food > 0
		var looted: bool = _roll([id, wave, 2], 100) < risk
		var target: int = _roll([id, wave, 3], clampi(zones.size(), 1, 17))
		var haven: Dictionary = zones[target] if target < zones.size() else place
		var fled: bool = unrest > 1 and _roll([id, wave, 4], 100) < risk * 2 and haven.get("unrest", 0) < unrest
		var sick: bool = _roll([id, wave, 5], 100) < (8 if fed else 20)
		health += (3 if fed else -14) - (6 if looted else 0) - (3 if fled else 0) - (15 if sick else 0)
		if rec["active"]: trust -= (1 if fed else 3)
		var note: String = "별일 없이 버텼다." if fed else "식량이 떨어져 굶었다."
		if looted: note = "약탈을 당했다."
		if fled: note = "소요를 피해 다른 구역으로 떠났다."
		if sick: note = "병을 앓았다."
		if health <= 0:
			note += " 끝내 숨졌다."
			rec.erase("fall")
		rec.merge({"zone": target if fled else zone, "food": clampi(food - (3 if looted else 1), 0, MAX_FOOD),
			"health": clampi(health, 0, 100), "trust": maxi(trust, 0), "alive": health > 0, "note": note}, true)

func support(owner: int, life: Dictionary) -> String:
	var rec: Dictionary = records.get(current(owner), {})
	if rec.is_empty(): return "연락이 닿는 가족이 없다."
	if not rec["alive"]: return "가족은 이미 세상을 떠났다."
	var food: int = rec["food"]
	var health: int = rec["health"]
	var trust: int = rec["trust"]
	if food >= MAX_FOOD: return "가족에게 식량이 충분하다."
	if life.get("food", 0) < 1: return "나눠 줄 식량이 없다."
	life["food"] -= 1
	rec.merge({"food": food + 1, "health": mini(health + 5, 100), "trust": mini(trust + 8, 100),
		"note": "나눠 준 식량으로 기운을 차렸다."}, true)
	return "가족에게 식량 1을 나눠 주었다."

func point(id:int)->Vector3:
	var region:int=records[id].zone
	var home:Vector2
	if region>=7:
		home=preload("res://src/world/region.gd").center(region-7)+Vector2(10,5.7)
	else:
		home=[Vector2(-2,12),Vector2(2,42),Vector2(-3,87),Vector2(3,132),Vector2(68,42),Vector2(120,42),Vector2(208,42)][region]
	return Vector3(home.x+(id%4)*.85,0,home.y+((id/4)%3)*.68)

## 103동 주민 번호와 외부 가족 번호는 서로 다른 기록이다.
func record_hit(id:int, trauma, own:bool)->void:
	var rec:Dictionary=records.get(id,{})
	if rec.is_empty() or not rec.alive:return
	rec.health=clampi(ceili(trauma.hp),0,100)
	rec.alive=rec.health>0
	if own:rec.trust=maxi(0,rec.trust-25)
	if trauma.remaining>0 and rec.alive:
		rec.fall={"left":trauma.remaining,"direction":trauma.fall_direction}
	else:
		rec.erase("fall")
	rec.note="공격을 받아 부상을 입었다." if rec.alive else "공격으로 숨졌다."

func tick(delta:float)->void:
	for rec:Dictionary in records.values():
		if not rec.has("fall"):continue
		rec.fall.left-=delta
		if rec.fall.left<=0 or not rec.alive:
			rec.erase("fall")
			if rec.alive:rec.note="의식을 되찾았다."

func positions(at:Vector3)->Dictionary:
	var visible:={}
	for id:int in records:
		if not records[id].alive:continue
		var p:=point(id)
		if p.distance_squared_to(at)<30*30:
			var rec:Dictionary=records[id]
			var fall:Dictionary=rec.get("fall",{})
			# 관계, 식량과 신뢰는 가족 본인에게만 알린다.
			visible[id]=[p,rec.health,fall.get("left",0.0),fall.get("direction",Vector3.BACK)]
	return visible

func contact(owner:int,actor,life:Dictionary)->String:
	var id:=current(owner)
	if not id or not records[id].alive:return report(owner)
	if records[id].has("fall"):return "가족이 의식을 잃었다."
	if actor.position.distance_to(point(id))>2.15:return "가족에게 가까이 다가가자."
	return support(owner,life)

func report(owner: int) -> String:
	var rec: Dictionary = records.get(current(owner), {})
	if rec.is_empty(): return "가족 소식 없음"
	if not rec["alive"]: return "가족 사망 · %s" % [rec["note"]]
	var p:=point(current(owner))
	return "가족   X %d  Z %d · 식량 %d · 건강 %d · 신뢰 %d · %s" % [roundi(p.x),roundi(p.z),rec.food,rec.health,rec.trust,rec.note]

func restore(data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY: return false
	var source: Dictionary = data
	var clean: Dictionary = {}
	var claimed: Dictionary = {}
	for key: Variant in source:
		if typeof(key) != TYPE_INT or key < 1 or key>1000000000 or typeof(source[key]) != TYPE_DICTIONARY: return false
		var rec: Dictionary = source[key]
		if rec.size() != 8+int(rec.has("fall")) or typeof(rec.get("note")) != TYPE_STRING: return false
		if rec.has("fall"):
			var fall:Variant=rec.fall
			if not fall is Dictionary or fall.size()!=2 or not fall.get("left") is float or not fall.get("direction") is Vector3:return false
			if not is_finite(fall.left) or fall.left<=0 or fall.left>Trauma.DOWN_TIME:return false
			if not fall.direction.is_normalized() or not is_zero_approx(fall.direction.y):return false
		if typeof(rec.get("alive")) != TYPE_BOOL or typeof(rec.get("active")) != TYPE_BOOL: return false
		for field: String in LIMITS:
			if typeof(rec.get(field)) != TYPE_INT: return false
			var value: int = rec[field]
			var bounds: Vector2i = LIMITS[field]
			if value < bounds.x or value > bounds.y: return false
		if rec["alive"] != (rec["health"] > 0) or (rec.has("fall") and not rec.alive): return false
		if rec["active"] and claimed.has(rec["owner"]): return false
		if rec["active"]: claimed[rec["owner"]] = true
		clean[key] = rec.duplicate(true)
	records = clean
	return true

static func _roll(parts: Array[int], size: int) -> int:
	var h: int = 5381
	for part: int in parts:
		h = ((h ^ (part & 0xffffffff)) * 0x5bd1e995) & 0xffffffff
		h ^= h >> 15
	h = (h * 0x2545f491) & 0xffffffff
	return (h ^ (h >> 13)) % size
