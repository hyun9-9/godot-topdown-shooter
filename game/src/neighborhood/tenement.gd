extends "res://src/neighborhood/block.gd"
## 본편의 동과 거리. 이동 전후에 동일한 인물, 충돌 공간, 카메라, 순찰대를 유지한다.
const View := preload("res://src/neighborhood/indoor_view.gd")
const Door := preload("res://src/neighborhood/street_door.gd")
const Flight := preload("res://src/neighborhood/staircase.gd")
const Market := preload("res://src/neighborhood/market.gd")
const Aftermath := preload("res://src/combat/aftermath.gd")
const BASE := Vector3(0, 0, -19.0)
const STOREY := 3.20
const FRONT := Vector3(0, 0, -14.55)
var main: Node3D
var market: Market
var entrance := Door.new()
var entered := false
var inside := false
var floors: Array[Landing] = []
var flights: Array[Flight] = []
var _facade: MeshInstance3D
var _preview := false
var _cut_level := 1
var _residents := {}
var _visit_wave := 0
var view := View.new(Rect2(-7, -23.5, 14, 9))
var _street_mask := false
var _zoom := 0.0
var _transition := 0
var _street_hint := PlainLabel.new("", 13, Color("ffe6b3"))


func _ready() -> void:
	resident = main.get_node("LocalPlayer").character
	camera = main.get_node("QuarterCamera")
	_alert = main.get_node("AlertHud")
	_combat = main.get_node("CombatHud")
	_setup_hud()
	set_process_unhandled_key_input(false)
	set_physics_process(false)
	_foreground(false)
	var squad := preload("res://src/neighborhood/continuous_sweep.gd").new()
	squad.floors = floors
	sweep = squad
	add_child(sweep)
	sweep._actor = resident
	sweep.passed_by.connect(_passed_by)
	_facade = main.map.get_node("Courtyard/Visuals/Building103")
	add_child(entrance)
	entrance.position = FRONT
	entrance.build(2.0, "7dcabb")
	entrance.hide()
	resident.health.hurt.connect(_bleed)
	resident.health.died.connect(_died)
	resident.floor_snap_length = 0.24
	resident.floor_constant_speed = true
	main.get_node("ObjectiveHud").add_child(_street_hint)
	_street_hint.hide()
	_street_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_street_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)


func _exit_tree() -> void:
	if is_instance_valid(_street_hint):
		_street_hint.queue_free()


func _foreground(active: bool) -> void:
	_canvas.visible = active
	set_process(active)
	main.get_node("ObjectiveHud").visible = not active


func _build() -> void:
	if not floors.is_empty():
		return
	for n in range(1, 7):
		var floor_node := Landing.new()
		floor_node.connected = true
		floor_node.position = BASE + Vector3.UP * (n - 1) * STOREY
		add_child(floor_node)
		var room: Dictionary = district.rooms.get(n, {})
		floor_node.build(n, room.get("open", false), room.get("taken", false))
		floors.append(floor_node)
		floor_node.hide()
		if n < 6:
			var stair := Flight.new()
			stair.position = floor_node.position
			add_child(stair)
			stair.build()
			flights.append(stair)
			stair.hide()
	landing = floors[0]


func reset_world(world: District) -> void:
	district = world
	_clear_residents()
	main.fight.cancel()
	_zoom = 0.0
	camera.distance = 18.0
	# 103동에 들어가기 전에 다시 시작해도 이전 출혈과 1 미만의 손실을 넘기지 않는다.
	_wound = 0.0
	resident.bleeding = false
	if entered:
		entered = false
		inside = false
		_expanded = false
		_foreground(false)
	sweep.leave()
	sweep.restore({})
	resident.health.recovery_rate = 8.0
	entrance.set_open(false)
	_street_hint.hide()
	_street_hint.text = ""
	_transition = 0
	level = 1
	market.reset_world(world)
	if not floors.is_empty():
		landing = floors[0]
		_restore_rooms()
		_show_people()
	_reveal()


func _restore_rooms() -> void:
	for n in range(1, 6):
		var room: Dictionary = district.rooms[n]
		floors[n - 1].move_door(room.open)
		if room.taken:
			floors[n - 1].collect()
		else:
			floors[n - 1].restock()


func at_gate() -> bool:
	return resident.position.distance_to(FRONT) < 2.18


