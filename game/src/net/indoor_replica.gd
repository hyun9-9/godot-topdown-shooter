extends RefCounted
## 103동 안의 가족, 방문자와 수색대를 방장에서 손님에게 비춘다. 손님은 판단하지 않고 받은 자리와 자세만 잇는다.
##
## 손님의 인물도 building의 원래 자리(_residents, _visitor, sweep.patrol)에 둔다. 가림, 안내와 재시작 정리가
## 방장과 같은 코드를 지나고, 같은 사람이 둘이 되지 않는다.

const District := preload("res://src/neighborhood/district.gd")
const Relative := preload("res://src/neighborhood/relative.gd")
const Trauma := preload("res://src/combat/trauma.gd")
const Patrol := preload("res://src/patrol/patrol.gd")
const Guard := preload("res://src/patrol/guard.gd")

## 인물 한 줄의 칸. 가족과 방문자는 POSE(웅크림)까지, 병사는 POSE(넘어진 정도) 뒤의 칸도 쓴다
enum { ID, FLAGS, X, Y, Z, YAW, HP, REST, FALL_X, FALL_Z, POSE, SPEED, LUNGE, PITCH, AIM_X, AIM_Y, AIM_Z }
## 안내와 경보가 읽는 동네 상태의 칸
enum { CLOCK, ATTACKS, BREACH, PENDING, WAVE, KIN, KIN_FLAGS, SHELTER, ARRIVAL }

const CIVILIAN := POSE + 1
const SOLDIER := AIM_Z + 1
const ERA := ARRIVAL + 1
## 방문자까지 한 번에 보내는 주민 수. 가득 차도 1000바이트를 넘지 않아 빠른 전송 한도(1200)에 든다
const MOST := 16
const AFRAID := 1
const ALERT := 1
const AIMING := 2
const ALIVE := 1
const JOINED := 2
## 이보다 멀리 옮겨졌으면 (m) 잇지 않고 곧바로 옮긴다. 층이나 분대가 바뀌어도 바닥을 뚫고 미끄러지지 않는다
const SNAP := 1.5
## 이만큼 소식이 없으면 (초) 숨기고 멈춘다
const PATIENCE := 2.0
## 말을 걸 수 있는 거리 (m). 손님 화면의 안내(1.3, 1.65)보다 조금 넉넉해 위치가 살짝 어긋나도 통한다
const TALK_DISTANCE := 1.45
const TABLE_DISTANCE := 1.75

var _house
var _tree: SceneTree
## 인물 → 지금 잇는 두 자리. 0은 방문자, 양수는 주민 번호, 음수는 병사(-1 선두, -2 엄호)
var _tracks := {}
var _squad := 0 ## 여기서 만든 수색대의 인스턴스 ID
var _quiet := 0.0 ## 마지막 소식 뒤로 흐른 시간 (초)
var _pace := 0.1 ## 소식이 오는 간격 (초)


# ── 방장 ──


## 지금 보낼 작은 상태. full 없이 send_world에 그대로 넣을 수 있다
func packet(house) -> Dictionary:
	var world: District = house.district
	if world.people.is_empty():
		return {}
	var people := PackedFloat32Array()
	if is_instance_valid(house._visitor):
		people.append_array(_civilian_row(0, house._visitor))
	var ids: Array = house._residents.keys()
	ids.sort()
	ids.reverse()
	for id: int in ids.slice(0, MOST - 1):
		people.append_array(_civilian_row(id, house._residents[id]))
	var men := PackedFloat32Array()
	if house.sweep.patrol != null:
		var guards: Array[Guard] = house.sweep.patrol.guards
		for i in mini(guards.size(), 2):
			men.append_array(_soldier_row(i, guards[i]))
	var kin: Dictionary = world.people.back()
	var kin_flags := (ALIVE if kin.alive else 0) | (JOINED if kin.joined else 0)
	# 도착 시각 대신 남은 시간을 보내 두 컴퓨터의 시계가 조금 어긋나도 같은 층을 가리킨다
	var left := maxf(0.0, kin.get("arrival", 0.0) - world.clock)
	return {
		"era": PackedFloat32Array([world.clock, world.attacks, world.last_breach, world.arrivals.pending,
			house._visit_wave, kin.owner, kin_flags, kin.shelter, left]),
		"kin": people,
		"men": men,
	}


