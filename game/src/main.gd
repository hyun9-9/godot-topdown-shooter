extends Node3D
## 지금 플레이하는 맵을 열고 바꾼다. 인물과 카메라, 화면 안내는 맵 밖에 있어서 맵을 바꿔도 그대로 남는다.

const Tenement := preload("res://src/neighborhood/tenement.gd")
const Market := preload("res://src/neighborhood/market.gd")
const District := preload("res://src/neighborhood/district.gd")
const WorkRing := preload("res://src/ui/scavenge_ring.gd")
const ParkingLot := preload("res://src/world/parking_lot.gd")
const Checkpoint := preload("res://src/patrol/checkpoint.gd")
const Patrol := preload("res://src/patrol/patrol.gd")
const LocalPlayer := preload("res://src/player/local_player.gd")
const QuarterCamera := preload("res://src/player/quarter_camera.gd")
const ObjectiveHud := preload("res://src/ui/objective_hud.gd")
const AlertHud := preload("res://src/ui/alert_hud.gd")
const CombatHud := preload("res://src/ui/combat_hud.gd")

## 맵 노드의 이름과 장면, 그 맵에서 쓰는 카메라 각도(도)와 거리(m). F6은 이 순서로 돈다
const MAPS := {
	&"ParkingLot":
	{"scene": preload("res://src/world/parking_lot.tscn"), "yaw": 26.0, "pitch": -50.0, "distance": 18.0},
	&"TrainingYard":
	{"scene": preload("res://src/world/training_yard.tscn"), "yaw": 45.0, "pitch": -48.0, "distance": 13.0},
}

## 난이도의 이름. G는 이 순서로 돈다
const DIFFICULTY_NAMES := {
	Patrol.Difficulty.NORMAL: "보통",
	Patrol.Difficulty.HARD: "어려움",
	Patrol.Difficulty.EASY: "쉬움",
}
## 총알이 이보다 가까이 스치면 (m) 화면도 아주 살짝 움찔한다. 맞았을 때(0.4 이상)보다 훨씬 약하다
const TWITCH_DISTANCE := 0.45
const TWITCH := 0.12

@export var first_map := &"ParkingLot"

## 지금 열린 맵
var field := preload("res://src/neighborhood/expedition.gd").new()
var room := preload("res://src/net/lan_room.gd").new()
var fight := preload("res://src/combat/brawl.gd").new()
var sound:=preload("res://src/audio/district_audio.gd").new()
var map: Node3D
var building: Tenement
var first_stores: Market
var _work := WorkRing.new()
var _practice := ""
@onready var _shop_prompt := preload("res://src/ui/plain_label.gd").new("", 13, Color("ffe6b3"))
## 이번 시도에서 103동 입구에 닿았는지. 다시 시작하거나 맵을 바꾸면 풀린다
var arrived := false
## 도착한 순간까지 한 번도 발각되지 않았는지. 도착하기 전에는 뜻이 없다
var arrived_unseen := false
## 순찰 시야와 조준선을 그릴지 (검수용). 다시 시작하거나 맵을 바꿔도 유지한다
var show_sight := false
## 순찰병의 사격 난이도. 바꾸면 바로 적용되고, 다시 시작하거나 맵을 바꿔도 유지한다
var difficulty := Patrol.Difficulty.NORMAL:
	set(value):
		difficulty = value
		if map is ParkingLot:
			map.patrol.difficulty = value

@onready var _player: LocalPlayer = $LocalPlayer
@onready var _camera: QuarterCamera = $QuarterCamera
@onready var _hud: ObjectiveHud = $ObjectiveHud
@onready var _alert_hud: AlertHud = $AlertHud
@onready var _combat_hud: CombatHud = $CombatHud