func toggle_gate() -> void:
	if entrance.opened and absf(resident.position.z - FRONT.z) < 0.54:
		_combat.announce("문에서 한 걸음 떨어지자.")
		return
	for team in [sweep.patrol, main.map.patrol]:
		if team != null:
			for guard in team.guards:
				if not guard.trauma.down() and guard.global_position.distance_to(FRONT) < 0.85:
					_combat.announce("문이 걸렸다.")
					return
	_build()
	entrance.set_open(not entrance.opened)
	_reveal()
	Cue.play(self,&"door/open" if entrance.opened else &"door/close",FRONT)
	resident.disturbance.emit(resident.global_position, Character.WALK_RADIUS)


func _reveal() -> void:
	var at := resident.position
	var cut := inside or (entrance.opened and at.distance_to(FRONT) < 8.0)
	_facade.visible = not cut
	main.map.get_node("Courtyard/DoorStrip").visible = not cut
	_cut_level = level
	if cut and _on_stairs():
		# 계단참을 돌아선 즉시 내려가는 쪽 천장을 벗긴다. 실제 층과 상호작용 전환은 발이 닿을 때다.
		_cut_level = _flight_at(at) + (1 if at.x < -3.91 else 2)
	entrance.visible = cut and _cut_level == 1
	entrance.set_cutaway(inside)
	if not cut and not _preview:
		return
	_preview = cut
	if cut:
		_build()
	if not cut:
		for floor_node in floors:
			floor_node.hide()
		for flight in flights:
			flight.hide()
		return
	var on_steps := _on_stairs()
	var flight_index := _flight_at(at)
	for i in floors.size():
		floors[i].visible = i == _cut_level - 1
	for i in flights.size():
		var flight := flights[i]
		flight.turn.visible = on_steps or i == level - 2 or level == 1
		if on_steps:
			flight.visible = i == flight_index
			flight.rise.visible = true
			flight.descent.visible = true
		else:
			flight.visible = i == level - 1 or i == level - 2
			flight.rise.visible = i == level - 1
			flight.descent.visible = i == level - 2
	floors[_cut_level - 1].bind_view(view)
	floors[_cut_level - 1].reveal_resident(at)


## 3D 1인칭 가림 판정은 물리 틱에서만 실행한다. 입력 이벤트에서 물리 서버를 읽지 않는다.
func _observe() -> void:
	var active: View = null
	if _preview:
		var flags := _cut_level * 4 + int(entrance.opened)
		if _cut_level < 6 and district.rooms[_cut_level].open:
			flags += 2
		view.observe(resident, flags)
		active = view
		floors[_cut_level - 1].reveal_resident(resident.global_position)
		for actor in _figures:
			if is_instance_valid(actor):
				actor.visible = view.sees(actor.global_position, 0.41)
		if is_instance_valid(_visitor):
			_visitor.visible = _cut_level == 2 and view.sees(_visitor.global_position)
		if sweep.patrol:
			for guard in sweep.patrol.guards:
				guard.visible = _visible_level(guard.global_position) and view.sees(guard.global_position)
	elif market.arcade.exposed():
		market.arcade.observe(resident)
		active = market.arcade.view
	if not _preview and sweep.patrol:
		for guard in sweep.patrol.guards:
			guard.hide()
	for actor: Relative in _residents.values():
		actor.visible = _preview and _visible_level(actor.global_position) and view.sees(actor.global_position)
	if active != null or _street_mask:
		_street_mask = active != null
		for team in [main.map.patrol.guards, main.map.crew.workers]:
			for person in team:
				person.visible = (
					not _street_mask or ((not inside or level == 1) and active.sees(person.global_position))
				)
		for body in market._bodies:
			var in_shop := body.get_parent() == market.arcade
			body.visible = (
				(not in_shop or market.arcade.exposed())
				and (not _street_mask or active.sees(body.global_position, 0.34))
			)


func _visible_level(point: Vector3) -> bool:
	var dy := point.y - (_cut_level - 1) * STOREY
	if absf(dy) < 0.12:
		return true
	if _on_stairs():
		return absf(point.y - resident.position.y) < 2.4 and _flight_at(point) == _flight_at(resident.position)
	return point.z < BASE.z and absf(dy) < 1.68 and ((dy > 0.0) == (point.x < -3.91))


func _flight_at(at: Vector3) -> int:
	# 방향 전환 지점에서도 한쪽 경사로에서 다음 층 경사로로 바뀌지 않는다.
	return clampi(roundi((at.y - (0.65 if at.x < -3.91 else 2.55)) / STOREY), 0, 4)


func _on_stairs() -> bool:
	var pos := resident.global_position - BASE
	return pos.x < -1.0 and pos.z < -0.10