static func _body_row(id: int, flags: int, actor: Node3D, body: Trauma, pose: float) -> PackedFloat32Array:
	var at := actor.global_position
	return PackedFloat32Array([id, flags, at.x, at.y, at.z, actor.rotation.y,
		body.hp, body.remaining, body.fall_direction.x, body.fall_direction.z, pose])


static func _civilian_row(id: int, person: Relative) -> PackedFloat32Array:
	return _body_row(id, AFRAID if person.fear > 0.0 else 0, person, person.trauma, person.duck_amount())


static func _soldier_row(slot: int, guard: Guard) -> PackedFloat32Array:
	var calm := guard.state in [Guard.State.PATROL, Guard.State.RETURN, Guard.State.LISTEN] and guard.stumble <= 0.0
	var aiming: bool = guard.marksman._tracking
	var flags := (0 if calm or guard.trauma.down() else ALERT) | (AIMING if aiming else 0)
	# 겨누지 않을 때도 앞쪽을 넣어 두어, 총을 드는 순간 엉뚱한 곳에서 이어지지 않는다
	var aim: Vector3 = guard.marksman.aim if aiming else guard.to_global(Vector3(0.0, 1.3, -3.0))
	var row := _body_row(slot, flags, guard, guard.trauma, guard._fall)
	row.append_array(PackedFloat32Array([guard.speed, guard._model.position.z, guard._model.rotation.x, aim.x, aim.y, aim.z]))
	return row


## 손님이 가까운 가족이나 방문자에게 말을 건다. 거리와 대상은 방장이 판정하고, 곁에 아무도 없으면 빈 문자열이다.
## supplies는 그 손님의 물자다. 거래와 가족 소식은 방장이 아니라 말을 건 사람에게 남는다
func talk(house, actor, supplies: Dictionary) -> String:
	var world: District = house.district
	if not actor.health.is_alive() or house.floors.is_empty() or world.people.is_empty():
		return ""
	var at: Vector3 = actor.global_position
	var kin: Dictionary = world.people.back()
	var person: Variant = house._residents.get(kin.owner)
	if kin.alive and is_instance_valid(person) and person.can_talk() and not world.family_moving(kin):
		if at.distance_to(person.global_position) < TALK_DISTANCE:
			supplies["known"] = true
			if world.family_floor(kin) == 1:
				return "“여기 모인 사람들과 함께 지낼게.”"
			world.order_evacuation(kin, 1)
			house._sync_family(0.0)
			return "“먼저 1층으로 내려갈게. 회의는 101호야.”"
	if is_instance_valid(house._visitor) and house._visitor.can_talk() and world.arrivals.available(world):
		var spot: Vector3 = house.floors[1].to_local(at)
		# 안내가 찬장이나 침대를 가리키는 자리에서는 뜻하지 않게 물자를 내주지 않는다
		var elsewhere: bool = spot.distance_to(house.CUPBOARD) < 1.48 or spot.distance_to(house.BED) < 1.70
		if not elsewhere and spot.z < 0.0 and spot.x > -0.7 and spot.distance_to(house.TABLE) < TABLE_DISTANCE:
			return _trade(house, supplies)
	return ""


## 방문자의 거래는 world.life의 물자를 쓴다. 그동안만 손님의 물자로 바꿔 끼운다
func _trade(house, supplies: Dictionary) -> String:
	var world: District = house.district
	var purse := {"dead": false}
	for item: String in District.SUPPLIES:
		purse[item] = int(supplies.get(item, 0))
	var host_life := world.life
	world.life = purse
	var reply: String = world.arrivals.help(world)
	world.life = host_life
	for item: String in District.SUPPLIES:
		supplies[item] = purse[item]
	house._sync_family(0.0, true)
	return reply