func _ready() -> void:
	# 같은 틱 안에 총알(-20), 이동(0)과 발각 판정(5)을 마친 다음에 도착 여부를 기록한다.
	process_physics_priority = 8
	_player.character.health.hurt.connect(_on_hurt)
	_hud.add_child(_shop_prompt)
	_shop_prompt.hide()
	_shop_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_shop_prompt.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_combat_hud.add_child(_work)
	add_child(sound)
	# 자식은 뒤에서부터 퇴장한다. 호흡과 발소리를 먼저 멈춘 뒤 관리자가 마지막 믹스를 기다린다.
	move_child(sound, 0)
	room.name = "Room"
	room.faction_count = 3
	add_child(room)
	room.setup(_player.character)
	add_child(field)
	field.setup(self)
	enter_map(first_map)
	if "--baegun" in OS.get_cmdline_user_args():
		_open_korea.call_deferred(true)
	elif "--korea" in OS.get_cmdline_user_args():
		_open_korea.call_deferred()
	if map is ParkingLot:
		for scene_id in ["indoor", "stairs", "walk", "family", "surfaces"]:
			if OS.get_cmdline_user_args().has("--" + scene_id):
				practice(scene_id)
				break


# 창을 닫을 때도 노드가 사라지기 전에 방장의 세계부터 저장한다.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_instance_valid(room) and room.online():
		if room.leave():
			get_tree().quit()


func practice(mode: String) -> void:
	sound.reset_world()
	_practice = mode
	var world := District.new()
	world.start(103)
	world.people[0].alive = true
	building.reset_world(world)
	building.save_path = "user://practice_103_%s.save" % mode
	if mode == "surfaces":
		_player.character.position=Vector3(4.06,0,13.85)
		_player.character.reset_physics_interpolation()
		_camera.snap()
		_combat_hud.announce("남쪽 화단    자갈 · 모래 · 잔디")
		return
	if mode == "family":
		building.show_floor(3, Vector3(2.47, 0, 1.38))
		building._say("301호 앞    E  문 열기·대화")
		return
	if mode == "walk":
		_player.character.position = Vector3(0, 0, -11.5)
		_player.character.reset_physics_interpolation()
		_camera.snap()
		_combat_hud.announce("E  현관문    WASD  이동")
		return
	world.relations["구청"] = "흡수"
	var stairs := mode == "stairs"
	world.advance(District.PERIOD + (30.0 if stairs else -5.0), false, false)
	var n := 2 if stairs else 1
	world.rooms[n].open = true
	world.search(n)
	building.show_floor(3 if stairs else 1, Vector3(-2.71, 0, 0.98) if stairs else Vector3(2.52, 0, -0.642))
	building._say("계단으로 걸어서 대피    F8 다시 연습    Esc 처음으로" if stairs else "E  문 닫기")


func _physics_process(delta: float) -> void:
	if not map is ParkingLot:
		return
	field.shared.care.step(field.shared,delta)
	if field.shared.client():
		building.remote_step()
	else:
		building.step(delta)
		fight.tick(delta, building, map, _busy_hands())
	field.advance(delta)
	var actor := _player.character
	var blocked: bool = not actor.health.is_alive() or field.stopped(actor)
	var result := "" if field.shared.client() else first_stores.tick(delta, actor.position, blocked or actor.state == actor.State.RUN)
	if not result.is_empty():
		_combat_hud.announce(result)
	sound.update_world(building,map,delta)
	_show_work()
	_shop_prompt.position.y = get_viewport().get_visible_rect().size.y - 60.0
	_shop_prompt.text = ""
	if not blocked and not building.inside:
		if building.at_gate():
			_shop_prompt.text = "E   공동현관 닫기" if building.entrance.opened else "E   공동현관 열기"
		else:
			_shop_prompt.text = first_stores.prompt(actor.position)
	if not blocked and not _busy_hands() and _shop_prompt.text.is_empty():
		_shop_prompt.text = field.hint()
	if actor.health.is_alive() and map.patrol.checkpoint.accepts_stow(actor):
		_shop_prompt.text = "E   무기 넣기" if actor.move_direction.is_zero_approx() else "멈춘 뒤 E   무기 넣기"
	_shop_prompt.visible = not _shop_prompt.text.is_empty()
	_update_objective()


