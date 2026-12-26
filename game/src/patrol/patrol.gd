extends Node3D
## 103동 주차장의 순찰 두 명. 각자의 상태는 guard.gd에 있고, 여기서는 배치와 이번 시도의 기록을 맡는다.

signal reloading(point: Vector3)
signal warned(origin: Vector3)

const Bullets := preload("res://src/combat/bullets.gd")
const Character := preload("res://src/character/character.gd")
const Checkpoint := preload("res://src/patrol/checkpoint.gd")
const Guard := preload("res://src/patrol/guard.gd")
const GuardScene := preload("res://src/patrol/guard.tscn")
const Marksman := preload("res://src/patrol/marksman.gd")
const Sight := preload("res://src/patrol/sight.gd")
const Walkways := preload("res://src/patrol/walkways.gd")

## 화면에 알릴 상황. 뒤로 갈수록 급하다
enum Level { CLEAR, COVER, SEARCH, WATCHED, ALERT }
## 순찰병 한 명이 주는 위험
enum Threat { WATCHED, ALERT, AIMING }
## 발각한 인물을 다루는 방침. INSPECT는 세워서 확인하고, ATTACK은 경고한 뒤 바로 공격한다
enum Orders { INSPECT, ATTACK }
## 사격 난이도. 발각과 검문, 피해량과 총은 그대로다
enum Difficulty { EASY, NORMAL, HARD }

## 난이도별 첫 조준·재조준·점사 뒤 휴지 시간(초)과 겨냥 오차의 배율. 어려움도 첫 조준은 0.5초보다 길어야 피할 틈이 있다
const SKILLS := {
	Difficulty.EASY: {"aim": 0.95, "reaim": 0.6, "rest": 0.9, "spread": 1.6},
	Difficulty.NORMAL: {"aim": Marksman.AIM_TIME, "reaim": Marksman.REAIM_TIME, "rest": 0.70, "spread": 1.0},
	Difficulty.HARD: {"aim": 0.55, "reaim": 0.32, "rest": 0.45, "spread": 0.7},
}

## 모든 지점은 출발점에서 시야 거리(11m) 밖이라 막 시작한 인물은 보이지 않는다.
const ROUTES := {
	# 중앙 통로와 서쪽 차 사이, 상가 앞을 오간다
	"Center": {"head_start": 7.0, "points": [
		{"at": Vector2(0.6, -9.6), "looks": [90.0, 0.0], "hold": 1.0},
		{"at": Vector2(3.0, 2.1), "looks": [180.0], "hold": 2.0},
		{"at": Vector2(-10.6, 1.2), "looks": [0.0, 180.0], "hold": 1.4},
		{"at": Vector2(3.0, 2.1), "looks": [-90.0], "hold": 1.2},
	]},
	# 동쪽 담장 길과 현관 앞을 오간다
	"East": {"head_start": 1.0, "points": [
		{"at": Vector2(10.7, 0.5), "looks": [180.0, 90.0], "hold": 1.6},
		{"at": Vector2(10.7, -10.2), "looks": [-90.0], "hold": 1.0},
		{"at": Vector2(3.6, -10.2), "looks": [90.0, 180.0], "hold": 1.4},
		{"at": Vector2(10.7, -10.2)},
	]},
}

## 실내 1층의 복도 경로. 끝에서 첫 지점으로 이어 돌기 때문에, 마지막은 첫 지점 바로 앞의 복도로 둔다
const FIRST_FLOOR_ROUTE := [
	{"at": Vector2(0.0, 3.74), "looks": [0.0], "hold": 0.3},
	# -Z 쪽 문을 살핀다
	{"at": Vector2(2.46, 1.85), "looks": [0.0], "hold": 0.7},
	{"at": Vector2(4.65, 1.85)},
	{"at": Vector2(-5.0, 1.85)},
	{"at": Vector2(0.0, 1.85)},
]

## 나머지 층의 복도 경로. z 0.8 아래는 벽이라 x -2.71 계단으로만 곧게 드나든다
const LANDING_ROUTE := [
	{"at": Vector2(-2.71, 0.1), "looks": [180.0], "hold": 0.3},
	{"at": Vector2(-2.71, 1.85)},
	# -Z 쪽 문을 살핀다
	{"at": Vector2(2.46, 1.85), "looks": [0.0], "hold": 0.7},
	{"at": Vector2(4.65, 1.85)},
	{"at": Vector2(-5.0, 1.85)},
	{"at": Vector2(-2.71, 1.85)},
]