# ── 손님 ──


## 받은 상태에 맞춰 인물을 만들고 치운다. 부상은 바로 바꾸고, 움직임은 다음 물리 틱부터 잇는다
func apply(house, data: Dictionary, initial := false) -> void:
	# 빠른 갱신을 먼저 받았다면 늦게 온 입장 당시의 자세로 되돌리지 않는다.
	if initial and _house == house:
		return
	if not _sound(data.get("era"), ERA, 1) or not _sound(data.get("kin"), CIVILIAN, MOST) or not _sound(data.get("men"), SOLDIER, 2):
		return
	var era: PackedFloat32Array = data.era
	if era.size() != ERA or not is_instance_valid(house) or not house.is_inside_tree():
		return
	_wake(house)
	if house.floors.is_empty():
		house._build()
	_read_era(house, era)
	var present := {}
	var people: PackedFloat32Array = data.kin
	for start in range(0, people.size(), CIVILIAN):
		var row := people.slice(start, start + CIVILIAN)
		var id := int(row[ID])
		var person := _person(house, id, int(era[WAVE]))
		if person != null:
			present[id] = true
			_set_person(person, row, _steer(id, person, row))
	# 입장할 때 이 컴퓨터가 따로 만든 가족도 여기서 사라진다
	for id: int in house._residents.keys():
		if not present.has(id):
			_drop(house, id)
	if not present.has(0):
		_drop(house, 0)
	house._family.clear()
	if house._residents.has(int(era[KIN])):
		house._family.append(house._residents[int(era[KIN])])
	_set_soldiers(house, data.men)


## 여기서 비추던 인물만 치운다. 재시작이나 불러오기 뒤에 불러도 새로 생긴 인물은 건드리지 않는다
func clear(house) -> void:
	_sleep()
	if is_instance_valid(house) and is_instance_valid(_house) and _house == house:
		for key: int in _tracks.keys():
			if key >= 0 and _find(key) != null:
				_drop(house, key)
		if house.sweep.patrol != null and house.sweep.patrol.get_instance_id() == _squad:
			house.sweep._end()
	_tracks.clear()
	_house = null
	_squad = 0
	_quiet = 0.0
	_pace = 0.1


static func _sound(value: Variant, stride: int, most: int) -> bool:
	if not value is PackedFloat32Array or value.size() % stride != 0 or value.size() > stride * most:
		return false
	for number: float in value:
		if not is_finite(number):
			return false
	return true


func _wake(house) -> void:
	if not is_instance_valid(_house) or _house != house:
		_sleep()
		_tracks.clear()
		_house = house
	if _tree == null:
		_tree = house.get_tree()
		_tree.physics_frame.connect(_advance)
	elif _quiet > 0.0:
		_pace = clampf(lerpf(_pace, _quiet, 0.25), 0.05, 0.3)
	_quiet = 0.0


func _sleep() -> void:
	if _tree != null and _tree.physics_frame.is_connected(_advance):
		_tree.physics_frame.disconnect(_advance)
	_tree = null


## 대화 안내, 경보와 정전이 방장과 같은 상태를 읽게 한다
func _read_era(house, era: PackedFloat32Array) -> void:
	var world: District = house.district
	# 시계는 전체 상태로도 온다. 크게 어긋났을 때만 맞춰 두 값이 번갈아 떨리지 않게 한다
	if absf(world.clock - era[CLOCK]) > 1.0:
		world.clock = era[CLOCK]
	world.attacks = int(era[ATTACKS])
	world.last_breach = int(era[BREACH])
	world.arrivals.pending = int(era[PENDING])
	if world.people.is_empty():
		world.people.append({})
	var kin: Dictionary = world.people.back()
	kin.owner = int(era[KIN])
	kin.alive = int(era[KIN_FLAGS]) & ALIVE != 0
	kin.joined = int(era[KIN_FLAGS]) & JOINED != 0
	kin.shelter = int(era[SHELTER])
	kin.arrival = world.clock + era[ARRIVAL]


