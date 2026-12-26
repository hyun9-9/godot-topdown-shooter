extends Node3D
## 백운시 열아홉 거점에 사는 시민과 가족의 일자리. 방장과 솔로가 판정하고, 참가자는 receive()로 받은 기록만 보여 준다.
## 기록은 멀리 있어도 남고 몸은 사람 곁에만 세운다. 자리는 방장이 벽을 확인해 고른 뒤 기록과 함께 보낸다.
## 공습 경보나 교전을 피해 자리를 비운 동안의 걸음은 refuge.gd가 맡는다.

const Community := preload("res://src/baegun/community.gd")
const Campaign := preload("res://src/neighborhood/campaign.gd")
const Addresses := preload("res://src/baegun/addresses.gd")
const Refuge := preload("res://src/baegun/refuge.gd")
const OPS: Array[String] = [
	"talk", "trade", "gift", "rumor", "aid", "deliver", "hire", "move",
	"kin_talk", "kin_job", "kin_share", "kin_move",
]
const FORMAT := 1
const SITES := 19
## 거점마다 처음 사는 사람 수. 시민 번호를 이 수로 나눈 몫이 태어난 거점, 나머지가 직업 차례다.
const PER := 3
const COUNT := SITES * PER
const GOODS: Array[String] = ["food", "water", "bandage", "parts"]
const REACH := 2.3
const NEAR := 62.0
const FAR := 78.0
const PACE := 0.85
const STOCK := 3
const SAVINGS := 3
## 한 거점에 모여 살 수 있는 시민 수
const ROOMY := 5
## 숨진 시민의 빈집에 새 이웃이 들어오기까지의 정세 변화 횟수
const VACANCY := 2
## 신뢰. START에서 시작하고 WARY 아래는 거래를 거절한다. WARM부터 제값, CLOSE부터 단골 값이다.
const START := 35
const WARY := 20
const WARM := 45
const CLOSE := 70
## 신뢰를 기억하는 생존자 수와 한 정세 동안 표시를 남기는 생존자 수. 스냅샷을 16 KB 안에 묶는다.
const MEMORY := 48
const RECENT := 8
## 정세가 바뀔 때까지 한 번만 할 수 있는 일
const TALK := 1
const GIFT := 2
const RUMOR := 4
const AID := 8
const SEND := 16
## 시민 기록의 칸과 범위. bound는 떠날 거점, gone은 숨진 때의 정세, deals는 거래 횟수다.
const FIELDS: Array[String] = ["site", "hp", "stock", "gen", "org", "bound", "gone", "deals"]
const LOWS: Array[int] = [0, 0, 0, 0, -1, -1, 0, 0]
const HIGHS: Array[int] = [
	SITES - 1, 100, STOCK, Campaign.LIMIT, Campaign.SLOTS - 1, SITES - 1, Campaign.LIMIT, Campaign.LIMIT,
]
const TABLES: Array[String] = ["people", "spots", "ties", "lives", "done", "work", "live"]
const HEADINGS: Array[String] = ["동", "남동", "남", "남서", "서", "북서", "북", "북동"]
const BUILDS: Array[String] = ["normal", "slim", "chubby", "normal", "muscular", "slim", "heavy"]
const SURNAMES: Array[String] = [
	"김", "이", "최", "정", "강", "조", "윤", "장", "임", "한", "오", "서", "신", "권", "황", "안", "송", "류", "홍", "배",
]
const WOMEN: Array[String] = [
	"정례", "미숙", "은주", "서연", "지현", "수빈", "영자", "혜진", "다은", "순옥", "가영", "민지", "보람", "소라", "경희", "윤아",
]
const MEN: Array[String] = [
	"서준", "태호", "영수", "민석", "동혁", "성재", "병철", "준영", "기태", "상훈", "우진", "재만", "철민", "도윤", "광수", "현석",
]
## 거점의 용도 → 그곳에 사는 세 사람의 직업
const CREWS := {
	"home": ["elder", "water", "tailor"],
	"office": ["clerk", "cook", "radio"],
	"police": ["warden", "clerk", "cook"],
	"food": ["grocer", "water", "porter"],
	"parts": ["mechanic", "porter", "driver"],
	"med": ["nurse", "pharmacist", "cook"],
	"industrial": ["scrapper", "mechanic", "tailor"],
	"station": ["guide", "peddler", "refugee"],
	"rescue": ["rescuer", "nurse", "cook"],
	"army": ["porter", "tailor", "cook"],
}
## 거점의 용도 → 먼저 마음을 여는 출신(시민 0, 군인 1, 정치 2)
const FRIENDLY := {
	"home": 0, "office": 2, "police": 1, "food": 0, "parts": 0, "med": 0, "industrial": 0, "station": 0, "rescue": 1, "army": 1,
}
## 거점의 용도 → 가족이 맡는 일과 모아 두는 물자
const KIN_WORK := {
	"home": ["공동 급식 당번", "food"],
	"office": ["배급표 정리", "water"],
	"police": ["실종자 명단 정리", "bandage"],
	"food": ["시장 배급 보조", "food"],
	"parts": ["부품 분류", "parts"],
	"med": ["병동 보조", "bandage"],
	"industrial": ["재활용품 선별", "parts"],
	"station": ["대합실 안내", "water"],
	"rescue": ["대피소 운영", "food"],
	"army": ["세탁과 취사", "food"],
}
## gives는 내놓는 물건, wants는 받는 물건, topic은 소문의 갈래, work는 일터에서 손을 놀리는지다. any는 정세마다 바뀐다.
const JOBS := {
	"elder": {"title": "주민 대표", "shirt": "9a8f7f", "pants": "4b463f", "gear": [],
		"gives": "food", "wants": "bandage", "topic": "zone", "work": false,
		"lines": ["복도에서는 천천히 걸어 주게. 다들 발소리에 예민해.", "떠난 집 열쇠도 내가 맡아 두고 있네."]},
	"water": {"title": "급수 당번", "shirt": "7fa9b8", "pants": "3d4a52", "gear": ["basic_gloves"],
		"gives": "water", "wants": "parts", "topic": "goods", "work": true,
		"lines": ["물은 꼭 끓여 마셔. 배관이 낡았어.", "통을 들고 오면 순서대로 채워 줄게."]},
	"tailor": {"title": "수선공", "shirt": "b89ab0", "pants": "4a4252", "gear": [],
		"gives": "bandage", "wants": "food", "topic": "kin", "work": true,
		"lines": ["찢어진 옷도 삶으면 붕대가 돼.", "실이 모자라서 커튼을 풀어 쓰고 있어."]},
	"clerk": {"title": "기록 담당", "shirt": "a7b1bd", "pants": "2f3640", "gear": [],
		"gives": "water", "wants": "food", "topic": "power", "work": false,
		"lines": ["이름을 적어 둬야 나중에라도 찾을 수 있어요.", "젖은 서류부터 말리는 중이에요."]},
	"cook": {"title": "급식원", "shirt": "d9d2c0", "pants": "57534a", "gear": [],
		"gives": "food", "wants": "water", "topic": "kin", "work": true,
		"lines": ["국물이 묽어도 따뜻하면 버틸 만해.", "빈 그릇은 돌려줘. 설거지물도 아껴야 하거든."]},
	"radio": {"title": "통신 기사", "shirt": "6d7f6a", "pants": "33383a", "gear": ["belt"],
		"gives": "parts", "wants": "food", "topic": "threat", "work": false,
		"lines": ["잡음 사이로 가끔 말소리가 섞여 들어와.", "건전지가 떨어지면 귀가 먹은 거나 같아."]},
	"warden": {"title": "자율방범대원", "shirt": "39424e", "pants": "23272d", "gear": ["belt", "basic_gloves"],
		"gives": "bandage", "wants": "food", "topic": "danger", "work": false,
		"lines": ["순찰은 둘씩 돌아. 혼자 나간 사람이 안 돌아왔거든.", "문은 잠그고, 두드리면 이름부터 물어."]},
	"grocer": {"title": "식료품 상인", "shirt": "c7ccb2", "pants": "4c5a45", "gear": [],
		"gives": "food", "wants": "parts", "topic": "goods", "work": true,
		"lines": ["외상은 안 돼. 대신 단골은 덤을 챙겨 줄게.", "상한 것부터 골라내는 게 하루 일이야."]},
	"porter": {"title": "하역 인부", "shirt": "7b5138", "pants": "3b3a38", "gear": ["gloves", "pack"],
		"gives": "parts", "wants": "water", "topic": "goods", "work": true,
		"lines": ["짐은 무릎으로 들어야 해. 허리는 약도 없어.", "빈 상자도 땔감으로 바꿔 가는 사람이 있어."]},
	"mechanic": {"title": "정비공", "shirt": "34506b", "pants": "26364a", "gear": ["gloves", "boots"],
		"gives": "parts", "wants": "food", "topic": "power", "work": true,
		"lines": ["소리만 들어도 어디가 닳았는지 알아.", "맞는 볼트 하나가 없어서 세워 둔 차가 많아."]},
	"driver": {"title": "화물 기사", "shirt": "8a6f4d", "pants": "2d3138", "gear": ["belt", "boots"],
		"gives": "water", "wants": "parts", "topic": "threat", "work": false,
		"lines": ["차를 세울 때는 바로 빠질 방향으로 돌려 둬.", "기름 냄새가 나면 사람이 몰려. 조심해."]},
	"nurse": {"title": "간호사", "shirt": "e7ebe8", "pants": "a9c2c4", "gear": ["basic_gloves"],
		"gives": "bandage", "wants": "water", "topic": "kin", "work": false,
		"lines": ["상처는 먼저 누르고, 그다음에 감아요.", "열이 나는 사람은 따로 눕혀 주세요."]},
	"pharmacist": {"title": "약사", "shirt": "f0efe9", "pants": "3c4450", "gear": [],
		"gives": "bandage", "wants": "food", "topic": "goods", "work": false,
		"lines": ["이름을 모르는 약은 먹지 말고 가져와요.", "약장보다 붕대가 먼저 비어요."]},
	"scrapper": {"title": "회수 작업자", "shirt": "a3652f", "pants": "3f3b33", "gear": ["gloves", "boots"],
		"gives": "parts", "wants": "water", "topic": "goods", "work": true,
		"lines": ["장갑 없이는 아무것도 만지지 마.", "버린 냉장고 하나면 부품이 한 움큼 나와."]},
	"guide": {"title": "역무원", "shirt": "5b6472", "pants": "252b36", "gear": [],
		"gives": "water", "wants": "food", "topic": "threat", "work": false,
		"lines": ["기차는 안 와요. 그래도 시계는 맞춰 둡니다.", "대합실에서는 유리창에서 떨어져 누우세요."]},
	"peddler": {"title": "봇짐장수", "shirt": "8f7d3f", "pants": "3a352a", "gear": ["pack"],
		"gives": "any", "wants": "any", "topic": "goods", "work": false,
		"lines": ["오늘 있는 게 내일은 없어. 그게 장사야.", "짐이 무거우면 발걸음 소리도 커지는 법이지."]},
	"refugee": {"title": "피란민", "shirt": "86807a", "pants": "5a554f", "gear": ["pack"],
		"gives": "", "wants": "food", "topic": "danger", "work": false,
		"lines": ["사흘을 걸었어. 신발 밑창이 다 떨어졌네.", "돌아갈 집이 남았는지 모르겠어."]},
	"rescuer": {"title": "구조대원", "shirt": "c65a2e", "pants": "2b2f33", "gear": ["gloves", "boots", "belt"],
		"gives": "bandage", "wants": "parts", "topic": "danger", "work": false,
		"lines": ["무너진 곳에는 혼자 들어가지 마세요.", "소리가 들리면 먼저 멈추고 귀를 기울여요."]},
}

