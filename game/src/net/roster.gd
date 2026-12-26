extends RefCounted
## LAN 인물의 장비와 위치는 방장 저장에만 남긴다. 방 주소별 로컬 표식은 신뢰하는 LAN에서만 사용한다.
const Inventory := preload("res://src/neighborhood/inventory.gd")
const Region := preload("res://src/world/region.gd")
const Medicine := preload("res://src/neighborhood/medicine.gd")
const LIMIT := 96
var records := {}

static func device(address: String, port: int) -> String:
	var path := "user://lan_" + (address.strip_edges()+"_"+str(port)).sha256_text().left(18) + ".id"
	var ticket := FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""
	if ticket.length() == 48 and ticket.is_valid_hex_number(false):
		return ticket
	var out := FileAccess.open(path,FileAccess.WRITE)
	if out == null:
		return ""
	ticket = Crypto.new().generate_random_bytes(24).hex_encode()
	out.store_string(ticket)
	out.close()
	return ticket


func write_entry(key: String, entry: Dictionary, actor) -> void:
	if key.is_empty():
		return
	var hp: float = actor.health.current
	records[key] = {
		"origin":entry.origin, "owner":entry.owner,
		"kit":entry.kit.snapshot(), "life":entry.life.duplicate(),
		"at":actor.position, "yaw":actor.rotation.y, "hp":hp,
		"stamina":actor.stamina, "pain":actor.pain, "limp":actor.limp, "limp_side":actor.limp_side,
		"exhausted":actor.exhausted, "recovery_wait":actor.recovery_wait(), "hurt":entry.hurt
	}


func apply(key: String, entry: Dictionary, actor, hand) -> void:
	if not records.has(key):
		return
	var saved: Dictionary = records[key]
	entry.life = saved.life.duplicate()
	entry.hurt = saved.hurt
	entry.kit.restore(saved.kit)
	entry.kit.apply_to(actor.get_node("Model").wardrobe)
	actor.armor = entry.kit.protection()
	hand.equip(entry.kit.weapon)
	actor.bleeding = entry.life.bleeding
	actor.health.current = saved.hp
	actor.limp = saved.limp
	actor.limp_side = saved.limp_side
	actor.load_stamina(saved)


func restore(value: Variant) -> bool:
	if not value is Dictionary or value.size() > LIMIT:
		return false
	var used := {}
	var validator := Inventory.new()
	for key in value:
		if not key is String or key.length()!=64 or not key.is_valid_hex_number(false):
			return false
		var p: Variant = value[key]
		if not p is Dictionary or not p.has_all(["origin","owner","kit","life","at","yaw","hp","exhausted"]):
			return false
		if not p.origin is int or p.origin < 0 or p.origin > 2 or not p.owner is int or p.owner < 2 or p.owner > LIMIT+1 or used.has(p.owner):
			return false
		used[p.owner]=true
		if not p.at is Vector3 or not p.at.is_finite() or absf(p.at.y)>18:
			return false
		if not Region.valid(p.at) and (p.at.x < -42 or p.at.x>282 or p.at.z < -24 or p.at.z > 159):
			return false
		if not p.yaw is float or not is_finite(p.yaw) or not p.hp is float or not (p.hp>0 and p.hp<=100) or not p.exhausted is bool:
			return false
		if not validator._usable(p.kit) or not p.life is Dictionary or not p.life.get("bleeding") is bool:
			return false
		if not Medicine.valid(p.life): return false
		for name in ["food","water","bandage","parts"]:
			if not p.life.get(name) is int or p.life[name] < 0 or p.life[name]>100000:
				return false
		for name in ["hunger","thirst","fatigue","warmth","stamina","pain","limp","limp_side","hurt","recovery_wait"]:
			var amount: Variant = p.life.get(name) if name in ["hunger","thirst","fatigue","warmth"] else p.get(name)
			if not amount is float or not is_finite(amount) or amount < (-1.0 if name=="limp_side" else 0.0) or amount > (4.0 if name=="recovery_wait" else 1.0):
				return false
	records = value.duplicate(true)
	return true
