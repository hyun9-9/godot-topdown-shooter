extends Node3D
## 층별 주민, 세대 상호작용과 저장. 본편에서는 Tenement가 이 동작을 거리와 연결한다.

const Cue := preload("res://src/audio/cue.gd")
const Sweep := preload("res://src/neighborhood/sweep.gd")
const QuarterCamera := preload("res://src/player/quarter_camera.gd")
const WARNING := 25.0
const Landing := preload("res://src/neighborhood/landing.gd")
const District := preload("res://src/neighborhood/district.gd")
const PlainLabel := preload("res://src/ui/plain_label.gd")
const Character := preload("res://src/character/character.gd")
const Relative := preload("res://src/neighborhood/relative.gd")
const Rig := preload("res://src/character/civilian_model.tscn")
const Model := preload("res://src/character/civilian_model.gd")
const SPAWN := Vector3(0, 0, 1.85)
const UP := Vector3(-5.11, 0, 0)
const DOWN := Vector3(-2.71, 0, 0)
const EXIT := Vector3(0, 0, 3.25)
const DOOR := Vector3(2.475, 0, 0.36)
const TABLE := Vector3(3.48, 0, -2.68)
const BED := Vector3(0.38, 0, -2.58)
const CUPBOARD := Vector3(5.96, 0, -2.55)
const RADIO := Vector3(0, 0, -2.6)
const PROMPTS := {
	"kin": "가족과 대화",
	"door": "현관문",
	"sleep": "침대에서 1분 휴식",
	"search": "찬장 수색",
	"note": "식탁의 쪽지 읽기",
	"council": "주민 회의",
	"radio": "옥상 무전기",
	"bag": "남은 소지품 확인",
	"visitor": "피난민과 물물교환",
	"lobby": "공동현관",
}
const SAVE_PATH := "user://block_103_preview.save"

var save_path := SAVE_PATH
var quiet_save:=false
var save_ok:=false
var _loaded := {}
var district := District.new()
var level := 1
var landing: Landing
var _message := ""
var _timer := 0.0
var _expanded := false
@onready var _canvas := CanvasLayer.new()
var _visitor: Node3D
var _alert: CanvasLayer
var _combat: CanvasLayer
@onready var _top := PlainLabel.new("", 12)
@onready var _prompt := PlainLabel.new("", 13, Color("ffe6b3"))
@onready var _notice := PlainLabel.new("", 13, Color("acf0ce"))
@onready var _guide := PlainLabel.new("", 12)
var _wound := 0.0
var _figures: Array[Node3D] = []
var _family: Array[Node] = []
var _selected := ""
var _body: Dictionary
var arrival := {}
var continuing := false
var entry_floor := 1
var resident: Character
var sweep: Sweep
var camera: QuarterCamera


func _ready() -> void:
	resident = $Resident
	camera = $Camera
	sweep = $Sweep
	_alert = $Alert
	_combat = $Combat
	if _loaded.is_empty() and not continuing:
		district.start(randi())
	resident.health.recovery_rate = 0.0
	_setup_hud()
	resident.health.died.connect(_died)
	resident.health.hurt.connect(_hurt)
	sweep.listen(resident)
	sweep.passed_by.connect(_passed_by)
	_start()


func _setup_hud() -> void:
	add_child(_canvas)
	for label in [_top, _prompt, _notice, _guide]:
		_canvas.add_child(label)
	for label in [_top, _prompt, _notice]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_top.position.y = 16
	_notice.position.y = 43
	_guide.position = Vector2(18, 76)
	_guide.add_theme_constant_override("outline_size", 4)


func _start() -> void:
	if not _loaded.is_empty():
		_apply_slot()
		return
	show_floor(entry_floor, SPAWN)
	if not arrival.is_empty():
		resident.health.current = arrival.hp
		sweep.shove.cooldown = arrival.get("cooldown", 0.0)
		resident.limp = arrival.get("limp", 0.0)
		resident.limp_side = arrival.get("limp_side", 0.0)
		resident.pain = arrival.get("pain", 0.0)
		_dress(resident.get_node("Model"), arrival)
	elif continuing:
		_reborn_clothes()
	if continuing and not arrival.get("first", false):
		_say("새 가족의 소식을 찾아보자." if arrival.is_empty() else "103동 복귀    K 저장")
	else:
		_say("301호에서 가족 찾기     F1  도움말")


