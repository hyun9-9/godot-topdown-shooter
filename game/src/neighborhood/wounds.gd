extends RefCounted
## Per-part injuries: life.wounds = {part: FRESH-shaped dict}, always replaced by an edited deep copy.

const PARTS: Dictionary = {"head": "머리", "chest": "가슴", "arm": "팔", "belly": "배", "leg": "다리", "foot": "발"}
const LIMBS: Array = ["arm", "leg", "foot"] # the only parts a splint fits
const CARE: Dictionary = {"bandage": "붕대", "disinfectant": "소독", "splint": "부목"}
const FRESH: Dictionary = {"severity": 0.0, "relief": 0.0, "bandage": false, "disinfectant": false, "splint": false}
const FULL_DAMAGE: float = 70.0 # total damage that means severity 1.0
const HEAL_RATE: float = 0.0003 # severity per second, untreated and active
const CARE_SPEED: float = 1.6 # healing multiplier for each of bandage, disinfectant and splint
const REST_SPEED: float = 2.0
const MEDKIT_HEAL: float = 0.3
const RELIEF_TIME: float = 240.0 # seconds for a painkiller's relief (1 -> 0) to wear off

static func hit(life: Dictionary, part: String, damage: float) -> void:
	if not PARTS.has(part) or not is_finite(damage) or damage <= 0.0: return
	var wounds: Dictionary = _wounds(life).duplicate(true)
	var level: float = minf(_level(wounds, part) + damage / FULL_DAMAGE, 1.0)
	wounds[part] = FRESH.merged({"severity": level}, true) # a new hit undoes this part's treatment
	life["wounds"] = wounds

static func tick(life: Dictionary, delta: float, resting: bool) -> void:
	var wounds: Dictionary = _wounds(life).duplicate(true)
	if wounds.is_empty() or not is_finite(delta) or delta <= 0.0: return
	for part: String in wounds.keys():
		var wound: Dictionary = wounds[part]
		var speed: float = REST_SPEED if resting else 1.0
		for item: String in CARE:
			if wound[item]: speed *= CARE_SPEED
		wound["relief"] = maxf(wound["relief"] - delta / RELIEF_TIME, 0.0)
		wound["severity"] = maxf(_level(wounds, part) - HEAL_RATE * speed * delta, 0.0)
		if _level(wounds, part) <= 0.0: wounds.erase(part)
	life["wounds"] = wounds

static func treat(life: Dictionary, item: String) -> void:
	var wounds: Dictionary = _wounds(life).duplicate(true)
	var target: String = "" # a single dressing goes to the worst wound still lacking it
	for part: String in wounds:
		var wound: Dictionary = wounds[part]
		if item == "painkiller":
			wound["relief"] = 1.0
		elif item == "medkit":
			wound.merge({"bandage": true, "disinfectant": true}, true)
			wound["severity"] = maxf(_level(wounds, part) - MEDKIT_HEAL, 0.0)
		elif CARE.has(item) and not wound[item] and (item != "splint" or LIMBS.has(part)):
			if _level(wounds, part) > _level(wounds, target): target = part
	if target != "": wounds[target][item] = true
	if not wounds.is_empty(): life["wounds"] = wounds

## Effective severity: a painkiller masks up to 60% (fading) and a splint takes 30% off a limb.
static func severity(life: Dictionary, part: String) -> float:
	var wound: Dictionary = _wounds(life).get(part, FRESH)
	var support: float = 0.7 if wound["splint"] else 1.0
	return clampf(wound["severity"] * support * (1.0 - 0.6 * wound["relief"]), 0.0, 1.0)

static func report(life: Dictionary) -> String:
	var wounds: Dictionary = _wounds(life)
	var lines: PackedStringArray = PackedStringArray()
	for part: String in PARTS:
		var level: float = _level(wounds, part)
		if level <= 0.0: continue
		var text: String = "%s %s" % [PARTS[part], "골절" if level>.65 and part in LIMBS else "중상" if level >= 0.55 else ("부상" if level >= 0.25 else "경상")]
		for item: String in CARE:
			if wounds[part][item]: text += "·" + str(CARE[item])
		lines.append(text)
	return ", ".join(lines)

static func valid(life: Dictionary) -> bool:
	var wounds: Variant = life.get("wounds", {})
	if typeof(wounds) != TYPE_DICTIONARY: return false
	for part: Variant in wounds:
		if typeof(part) != TYPE_STRING or not PARTS.has(part): return false
		if typeof(wounds[part]) != TYPE_DICTIONARY: return false
		var wound: Dictionary = wounds[part]
		if wound.size() != FRESH.size() or (wound.get("splint") and not LIMBS.has(part)): return false
		for field: String in FRESH:
			var value: Variant = wound.get(field)
			if typeof(value) != typeof(FRESH[field]): return false
			if value is float and not (value >= 0.0 and value <= 1.0): return false
	return true

static func _wounds(life: Dictionary) -> Dictionary:
	var stored: Variant = life.get("wounds")
	return stored if stored is Dictionary else {}

static func _level(wounds: Dictionary, part: String) -> float:
	var wound: Dictionary = wounds.get(part, FRESH)
	return wound["severity"]