## 실내 엄호병(Cover)의 1층 경로. 정찰병(Scout)의 복도 선(z 1.85)에서 떨어진 z 2.7로 서쪽 초소를 오가고, 방은 확인하지 않는다.
## 현관에서는 정찰병이 동쪽으로 나서는 대각선과 대칭으로 비켜, x 0으로 들어오는 정찰병과 마주 서서 막히지 않는다
const COVER_FIRST := [
	# 계단 쪽(북서)을 본다
	{"at": Vector2(0.0, 3.74), "looks": [45.0], "hold": 0.3},
	{"at": Vector2(-1.35, 2.7)},
	# 초소. 계단 입구(북동)를 살핀 다음 현관 쪽 복도(동)를 지켜본다
	{"at": Vector2(-4.6, 2.7), "looks": [-45.0, -90.0], "hold": 2.0},
	{"at": Vector2(-1.35, 2.7)},
]

## 나머지 층의 엄호 경로. 계단은 x -2.71로만 곧게 드나들고, 초소는 1층과 같다
const COVER_UPPER := [
	{"at": Vector2(-2.71, 0.1), "looks": [180.0], "hold": 0.3},
	{"at": Vector2(-2.71, 2.75)},
	{"at": Vector2(-4.6, 2.7), "looks": [-45.0, -90.0], "hold": 2.0},
	{"at": Vector2(-2.71, 2.75)},
]

## 실내에서 동료를 부를 때, 목격한 자리에서 이만큼 못 미친 곳을 살피게 한다 (m)
const RELAY_GAP := 1.6
## 목격한 자리가 이보다 높거나 낮으면 다른 층으로 보고 알리지 않는다 (m)
const RELAY_HEIGHT := 1.0

var guards: Array[Guard] = []
var walkways := Walkways.new()
## 이번 시도에서 한 번이라도 발각됐는지. 순찰이 돌아가도 남고 reset에서만 풀린다
var detected := false
## 순찰병들이 함께 쓰는 검문
var checkpoint := Checkpoint.new()
var orders := Orders.INSPECT:
	set(value):
		if orders != value:
			checkpoint.reset()
		orders = value
		checkpoint.enabled = value == Orders.INSPECT
var difficulty := Difficulty.NORMAL:
	set(value):
		difficulty = value
		for guard in guards:
			_apply_skill(guard)

var _bullets: Bullets
var _bystanders: Array[Node] = []
## 발소리를 듣고 있는 인물
var _watched: Character
## 실내에서 돌 경로. 비어 있으면 주차장 순찰을 배치한다
var _indoor_route: Array = []
## 이번 접촉을 동료에게 이미 알렸는지. 쫓는 사람이 없어지면 풀린다
var _relayed := false


func _ready() -> void:
	# 순찰병(5)이 모두 보고 움직인 다음 검문을 한 번 판정한다
	process_physics_priority = 6
	# 실내 수색이면 주차장 순찰은 두지 않는다
	if not _indoor_route.is_empty():
		var scout: Guard = GuardScene.instantiate()
		scout.name = "Scout"
		scout.route = _indoor_route
		scout.head_start = 0.0
		add_guard(scout)
		return
	for id: String in ROUTES:
		var guard: Guard = GuardScene.instantiate()
		guard.name = id
		guard.route = ROUTES[id].points
		guard.head_start = ROUTES[id].head_start
		add_guard(guard)
	# 둘 다 같은 인물을 보며 쫓을 때 동쪽만 조금 앞질러 간다. 먼저 넣은 중앙이 같은 틱에 먼저 살핀다
	($East as Guard).intercept_lead = $Center as Guard