func _reborn_clothes() -> void:
	resident.get_node("Model").set_appearance("male" if district.life.id % 2 == 1 else "female", "normal")
	resident.get_node("Model").wardrobe.wear_set("civilian")


func appearance() -> Dictionary:
	var model := resident.get_node("Model")
	return {
		"hp": resident.health.current,
		"cooldown": sweep.shove.cooldown,
		"sex": model.current_sex,
		"build": model.current_build,
		"worn": model.wardrobe.worn.duplicate(),
		"limp": resident.limp,
		"limp_side": resident.limp_side,
		"pain": resident.pain
	}


func show_floor(target: int, at: Vector3) -> void:
	if landing != null:
		sweep.leave()
		_alert.reset()
		_combat.reset()
		remove_child(landing)
		landing.queue_free()
	level = clampi(target, 1, Landing.ROOF)
	landing = Landing.new()
	add_child(landing)
	var room: Dictionary = district.rooms.get(level, {})
	landing.build(level, room.get("open", false), room.get("taken", false))
	resident.position = at
	resident.velocity = Vector3.ZERO
	resident.reset_physics_interpolation()
	$Camera.snap()
	_show_people()
	sweep.follow(district, level, landing)
	_selected = _near()


func _show_people() -> void:
	_visitor_at_table()
	for item in _figures:
		if is_instance_valid(item) and item.get_parent() == landing:
			item.queue_free()
	_figures.clear()
	for corpse in district.bodies:
		if corpse.level == level:
			var figure := Rig.instantiate()
			landing.add_child(figure)
			figure.position = corpse.pos
			_dress(figure, corpse)
			figure.fall(Vector3.LEFT, 0.0)
			figure.animate(Vector3.ZERO, false, 0.0, 2.0)
			_figures.append(figure)
	_family = []
	_sync_family(0.0, true)


func _sync_family(delta: float, rebuild := false) -> void:
	if is_instance_valid(_visitor) != (level == 2 and district.arrivals.available(district)):
		_visitor_at_table()
		rebuild = true
	var present: Array[int] = []
	for i in range(district.people.size() - 1, -1, -1):
		var person := district.people[i]
		if person.alive and district.family_floor(person) == level:
			present.append(person.owner)
			if present.size() == 3:
				break
	if present.size() != _family.size():
		rebuild = true
	if not rebuild:
		for i in present.size():
			if present[i] != _family[i].person_id:
				rebuild = true
				break
	if rebuild:
		for old in _family:
			_figures.erase(old)
			old.queue_free()
		_family = []
		for owner_id in present:
			var figure := Relative.new()
			landing.add_child(figure)
			figure.settle(_seat(_family.size()), owner_id)
			_figures.append(figure)
			_family.append(figure)
		var civilians := _family.duplicate()
		if is_instance_valid(_visitor):
			civilians.append(_visitor)
		sweep.set_family(civilians)
	var alarm := _until_attack() <= WARNING or district.raid_level() > 0
	if is_instance_valid(_visitor):
		_visitor.wait_at_table(delta)
	for figure: Relative in _family:
		figure.sync(district, alarm, 0.0 if rebuild else delta)


func _seat(index: int) -> Vector3:
	return Vector3(5.8 - index * 1.12, 0, 2.65)


func _local() -> Vector3:
	return landing.to_local(resident.global_position)