func _person(house, id: int, wave: int) -> Relative:
	if id > 0:
		return house._get_resident(id)
	if id < 0 or wave <= 0:
		return null
	if not is_instance_valid(house._visitor) or house._visit_wave != wave:
		_drop(house, 0)
		house._spawn_visitor(wave)
	return house._visitor


func _drop(house, id: int) -> void:
	var actor: Variant = house._visitor if id == 0 else house._residents.get(id)
	_tracks.erase(id)
	if id == 0:
		house._visitor = null
		house._visit_wave = 0
	else:
		house._residents.erase(id)
	if is_instance_valid(actor):
		house._family.erase(actor)
		actor.queue_free()


## 다음 자리를 정한다. 처음 보거나 멀리 옮겨졌으면 바로 세우고 true. 가림은 다음 틱에 다시 판정한다
func _steer(key: int, actor: Node3D, row: PackedFloat32Array) -> bool:
	var track: Dictionary = _tracks.get(key, {})
	var body := actor.get_instance_id()
	var fresh: bool = track.get("body", 0) != body or actor.global_position.distance_to(_spot(row)) > SNAP
	var from := row
	if not fresh:
		from = _blend(track)
	_tracks[key] = {"body": body, "from": from, "to": row, "age": 0.0}
	if fresh:
		actor.global_position = _spot(row)
		actor.rotation.y = row[YAW]
		actor.hide()
		actor.reset_physics_interpolation()
	return fresh


static func _wound(body: Trauma, row: PackedFloat32Array) -> void:
	var way := Vector3(row[FALL_X], 0.0, row[FALL_Z]).normalized()
	body.hp = row[HP]
	body.remaining = row[REST]
	body.fall_direction = Vector3.BACK if way.is_zero_approx() else way


func _set_person(person: Relative, row: PackedFloat32Array, fresh: bool) -> void:
	var before := person.trauma.hp
	_wound(person.trauma, row)
	person.fear = 1.0 if int(row[FLAGS]) & AFRAID != 0 else 0.0
	if person.trauma.down():
		if not person._fallen:
			person._fall(person.trauma.fall_direction)
			if fresh:
				# 이미 쓰러져 있던 사람은 넘어지는 동작 없이 누운 채로 나타난다
				person._model.animate(Vector3.ZERO, false, 0.0, 1.0)
	elif person._fallen:
		person._fallen = false
		person._model.stand_up()
	elif not fresh and person.trauma.hp < before - 1.0:
		person._model.flinch(person.trauma.fall_direction, 1.0)


## 병사가 줄었으면 다른 층의 새 분대다. 남은 한 명을 옛 자리에 두지 않도록 통째로 다시 만든다
func _set_soldiers(house, men: PackedFloat32Array) -> void:
	var count := floori(men.size() / float(SOLDIER))
	var old: Variant = house.sweep.patrol
	if old != null and (count < old.guards.size() or old.get_instance_id() != _squad):
		_tracks.erase(-1)
		_tracks.erase(-2)
		house.sweep._end()
	if count == 0:
		return
	if house.sweep.patrol == null:
		var team := Patrol.new()
		team.indoor_sweep(2)
		house.sweep.add_child(team)
		team.set_physics_process(false)
		# 손님의 sweep은 멈춰 있다. 판단은 끈 채 모델의 동작만 이어 가게 한다
		team.process_mode = Node.PROCESS_MODE_PAUSABLE
		house.sweep.patrol = team
		_squad = team.get_instance_id()
	var squad: Patrol = house.sweep.patrol
	if count > squad.guards.size():
		squad.add_cover(2)
	for i in count:
		var guard := squad.guards[i]
		if guard.is_physics_processing():
			guard.set_physics_process(false)
			guard.target = house.resident
			var light := guard.get_node("SearchLight")
			light.light_energy = 3.2
			light.spot_range = 7.4
			light.hide()
		var row := men.slice(i * SOLDIER, (i + 1) * SOLDIER)
		_wound(guard.trauma, row)
		guard._downed = guard.trauma.down()
		_steer(-1 - i, guard, row)


