extends RefCounted
## 입력은 한 번만 소비한다. 대상과 목격자는 물리 틱의 세계 좌표로 판정한다.
const Unarmed := preload("res://src/combat/unarmed.gd")
const Character := preload("res://src/character/character.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Sight := preload("res://src/patrol/sight.gd")
const Relative := preload("res://src/neighborhood/relative.gd")
const Cue := preload("res://src/audio/cue.gd")

var punch := Unarmed.new()
var queued := false
var style := "fist"
var flash_wait := 0.0
var freeze_enabled := true
var sparks_enabled := true
signal swung(kind: String)
signal contact(kind: String, point: Vector3, armored: bool)
signal landed(kind: String, point: Vector3)

func stomp(house, lot) -> bool:
	if queued or punch.busy() or lot.shove.busy() or house.sweep.shove.busy():
		return false
	var people := melee_targets(house, lot, house.resident)
	if punch._nearest(house.resident, people, true) == null:
		return false
	if punch.request(house.resident, people, "stomp"):
		swung.emit("stomp")
		house.district.life.fatigue = minf(1.0, house.district.life.fatigue + 0.014)
	return true


func cancel() -> void:
	queued = false
	punch.cancel()


func _nearby(house, lot) -> Array[Node3D]:
	var actors: Array[Node3D] = []
	actors.append_array(lot.patrol.guards)
	actors.append_array(lot.crew.workers)
	if is_instance_valid(house.main.field.watch):
		actors.append_array(house.main.field.watch.guards)
	if house.sweep.patrol != null:
		actors.append_array(house.sweep.patrol.guards)
	actors.append_array(house._residents.values())
	actors.append_array(house.main.field.contacts.values())
	if is_instance_valid(house._visitor):
		actors.append(house._visitor)
	return actors


func melee_targets(house, lot, who: Character) -> Array[Node3D]:
	var actors := _nearby(house, lot)
	var room = house.main.room
	if room.hosting() and room.pvp:
		for peer in room.avatars.values():
			if peer != who:
				actors.append(peer)
	return actors


func tick(delta: float, house, lot, blocked: bool, player: Character = null) -> void:
	flash_wait = maxf(0, flash_wait - delta)
	var who: Character = house.resident if player == null else player
	if blocked or not who.health.is_alive() or (player == null and (lot.shove.busy() or house.sweep.shove.busy())):
		cancel()
	var actors: Array[Node3D] = []
	if queued or punch.busy():
		actors = melee_targets(house, lot, who)
	if queued:
		queued = false
		if punch.request(who, actors, style):
			swung.emit(style)
			Cue.play(who,&"melee/swing",who.global_position, -2.0 if style in ["pipe","knife"] else -6.0)
			var life: Dictionary = house.district.life
			life.fatigue = minf(1.0, life.fatigue + 0.008)
	var victim := punch.tick(delta, who, actors)
	if victim == null:
		return
	resolve(who, victim, house, actors, punch.style)


func resolve(who: Character, victim: Node3D, house, actors: Array[Node3D], kind: String, power := 0.0) -> void:
	if victim is Character:
		if not house.main.room.hosting() or not house.main.room.pvp or victim == who:
			return
		var point: Vector3 = victim.global_position + Vector3.UP * victim.height * 0.6
		var impact: float = {"pipe": 36.0, "knife": 44.0}.get(kind, 12.0)
		victim.take_hit(impact, (victim.global_position - who.global_position).normalized(), point)
		who.disturbance.emit(who.global_position, Character.RUN_RADIUS)
		feedback(who,house,kind,point,false)
		contact.emit(kind,point,false)
		landed.emit(kind,point)
		return
	if victim is Relative and victim.person_id > 0 and not house.main.room.family_damage:
		return
	if victim.trauma.dead():
		return
	var point := victim.global_position
	var low: bool = victim.trauma.down()
	var civilian_saw := false
	for other in actors:
		if other is Character or other == victim or other.trauma.down() or not _witness(other, who, point, low):
			continue
		other.assaulted(who, false)
		civilian_saw = civilian_saw or other is Relative
	if not low:
		victim.trauma.fall_direction = _room_to_fall(victim, who)
	var ranged := kind in ["shot", "blast"]
	if not ranged:
		power = {"pipe": 59.0, "knife": 48.0, "stomp": 24.0}.get(kind, 0.0)
	victim.assaulted(who, true, power, ranged or kind == "knife")
	if not ranged:
		who.disturbance.emit(who.global_position, Character.RUN_RADIUS)
		point = punch._point(who, victim) if low else point
		point.y += 0.22 if low else 1.16
		feedback(who,house,kind,point,victim is Guard)
		contact.emit(kind,point,victim is Guard)
	landed.emit(kind, point)
	if victim is Relative:
		var field=house.main.field
		if field.contacts.get(victim.person_id)==victim:
			var families=house.district.kinship
			var guest:Dictionary=field.shared.guests.get(house.main.room.avatars.find_key(who),{})
			var own:bool=not guest.is_empty() and families.current(guest.owner)==victim.person_id
			families.record_hit(victim.person_id,victim.trauma,own)
			if victim.trauma.dead():house.district.journal.due=true
		else:
			house.district.assault_resident(victim.person_id, victim.trauma.dead(), civilian_saw)
	elif victim.trauma.dead():
		house.district.note("순찰병 사망" if victim is Guard else "회수반원 사망")


## 네트워크에서는 방장만 판정하고 각 클라이언트는 이 표현만 재생한다.
func feedback(who: Character, house, kind: String, point: Vector3, armored: bool) -> void:
	var heavy := kind in ["pipe","stomp"]
	var sound: StringName = {"pipe":&"melee/pipe","knife":&"melee/knife","stomp":&"melee/stomp"}.get(kind,&"melee/punch")
	Cue.play(who, sound, point)
	if armored:
		Cue.play(who, &"character_hit/armor", point, -5.5)
	if freeze_enabled and is_instance_valid(who):
		who.get_node("Model").hit_hold = 0.066 if heavy else 0.038
	if who == house.resident:
		house.camera.jolt((who.global_position - point) * Vector3(1,0,1), 0.34 if heavy else 0.17)
		if heavy:
			house.camera.punch_zoom = 0.017
	if sparks_enabled and flash_wait <= 0.0:
		flash_wait = 0.36
		preload("res://src/combat/contacts.gd").burst(house, point, armored, heavy)


## 벽이나 찬장을 등진 사람은 옆으로 무너진다. 판정과 쓰러지는 자세가 같은 방향을 쓴다.
func _room_to_fall(person: Node3D, who: Character) -> Vector3:
	var origin := person.global_position + Vector3.UP * 0.32
	var space := who.get_world_3d().direct_space_state
	var way := ((person.global_position - who.global_position) * Vector3(1, 0, 1)).normalized()
	if way.is_zero_approx():
		way = person.global_basis.z
	for turn: float in [0.0, 0.8, -0.8, 1.57, -1.57, 2.35, -2.35, PI]:
		var direction := way.rotated(Vector3.UP, turn)
		if Sight.is_clear(space, origin, origin + direction * 1.76):
			return (person.global_basis.inverse() * direction).normalized()
	return Vector3.BACK


## 소리만 들으면 주위를 살핀다. 양쪽을 모두 본 목격자만 가해자를 알아본다.
func _witness(other: Node3D, who: Character, point: Vector3, low: bool) -> bool:
	var offset := who.global_position - other.global_position
	if absf(offset.y) > 1.85 or not Sight.in_view(-other.global_basis.z, offset):
		return false
	var space := who.get_world_3d().direct_space_state
	var eye := other.global_position + Vector3.UP * Sight.EYE_HEIGHT
	return (
		Sight.is_clear(space, eye, who.global_position + Vector3.UP * 1.2)
		and Sight.is_clear(space, eye, point + Vector3.UP * (0.25 if low else 1.1))
	)