func _physics_process(delta: float) -> void:
	_relay_contact()
	if checkpoint.phase == Checkpoint.Phase.IDLE:
		return
	if not checkpoint.has_subject():
		if is_instance_valid(checkpoint.subject):
			checkpoint.forget(checkpoint.subject)
		checkpoint.end_order()
		_stand_down()
		return
	var was_active := checkpoint.is_active()
	checkpoint.update(delta)
	if was_active and checkpoint.phase == Checkpoint.Phase.CLEARED:
		_stand_down()
	# 죽은 순찰병은 기다리지 않고, 기절한 순찰병은 깨어나 진정할 때까지 불응을 기억한다
	elif checkpoint.phase == Checkpoint.Phase.FLED and guards.all(func(guard: Guard) -> bool: return guard.trauma.dead() or not guard.trauma.down() and guard.is_calm()):
		checkpoint.end_order()


## 실내 2인조만 쓴다. 대상을 지금 보며 쫓는 한 명이, 아직 못 보고 순찰 중인 동료에게 방금 본 자리를 접촉마다 한 번 알린다.
## 넘기는 것은 살필 지점 하나뿐이다. 동료는 직접 보고 위험도를 쌓아야 쏠 수 있고, 그 뒤에 대상이 옮겨 간 곳은 알리지 않는다
func _relay_contact() -> void:
	if _indoor_route.is_empty() or guards.size() < 2:
		return
	# 잠깐 가려졌다 다시 보이는 동안은 같은 접촉이다. 쫓는 사람이 없어져야 다음 접촉을 알린다
	if not guards.any(func(guard: Guard) -> bool: return guard.state == Guard.State.ALERT):
		_relayed = false
		return
	if _relayed or not is_instance_valid(_watched):
		return
	for caller in guards:
		if not caller.is_tracking(_watched):
			continue
		for mate in guards:
			if mate == caller or mate.trauma.down() or mate.state != Guard.State.PATROL or mate.exposure > 0.0:
				continue
			# 계단에서 위아래층에 걸친 대상은 이 층의 동료에게 알리지 않는다
			if absf(caller.last_seen.y - mate.global_position.y) > RELAY_HEIGHT:
				continue
			mate.check_room(_relay_point(caller, mate))
			_relayed = true
			return


## 목격한 자리에서 동료 쪽으로 조금 물러난 지점. 부른 사람은 목격한 자리로 가므로 둘이 한 점에 겹치지 않는다.
## 그 사이가 벽이면, 지금 트여 보이는 부른 사람 쪽으로 물린다
func _relay_point(caller: Guard, mate: Guard) -> Vector3:
	var seen := caller.last_seen
	var back := (mate.global_position - seen) * Vector3(1, 0, 1)
	var point := seen + back.limit_length(minf(RELAY_GAP, back.length() * 0.5))
	if Sight.is_clear(get_world_3d().direct_space_state, seen + Vector3.UP, point + Vector3.UP):
		return point
	back = (caller.global_position - seen) * Vector3(1, 0, 1)
	return seen + back.limit_length(minf(RELAY_GAP, back.length() * 0.5))


func _stand_down() -> void:
	for guard in guards:
		guard.stand_down()


## 주차장 순찰 대신 실내를 수색하는 적 한 명만 둔다. 검문하지 않고 공격한다.
## add_child 전에 부르고, 대상을 정하는 watch는 순찰병이 생긴 뒤에 부른다
func indoor_sweep(floor_number: int) -> void:
	orders = Orders.ATTACK
	_indoor_route = FIRST_FLOOR_ROUTE if floor_number == 1 else LANDING_ROUTE


## 실내를 도는 정찰병(Scout)에 엄호병(Cover) 한 명을 더한다. 트리에 들어가고 watch까지 마친 뒤에 부른다.
## 이미 더했으면 그 엄호병을 그대로 돌려준다
func add_cover(floor_number: int) -> Guard:
	if guards.size() == 1:
		var cover: Guard = GuardScene.instantiate()
		cover.name = "Cover"
		cover.route = COVER_FIRST if floor_number == 1 else COVER_UPPER
		cover.target = _watched
		# 먼저 들어온 정찰병이 같은 틱에 먼저 살핀다
		cover.intercept_lead = guards[0]
		add_guard(cover)
	return guards[1]


func add_guard(guard: Guard) -> void:
	guard.spotted.connect(_on_spotted)
	guard.reloading.connect(reloading.emit)
	guard.warned.connect(warned.emit)
	guard.random_seed = 7919 * (guards.size() + 1)
	guards.append(guard)
	for each in guards:
		_equip(each)
	add_child(guard)
	_apply_skill(guard)