func _show_work() -> void:
	var actor := _player.character
	var model := actor.get_node("Model")
	var arcade := first_stores.arcade
	var parts := arcade.searching >= 0
	if first_stores.searching < 0 and not parts:
		_work.hide()
		model.rummage = -1.0
		return
	var target: Vector3
	var progress: float
	if parts:
		target = arcade.to_global(arcade.center(arcade.searching) + arcade.COUNTER)
		progress = 1.0 - arcade.remaining / arcade.DURATION
	else:
		target = Market.STALLS[first_stores.searching].at
		progress = 1.0 - first_stores.remaining / Market.SEARCH_TIME
	model.rummage = progress
	model.low_shelf = not parts
	_player.work_target = target
	_work.show_work(_camera.unproject_position(target + Vector3.UP * 1.55), progress, parts)


func _busy_hands() -> bool:
	return field.panel.active() or $Controls.side_width() > 0.0 or first_stores.searching >= 0 or first_stores.arcade.searching >= 0


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if map is ParkingLot and not _busy_hands() and _player.character.health.is_alive():
		field.fire()
		get_viewport().set_input_as_handled()


func _open_korea(baegun := false) -> void:
	if room.online() or has_node("KoreaExplorer"):
		return
	var explorer: CanvasLayer
	if baegun:
		explorer = preload("res://src/baegun/expedition.gd").new()
	else:
		explorer = preload("res://src/korea/explorer.gd").new()
	explorer.name = "KoreaExplorer"
	add_child(explorer)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.alt_pressed:
		return
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	var viewport := get_viewport()
	if code in [KEY_P, KEY_O] and not room.online():
		if map is ParkingLot and (_busy_hands() or map.patrol.detected or not _player.character.health.is_alive()):
			return
		viewport.set_input_as_handled()
		_open_korea(code==KEY_O)
		return
	if map is ParkingLot and field.key(code):
		viewport.set_input_as_handled()
		return
	if code==KEY_F10:
		sound.toggle_music()
		viewport.set_input_as_handled()
		return
	if code in [KEY_G,KEY_F7,KEY_F9]:
		sound.play(&"ui/select",null,-14.0)
	if map is ParkingLot:
		if not _practice.is_empty() and code in [KEY_F8, KEY_ESCAPE]:
			viewport.set_input_as_handled()
			restart()
			if code == KEY_F8:
				practice(_practice)
			else:
				_practice = ""
				building.save_path = Tenement.SAVE_PATH
			return
		if code == KEY_F8 and not building.entered and not map.patrol.detected:
			viewport.set_input_as_handled()
			practice("stairs")
			return
		if code in [KEY_SPACE, KEY_E] and (fight.queued or fight.punch.busy()):
			viewport.set_input_as_handled()
			return
		if building.handle(event, code):
			viewport.set_input_as_handled()
			return
	if code == KEY_SPACE and map is ParkingLot:
		if map.shove.request(_player.character, map.patrol):
			var life: Dictionary = first_stores.district.life
			life.fatigue = minf(1.0, life.fatigue + 0.045)
		viewport.set_input_as_handled()
		return
	if code == KEY_E and map is ParkingLot:
		var actor := _player.character
		if actor.health.is_alive() and not field.stopped(actor) and first_stores.searching < 0:
			if building.at_gate():
				building.toggle_gate()
			else:
				var result := first_stores.start(actor.position)
				if not result.is_empty():
					_combat_hud.announce(result)
				if first_stores.searching >= 0 or first_stores.arcade.searching >= 0:
					actor.disturbance.emit(actor.position, actor.WALK_RADIUS)
		viewport.set_input_as_handled()
		return
	if code == KEY_L and map is ParkingLot and not map.patrol.detected and _player.character.health.is_alive():
		if building.read_slot():
			building._apply_slot()
		else:
			_combat_hud.announce("103동 기록을 읽을 수 없다.")
	elif event.keycode == KEY_F6:
		var names := MAPS.keys()
		enter_map(names[(names.find(map.name) + 1) % names.size()])
	elif event.keycode == KEY_F7 and map is ParkingLot:
		show_sight = not show_sight
		map.patrol.show_sight(show_sight)
	elif event.physical_keycode == KEY_G and not event.ctrl_pressed and not event.meta_pressed:
		var levels := DIFFICULTY_NAMES.keys()
		difficulty = levels[(levels.find(difficulty) + 1) % levels.size()]
		_combat_hud.announce("난이도 " + DIFFICULTY_NAMES[difficulty])
	elif event.keycode == KEY_F9:
		_camera.set_shake(not _camera.shake_enabled)
		_combat_hud.announce("화면 흔들림 " + ("켬" if _camera.shake_enabled else "끔"))
	elif event.physical_keycode == KEY_R:
		restart()
	else:
		return
	get_viewport().set_input_as_handled()