func _near() -> String:
	var pos := _local()
	for body in district.bodies:
		if body.level == level and body.pos.distance_to(pos) < 1.2 and District.has_loot(body):
			_body = body
			return "bag"
	var kin: Dictionary = district.people.back()
	if (
		kin.alive
		and not district.family_moving(kin)
		and district.family_floor(kin) == level
		and not _family.is_empty()
		and _family[0].can_talk()
		and resident.global_position.distance_to(_family[0].global_position) < 1.3
	):
		return "kin"
	if level == Landing.ROOF:
		if pos.distance_to(RADIO) < 1.7:
			return "radio"
	else:
		if pos.distance_to(DOOR) < 1.22:
			return "door"
		if pos.z < 0.0 and pos.x > -0.7:
			if pos.distance_to(BED) < 1.70:
				return "sleep"
			if pos.distance_to(CUPBOARD) < 1.48:
				return "search"
			if level == 2 and is_instance_valid(_visitor) and _visitor.can_talk() and pos.distance_to(TABLE) < 1.65:
				return "visitor"
			if level in [1, 3] and pos.distance_to(TABLE) < 1.50:
				return "note" if level == 3 else "council"
	return ""


func _say(message: String) -> void:
	_message = message
	_timer = 3.5


func _visitor_at_table() -> void:
	if is_instance_valid(_visitor):
		_visitor.queue_free()
	_visitor = null
	if level != 2 or not district.arrivals.available(district):
		return
	_visitor = Relative.new()
	landing.add_child(_visitor)
	_visitor.meet(Vector3(4.65, 0, -2.64), district.attacks % 2 == 1)


func _act() -> void:
	var room: Dictionary = district.rooms.get(level, {})
	match _near():
		"visitor":
			_say(district.arrivals.help(district))
			_sync_family(0.0, true)
		"door":
			var pos := _local()
			if (room.open and absf(pos.z - DOOR.z) < 0.41) or (not room.open and pos.x < 2.24 and pos.z < 0):
				_say("문에서 한 걸음 떨어지자.")
				return
			if not sweep.door_clear():
				_say("문이 걸렸다.")
				return
			room.open = not room.open
			landing.move_door(room.open)
			sweep.impact_marks.move_with(landing.door)
			sweep.refresh_door(room.open)
			Cue.play(self,&"door/open" if room.open else &"door/close",landing.to_global(DOOR))
		"kin":
			var kin: Dictionary = district.people.back()
			district.life.known = true
			if level == 1:
				_say("“여기 모인 사람들과 함께 지낼게.”")
			else:
				district.order_evacuation(kin, 1)
				_sync_family(0.0)
				_say("“먼저 1층으로 내려갈게. 회의는 101호야.”")
		"note":
			Cue.play(self,&"ui/select",null,-16.0)
			_say(district.family_note())
		"search":
			if not room.taken:
				Cue.play(self,&"items/search",resident.global_position)
			var msg := district.search(level)
			landing.collect()
			_say(msg)
		"council":
			_say(district.organize())
		"radio":
			if district.party.leader == district.life.id:
				_say("방위대 4 복속 5 흡수 8 재건    구청 6 복속 7 흡수 9 재건")
			else:
				_say("101호에서 대표를 정해야 한다.")
		"bag":
			Cue.play(self,&"items/search",resident.global_position)
			_say(district.recover(_body))
		"sleep":
			if district.life.bleeding:
				_say("지혈부터 해야 한다.")
				return
			var rest := minf(60.0, _until_attack() - WARNING)
			if district.raid_level() > 0 or rest <= 0.0:
				_say("밖이 조용해져야 쉴 수 있다.")
				return
			district.life.fatigue = maxf(0.0, district.life.fatigue - 0.55 * rest / 60.0)
			resident.health.current = minf(100.0, resident.health.current + 15.0 * rest / 60.0)
			if rest >= 12.0:
				resident.restore_stamina()
			_say("잠시 눈을 붙였다." if rest >= 60.0 else "경보에 잠이 깼다.")
			_advance(rest)
			District.Medicine.tick(resident,district.life,rest)
			# 건너뛴 시간만큼 부상도 쉬게 한다. 자는 동안 굶어 숨졌다면 건드리지 않는다.
			if resident.health.is_alive():
				resident.rest_injury(rest)


func _until_attack() -> float:
	return (district.attacks + 1) * District.PERIOD - district.clock


