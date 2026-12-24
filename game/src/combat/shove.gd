extends RefCounted
## 다가오는 공격자를 잠깐 떼어 놓는다. 실제 접촉 틱에 사거리, 각도, 장애물과 시야를 재검사한다.
const Cue := preload("res://src/audio/cue.gd")
const Character := preload("res://src/character/character.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Patrol := preload("res://src/patrol/patrol.gd")
const Sight := preload("res://src/patrol/sight.gd")
const REACH := 1.32
const WINDUP := 0.16
const INTERVAL := 3.2
const FACING := 0.57
var cooldown := 0.0
var _pending := 0.0


func busy() -> bool:
	return _pending > 0.0


func cancel() -> void:
	_pending = 0.0


func _ready_to_fight(who: Character, team: Patrol) -> bool:
	return (
		who != null
		and who.health.is_alive()
		and not who.health.safe
		and not who.crouched
		and team != null
		and not team.checkpoint.is_active()
		and not team.checkpoint.is_cleared(who)
	)


func request(who: Character, team: Patrol) -> bool:
	if cooldown > 0.0 or not _ready_to_fight(who, team):
		return false
	for guard in team.guards:
		if guard.state == Guard.State.ALERT and guard.is_seen() and guard.position.distance_to(who.position) < 2.2:
			_pending = WINDUP
			cooldown = INTERVAL
			who.get_node("Model").push_off()
			return true
	return false


func tick(delta: float, who: Character, team: Patrol) -> bool:
	cooldown = maxf(0.0, cooldown - delta)
	if _pending <= 0:
		return false
	if not _ready_to_fight(who, team):
		cancel()
		return false
	_pending -= delta
	if _pending > 0.0:
		return false
	var recipient: Guard
	var nearest := REACH
	var chest := Vector3.UP * 1.14
	var space := who.get_world_3d().direct_space_state
	for soldier in team.guards:
		if soldier.state != Guard.State.ALERT or not soldier.is_seen() or soldier.target != who:
			continue
		var offset := (soldier.global_position - who.global_position) * Vector3(1, 0, 1)
		var gap := offset.length()
		if gap < 0.001 or gap > nearest or (-who.global_basis.z).dot(offset / gap) < FACING:
			continue
		if not Sight.is_clear(space, who.global_position + chest, soldier.global_position + chest):
			continue
		# 앞에 동료나 주민이 있는 경우 몸을 관통해 밀지 않는다.
		var blocked := false
		for other: Node3D in soldier.comrades + soldier.bystanders:
			if other == soldier:
				continue
			var axis := (other.global_position - who.global_position).dot(offset) / (gap * gap)
			if (
				axis > 0
				and axis < 1
				and (who.global_position + axis * offset).distance_to(other.global_position) < 0.4
			):
				blocked = true
				break
		if not blocked:
			recipient = soldier
			nearest = gap
	if recipient == null:
		return false
	recipient.shoved((recipient.global_position - who.global_position).normalized())
	who.disturbance.emit(who.global_position, Character.RUN_RADIUS)
	Cue.play(who,&"character_hit/armor",recipient.global_position,-4.0)
	return true