## 맵을 새로 열고 조종 중인 인물을 시작점에 세운다
func enter_map(id: StringName) -> void:
	if map != null:
		if is_instance_valid(building):
			remove_child(building)
			building.queue_free()
			building = null
		_work.hide()
		_player.character.get_node("Model").rummage = -1.0
		remove_child(map)
		map.queue_free()
	var settings: Dictionary = MAPS[id]
	map = settings.scene.instantiate()
	map.name = id
	add_child(map)
	_shop_prompt.text = ""
	if map is ParkingLot:
		first_stores = Market.new()
		first_stores.district = District.new()
		map.add_child(first_stores)
		building = Tenement.new()
		building.main = self
		building.market = first_stores
		add_child(building)
		field.attach()
		map.patrol.watch(_player.character)
		_player.character.footstep.connect(map.footsteps.play_step)
		map.footsteps.stepped.connect(_player_step)
		map.crew.watch(_player.character)
		map.configure_listener(_player.character)
		map.patrol.show_sight(show_sight)
		map.patrol.difficulty = difficulty
		# 맵마다 한 번만 잇는다. 연결은 맵과 함께 사라진다
		map.passed_by.connect(_on_passed_by)
	_camera.adaptive = map is ParkingLot
	_camera.set_view(settings.yaw, settings.pitch, settings.distance)
	restart()


## 지금 맵의 시작점으로 돌아간다. 외형과 장비는 바꾸지 않는다
func restart() -> void:
	fight = preload("res://src/combat/brawl.gd").new()
	sound.reset_world()
	field.reset()
	var character := _player.character
	var start: Vector3 = map.start.global_position if map is ParkingLot else Vector3.ZERO
	character.global_transform = Transform3D(Basis.IDENTITY, start)
	character.revive()
	character.reset_physics_interpolation()
	_camera.snap()
	arrived = false
	arrived_unseen = false
	if map is ParkingLot:
		var world := District.new()
		world.start(randi())
		building.reset_world(world)
		_player.character.get_node("Model").rummage = -1.0
		_work.hide()
		_shop_prompt.text = ""
		$Controls.show()
		$Controls.set_process_unhandled_key_input(true)
		map.patrol.reset()
		map.crew.reset()
		map.footsteps.reset()
		map.clear_shots()
		map.shove.cooldown = 0.0
	_combat_hud.reset()
	_alert_hud.reset()
	_hud.reset()
	_hud.visible = map is ParkingLot
	_alert_hud.visible = map is ParkingLot
	_update_objective()


func _player_step(at:Vector3,running:bool)->void:
	if not running:
		return
	var worn:Dictionary=_player.character.get_node("Model").wardrobe.worn
	sound.gear(at,true,not worn.get("vest","").is_empty() or not worn.get("back","").is_empty())