## 지금 서 있는 시민. 숨진 사람은 빠진다. 사격과 근접 판정에 쓴다.
var actors: Array[Node3D] = []
var refuge := Refuge.new()
var s
## 시민 번호 → 기록. 몸이 없어도 남는다.
var _people: Array[Dictionary] = []
## 시민 번호 → [일터 x, z, 쉬는 자리 x, z]. 백운시 로컬 m다.
var _spots := {}
## 생존자 번호 → 시민별 신뢰, 그 신뢰를 쌓은 생애의 가족 번호, 이번 정세에 한 일
var _ties := {}
var _lives := {}
var _done := {}
## 가족 번호 → [일하는 거점, 모은 수, 물자 번호, 옮겨 갈 거점]
var _work := {}
## 마지막으로 처리한 정세 변화
var _wave := -1
var _bodies := {}
var _waits := {} # 시민 번호 → 자리를 고를 시각. 막 깔린 벽이 물리 판정에 들어오길 기다린다.
var _pause := 0.0
var _guest := false


## 가족과 같은 인물 모델에 직업의 옷을 입힌다.
class Townsman extends "res://src/neighborhood/relative.gd":
	var goal := Vector3.ZERO
	var path := PackedFloat32Array()
	var generation := 0
	var along := 0.0 # 일터에서 쉬는 자리 쪽으로 온 거리(m)
	var chore := -1.0 # 손을 한 번 놀리는 진행. 쉬면 -1
	var away := false # 피신하거나 돌아오는 중
	var stray := Vector2.ZERO # 돌아온 자리와 일하던 길의 어긋남(m). 걸으면서 좁힌다

	func enter(sex: String, build: String, role: Dictionary) -> void:
		rotation.y = _facing
		_dress(sex, build, Color(role.shirt))
		for item: String in role.gear:
			_model.wardrobe.wear(item)
		var pants: MeshInstance3D = _model.wardrobe.parts.bottom
		pants.material_override.set_shader_parameter("tint", Color(role.pants))
		_model.low_shelf = true
		reset_physics_interpolation()

	## 이번 틱의 이동을 걸음으로 보인다. 지도 원점이 바뀐 틱에는 자리만 옮긴다.
	func _animate_step(_before: Vector3, progress: float, delta: float) -> void:
		var start := position
		position = goal
		if start.distance_to(goal) > 0.5:
			reset_physics_interpolation()
		_model.rummage = chore
		super(start, progress, delta)


func setup(survival) -> void:
	s = survival
	if get_parent() == null:
		s.walk.add_child(self)
	refuge.setup(s, self)
	if not s.walk.shifted.is_connected(_shifted):
		s.walk.shifted.connect(_shifted)
	restore({})


## 지도 원점이 옮겨져도 몸은 지도에서 있던 자리에 남는다.
func _shifted(offset: Vector3) -> void:
	for body: Townsman in _bodies.values():
		body.position -= offset
		body.goal -= offset
		body.reset_physics_interpolation()


## 방장과 참가자가 매 물리 틱 부른다.
func advance(delta: float) -> void:
	var guest: bool = s.link.client()
	if guest and not _guest:
		_reset()
	_guest = guest
	var people := _whereabouts()
	if not guest:
		_turn(people)
	var now: float = s.community.clock
	_pause = maxf(0.0, _pause - delta)
	actors.clear()
	for id in COUNT:
		var rec := _people[id]
		var body: Townsman = _bodies.get(id)
		if body != null and (body.generation != rec.gen or not _spots.has(id) or _spots[id] != body.path):
			_drop(id)
			body = null
		var gap := _gap(_anchor(id), people)
		if body == null:
			if rec.hp <= 0 or gap > NEAR:
				_waits.erase(id)
				if not guest:
					refuge.expire(id)
				# 떠나기로 한 시민은 두 거점 모두 보는 사람이 없을 때 옮긴다.
				if not guest and rec.bound >= 0 and gap > FAR and _gap(s.scene.access(rec.bound), people) > FAR:
					_settle(id, rec.bound)
				continue
			if now < _waits.get_or_add(id, now + 0.3) or _pause > 0.0 or (guest and not _spots.has(id)):
				continue
			body = _place(id)
			if body == null:
				_waits[id] = now + 15.0
				continue
			_pause = 0.1
		elif gap > FAR:
			_drop(id)
			continue
		if guest:
			body.trauma.remaining = maxf(0.0, body.trauma.remaining - delta)
		else:
			body.trauma.tick(delta)
			rec.hp = clampi(ceili(body.trauma.hp), 0, 100)
		var away := refuge.follow(id, body, delta) if guest else refuge.advance(id, body, delta)
		if not away:
			if body.away:
				_rejoin(body)
			_stroll(id, body, delta)
		body.away = away
		var health: float = float(rec.hp) if guest else body.trauma.hp
		body.sync_contact([body.goal, health, body.trauma.remaining, body.trauma.fall_direction], delta)
		if (Engine.get_physics_frames() + id) % 5 == 0:
			body.visible = _seen(s.hero, body)
		if rec.hp > 0:
			actors.append(body)