func _screen(direction: Vector3) -> Vector2:
	var projected := camera.global_basis.inverse() * direction
	return Vector2(projected.x, -projected.y)


func _hurt(damage: float, direction: Vector3) -> void:
	_bleed(damage, direction)
	_combat.show_hit(_screen(-direction))
	camera.jolt(direction, clampf(damage / 30.0, 0.4, 1.0))


## 직접 맞은 순간에만 출혈을 시작한다. 출혈로 깎이는 체력은 hurt를 내지 않아 다시 들어오지 않는다.
func _bleed(_damage: float, _direction: Vector3) -> void:
	if resident.health.is_alive():
		district.life.bleeding = true
		District.Medicine.Wounds.hit(district.life,resident.wound_part(),_damage)
	_sync_condition()


func _passed_by(at: Vector3, distance: float) -> void:
	var way := (at - resident.global_position) * Vector3(1, 0, 1)
	if not resident.health.is_alive() or way.is_zero_approx():
		return
	_combat.show_near_miss(_screen(way), 1.0 - distance / Sweep.PASS_DISTANCE)
	if distance <= 0.45 and not _combat.is_hurting():
		camera.jolt(-way.normalized(), 0.12)


func _threats() -> void:
	var found: Array[Dictionary] = []
	if sweep.patrol != null and resident.health.is_alive():
		found = sweep.patrol.threats()
		for threat in found:
			threat.toward = _screen(threat.at - resident.global_position)
	_alert.show_threats(found)


func _advance(seconds: float) -> void:
	var previous := district.attacks
	var was_empty: bool = district.rooms.has(level) and district.rooms[level].taken
	var loss := district.advance(seconds, level == Landing.ROOF, resident.state == Character.State.RUN)
	if previous != district.attacks:
		_say(district.history.back())
		if was_empty and not district.rooms[level].taken:
			landing.restock()
		_show_people()
	_drain(loss)


## 실내, 거리와 첫 진입 전의 손실을 한곳에 쌓고, 1이 찰 때마다 정수만큼만 체력을 깎는다.
func _drain(loss: float) -> void:
	_wound += loss
	if _wound >= 1.0:
		var damage := floorf(_wound)
		_wound -= damage
		resident.health.apply(damage, Vector3.FORWARD, false)


func _sync_condition() -> void:
	# 장기 생존 지표는 동네에, 짧은 운동과 회복 판정은 각 인물에 둔다.
	resident.fatigue = district.life.fatigue
	resident.thirst = district.life.thirst
	# 출혈은 동네 기록을 그대로 비춘다. 숨진 인물에게는 다시 켜지 않는다.
	resident.bleeding = district.life.bleeding and not district.life.dead and resident.health.is_alive()


## 모든 장소에서 함께 쓰는 소지품 사용. 지혈은 출혈만 멈추고 체력, 통증과 절뚝임은 그대로 둔다.
func _use(item: String) -> String:
	var before:int=district.life.get(item,0)
	var message := district.use(item)
	if item=="bandage" and district.life.bandage<before:District.Medicine.Wounds.treat(district.life,item)
	_sync_condition()
	return message


func _physics_process(delta: float) -> void:
	_sync_condition()
	if not district.life.dead:
		_advance(delta)
	_sync_family(delta)
	sweep.follow(district, level, landing)
	_selected = _near()


func _died(_way: Vector3) -> void:
	district.die(level, _local())
	resident.bleeding = false
	var body: Dictionary = district.bodies.back()
	body.sex = resident.get_node("Model").current_sex
	body.build = resident.get_node("Model").current_build
	body.worn = resident.get_node("Model").wardrobe.worn.duplicate()
	_timer = 0.0