# ── 손님의 물리 틱 ──


static func _spot(row: PackedFloat32Array) -> Vector3:
	return Vector3(row[X], row[Y], row[Z])


## 지금 보여 줄 한 줄. 부상과 상태는 섞지 않고 자리, 방향과 자세만 잇는다
func _blend(track: Dictionary) -> PackedFloat32Array:
	var from: PackedFloat32Array = track.from
	var to: PackedFloat32Array = track.to
	var row := to.duplicate()
	# 다음 소식보다 조금 늦게 닿게 해서 걸음이 끊기지 않는다
	var weight := clampf(track.age / (_pace * 1.2), 0.0, 1.0)
	for i in range(X, row.size()):
		if i == YAW:
			row[i] = lerp_angle(from[i], to[i], weight)
		elif i < HP or i >= POSE:
			row[i] = lerpf(from[i], to[i], weight)
	return row


## 지금도 여기서 비추는 바로 그 인물. 재시작으로 바뀌었거나 사라졌으면 null
func _find(key: int) -> Node3D:
	var actor: Variant = null
	if key > 0:
		actor = _house._residents.get(key)
	elif key == 0:
		actor = _house._visitor
	elif _house.sweep.patrol != null and _house.sweep.patrol.guards.size() >= -key:
		actor = _house.sweep.patrol.guards[-key - 1]
	if is_instance_valid(actor) and actor.get_instance_id() == _tracks[key].body:
		return actor
	return null


func _advance() -> void:
	if not is_instance_valid(_house) or not _house.is_inside_tree():
		_sleep()
		return
	var delta: float = _house.get_physics_process_delta_time()
	_quiet += delta
	var lost := _quiet > PATIENCE
	for key: int in _tracks:
		var actor := _find(key)
		if actor == null:
			continue
		if lost:
			actor.hide()
			continue
		var track: Dictionary = _tracks[key]
		track.age += delta
		if key < 0:
			_move_guard(actor as Guard, _blend(track))
		else:
			_move_person(actor as Relative, _blend(track), delta)
	if lost:
		_sleep()
		return
	# 층, 계단, 열린 문과 벽의 가림은 방장과 같은 판정을 손님의 눈으로 한다
	_house._observe()


func _move_person(person: Relative, row: PackedFloat32Array, delta: float) -> void:
	var step := _spot(row) - person.global_position
	person.global_position += step
	person.rotation.y = row[YAW]
	person._crouch = 0.0 if person._fallen else row[POSE]
	var velocity := Vector3.ZERO
	if not person._fallen:
		velocity = person.global_basis.inverse() * step / delta
	person._model.animate(velocity, false, person._crouch, delta)


func _move_guard(guard: Guard, row: PackedFloat32Array) -> void:
	guard.global_position = _spot(row)
	guard.rotation.y = row[YAW]
	guard.speed = row[SPEED]
	guard._fall = row[POSE]
	guard._place_model()
	if guard._fall <= 0.0:
		# 개머리판을 지르거나 맞고 밀린 몸짓은 방장의 모델에서 그대로 옮긴다
		guard._model.position.z = row[LUNGE]
		guard._model.rotation.x = row[PITCH]
	var flags := int(row[FLAGS])
	guard._model.set_motion(guard.speed, flags & ALERT != 0)
	if flags & AIMING != 0:
		guard._model.aim_at_point(guard._in_front(Vector3(row[AIM_X], row[AIM_Y], row[AIM_Z])))
	else:
		guard._model.clear_aim()
	guard._model.visible = guard._target_sees_me()
	guard.get_node("SearchLight").visible = not guard._downed and guard.is_seen()