## 곁에 있는 가족과 시민의 상태. 아무도 없으면 빈 문자열이다.
func report(slot: int, actor: Node3D) -> String:
	if not _able(slot, actor):
		return ""
	var lines := PackedStringArray()
	if s.family.near(slot, actor):
		lines.append(_kin_note(slot))
	var id := _nearest(actor)
	if id >= 0:
		lines.append(_note(id, slot))
	return "\n".join(lines)


## 지금 할 수 있는 일. 물자가 모자란 일도 비용과 함께 보여 준다.
func choices(slot: int, actor: Node3D) -> Dictionary:
	var menu := {}
	if not _able(slot, actor):
		return menu
	var near_kin: bool = s.family.near(slot, actor)
	if near_kin:
		_kin_menu(slot, menu)
	var id := _nearest(actor)
	if id < 0:
		return menu
	var body: Townsman = _bodies[id]
	if not body.can_talk():
		return menu
	var rec := _people[id]
	var like := _standing(id, slot)
	var goods := _goods(id)
	if not _spent(slot, id, TALK):
		menu.talk = "이야기하기"
	var deal := _deal(id, slot)
	if not deal.is_empty():
		menu.trade = "거래   %s → %s" % [_bill({goods[1]: deal.cost}), _bill({goods[0]: deal.count})]
	if not _spent(slot, id, GIFT):
		menu.gift = "나눠 주기   %s" % _bill({goods[1]: 1})
	if like >= 30 and not _spent(slot, id, RUMOR):
		menu.rumor = "소문 묻기"
	if like >= CLOSE and rec.stock > 0 and not goods[0].is_empty() and not _spent(slot, id, AID):
		menu.aid = "도움 청하기   %s" % _bill({goods[0]: 1})
	var kin: Dictionary = s.community.kin.records.get(s.community.kin.current(slot), {})
	if kin.get("alive", false) and not near_kin and like >= 40 and not _spent(slot, COUNT, SEND):
		menu.deliver = "가족에게 전달   %s" % _bill({"food": 1, "water": 1})
	var org: int = s.community.campaign.players[slot - 1].org
	if org >= 0 and rec.org != org and like >= 55:
		menu.hire = "조직에 영입   %s" % _bill(Campaign.COSTS.recruit)
	var haven := _destination(slot, id)
	if rec.bound < 0 and haven >= 0 and like >= 60:
		menu.move = "이주 권유   %s · %s" % [_site_name(haven), _bill({"food": 1})]
	return menu


## 방장과 솔로에서만 판정한다. 거리와 조건은 choices()로 다시 확인하고, 비용은 성공했을 때만 life에서 빠진다.
func act(op: String, slot: int, actor: Node3D, life: Dictionary) -> String:
	if s.link.client() or not OPS.has(op) or not _able(slot, actor) or life.get("dead", false):
		return ""
	if not choices(slot, actor).has(op):
		return "지금은 할 수 없다."
	var before := life.duplicate()
	var answer := _kin_act(op, slot, life) if op.begins_with("kin_") else _serve(op, _nearest(actor), slot, life)
	if life != before:
		s.field.sound.play(&"field/kit", actor.position)
	s.link.changed()
	return answer


## 바뀐 기록만 담는다. 사전 안의 사전에 정수나 실수 묶음만 두어 전송 깊이를 줄인다.
func snapshot() -> Dictionary:
	var people := {}
	var live := {}
	for id in COUNT:
		var rec := _people[id]
		if rec != _blank(id):
			var row := PackedInt32Array()
			for key in FIELDS:
				row.append(rec[key])
			people[id] = row
		if not _bodies.has(id):
			continue
		var body: Townsman = _bodies[id]
		if body.fear > 0.0 or body.trauma.remaining > 0.0:
			var way: Vector3 = body.trauma.fall_direction
			live[id] = PackedFloat32Array([body.fear, body.trauma.remaining, way.x, way.z])
	return {
		"format": FORMAT, "wave": _wave, "people": people, "spots": _spots.duplicate(true), "ties": _ties.duplicate(true),
		"lives": _lives.duplicate(), "done": _done.duplicate(true), "work": _work.duplicate(true), "live": live,
		"away": refuge.rows(_bodies),
	}