func _process(delta: float) -> void:
	landing.reveal_resident(resident.global_position)
	_threats()
	_timer = maxf(_timer - delta, 0.0)
	var h := district.life
	var phase := "옥상" if level == Landing.ROOF else "%d층" % level
	var risks := ""
	if h.bleeding:
		risks += "   출혈"
	if h.hunger > 0.75:
		risks += "   허기"
	if h.thirst > 0.75:
		risks += "   갈증"
	if h.fatigue > 0.75:
		risks += "   피로"
	if h.warmth < 0.25:
		risks += "   추위"
	var active := district.raid_level() > 0
	landing.warn(district.raid_remaining() if active else _until_attack(), active)
	if active:
		risks += "   건물 수색 중"
	elif _until_attack() <= WARNING:
		risks += "   외부군 접근   %ds" % ceili(_until_attack())
	_top.text = "103동    %s%s" % [phase, risks]
	_notice.text = _message if _timer > 0 else ""
	_prompt.position.y = get_viewport().get_visible_rect().size.y - 60
	_prompt.text = "E   " + PROMPTS[_selected] if PROMPTS.has(_selected) else ""
	if _selected == "visitor":
		_prompt.text = "E   " + district.arrivals.request(district)
	elif _selected == "council":
		_prompt.text += "     B   방어선 보수"
	if _selected == "sleep" and (active or _until_attack() <= WARNING or h.bleeding):
		_prompt.text = ""
	if h.dead:
		_prompt.text = "새 주민    R  1층     2  2층     5  5층"
	_guide.visible = _expanded
	if _expanded:
		_guide.scale = Vector2.ONE * clampf((get_viewport().get_visible_rect().size.y - 150.0) / 338.0, 0.38, 1.0)
		_guide.text = (
			(
				"좌클릭   공격    Space   밀치기·밟기\nI  가방    R  장전    H  투척    M  지도    F5  세력\n301호 식탁   가족 소식\n101호 식탁   주민 회의\n옥상 무전기   협상\n\n"
				+ "체력  %d    허기  %d    갈증  %d\n피로  %d    통증  %d    체온  %d\n\n"
				+ "1   통조림  %d    2   식수  %d    3   붕대  %d\n\n"
				+ "자치회  %d명    비축  %d    방어선  %d/3\n방위대  %s    구청  %s\n\n"
				+ "K  저장     L  불러오기     F1  닫기"
			)
			% [
				resident.health.current,
				h.hunger * 100,
				h.thirst * 100,
				h.fatigue * 100,
				resident.pain * 100,
				h.warmth * 100,
				h.food,
				h.water,
				h.bandage,
				district.party.members,
				district.party.stock,
				district.integrity,
				district.relations["방위대"],
				district.relations["구청"]
			]
		)
		_guide.text += "\n부품 %d    정착 %d명    101호 B 보수" % [h.parts, district.arrivals.settled]
		if district.arrivals.available(district):
			_guide.text += "\n201호   물자를 찾는 피난민"
		if h.known:
			var kin: Dictionary = district.people.back()
			_guide.text += "\n가족   "
			if kin.alive:
				_guide.text += "%d층  " % district.family_floor(kin)
				_guide.text += "대피 중" if district.family_moving(kin) else ("자치회" if kin.joined else "대기 중")
			else:
				_guide.text += "사망"
		if not district.history.is_empty():
			_guide.text += "\n" + district.history.back()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.alt_pressed:
		return
	var viewport := get_viewport()
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	if code == KEY_F1:
		_expanded = not _expanded
		Cue.play(self,&"ui/click",null,-15.0)
	elif code == KEY_F9:
		camera.set_shake(not camera.shake_enabled)
		_say("화면 흔들림 " + ("켬" if camera.shake_enabled else "끔"))
	elif district.life.dead:
		if code in [KEY_R, KEY_2, KEY_5]:
			district.rebirth()
			resident.revive()
			_reborn_clothes()
			sweep.shove.cooldown = 0.0
			_wound = 0.0
			show_floor(1 if code == KEY_R else code - KEY_0, SPAWN)
			_say("새 가족의 소식을 찾아보자.")
	elif code == KEY_SPACE:
		if sweep.shove.request(resident, sweep.patrol):
			district.life.fatigue = minf(1.0, district.life.fatigue + 0.045)
	elif code == KEY_E:
		_act()
	elif code in [KEY_1, KEY_2, KEY_3]:
		var item:String=District.SUPPLIES[code-KEY_1]
		var before:int=district.life[item]
		_say(_use(item))
		Cue.play(self,&"ui/confirm" if district.life[item]<before else &"ui/cancel",null,-14.0)
	elif code in [KEY_4, KEY_5, KEY_6, KEY_7] and _near() == "radio":
		_say(district.negotiate("방위대" if code < KEY_6 else "구청", code in [KEY_5, KEY_7]))
	elif code == KEY_B and _near() == "council":
		_say(district.fortify())
	elif code in [KEY_8, KEY_9] and _near() == "radio":
		_say(district.rebuild("방위대" if code == KEY_8 else "구청"))
	elif code == KEY_K:
		_save()
	elif code == KEY_L:
		_load_game()
	else:
		return
	viewport.set_input_as_handled()


