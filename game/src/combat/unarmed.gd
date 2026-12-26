extends RefCounted
## 맨손 공격 한 사람분. 한 번 누르면 한 번 휘두르고, 닿는 순간에 다시 판정해 맞은 사람만 알려 준다.
##
## 피해와 반응은 부르는 쪽이 맡는다. 물리 공간을 조회하므로 물리 틱에서 부른다.

const Character := preload("res://src/character/character.gd")
const Sight := preload("res://src/patrol/sight.gd")

## 휘두르기 시작해 닿기까지의 시간과 다음 공격까지의 간격 (초)
const WINDUP := 0.15
const INTERVAL := 0.52
## 선 사람에게 닿는 수평 거리 (m)
const REACH := 1.0
## 쓰러진 사람은 일부러 바짝 다가가야 닿는다 (m)
const LOW_REACH := 0.72
const MIN_DOT := 0.81
const MAX_RISE := 0.6
## 이보다 가까우면 방향을 따지지 않는다. 쓰러진 사람 바로 위에 섰을 때다 (m)
const OVERLAP := 0.1
## 주먹이 나가는 높이의 키에 대한 비율과 맞는 높이 (m)
const FIST_HEIGHT := 0.72
const HIGH_TARGET := 1.2
const LOW_TARGET := 0.25

## 다시 휘두를 수 있을 때까지 남은 시간 (초)
var cooldown := 0.0
var style := "fist"

var _windup := 0.0
## 쓰러진 사람을 노린 공격인지. 누른 순간에 정하고 닿을 때까지 바꾸지 않는다
var _low := false


## 휘둘러서 닿기 전까지만 true다
func busy() -> bool:
	return _windup > 0.0


## 닿기 전의 공격을 거둔다. 거듭 취소해 빨리 때리지 못하게 간격은 남긴다
func cancel() -> void:
	_windup = 0.0
	_low = false


func request(who: Character, people: Array[Node3D], kind := "fist") -> bool:
	if busy() or cooldown > 0.0 or not _can_punch(who):
		return false
	# 선 사람이 닿으면 언제나 먼저다. 아무도 없으면 선 높이로 헛친다
	style = kind
	var target := _nearest(who, people, false)
	var low := false
	if target == null:
		target = _nearest(who, people, true)
		low = target != null
	if kind == "stomp" and not low:
		return false
	if not who.spend_punch(1.5 if kind in ["stomp", "pipe"] else 1.0):
		return false
	_low = low
	_windup = WINDUP
	cooldown = INTERVAL
	var yaw := 0.0
	var duck := 0.0
	if target != null:
		var offset := who.to_local(_point(who, target))
		if Vector2(offset.x, offset.z).length() > OVERLAP:
			yaw = atan2(-offset.x, -offset.z)
		if target.has_method("duck_amount"):
			duck = target.duck_amount()
	var model := who.get_node("Model")
	if kind == "stomp":
		_windup = 0.28
		cooldown = 0.79
		model.stomp(yaw)
	elif not low and kind in ["pipe", "knife"]:
		_windup = 0.23
		cooldown = 0.69
		model.swing_melee()
	else:
		model.punch(low, yaw, duck)
	return true


## 주먹이 닿는 틱에 맞은 한 사람을 돌려준다. 그 밖에는 null이다
func tick(delta: float, who: Character, people: Array[Node3D]) -> Node3D:
	cooldown = maxf(cooldown - delta, 0.0)
	if not busy():
		return null
	if not _can_punch(who):
		cancel()
		return null
	_windup = maxf(_windup - delta, 0.0)
	if busy():
		return null
	var victim := _nearest(who, people, _low)
	if _low and victim != null:
		# 더 가까이 선 사람 너머로는 쓰러진 사람을 때리지 못한다
		var upright := _nearest(who, people, false)
		if upright != null and _distance(who, upright) <= _distance(who, victim):
			return null
	return victim


func _can_punch(who: Character) -> bool:
	return (is_instance_valid(who) and who.is_inside_tree() and who.health.is_alive() and not who.health.safe
			and who.state != Character.State.DOWN and not who.sprinting and not who.crouched)


## 앞쪽에서 막히지 않고 닿는 가장 가까운 산 사람. low면 쓰러진 사람만, 아니면 선 사람만 본다
func _nearest(who: Character, people: Array[Node3D], low: bool) -> Node3D:
	var forward := (-who.global_basis.z * Vector3(1, 0, 1)).normalized()
	var fist := who.global_position + Vector3.UP * who.height * FIST_HEIGHT
	var space := who.get_world_3d().direct_space_state
	var best: Node3D = null
	var best_distance := LOW_REACH if low else (1.47 if style == "pipe" else REACH)
	for i in people.size():
		# 이미 해제된 노드일 수 있어 확인하기 전에는 Node3D로 받지 않는다
		var entry: Variant = people[i]
		if not is_instance_valid(entry) or entry == who:
			continue
		var person: Node3D = entry
		if person.is_queued_for_deletion() or not person.is_inside_tree():
			continue
		if person is Character:
			if person == who or low or person.driving or person.carried_by or not person.health.is_alive() or person.health.safe:
				continue
		else:
			var trauma: Variant = person.get(&"trauma")
			if trauma == null or trauma.dead() or trauma.down() != low:
				continue
		var center := _point(who, person)
		var offset := center - who.global_position
		var distance := _distance(who, person)
		if distance > best_distance or absf(offset.y) > MAX_RISE:
			continue
		if distance > OVERLAP and forward.dot(offset * Vector3(1, 0, 1) / distance) < MIN_DOT:
			continue
		var height := LOW_TARGET if low else HIGH_TARGET
		if not low and person.has_method("duck_amount"):
			height -= person.duck_amount() * 0.45
		var point := center + Vector3.UP * height
		if Sight.is_clear(space, fist, point):
			best = person
			best_distance = distance
	return best


## 누워 있으면 발끝만 겨누지 않아도 된다. 내려칠 손과 가장 가까운 몸통 구간을 고른다.
func _point(who: Node3D, person: Node3D) -> Vector3:
	var base := person.global_position
	if person is Character or not person.trauma.down():
		return base
	var way: Vector3 = person.global_basis * person.trauma.fall_direction
	var hand := who.global_position - who.global_basis.z * 0.48
	var nearest := Geometry3D.get_closest_point_to_segment(hand, base, base + way * 1.35)
	if ((nearest - who.global_position) * Vector3(1, 0, 1)).length() <= LOW_REACH:
		return nearest
	return Geometry3D.get_closest_point_to_segment(who.global_position, base, base + way * 1.35)


func _distance(who: Node3D, person: Node3D) -> float:
	return ((_point(who, person) - who.global_position) * Vector3(1, 0, 1)).length()