func _update_objective() -> void:
	if not map is ParkingLot:
		return
	var at := _player.character.global_position
	var alive := _player.character.health.is_alive()
	if building.inside:
		var gate_check: Checkpoint = map.patrol.checkpoint
		_player.character.set_hands_up(
			alive and gate_check.subject == _player.character and gate_check.phase == Checkpoint.Phase.INSPECT
		)
		arrived = false
		map.entry_ring.hide()
		return
	if not building.entered and not arrived and alive and map.is_at_door(at):
		arrived = true
		arrived_unseen = not map.patrol.detected
	elif arrived and not map.is_at_door(at):
		arrived = false
	var offset: Vector3 = map.to_door(at)
	_hud.show_objective(offset.length(), _on_screen(offset), arrived)
	var risk := 0.0
	var check: Checkpoint = map.patrol.checkpoint
	var phase := check.phase if check.subject == _player.character else Checkpoint.Phase.IDLE
	_player.character.set_hands_up(alive and phase == Checkpoint.Phase.INSPECT)
	if not alive:
		_alert_hud.show_down(building.entered,field.shared.client())
	else:
		var threats: Array[Dictionary] = map.patrol.threats()
		for team in field.watch.squads:
			if team.visible:
				threats.append_array(team.threats())
		for threat in threats:
			threat.toward = _on_screen(threat.at - at)
			# 방향을 표시해도 되는 군인만 경계도에 반영한다. 조준 직전에 다시 0이 되지 않는다.
			risk = maxf(risk, threat.amount if threat.kind == Patrol.Threat.WATCHED else 1.0)
		_alert_hud.show_threats(threats, phase, check.indicator())
	var remaining := offset.length() - ParkingLot.ARRIVAL_DISTANCE
	var span: float = map.to_door(map.start.global_position).length() - ParkingLot.ARRIVAL_DISTANCE
	var active := alive and not arrived and not first_stores.indoors(at)
	map.entry_ring.visible = active
	_hud.show_route(1.0 - clampf(remaining / maxf(span, 0.01), 0.0, 1.0), risk, active)


## 카메라가 보는 평면에 눕힌 방향 (오른쪽 +X, 아래 +Y). 표시가 화면에서 그쪽을 가리키게 한다
func _on_screen(offset: Vector3) -> Vector2:
	var seen := _camera.global_basis.inverse() * offset
	return Vector2(seen.x, -seen.y)


## 이 화면의 주인공이 맞았을 때만 화면이 반응한다. 몸의 움찔은 인물이 스스로 한다
func _on_hurt(amount: float, direction: Vector3) -> void:
	fight.cancel()
	field.panel.close()
	if is_instance_valid(field.guns):
		field.guns.reloads.erase(_player.character)
	if is_instance_valid(first_stores):
		first_stores.searching = -1
		first_stores.arcade.searching = -1
	_camera.jolt(direction, clampf(amount / 30.0, 0.4, 1.0))
	_combat_hud.show_hit(_on_screen(-direction))


## 총알이 몸 곁을 스쳤다. 스친 쪽만 알리고 쏜 사람의 방향은 알려 주지 않는다
func _on_passed_by(point: Vector3, distance: float) -> void:
	var character := _player.character
	if character.health.safe or not character.health.is_alive():
		return
	# 발밑에서 잰 높이가 섞이면 늘 위쪽을 가리키므로 바닥에 눕혀서 본다
	var side := point - character.global_position
	side.y = 0.0
	_combat_hud.show_near_miss(_on_screen(side), 1.0 - distance / ParkingLot.PASS_DISTANCE)
	# 방금 맞은 화면 반응을 약한 움찔로 덮지 않는다
	if (
		distance <= TWITCH_DISTANCE
		and _camera.shake_enabled
		and not _combat_hud.is_hurting()
		and not side.is_zero_approx()
	):
		_camera.jolt(-side.normalized(), TWITCH)