## 독립 층 연습 장면에는 거리 인물이 없다.
func _combat_snapshot() -> Dictionary:
	return {}


func _valid_combat(data: Variant, _world: District) -> bool:
	return preload("res://src/combat/aftermath.gd").valid(data, _world)


func _save_location() -> Dictionary:
	return {"level": level, "position": _local()}


func _save() -> void:
	save_ok=false
	var temp := save_path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		_say("저장 실패")
		return
	var model := resident.get_node("Model")
	var location := _save_location()
	var ok := file.store_var(
		{
			"district": district.snapshot(),
			"combat": _combat_snapshot(),
			"sweep": sweep.snapshot(district),
			"difficulty": sweep.difficulty,
			"level": location.level,
			"position": location.position,
			"street": location.get("street", false),
			"hp": resident.health.current,
			"wound": _wound,
			"cooldown": sweep.shove.cooldown,
			"stamina": resident.stamina,
			"recovery_wait": resident.recovery_wait(),
			"exhausted": resident.exhausted,
			"breath_load": resident.breath_load,
			"breath_phase": resident.breath_phase,
			"limp": resident.limp,
			"limp_side": resident.limp_side,
			"pain": resident.pain,
			"sex": model.current_sex,
			"build": model.current_build,
			"worn": model.wardrobe.worn
		}
	)
	file.close()
	if (
		not ok
		or not _read_checked(temp,false)
		or (
			DirAccess.rename_absolute(
				ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(save_path)
			)
			!= OK
		)
	):
		_say("저장 실패")
		return
	save_ok=true
	if quiet_save:return
	Cue.play(self,&"ui/confirm",null,-14.0)
	_say("103동 기록 저장")


func _valid_slot(data: Dictionary) -> bool:
	if not data.has_all(["district", "level", "position", "hp", "wound", "sex", "build"]):
		return false
	if not data.district is Dictionary or not data.level is int or data.level < 1 or data.level > Landing.ROOF:
		return false
	if not data.position is Vector3 or not data.position.is_finite():
		return false
	var pos: Vector3 = data.position
	if not data.get("street", false) is bool:
		return false
	if data.get("street", false):
		var east := Rect2(41,17,240,141).has_point(Vector2(pos.x,pos.z))
		if data.level != 1 or not has_method("at_gate"):
			return false
		if not District.Region.valid(pos) and absf(pos.y) > (18.0 if east else 0.5):
			return false
		if not (east or District.Region.valid(pos) or Rect2(-19.1,-14.65,38.2,31.65).has_point(Vector2(pos.x,pos.z)) or Rect2(-41,16.4,82,141.6).has_point(Vector2(pos.x,pos.z)) or Rect2(-26,-12,10,24).has_point(Vector2(pos.x,pos.z))):
			return false
	elif absf(pos.x) > 6.8 or absf(pos.z) > 4.4 or absf(pos.y) > 0.5:
		return false
	if not data.hp is float or not (data.hp > 0.0 and data.hp <= 100.0):
		return false
	if not data.wound is float or not (data.wound >= 0.0 and data.wound < 1.0):
		return false
	var rest: Variant = data.get("cooldown", 0.0)
	if not rest is float or not is_finite(rest) or rest < 0 or rest > preload("res://src/combat/shove.gd").INTERVAL:
		return false
	var wait: Variant = data.get("recovery_wait", 0.0)
	if not wait is float or not (wait >= 0.0 and wait <= Character.RECOVERY_DELAY):
		return false
	if not data.get("exhausted", false) is bool:
		return false
	# 통증처럼 이전 저장본에 없는 값은 통과시킨다.
	for field in ["limp", "limp_side", "pain", "stamina", "breath_load", "breath_phase"]:
		var value: Variant = data.get(field, 0.0)
		if (
			not value is float
			or not is_finite(value)
			or value > 1.0
			or value < (-1.0 if field == "limp_side" else 0.0)
		):
			return false
	return _valid_outfit(data)