func _near() -> String:
	if at_gate():
		return "lobby"
	if _on_stairs():
		for body in district.bodies:
			if (
				body.level in [level, _transition]
				and District.has_loot(body)
				and resident.position.distance_to(floors[body.level - 1].position + body.pos) < 1.20
			):
				_body = body
				return "bag"
		return ""
	return super()


func _act() -> void:
	if _selected=="sleep" and main.room.hosting():
		_say(main.field.shared.care.act(main.field.shared,1,"rest"))
		return
	if at_gate():
		toggle_gate()
	else:
		super()


func _clear_residents() -> void:
	for actor in _residents.values():
		actor.queue_free()
	_residents.clear()
	_family.clear()
	if is_instance_valid(_visitor):
		_visitor.queue_free()
	_visitor = null
	_visit_wave = 0


func _get_resident(id: int) -> Relative:
	if not _residents.has(id):
		var member := Relative.new()
		add_child(member)
		member.settle(_seat((id - 1) % 3), id)
		member.hide()
		_residents[id] = member
	return _residents[id]


## 2층을 벗어나도 같은 방문자가 회복을 이어간다.
func _visitor_at_table() -> void:
	var wave := district.arrivals.pending if district.arrivals.available(district) else 0
	if is_instance_valid(_visitor) and _visitor.trauma.dead() and _visit_wave == district.attacks:
		return
	if _visit_wave == wave:
		return
	if is_instance_valid(_visitor):
		_visitor.queue_free()
	_visitor = null
	if wave > 0:
		_spawn_visitor(wave)
	else:
		_visit_wave = 0


func _spawn_visitor(wave: int) -> void:
	_visit_wave = wave
	if wave > 0:
		_visitor = Relative.new()
		floors[1].add_child(_visitor)
		_visitor.meet(Vector3(4.65, 0, -2.64), wave % 2 == 1)


## 가족은 층 노드에 종속되지 않는다. 같은 사람이 계단참을 지나갈 때도 리그를 유지한다.
func _sync_family(delta: float, rebuild := false) -> void:
	var previous := _visit_wave
	_visitor_at_table()
	rebuild = rebuild or previous != _visit_wave
	if is_instance_valid(_visitor):
		_visitor.wait_at_table(delta)
	var present: Array[Node] = []
	var alive: Dictionary = {}
	var alarm := _until_attack() <= WARNING or district.raid_level() > 0
	for i in range(district.people.size() - 1, -1, -1):
		var kin := district.people[i]
		var id: int = kin.owner
		if not kin.alive:
			# 현장에서 쓰러진 주민은 그 자리에 남고 대화·대피 대상에서만 빠진다.
			if _residents.has(id) and _residents[id].trauma.dead():
				alive[id] = true
				_residents[id].wait_at_table(delta)
			continue
		alive[id] = true
		var seat := (id - 1) % 3
		var actor := _get_resident(id)
		actor.walk_home(district, alarm, delta, BASE, [0.0, -0.32, 0.32][seat])
		if district.family_floor(kin) == level and present.size() < 3:
			present.append(actor)
	for id in _residents.keys():
		if not alive.has(id):
			_residents[id].queue_free()
			_residents.erase(id)
	if rebuild or present != _family:
		_family = present
		var civilians := _family.duplicate()
		if level == 2 and is_instance_valid(_visitor):
			civilians.append(_visitor)
		sweep.set_family(civilians)


func _activate(target: int) -> void:
	if landing != null:
		_alert.reset()
		for item in _figures:
			if is_instance_valid(item):
				item.queue_free()
		_figures.clear()
	level = target
	landing = floors[level - 1]
	_show_people()
	sweep.follow(district, level, landing)
	_selected = _near()


func _enter(target := 1) -> void:
	_build()
	inside = true
	_foreground(true)
	_street_hint.hide()
	_street_hint.text = ""
	if not entered:
		entered = true
		resident.health.recovery_rate = 0.0
		_say("301호에서 가족 찾기    F1  도움말")
	main.get_node("Controls").set_process_unhandled_key_input(false)
	main.get_node("Controls").hide()
	_activate(target)
	sweep.shove.cooldown = main.map.shove.cooldown


func _leave() -> void:
	inside = false
	_transition = 0
	main.map.shove.cooldown = sweep.shove.cooldown
	_foreground(false)
	_alert.reset()