## 빈 사전은 새 세계다.
static func valid(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	if not _within(data.get("format"), FORMAT, FORMAT) or not _within(data.get("wave"), -1, Campaign.LIMIT):
		return false
	for key in TABLES:
		if not data.get(key) is Dictionary:
			return false
	# 피신 기록이 없던 저장본은 모두 제자리에 있는 것으로 읽는다.
	if not Refuge.valid(data.get("away", {}), COUNT):
		return false
	for id: Variant in data.people:
		var row: Variant = data.people[id]
		if not _within(id, 0, COUNT - 1) or not row is PackedInt32Array or row.size() != FIELDS.size():
			return false
		for index in FIELDS.size():
			if not _within(row[index], LOWS[index], HIGHS[index]):
				return false
	for table: Dictionary in [data.spots, data.live]:
		for id: Variant in table:
			var row: Variant = table[id]
			if not _within(id, 0, COUNT - 1) or not row is PackedFloat32Array or row.size() != 4:
				return false
			for value: float in row:
				if not is_finite(value) or absf(value) > 20000.0:
					return false
	if data.ties.size() > MEMORY or data.lives.size() != data.ties.size() or data.done.size() > RECENT:
		return false
	for slot: Variant in data.ties:
		var row: Variant = data.ties[slot]
		if not _within(slot, 1, Campaign.PLAYERS) or not _within(data.lives.get(slot), 0, Campaign.LIMIT):
			return false
		if not row is PackedByteArray or row.size() != COUNT:
			return false
		for value: int in row:
			if value > 100:
				return false
	for slot: Variant in data.done:
		var row: Variant = data.done[slot]
		if not data.ties.has(slot) or not row is PackedByteArray or row.size() != COUNT + 1:
			return false
	for kin_id: Variant in data.work:
		var row: Variant = data.work[kin_id]
		if not _within(kin_id, 1, Campaign.LIMIT) or not row is PackedInt32Array or row.size() != 4:
			return false
		if not _within(row[0], -1, SITES - 1) or not _within(row[1], 0, SAVINGS):
			return false
		if not _within(row[2], 0, GOODS.size() - 1) or not _within(row[3], -1, SITES - 1):
			return false
	return true


## 저장본을 되살린다. 빈 사전이면 처음 상태로 돌아가고, 잘못된 기록이면 아무것도 바꾸지 않는다.
func restore(data: Dictionary) -> void:
	if not valid(data):
		return
	_reset()
	_guest = false
	_adopt(data)


## 방장의 전체 기록을 받는다. 자리와 사람이 그대로면 서 있던 몸을 계속 쓴다.
func receive(data: Dictionary) -> void:
	if not valid(data):
		return
	if not _guest:
		_reset()
		_guest = true
	_adopt(data)
	var live: Dictionary = data.get("live", {})
	for id: int in _bodies:
		var body: Townsman = _bodies[id]
		if not live.has(id):
			body.trauma.remaining = 0.0
			continue
		var row: PackedFloat32Array = live[id]
		body.fear = maxf(body.fear, row[0])
		body.trauma.remaining = row[1]
		var way := Vector3(row[2], 0.0, row[3])
		if way.length_squared() > 0.01:
			body.trauma.fall_direction = way.normalized()


## 현재 시민만 다친다. 때린 생존자는 본인과 목격자의 신뢰를 잃고, 숨지면 그 구역의 불만이 오른다.
func hit(victim: Node3D, attacker: Node3D, amount: float, fatal: bool) -> void:
	var id := _identity(victim)
	if id < 0 or s.link.client():
		return
	var body: Townsman = _bodies[id]
	if body.trauma.dead():
		return
	var source: Node3D = attacker if is_instance_valid(attacker) else victim
	body.assaulted(source, true, amount, fatal)
	body.chore = -1.0
	var rec := _people[id]
	rec.hp = clampi(ceili(body.trauma.hp), 0, 100)
	var slot := _slot_of(attacker)
	var died: bool = rec.hp <= 0
	if died:
		rec.gone = maxi(_wave, 0)
		rec.bound = -1
		actors.erase(body)
		if slot > 0:
			var land: Dictionary = s.community.campaign.zones[_zone(rec.site)]
			land.unrest = mini(land.unrest + 1, Campaign.MAX_UNREST)
	if slot > 0:
		_bond(slot, id, -45)
	for other: int in _bodies:
		var witness: Townsman = _bodies[other]
		if other == id or witness.trauma.down() or witness.position.distance_to(body.position) > 26.0:
			continue
		if not _seen(witness, body):
			continue
		witness.assaulted(source, false)
		if slot > 0:
			_bond(slot, other, -20 if died else -12)
	s.link.changed()


# ── 시민과 나누는 일 ──

func _serve(op: String, id: int, slot: int, life: Dictionary) -> String:
	var rec := _people[id]
	var goods := _goods(id)
	match op:
		"talk":
			var line := _chat(id, slot, life)
			_mark(slot, id, TALK)
			_bond(slot, id, 4)
			return _say(id, line)
		"trade":
			var deal := _deal(id, slot)
			var lack := _pay(life, {goods[1]: deal.cost})
			if not lack.is_empty():
				return lack
			_give(life, goods[0], deal.count)
			rec.stock -= deal.count
			rec.deals = mini(rec.deals + 1, Campaign.LIMIT)
			_bond(slot, id, 2)
			return "%s → %s    남은 재고 %d" % [_bill({goods[1]: deal.cost}), _bill({goods[0]: deal.count}), rec.stock]
		"gift":
			var lack := _pay(life, {goods[1]: 1})
			if not lack.is_empty():
				return lack
			_mark(slot, id, GIFT)
			# 내놓을 것이 없는 피란민은 작은 도움도 더 크게 기억한다.
			_bond(slot, id, 14 if goods[0].is_empty() else 9)
			return _say(id, "이걸 그냥 준다고? 잊지 않을게.")
		"rumor":
			_mark(slot, id, RUMOR)
			return _say(id, _clue(id, slot))
		"aid":
			_mark(slot, id, AID)
			_give(life, goods[0], 1)
			rec.stock -= 1
			_bond(slot, id, -6)
			return "%s    %s 받음" % [_say(id, "지금은 이것뿐이야. 조심해서 가."), _bill({goods[0]: 1})]
		"deliver":
			if life.get("food", 0) < 1 or life.get("water", 0) < 1:
				return "필요한 물자   %s" % _bill({"food": 1, "water": 1})
			var stored: int = life.food
			var text: String = s.community.kin.support(slot, life)
			if life.food >= stored:
				return text
			life.water -= 1
			_mark(slot, COUNT, SEND)
			_bond(slot, id, 2)
			return "%s 편에 보냈다.   %s" % [_full_name(id), text]
		"hire":
			var war = s.community.campaign
			var org: int = war.players[slot - 1].org
			var members: int = war.orgs[org].members
			var text: String = s.community.act(slot, s.scene.access(rec.site), "recruit", life)
			if war.orgs[org].members > members:
				rec.org = org
				_bond(slot, id, 6)
			return text
		"move":
			var haven := _destination(slot, id)
			var lack := _pay(life, {"food": 1})
			if not lack.is_empty():
				return lack
			rec.bound = haven
			_bond(slot, id, 3)
			return "%s 옮기기로 했다.   자리를 비켜 주면 짐을 꾸려 떠난다." % _toward(_site_name(haven))
	return ""


func _note(id: int, slot: int) -> String:
	var rec := _people[id]
	var like := _standing(id, slot)
	var mood := "단골" if like >= CLOSE else "이웃" if like >= WARM else "경계" if like >= WARY else "불신"
	var text := "%s · %s    신뢰 %d · %s" % [_full_name(id), _job(id).title, _trust(slot, id), mood]
	var goods := _goods(id)
	if goods[0].is_empty():
		text += "\n%s 필요" % Campaign.ITEMS[goods[1]]
	else:
		text += "\n%s %d 보유    %s 필요" % [Campaign.ITEMS[goods[0]], rec.stock, Campaign.ITEMS[goods[1]]]
	var body: Townsman = _bodies[id]
	var errand := refuge.note(id, body)
	if not errand.is_empty():
		text += "\n" + errand
	elif body.fear > 0.0:
		text += "\n몸을 낮추고 숨을 죽이고 있다."
	elif rec.bound >= 0:
		text += "\n%s 떠날 채비를 한다." % _toward(_site_name(rec.bound))
	elif rec.org >= 0:
		text += "\n%s 소속" % _holder(rec.org)
	return text


func _say(id: int, line: String) -> String:
	return "%s   “%s”" % [_full_name(id), line]


func _chat(id: int, slot: int, life: Dictionary) -> String:
	if _standing(id, slot) < WARY:
		return "할 말 없어. 그냥 지나가."
	if life.get("bleeding", false):
		return "피가 나잖아. 붕대부터 감아."
	if life.get("thirst", 0.0) > 0.65:
		return "입술이 다 텄네. 물부터 마셔."
	if life.get("hunger", 0.0) > 0.65:
		return "얼굴이 반쪽이네. 뭐라도 먹고 다녀."
	if s.community.campaign.zones[_zone(_people[id].site)].unrest >= 3:
		return "요즘 여기 분위기가 험해. 오래 서 있지 마."
	var lines: Array = _job(id).lines
	return lines[(maxi(_wave, 0) + id) % lines.size()]


## 지금 세계의 기록으로만 답한다. 꾸며 낸 위치나 재고를 알려 주지 않는다.
func _clue(id: int, slot: int) -> String:
	var war = s.community.campaign
	var home: int = _people[id].site
	var topic: String = _job(id).topic
	match topic:
		"threat":
			var front: int = war.weakest_city()
			if front < 0:
				return "외부군이 노릴 만한 곳은 아직 없대."
			var place := _site_name(s.community.site(front))
			return "외부군이 %s 노린대. 정세가 %d번 더 바뀌면 들이닥칠 거야." % [_josa(place, "을", "를"), 3 - war.waves % 3]
		"power":
			var zone := _roll([id, _wave, 5], Campaign.ZONES.size())
			if zone == _zone(home):
				zone = (zone + 1) % Campaign.ZONES.size()
			var land: Dictionary = war.zones[zone]
			var place := _josa(_site_name(s.community.site(zone)), "은", "는")
			if land.owner < 0:
				return "%s 아직 임자가 없어. 대원을 모아 가면 자리를 잡을 수 있어." % place
			return "%s %s 쥐고 있어. 방비 %d, 주민 불만 %d." % [place, _josa(_holder(land.owner), "이", "가"), land.guard, land.unrest]
		"zone":
			var land: Dictionary = war.zones[_zone(home)]
			var outlook := "구호가 없으면 곧 들고일어나." if land.unrest >= 2 else "아직은 견딜 만해."
			return "이 동네 방비는 %d, 주민 불만은 %d/%d. %s" % [land.guard, land.unrest, Campaign.MAX_UNREST, outlook]
		"danger":
			return _warning(home)
		"kin":
			var kin: Dictionary = s.community.kin.records.get(s.community.kin.current(slot), {})
			if kin.get("alive", false):
				var state := "많이 지쳐 보였대." if kin.health < 40 else "먹을 게 떨어졌다더라." if kin.food < 1 else "그럭저럭 버티고 있대."
				return "%s에서 네 가족을 봤다는 사람이 있어. %s" % [_site_name(s.community.site(kin.zone)), state]
			if not kin.is_empty():
				return "사망자 명단에 네 가족 이름이 있었어. 미안해."
	return _tip(id, slot)


## 가장 가까운 군부대의 방향과 거리
func _warning(site: int) -> String:
	var here: Vector2 = s.scene.access(site)
	var best := 0
	for index in Addresses.BASES.size():
		if here.distance_to(Addresses.center(index)) < here.distance_to(Addresses.center(best)):
			best = index
	var way := Addresses.center(best) - here
	if way.length() < 200.0:
		return "저 울타리 안에서는 보자마자 쏴. 정문 앞도 얼쩡거리지 마."
	var heading: String = HEADINGS[posmod(roundi(way.angle() / (PI / 4.0)), HEADINGS.size())]
	var post := _josa(Addresses.BASES[best][0], "이", "가")
	return "%s %s쪽 %.1f km에 있어. 울타리 안에서는 보자마자 쏴." % [post, heading, way.length() * 0.001]


## 재고가 가득한 다른 거점의 시민을 소개한다. 소개받은 사람은 조금 더 믿어 준다.
func _tip(id: int, slot: int) -> String:
	var home: int = _people[id].site
	var here: Vector2 = s.scene.access(home)
	var best := -1
	var reach := INF
	for other in COUNT:
		var rec := _people[other]
		if rec.hp <= 0 or rec.site == home or rec.bound >= 0 or rec.stock < STOCK or _goods(other)[0].is_empty():
			continue
		var gap := here.distance_to(s.scene.access(rec.site)) * (1.0 + _roll([id, other, _wave], 100) * 0.02)
		if gap < reach:
			reach = gap
			best = other
	if best < 0:
		return "요즘은 어디나 재고가 바닥이래."
	_bond(slot, best, 8)
	var place := _site_name(_people[best].site)
	return "%s에 가면 %s 찾아. %s 재고가 넉넉해. 내 이름을 대면 돼." % [place, _josa(_full_name(best), "을", "를"), Campaign.ITEMS[_goods(best)[0]]]


## 거래 조건. 낯선 이에게는 박하고 단골에게는 후하다. 거절하면 빈 사전이다.
func _deal(id: int, slot: int) -> Dictionary:
	var like := _standing(id, slot)
	var stock: int = _people[id].stock
	if stock < 1 or like < WARY or _goods(id)[0].is_empty():
		return {}
	return {"count": mini(stock, 2) if like >= CLOSE else 1, "cost": 2 if like < WARM else 1}


## [내놓는 물건, 받는 물건]. 봇짐장수는 정세마다 바뀌고, 피란민은 내놓을 것이 없다.
func _goods(id: int) -> PackedStringArray:
	var role := _job(id)
	if role.gives != "any":
		return PackedStringArray([role.gives, role.wants])
	var turn := maxi(_wave, 0) + id
	return PackedStringArray([GOODS[turn % GOODS.size()], GOODS[(turn + 2) % GOODS.size()]])


## 쌓은 신뢰에 출신, 구역의 주인과 민심을 더한 태도(0..100)
func _standing(id: int, slot: int) -> int:
	var war = s.community.campaign
	var rec := _people[id]
	var person: Dictionary = war.players[slot - 1]
	var land: Dictionary = war.zones[_zone(rec.site)]
	var score := _trust(slot, id)
	if FRIENDLY[_kind(rec.site)] == person.origin:
		score += 10
	if person.org >= 0:
		if rec.org == person.org:
			score += 15
		if land.owner >= 0:
			score += 10 if war.allied(person.org, land.owner) else -15
	score -= land.unrest * 4
	return clampi(score, 0, 100)


## 이주를 권할 곳. 가족이 있는 거점, 조직의 본거지, 103동 순서로 자리가 남은 곳을 고른다.
func _destination(slot: int, id: int) -> int:
	var war = s.community.campaign
	var org: int = war.players[slot - 1].org
	var kin: Dictionary = s.community.kin.records.get(s.community.kin.current(slot), {})
	var options: Array[int] = []
	if kin.get("alive", false):
		options.append(s.community.site(kin.zone))
	if org >= 0 and war.zones[war.orgs[org].base].owner == org:
		options.append(s.community.site(war.orgs[org].base))
	options.append(0)
	for site in options:
		if site != _people[id].site and _crew(site) < ROOMY:
			return site
	return -1


# ── 가족의 대화와 일자리 ──

func _kin_menu(slot: int, menu: Dictionary) -> void:
	var kin_id: int = s.community.kin.current(slot)
	var site: int = s.community.site(s.community.kin.records[kin_id].zone)
	var task := _task(kin_id)
	if not _spent(slot, COUNT, TALK):
		menu.kin_talk = "가족과 이야기"
	if task[1] > 0:
		menu.kin_share = "모은 물자 받기   %s" % _bill({GOODS[task[2]]: task[1]})
	if task[0] != site:
		menu.kin_job = "일자리 소개   %s" % KIN_WORK[_kind(site)][0]
	var haven := _kin_haven(slot, site)
	if task[3] < 0 and haven >= 0:
		menu.kin_move = "함께 옮기기   %s · %s" % [_site_name(haven), _bill({"food": 1})]


func _kin_act(op: String, slot: int, life: Dictionary) -> String:
	var kin_id: int = s.community.kin.current(slot)
	var rec: Dictionary = s.community.kin.records[kin_id]
	var site: int = s.community.site(rec.zone)
	var task := _task(kin_id)
	match op:
		"kin_talk":
			var line := _kin_chat(rec, task, site)
			_mark(slot, COUNT, TALK)
			rec.trust = mini(rec.trust + 3, 100)
			# 가족이 이웃에게 이야기를 전해 같은 거점의 시민도 조금 가까워진다.
			for id in COUNT:
				if _people[id].hp > 0 and _people[id].site == site:
					_bond(slot, id, 2)
			return "가족   “%s”" % line
		"kin_job":
			var post: Array = KIN_WORK[_kind(site)]
			var item := GOODS.find(post[1])
			if task[1] > 0 and task[2] != item:
				return "모아 둔 물자부터 받아야 한다."
			var friend := _sponsor(slot, site)
			if friend < 0:
				return "이곳 시민 가운데 소개해 줄 사람이 필요하다.   신뢰 %d" % WARM
			_work[kin_id] = PackedInt32Array([site, task[1], item, task[3]])
			rec.note = "%s 일을 시작했다." % post[0]
			return "%s 소개로 가족이 %s 일을 시작했다." % [_full_name(friend), post[0]]
		"kin_share":
			var item: String = GOODS[task[2]]
			_give(life, item, task[1])
			_work[kin_id] = PackedInt32Array([task[0], 0, task[2], task[3]])
			return "가족이 모은 물자   %s" % _bill({item: task[1]})
		"kin_move":
			var lack := _pay(life, {"food": 1})
			if not lack.is_empty():
				return lack
			var haven := _kin_haven(slot, site)
			_work[kin_id] = PackedInt32Array([task[0], task[1], task[2], haven])
			return "가족이 %s 옮길 짐을 꾸린다.   자리를 비켜 주면 출발한다." % _toward(_site_name(haven))
	return ""


func _kin_note(slot: int) -> String:
	var kin_id: int = s.community.kin.current(slot)
	var task := _task(kin_id)
	var post: String = KIN_WORK[_kind(task[0])][0] if task[0] >= 0 else "일자리 없음"
	var text := "가족 · %s    신뢰 %d" % [post, s.community.kin.records[kin_id].trust]
	if task[1] > 0:
		text += "    모은 %s" % _bill({GOODS[task[2]]: task[1]})
	if task[3] >= 0:
		text += "\n%s 떠날 채비를 한다." % _toward(_site_name(task[3]))
	return text


func _kin_chat(rec: Dictionary, task: PackedInt32Array, site: int) -> String:
	if rec.food < 1:
		return "먹을 게 떨어졌어. 조금만 나눠 줄래?"
	if rec.health < 40:
		return "몸이 무거워. 그래도 네 얼굴을 보니 낫다."
	if s.community.campaign.zones[rec.zone].unrest >= 3:
		return "여기 사람들이 날카로워졌어. 다른 데로 옮기면 어떨까."
	if task[1] > 0:
		return "일하면서 조금 모아 뒀어. 갈 때 챙겨 가."
	if task[0] == site:
		return "일은 할 만해. 이웃들도 네 이야기를 알아."
	return "손이 놀고 있으니 더 불안해. 할 일이 있으면 좋겠어." if rec.trust >= 40 else "요즘 얼굴 보기 힘들더라. 자주 좀 와."


## 103동 밖에 있으면 103동으로, 103동에 있으면 조직의 본거지로 옮긴다. 갈 곳이 없으면 -1이다.
func _kin_haven(slot: int, site: int) -> int:
	if site != 0:
		return 0
	var war = s.community.campaign
	var org: int = war.players[slot - 1].org
	if org < 0 or war.zones[war.orgs[org].base].owner != org:
		return -1
	var base: int = s.community.site(war.orgs[org].base)
	return base if base != 0 else -1


## 그 거점에 살면서 생존자를 믿는 시민
func _sponsor(slot: int, site: int) -> int:
	for id in COUNT:
		if _people[id].hp > 0 and _people[id].site == site and _trust(slot, id) >= WARM:
			return id
	return -1


func _task(kin_id: int) -> PackedInt32Array:
	if not _work.has(kin_id):
		return PackedInt32Array([-1, 0, 0, -1])
	return _work[kin_id]


## 아무도 보지 않을 때 가족을 옮긴다. 정세가 바뀌면 도착지에 사람이 있어도 떠난다.
func _escort(people: PackedVector2Array, forced: bool) -> void:
	for kin_id: int in _work.keys():
		var task := _task(kin_id)
		var rec: Dictionary = s.community.kin.records.get(kin_id, {})
		if task[3] < 0 or not rec.get("alive", false) or rec.has("fall"):
			continue
		if _gap(s.family.position_in_city(kin_id), people) < 90.0:
			continue
		if not forced and _gap(s.scene.access(task[3]), people) < 90.0:
			continue
		rec.zone = _zone(task[3])
		rec.note = "%s에 도착해 자리를 잡았다." % _site_name(task[3])
		_work[kin_id] = PackedInt32Array([-1, task[1], task[2], -1])
		s.link.changed()


# ── 정세에 따라 바뀌는 기록 ──

func _turn(people: PackedVector2Array) -> void:
	var now: int = s.community.campaign.waves
	# 이 기록이 없던 저장본은 지금 정세부터 센다.
	if _wave < 0 or now < _wave or now > _wave + 6:
		_wave = now
	while _wave < now:
		_wave += 1
		_season(people)
	_escort(people, false)


## 재고를 채우고, 소요가 큰 곳의 시민은 조용한 거점으로 떠난다. 빈집에는 새 이웃이 들어온다.
func _season(people: PackedVector2Array) -> void:
	_done.clear()
	var war = s.community.campaign
	for id in COUNT:
		var rec := _people[id]
		if rec.hp <= 0:
			if _wave - rec.gone >= VACANCY and not _bodies.has(id) and _crew(_birthplace(id)) < ROOMY:
				_replace(id)
			continue
		rec.stock = mini(rec.stock + 1, STOCK)
		if rec.org >= 0 and war.orgs[rec.org].members < 1:
			rec.org = -1
		# 누군가 보고 있는 시민은 그 자리에 둔다.
		if _bodies.has(id):
			continue
		rec.hp = 100
		if rec.bound >= 0:
			_settle(id, rec.bound)
		elif war.zones[_zone(rec.site)].unrest >= 3 and _roll([id, _wave], 100) < 35:
			rec.bound = _calmer(id)
	for kin_id: int in _work.keys():
		var kin: Dictionary = s.community.kin.records.get(kin_id, {})
		if not kin.get("alive", false) or not kin.active:
			_work.erase(kin_id)
			continue
		var task := _task(kin_id)
		if task[0] >= 0 and s.community.site(kin.zone) != task[0]:
			task[0] = -1 # 소요를 피해 떠나면 일자리도 잃는다.
		elif task[0] >= 0 and kin.health >= 35:
			task[1] = mini(task[1] + 1, SAVINGS)
			kin.food = mini(kin.food + 1, Community.Kin.MAX_FOOD)
		if task[0] < 0 and task[1] < 1 and task[3] < 0:
			_work.erase(kin_id)
		else:
			_work[kin_id] = task
	_escort(people, true)
	_mutual_aid()


## 평온한 권역의 구호. 시민이 실제로 가진 물품 한 개와 세력 비축분 한 개를 쓴다.
## 오래된 가족과 새 가족이 함께 살면 매번 다른 순서로 돕는다.
func _mutual_aid() -> void:
	var war = s.community.campaign
	var families: Dictionary = s.community.kin.records
	var ids := families.keys()
	ids.sort()
	var served := {}
	for i in ids.size():
		var kin: Dictionary = families[ids[(i + _wave) % ids.size()]]
		if not kin.alive or kin.has("fall") or served.has(kin.zone):continue
		var land: Dictionary = war.zones[kin.zone]
		if land.owner < 0 or land.unrest > 1:continue
		var group: Dictionary = war.orgs[land.owner]
		if group.stock <= 3 or group.members == 0:continue
		var need := "food" if kin.food == 0 else ("bandage" if kin.health < 45 else "")
		if need.is_empty():continue
		for id in COUNT:
			var rec := _people[id]
			if rec.hp < 50 or rec.stock < 2 or rec.bound >= 0 or refuge.trips.has(id):continue
			if _zone(rec.site) != kin.zone or _goods(id)[0] != need:continue
			if rec.org >= 0 and rec.org != land.owner:continue
			rec.stock -= 1
			group.stock -= 1
			served[kin.zone] = true
			if need == "food":kin.food += 1
			else:kin.health += 6
			kin.note = "%s 주민이 %s 지원으로 %s 건넸다." % [_site_name(rec.site),_holder(land.owner),"식량을" if need=="food" else "붕대를"]
			break


func _settle(id: int, site: int) -> void:
	_people[id].site = site
	_people[id].bound = -1
	_spots.erase(id)
	_waits.erase(id)
	refuge.trips.erase(id)


func _replace(id: int) -> void:
	var rec := _blank(id)
	rec.gen = _people[id].gen + 1
	rec.stock = 1
	_people[id] = rec
	_spots.erase(id)
	refuge.trips.erase(id)
	for slot: int in _ties.keys():
		var row: PackedByteArray = _ties[slot]
		row[id] = START
		_ties[slot] = row


## 불만이 적고 자리가 남은 가장 가까운 거점. 없으면 -1이다.
func _calmer(id: int) -> int:
	var here: Vector2 = s.scene.access(_people[id].site)
	var best := -1
	var reach := INF
	for site in SITES:
		if site == _people[id].site or _crew(site) >= ROOMY or s.community.campaign.zones[_zone(site)].unrest > 1:
			continue
		var gap := here.distance_to(s.scene.access(site))
		if gap < reach:
			reach = gap
			best = site
	return best


## 살고 있거나 오기로 한 시민 수
func _crew(site: int) -> int:
	var total := 0
	for rec in _people:
		var home: int = rec.bound if rec.bound >= 0 else rec.site
		if rec.hp > 0 and home == site:
			total += 1
	return total


# ── 신뢰와 물자 ──

func _trust(slot: int, id: int) -> int:
	return _ties[slot][id] if _same(slot) else START


func _bond(slot: int, id: int, amount: int) -> void:
	var row := _row(slot)
	row[id] = clampi(row[id] + amount, 0, 100)
	_ties[slot] = row


## 새 인물로 다시 시작하면 가족 번호가 바뀐다. 이전 인물이 쌓은 신뢰는 잇지 않는다.
func _same(slot: int) -> bool:
	return _ties.has(slot) and _lives.get(slot, -1) == s.community.kin.current(slot)


func _row(slot: int) -> PackedByteArray:
	if not _same(slot):
		var fresh := PackedByteArray()
		fresh.resize(COUNT)
		fresh.fill(START)
		_ties[slot] = fresh
		_lives[slot] = s.community.kin.current(slot)
		_done.erase(slot)
		if _ties.size() > MEMORY:
			# 가장 먼저 만난 생존자부터 잊는다. 방금 만난 사람은 목록의 끝에 있다.
			var oldest: int = _ties.keys()[0]
			for table: Dictionary in [_ties, _lives, _done]:
				table.erase(oldest)
	return _ties[slot]


func _spent(slot: int, index: int, bit: int) -> bool:
	return _same(slot) and _done.has(slot) and (_done[slot][index] & bit) != 0


func _mark(slot: int, index: int, bit: int) -> void:
	_row(slot)
	var marks := PackedByteArray()
	if _done.has(slot):
		marks = _done[slot]
	else:
		marks.resize(COUNT + 1)
		marks.fill(0)
	marks[index] = marks[index] | bit
	_done[slot] = marks
	if _done.size() > RECENT:
		_done.erase(_done.keys()[0])


## 모두 있으면 쓰고 빈 문자열을, 모자라면 쓰지 않고 필요한 물자를 돌려준다.
func _pay(life: Dictionary, cost: Dictionary) -> String:
	for item: String in cost:
		if life.get(item, 0) < cost[item]:
			return "필요한 물자   %s" % _bill(cost)
	for item: String in cost:
		life[item] -= cost[item]
	return ""


func _give(life: Dictionary, item: String, count: int) -> void:
	life[item] = life.get(item, 0) + count


func _bill(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	for item: String in cost:
		parts.append("%s %d" % [Campaign.ITEMS[item], cost[item]])
	return " · ".join(parts)


# ── 몸과 자리 ──

func _place(id: int) -> Townsman:
	if not _guest and (not _spots.has(id) or _crossed(id)):
		var found := _search(id)
		if found.is_empty():
			_spots.erase(id)
			return null
		_spots[id] = found
	var rec := _people[id]
	var road: Vector2 = s.scene.access(rec.site)
	var body := Townsman.new()
	body.path = _spots[id]
	body.generation = rec.gen
	var from := Vector2(body.path[0], body.path[1])
	var to := Vector2(body.path[2], body.path[3])
	var span := from.distance_to(to)
	body.along = _shift(id, span) * span
	body.away = refuge.trips.has(id)
	body.goal = refuge.landing(id) if body.away else _stand(from.move_toward(to, body.along))
	body.position = body.goal
	body._facing = atan2(from.x - road.x, from.y - road.y)
	add_child(body)
	body.enter(_sex(id), BUILDS[id % BUILDS.size()], _job(id))
	body.trauma.hp = float(rec.hp)
	body.visible = _seen(s.hero, body)
	_bodies[id] = body
	return body


func _drop(id: int) -> void:
	if _bodies.has(id):
		if not _guest:
			refuge.part(id, _bodies[id])
		_bodies[id].queue_free()
	_bodies.erase(id)


func _reset() -> void:
	for id: int in _bodies.keys():
		_drop(id)
	_waits.clear()
	actors.clear()
	refuge.trips.clear()
	_adopt({})


func _adopt(data: Dictionary) -> void:
	_wave = data.get("wave", -1)
	var rows: Dictionary = data.get("people", {})
	_people.clear()
	for id in COUNT:
		var rec := _blank(id)
		if rows.has(id):
			var row: PackedInt32Array = rows[id]
			for index in FIELDS.size():
				rec[FIELDS[index]] = row[index]
		_people.append(rec)
	_spots = data.get("spots", {}).duplicate(true)
	_ties = data.get("ties", {}).duplicate(true)
	_lives = data.get("lives", {}).duplicate()
	_done = data.get("done", {}).duplicate(true)
	_work = data.get("work", {}).duplicate(true)
	refuge.adopt(data.get("away", {}))


## 거점 앞에서 일할 자리와 쉴 자리를 고른다. 두 자리 사이에는 벽과 차도가 없다. 찾지 못하면 빈 배열이다.
func _search(id: int) -> PackedFloat32Array:
	var road: Vector2 = s.scene.access(_people[id].site)
	var taken := _taken(id, road)
	for turn in 176:
		# 안쪽 둘레는 가족이 설 자리로 남긴다.
		var spot := road + Vector2.from_angle(id * 2.4 + turn * TAU / 16.0) * (6.5 + floorf(turn / 16.0) * 2.0)
		if not _fits(spot, road, taken):
			continue
		for side in 14:
			var other := spot + Vector2.from_angle(id * 1.7 + side * 2.4) * (5.5 if side < 8 else 3.2)
			if _fits(other, road, taken) and _open(spot, other):
				return PackedFloat32Array([spot.x, spot.y, other.x, other.y])
		return PackedFloat32Array([spot.x, spot.y, spot.x, spot.y])
	return PackedFloat32Array()


## 비켜야 할 문간, 가족과 다른 시민의 자리
func _taken(id: int, road: Vector2) -> PackedVector2Array:
	var spots := PackedVector2Array([road])
	for patch in s.walk.blocks.values():
		for house in patch.entries:
			var door: Vector2 = patch.nw + house.entry.at - s.scene.ORIGIN
			if door.distance_to(road) < 45.0:
				spots.append(door)
	for home: Dictionary in s.family._homes.values():
		spots.append(home.spot)
	for other: int in _spots:
		if other != id:
			var path: PackedFloat32Array = _spots[other]
			spots.append(Vector2(path[0], path[1]))
			spots.append(Vector2(path[2], path[3]))
	return spots


## 길에서 보이고 벽, 문간, 차도, 군 시설과 떨어진 자리
func _fits(spot: Vector2, road: Vector2, taken: PackedVector2Array) -> bool:
	if s.walk.land_at(s.scene.ORIGIN + spot) in [0, 8] or Addresses.plot(spot) >= 0:
		return false
	for other in taken:
		if other.distance_to(spot) < 2.4:
			return false
	var at := _stand(spot)
	var eye := Vector3.UP * 1.7
	if _cast(_stand(road) + eye, at + eye) or _cast(at + eye, at + Vector3.UP * 0.45):
		return false
	var waist := at + Vector3.UP * 0.6
	for side in 8:
		var edge := Vector3.FORWARD.rotated(Vector3.UP, side * TAU / 8.0) * 0.9
		if _cast(waist, waist + edge) or (side % 2 == 0 and not s.walk.road_surface(at + edge).is_empty()):
			return false
	return true


## 두 자리 사이를 어깨너비로 훑는다. 낮은 담과 차도, 물과 가파른 턱도 막힌 길로 본다.
func _open(from: Vector2, to: Vector2) -> bool:
	var side := from.direction_to(to).orthogonal() * 0.35
	var last := _stand(from)
	for index in ceili(from.distance_to(to) / 0.8):
		var spot := from.move_toward(to, (index + 1) * 0.8)
		var next := _stand(spot)
		if s.walk.land_at(s.scene.ORIGIN + spot) in [0, 8] or absf(next.y - last.y) > 0.45:
			return false
		if not s.walk.road_surface(next).is_empty():
			return false
		for shoulder: Vector2 in [Vector2.ZERO, side, -side]:
			for height: float in [0.35, 1.2]:
				var lift := Vector3(shoulder.x, height, shoulder.y)
				if _cast(last + lift, next + lift):
					return false
		last = next
	return true


## 나중에 온 가족이 이 시민의 길 위에 섰는지
func _crossed(id: int) -> bool:
	var path: PackedFloat32Array = _spots[id]
	var from := Vector2(path[0], path[1])
	var to := Vector2(path[2], path[3])
	for home: Dictionary in s.family._homes.values():
		var spot: Vector2 = home.spot
		if Geometry2D.get_closest_point_to_segment(spot, from, to).distance_to(spot) < 1.7:
			return true
	return false


## 일터와 쉬는 자리를 오간다. 겁이 나거나 곁에 사람이 있으면 멈추고, 앞이 막히면 기다린다.
func _stroll(id: int, body: Townsman, delta: float) -> void:
	var from := Vector2(body.path[0], body.path[1])
	var to := Vector2(body.path[2], body.path[3])
	var span := from.distance_to(to)
	var company := _company(body)
	var busy := company != null or body.fear > 0.0 or body.trauma.down()
	if body.chore >= 0.0:
		body.chore = -1.0 if body.chore >= 1.0 or body.trauma.down() else body.chore + delta / 4.5
	elif not busy and body.along < 0.05 and _job(id).work and fposmod(s.community.clock + id * 3.1, 9.0) < 1.0:
		body.chore = 0.0
	var aim := body.along
	if not busy and body.chore < 0.0:
		aim = _shift(id, span) * span
	var next := move_toward(body.along, aim, PACE * 1.25 * delta)
	if next != body.along and _barred(id, body, from.direction_to(to) * signf(next - body.along)):
		next = body.along
	body.along = next
	body.stray = body.stray.move_toward(Vector2.ZERO, PACE * delta)
	var spot := from.move_toward(to, next) + body.stray
	body.goal = _stand(spot)
	var road: Vector2 = s.scene.access(_people[id].site)
	var look := road - spot
	var tilt := sin(id * 1.9) * 0.6
	if company != null:
		look = Vector2(company.position.x - body.position.x, company.position.z - body.position.z)
		tilt = 0.0
	if look.length() > 0.2:
		body._facing = atan2(-look.x, -look.y) + tilt


## 일터와 쉬는 자리를 잇는 길에서 지금 있는 곳과 가장 가까운 자리
func _homeward(body: Townsman) -> Vector2:
	var from := Vector2(body.path[0], body.path[1])
	var to := Vector2(body.path[2], body.path[3])
	return Geometry2D.get_closest_point_to_segment(refuge.city(body.position), from, to)


## 피신에서 돌아온 몸을 일하던 길에 잇는다. 한 번에 옮기지 않고 남은 어긋남을 걸음에 섞는다.
func _rejoin(body: Townsman) -> void:
	var near := _homeward(body)
	body.along = near.distance_to(Vector2(body.path[0], body.path[1]))
	body.stray = (refuge.city(body.position) - near).limit_length(3.0)
	body.leaving = false


## 세계 시각만으로 정하므로 방장과 참가자가 같은 걸음을 본다. 0은 일터, 1은 쉬는 자리다.
func _shift(id: int, span: float) -> float:
	if span < 0.1:
		return 0.0
	var cycle := 52.0 + id * 7 % 23
	var at := fposmod(s.community.clock + id * 11.7, cycle)
	var stride := span / PACE
	if at < stride:
		return 1.0 - at / stride
	return clampf((at - cycle * 0.58) / stride, 0.0, 1.0)


## 말을 걸 만큼 가까운 생존자. 없으면 null이다.
func _company(body: Townsman) -> Node3D:
	var best: Node3D = null
	var reach := REACH
	for person: Node3D in s.link.room.avatars.values():
		var gap := body.position.distance_to(person.position)
		if gap < reach:
			reach = gap
			best = person
	return best


## 문짝이나 먼저 지나가는 사람이 앞을 막았는지. 번호가 작은 시민이 먼저 지나가 서로 기다리지 않는다.
func _barred(id: int, body: Townsman, heading: Vector2) -> bool:
	var way := Vector3(heading.x, 0.0, heading.y)
	for height: float in [0.35, 1.2]:
		var start := body.position + Vector3.UP * height
		if _cast(start, start + way * 0.55):
			return true
	for other: int in _bodies:
		if other < id and _ahead(body, _bodies[other], way):
			return true
	for kin: Node3D in s.family.actors:
		if _ahead(body, kin, way):
			return true
	return false


func _ahead(body: Townsman, other: Node3D, way: Vector3) -> bool:
	var gap := other.position - body.position
	return gap.length() < 0.9 and gap.dot(way) > 0.0


func _seen(actor: Node3D, body: Townsman) -> bool:
	var height := 0.3 if body.trauma.down() else 1.5 - body.duck_amount() * 0.6
	return s._visible(actor, body.global_position + Vector3.UP * height)


func _cast(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


## 지형 높이에서 시작해 보도처럼 실제로 밟는 면에 발을 맞춘다.
func _stand(spot: Vector2) -> Vector3:
	var flat: Vector2 = spot + (s.scene.ORIGIN - s.walk.origin)
	var at := Vector3(flat.x, s.walk.relief.altitude(s.scene.ORIGIN + spot), flat.y)
	var ground := _cast(at + Vector3.UP * 0.4, at + Vector3.DOWN)
	return ground.position if ground else at


func _anchor(id: int) -> Vector2:
	if refuge.trips.has(id):
		return refuge.where(id)
	if not _spots.has(id):
		return s.scene.access(_people[id].site)
	var path: PackedFloat32Array = _spots[id]
	return Vector2(path[0], path[1])


## 시민을 세울 둘레의 중심. 방장은 모든 참가자를, 참가자는 자기 인물만 본다. 백운시 로컬 m다.
func _whereabouts() -> PackedVector2Array:
	var watchers: Array = [s.hero] if _guest else s.link.room.avatars.values()
	var points := PackedVector2Array()
	for person in watchers:
		points.append(s.city_at(person) - s.scene.ORIGIN)
	return points


func _gap(spot: Vector2, people: PackedVector2Array) -> float:
	var best := INF
	for point in people:
		best = minf(best, point.distance_to(spot))
	return best


func _nearest(actor: Node3D) -> int:
	var best := -1
	var reach := REACH
	for id: int in _bodies:
		var body: Townsman = _bodies[id]
		var gap := body.global_position.distance_to(actor.global_position)
		if gap < reach and not body.trauma.down() and _seen(actor, body):
			reach = gap
			best = id
	return best


func _identity(actor: Node3D) -> int:
	for id: int in _bodies:
		if _bodies[id] == actor:
			return id
	return -1


## 생존자의 번호. 병사나 알 수 없는 공격이면 0이다.
func _slot_of(actor: Node3D) -> int:
	if not is_instance_valid(actor):
		return 0
	if actor == s.hero:
		return s.link.owner
	var peer: Variant = s.link.room.avatars.find_key(actor)
	return s.link.guests[peer].owner if s.link.guests.has(peer) else 0


func _able(slot: int, actor: Node3D) -> bool:
	if slot < 1 or slot > s.community.campaign.players.size() or not is_instance_valid(actor):
		return false
	if actor.get("driving"):
		return false
	var health: Variant = actor.get("health")
	return health == null or health.is_alive()


# ── 이름과 고정 자료 ──

static func _blank(id: int) -> Dictionary:
	return {"site": _birthplace(id), "hp": 100, "stock": STOCK, "gen": 0, "org": -1, "bound": -1, "gone": 0, "deals": 0}


static func _birthplace(id: int) -> int:
	return floori(id / float(PER))


static func _within(value: Variant, low: int, high: int) -> bool:
	return value is int and value >= low and value <= high


static func _roll(parts: Array[int], size: int) -> int:
	var h := 5381
	for part in parts:
		h = ((h ^ (part & 0xffffffff)) * 0x5bd1e995) & 0xffffffff
		h ^= h >> 15
	h = (h * 0x2545f491) & 0xffffffff
	return (h ^ (h >> 13)) % size


## 받침에 맞는 조사를 붙인다.
static func _josa(word: String, closed: String, open: String) -> String:
	return word + (closed if _final(word) > 0 else open)


static func _toward(word: String) -> String:
	return word + ("로" if _final(word) in [0, 8] else "으로")


## 마지막 글자의 받침 번호. 받침이 없거나 한글이 아니면 0, ㄹ은 8이다.
static func _final(word: String) -> int:
	var code := word.unicode_at(word.length() - 1) - 0xAC00
	return code % 28 if code >= 0 and code < 11172 else 0


func _zone(site: int) -> int:
	return Community.AREAS[site]


func _kind(site: int) -> String:
	return s.scene.city.sites[site][4]


func _site_name(site: int) -> String:
	return s.scene.city.sites[site][0]


func _holder(org: int) -> String:
	return Campaign.RIVALS[org].name if org < Campaign.RIVALS.size() else "주민 조직"


func _job(id: int) -> Dictionary:
	return JOBS[CREWS[_kind(_birthplace(id))][id % PER]]


func _sex(id: int) -> String:
	return "female" if (id + _people[id].gen) % 2 == 1 else "male"


func _full_name(id: int) -> String:
	var index: int = id + _people[id].gen * COUNT
	var given: Array[String] = WOMEN if _sex(id) == "female" else MEN
	return SURNAMES[index * 3 % SURNAMES.size()] + given[index * 7 % given.size()]