func _apply_skill(guard: Guard) -> void:
	var skill: Dictionary = SKILLS[difficulty]
	guard.marksman.aim_time = skill.aim
	guard.marksman.reaim_time = skill.reaim
	guard.marksman.spread = skill.spread
	guard.marksman.rest_time = skill.rest


## 총알을 맡길 곳과, 쏘거나 걸을 때 피할 사람들을 정한다
func setup(bullets: Bullets, bystanders: Array[Node]) -> void:
	_bullets = bullets
	_bystanders = bystanders
	for guard in guards:
		_equip(guard)


func _equip(guard: Guard) -> void:
	guard.bullets = _bullets
	guard.walkways = walkways
	guard.checkpoint = checkpoint
	guard.comrades.assign(guards)
	guard.bystanders = _bystanders


func watch(character: Character) -> void:
	# 지켜볼 인물이 바뀌면 앞사람의 발소리는 끊는다
	if _watched != character:
		if is_instance_valid(_watched):
			_watched.footstep.disconnect(_on_footstep)
			_watched.disturbance.disconnect(_on_footstep)
		# 앞사람의 의심과 검문·추격 상태를 다음 사람에게 잇지 않는다.
		if _watched != null or checkpoint.phase != Checkpoint.Phase.IDLE:
			checkpoint.reset()
			_stand_down()
		_watched = character
		if is_instance_valid(_watched):
			_watched.footstep.connect(_on_footstep)
			_watched.disturbance.connect(_on_footstep)
	for guard in guards:
		guard.target = character


func reset() -> void:
	detected = false
	checkpoint.reset()
	for guard in guards:
		guard.reset()


## 검수용 시야와 조준선 (F7)
func show_sight(value: bool) -> void:
	for guard in guards:
		guard.fan.set_shown(value and not guard.trauma.down())
		guard.debug_aim = value


## 화면에 방향을 알려도 되는 위험들. 인물에게 보이는 순찰병만 넣어 벽이나 차 너머의 위치를 알려 주지 않는다.
## at은 순찰병의 위치, amount는 위험도이고 조준 중이면 겨눈 정도다
func threats() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for guard in guards:
		if guard.trauma.down() or not guard.is_seen():
			continue
		var kind := Threat.WATCHED
		var amount := guard.gauge
		if guard.state == Guard.State.ALERT:
			kind = Threat.ALERT
			if guard.exposure > 0.0 and guard.marksman.is_busy():
				kind = Threat.AIMING
				amount = guard.marksman.readiness()
		elif guard.exposure <= 0.0 and guard.state not in [Guard.State.SUSPECT, Guard.State.SEARCH]:
			continue
		# 시야에 들어온 사수의 동작만 내보낸다. 가려진 동안에는 사격 주기를 전하지 않는다.
		var action := Marksman.Phase.IDLE
		if guard.state == Guard.State.ALERT and guard.exposure > 0.0:
			action = guard.marksman.phase
		found.append({"at": guard.global_position, "kind": kind, "amount": amount, "action": action})
	return found


## 가장 높은 위험도 (0~1)
func danger() -> float:
	return guards.reduce(func(top: float, guard: Guard) -> float: return maxf(top, guard.gauge), 0.0)


## 가장 급한 순찰병을 기준으로 한 상황
func level() -> Level:
	var top := Level.CLEAR
	for guard in guards:
		var now := Level.CLEAR
		if guard.state == Guard.State.ALERT and guard.exposure > 0.0:
			now = Level.ALERT
		elif guard.exposure > 0.0:
			now = Level.WATCHED
		elif guard.state in [Guard.State.SEARCH, Guard.State.ALERT]:
			now = Level.SEARCH
		elif guard.covered:
			now = Level.COVER
		elif guard.state == Guard.State.SUSPECT:
			now = Level.SEARCH
		top = maxi(top, now) as Level
	return top


func _on_spotted() -> void:
	detected = true


func _on_footstep(origin: Vector3, radius: float) -> void:
	for guard in guards:
		guard.hear_step(origin, radius)