## 의도적인 배치가 필요한 새 주민 시작, 불러오기와 연습 전용. 출입과 층간 이동은 물리로 처리한다.
func show_floor(target: int, at: Vector3) -> void:
	_build()
	_restore_rooms()
	if _loaded.get("street", false):
		if inside:
			_leave()
		begin_journey()
		market.reset_world(district)
		main.first_stores.district = district
		main.difficulty = sweep.difficulty
		level = 1
		landing = floors[0]
		_transition = 0
		resident.position = District.Region.safe_spawn(at)
		main.field.cities.update([resident.position],district)
		resident.velocity = Vector3.ZERO
		resident.reset_physics_interpolation()
		camera.snap()
		_reveal()
		return
	resident.position = floors[target - 1].position + at
	resident.velocity = Vector3.ZERO
	resident.reset_physics_interpolation()
	_transition = 0
	if not inside:
		_enter(target)
	else:
		_activate(target)
	market.reset_world(district)
	main.first_stores.district = district
	main.difficulty = sweep.difficulty
	_reveal()
	camera.snap()


func _climb() -> void:
	var at := resident.position
	var h := (level - 1) * STOREY
	if _on_stairs() and _transition == 0:
		var up := at.x < -3.91
		var dest := level + (1 if up else -1)
		if dest >= 1 and dest <= 6 and absf(at.y - h) < 0.48:
			_transition = dest
			sweep.took_stairs(district, dest)
	if _transition != 0:
		if not _on_stairs() and absf(at.y - h) < 0.28:
			_transition = 0
		elif absf(at.y - h) >= STOREY - 0.18:
			_activate(_transition)
			_transition = 0


##  손님은 카메라와 실내 가림만 갱신한다. 시간과 인물 상태는 방장이 보낸다.
func remote_step() -> void:
	var at := resident.position
	var indoors := at.z < FRONT.z and at.z > -23.5 and absf(at.x) < 7.0
	if indoors != inside:
		inside = indoors
		_foreground(inside)
	level = clampi(roundi(at.y / STOREY) + 1,1,6)
	landing = floors[level-1]
	_reveal()
	market.arcade.reveal(at)
	if inside:
		_selected = _near()


func begin_journey() -> void:
	if entered:
		return
	_build()
	entered = true
	landing = floors[0]
	_restore_rooms()
	resident.health.recovery_rate = 0.0


func step(delta: float) -> void:
	if district.life.dead and main.room.hosting():
		district.absent(delta*main.field.shared.care.pace)
		_sync_family(delta)
	if not inside:
		_sync_condition()
	var at := resident.position
	if not entered and at.z > 16.6:
		begin_journey()
	# 카메라의 방위는 유지하고 실내에서만 거리를 조금 좁힌다.
	var near_inside := 1.0 if inside else 0.0
	if market.indoors(at) or main.field.sheltered(at):
		near_inside = 1.0
	_zoom = move_toward(_zoom, near_inside, delta * 1.32)
	camera.distance = lerpf(18.0, 14.5, smoothstep(0.0, 1.0, _zoom))
	if floors.is_empty() and at.distance_to(FRONT) < 5.0:
		_build()
	sweep.difficulty = main.difficulty
	if not district.life.dead and resident.health.is_alive():
		if not inside and absf(at.x) < 1.1 and at.z < FRONT.z - 0.05 and at.z > FRONT.z - 1.1:
			_enter()
		elif inside and at.z > FRONT.z + 0.05:
			_leave()
		if inside:
			_climb()
			super._physics_process(delta*main.field.shared.care.pace)
		elif entered:
			_outside(delta*main.field.shared.care.pace)
			_sync_family(delta)
			sweep.follow(district, level, landing)
		elif district.life.bleeding:
			# 첫 진입 전에는 세계 시계와 욕구를 멈춰 두고 출혈만 같은 속도로 진행한다.
			_drain(District.BLEED_LOSS * delta)
	_reveal()
	_observe()


func _advance(seconds: float) -> void:
	var attacks := district.attacks
	super(seconds)
	if attacks != district.attacks:
		_restore_rooms()


func _threats() -> void:
	var found: Array[Dictionary] = []
	if resident.health.is_alive():
		if sweep.patrol != null:
			found.append_array(sweep.patrol.threats())
		if level == 1:
			found.append_array(main.map.patrol.threats())
		for threat in found:
			threat.toward = _screen(threat.at - resident.global_position)
	var check = main.map.patrol.checkpoint
	var phase: int = check.phase if check.subject == resident else 0
	_alert.show_threats(found, phase, check.indicator())