func _valid_outfit(person: Dictionary) -> bool:
	if (
		person.get("sex") not in Model.SEXES
		or person.get("build") not in Model.BUILDS
		or not person.get("worn") is Dictionary
	):
		return false
	var catalog: Dictionary = Model.Wardrobe.Catalog.get_meta("items")
	for slot in person.worn:
		var item: Variant = person.worn[slot]
		if not item is String or not catalog.has(item) or catalog[item].slot != slot:
			return false
	return true


func _dress(model: Model, person: Dictionary) -> void:
	model.set_appearance(person.sex, person.build)
	var wardrobe := model.wardrobe
	for slot in wardrobe.worn.keys():
		if not person.worn.has(slot):
			wardrobe.take_off(slot)
	for entry in wardrobe.slots:
		if person.worn.has(entry.id) and wardrobe.worn.get(entry.id) != person.worn[entry.id]:
			wardrobe.wear(person.worn[entry.id])


## 현재 세계에 반영하기 전 저장 슬롯 전체를 확인한다.
func read_slot() -> bool:
	var copy:=save_path+".lan"
	var backup:=FileAccess.file_exists(copy)
	var newer:=backup and (not FileAccess.file_exists(save_path) or FileAccess.get_modified_time(copy)>FileAccess.get_modified_time(save_path))
	if newer and _read_checked(copy):return true
	if _read_checked(save_path):return true
	return backup and not newer and _read_checked(copy)

func _read_checked(path:String,apply:=true) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var data: Variant = file.get_var(false)
	var restored := District.new()
	if not data is Dictionary or not _valid_slot(data) or not restored.restore(data.district) or restored.life.dead:
		return false
	if not _valid_combat(data.get("combat", {}), restored):
		return false
	var saved_sweep: Variant = data.get("sweep", {})
	if not saved_sweep is Dictionary or not Sweep.valid(saved_sweep, restored):
		return false
	var saved_skill: Variant = data.get("difficulty", Sweep.Patrol.Difficulty.NORMAL)
	if not saved_skill is int or not Sweep.Patrol.SKILLS.has(saved_skill):
		return false
	for body in restored.bodies:
		if not _valid_outfit(body):
			return false
	if apply:
		district = restored
		_loaded = data
	return true


func _load_game() -> void:
	if read_slot():
		_apply_slot()
	else:
		_say("불러올 수 있는 기록이 없다.")


func _apply_slot() -> void:
	resident.revive()
	_dress(resident.get_node("Model"), _loaded)
	resident.health.current = _loaded.hp
	_sync_condition()
	resident.limp = _loaded.get("limp", 0.0)
	resident.limp_side = _loaded.get("limp_side", 0.0)
	# 통증을 읽고 절뚝이는 자세까지 갱신하므로 절뚝임을 넣은 뒤에 부른다.
	resident.load_stamina(_loaded)
	sweep.shove.cooldown = _loaded.get("cooldown", 0.0)
	_wound = _loaded.wound
	sweep.restore(_loaded.get("sweep", {}))
	sweep.difficulty = _loaded.get("difficulty", sweep.difficulty)
	show_floor(_loaded.level, _loaded.position)
	_loaded = {}
	Cue.play(self,&"ui/confirm",null,-14.0)
	_say("저장한 시점으로 돌아왔다.")
