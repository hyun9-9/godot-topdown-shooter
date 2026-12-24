extends RefCounted
## 분대는 마지막으로 목격한 계단으로만 간다. 층을 떠난 인물의 현재 위치는 입력받지 않는다.
const District := preload("res://src/neighborhood/district.gd")
const Guard := preload("res://src/patrol/guard.gd")
const CLIMB := 2.4
const COVER_DELAY := 4.5
const STAIR_GAP := 2.1

var order := {}


func redirect(world: District, from: int, to: int, witness: Guard, other: Guard) -> void:
	var distance := witness.position.distance_to(witness.last_seen)
	var eta := world.clock + CLIMB + distance / Guard.CHASE_SPEED
	order = {
		"wave": world.attacks,
		"from": from,
		"to": to,
		"at": eta,
		"ammo": witness.marksman.gun.ammo,
		"support": other.marksman.gun.ammo if other != null else Guard.Firearm.MAGAZINE,
	}


func level(world: District) -> int:
	var scheduled := world.raid_level()
	if scheduled == 0 or order.get("wave") != world.attacks:
		order.clear()
		return scheduled
	if order.is_empty():
		return scheduled
	var seconds: float = world.clock - order.at
	if seconds < 0.0:
		return 0
	# 확인한 층부터 수색을 재개하고, 옥상까지 다녀오면 철수한다.
	var actual: int = order.to + int(seconds / District.FLOOR_SECONDS)
	return actual if actual <= 6 else 0


func elapsed(world: District) -> float:
	if order.is_empty():
		return District.FLOOR_SECONDS - world.raid_remaining()
	return fposmod(world.clock - order.at, District.FLOOR_SECONDS)


func on_trail(floor_id: int) -> bool:
	return order.get("to") == floor_id


func from_above(floor_id: int) -> bool:
	return on_trail(floor_id) and order.from > floor_id


static func valid(data: Dictionary, world: District) -> bool:
	if data.is_empty():
		return true
	if not data.has_all(["wave", "from", "to", "at", "ammo", "support"]):
		return false
	for field in ["wave", "from", "to", "ammo", "support"]:
		if not data[field] is int:
			return false
	if data.wave != world.attacks or world.raid_level() == 0:
		return false
	for field in ["from", "to"]:
		if data[field] < 1 or data[field] > 6:
			return false
	for field in ["ammo", "support"]:
		if data[field] < 0 or data[field] > Guard.Firearm.MAGAZINE:
			return false
	return (
		absi(data.from - data.to) == 1
		and data.at is float
		and is_finite(data.at)
		and data.at >= world.attacks * District.PERIOD + CLIMB
		and data.at <= world.clock + 8.0
	)