func _outside(delta: float) -> void:
	var before := district.attacks
	var outdoors: bool = not main.field.indoors(resident.position)
	var weather = main.field.weather
	var loss := district.advance(delta, outdoors, resident.state == Character.State.RUN, district.kit.chill(weather.rain,weather.wind))
	if not outdoors and not district.life.bleeding and resident.velocity.length_squared()<.02 and resident.crouched:
		district.life.fatigue=maxf(0,district.life.fatigue-delta*.009)
	if before != district.attacks:
		_combat.announce(district.history.back())
		_restore_rooms()
	_drain(loss)
	_street_hint.position.y = 22
	var h := district.life
	var text := "출혈   " if h.bleeding else ""
	if h.thirst > 0.75 or h.hunger > 0.75 or h.fatigue > 0.75 or h.warmth < 0.25:
		text += "휴식·보급 필요   "
	if _until_attack() <= WARNING:
		text += "경보  %ds" % ceili(_until_attack())
	elif district.raid_level() > 0:
		text += "103동 수색 중"
	if _expanded:
		text += (
			"\n1 통조림 %d    2 식수 %d    3 붕대 %d    부품 %d\n체력 %d   체온 %d   허기 %d   갈증 %d   피로 %d   통증 %d\nK 저장"
			% [
				h.food,
				h.water,
				h.bandage,
				h.parts,
				resident.health.current,
				h.warmth * 100,
				h.hunger * 100,
				h.thirst * 100,
				h.fatigue * 100,
				resident.pain * 100
			]
		)
	_street_hint.text = "" if h.dead else text
	_street_hint.visible = not _street_hint.text.is_empty()


func _died(_way: Vector3) -> void:
	main.map.patrol.checkpoint.forget(resident)
	resident.bleeding = false
	if main.field.shared.client():
		return
	if not entered:
		# 첫 진입 전 죽음은 세계에 기록하지 않으므로 다음 인물에게 상처도 남기지 않는다.
		district.life.bleeding = false
		_wound = 0.0
		return
	var at := resident.global_position
	var place := 0
	if inside:
		at = _local()
		place = level
	elif market.indoors(at):
		at = market.arcade.to_local(at)
		place = District.ARCADE
	district.die(place, at)
	var body: Dictionary = district.bodies.back()
	var outfit := appearance()
	for key in ["sex", "build", "worn"]:
		body[key] = outfit[key]
	_timer = 0.0
	_street_hint.hide()
	_street_hint.text = ""


func _combat_snapshot() -> Dictionary:
	return Aftermath.snapshot(self)


func _apply_slot() -> void:
	var state: Dictionary = _loaded.get("combat", {})
	_clear_residents()
	super()
	Aftermath.restore(self, state)
	main.field.guns.clear()
	main.field.cities.changed()
	main.field.sync_gear()


func _save_location() -> Dictionary:
	if not inside:
		return {"level": 1, "position": resident.position, "street": true}
	return super()


func _save() -> void:
	save_ok=false
	if resident.driving or not main.field.fleet.drivers.is_empty():
		_say("차량에서 내린 뒤 저장하자.")
		return
	if inside and (_on_stairs() or absf(_local().y) > 0.1):
		_say("계단을 벗어나 저장하자.")
		return
	# 저장본은 방을 닫은 뒤의 상태다. 현 세션의 손님 장비는 계속 각자의 가방에 둔다.
	var current := district.depot
	if main.room.hosting():
		district.depot = current.duplicate()
		for id in main.field.shared.guests:
			main.field.shared.remember(id)
	super()
	district.depot = current


func handle(event: InputEventKey, code: Key) -> bool:
	if not entered:
		# 첫 진입 전에는 붕대만 받고 나머지 키는 본편 조작에 그대로 넘긴다.
		if code != KEY_3 or not resident.health.is_alive() or main.field.stopped(resident):
			return false
		_combat.announce(_use("bandage"))
		return true
	if district.life.dead:
		super._unhandled_key_input(event)
		return true
	if code in [KEY_F6, KEY_F8, KEY_R]:
		return true
	if inside:
		if code == KEY_E and main.field.stopped(resident):
			return true
		if code == KEY_SPACE and sweep.patrol == null:
			return false
		if code == KEY_G:
			return false
		super._unhandled_key_input(event)
		return true
	if code == KEY_F1:
		_expanded = not _expanded
		Cue.play(self,&"ui/click",null,-15.0)
	elif code in [KEY_K, KEY_L]:
		if main.map.patrol.detected:
			_combat.announce("추격을 벗어난 뒤 시도하자.")
		elif code == KEY_K:
			_save()
			_combat.announce(_message)
		else:
			_load_game()
			_combat.announce(_message)
	elif code in [KEY_1, KEY_2, KEY_3] and not main.field.stopped(resident):
		_combat.announce(_use(District.SUPPLIES[code - KEY_1]))
	else:
		return false
	return true
