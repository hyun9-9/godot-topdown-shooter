extends Node3D
## 폐공단 회수반 한 명. 정해진 지점을 돌며 맡은 일을 되풀이한다. 중립이라 아무도 쫓거나 신고하지 않는다.
##
## 충돌체가 없어 인물을 막거나 순찰병의 시야를 가리지 않는다. 경로가 장애물이나 다른 경로와 겹치지 않게 crew.gd에서 정한다.
## 여기서는 위치와 할 일만 정한다. 자세와 손에 든 상자는 worker_model.gd가 그린다.
##
## 가까운 총성을 들으면 하던 일을 그대로 멈추고 근처 엄폐물 곁에 웅크린다. 잠잠해지면 온 길을 되짚어 돌아가 이어서 한다.
## 쏜 사람의 위치는 총성이 난 순간 이 사람의 눈에 보였을 때만 threat에 옮긴다. 소리만 들었으면 주변 지형만 보고 숨는다.

const Character := preload("res://src/character/character.gd")
const Sight := preload("res://src/patrol/sight.gd")
const Walkways := preload("res://src/patrol/walkways.gd")
const Worker := preload("res://src/salvage/worker.gd")
const WorkerModel := preload("res://src/salvage/worker_model.gd")

## LOOK 둘러보기, WORK 뒤져서 꺼내기, LOAD 상자 들기, UNLOAD 상자 내려놓기
enum Task { WALK, LOOK, WORK, LOAD, UNLOAD }
## 총성에 대한 반응. NONE 평소, ALERT 멈칫함, FLEE 엄폐물로 이동, HIDE 웅크림, RETURN 하던 자리로 돌아감
enum Reaction { NONE, ALERT, FLEE, HIDE, RETURN }

const ACCELERATION := 2.4
const TURN_SPEED := 2.8
## 앞에 인물이 이만큼 가까이 있으면 비킬 때까지 멈춰 선다 (m)
const YIELD_DISTANCE := 0.9

## 마지막 총성 뒤 이만큼 조용하면 일하던 곳으로 돌아간다 (초)
const QUIET_TIME := 4.0
## 멈칫한 뒤 숨을 곳을 정하기까지의 시간과 사람마다 더 늦는 시간 (초). 길 찾기가 한 틱에 몰리지 않는다
const REACT_TIME := 0.1
const REACT_STAGGER := 0.04
## 숨을 곳을 다시 고르기까지의 최소 간격 (초). 연사 중에 이리저리 오가지 않게 한다
const RETHINK_TIME := 2.0
const FLEE_SPEED := 2.4
const FLEE_ACCELERATION := 6.0
const FLEE_TURN_SPEED := 7.0
const RETURN_SPEED := 1.1
## 숨으러 가는 직선거리와 걷는 거리의 한도 (m)
const SHELTER_RANGE := 7.0
const PATH_LIMIT := 9.0
## 길을 확인해 볼 자리의 수와, 그중 돌아가는 길까지 찾아볼 자리의 수, 돌아가는 길의 최대 구간 수
const MAX_TRIES := 20
const MAX_DETOURS := 3
const MAX_LEGS := 5
## 엄폐 자리에서 이 안이면 이미 엄폐물 곁이다 (m)
const SHELTERED_DISTANCE := 0.6
## 동료의 자리와 띄우는 거리, 지나갈 때 띄우는 거리 (m)
const PEER_SPACE := 0.95
const PEER_GAP := 0.6
## 보이는 위협에 이보다 가까이 다가가는 길은 고르지 않는다 (m)
const KEEP_AWAY := 3.0
## 웅크린 키와, 위협이 겨누는 것으로 보는 높이 (m)
const CROUCHED_HEIGHT := 1.25
const THREAT_HEIGHT := 1.4
const CROUCHED_EYE_HEIGHT := 1.1
## 달아나다가 인물에게 막혀 이만큼 서 있으면 그 자리에 웅크린다 (초)
const BLOCKED_LIMIT := 0.8
const CROUCH_RATE := 3.5
## 달아나는 동안 이미 가려졌는지 확인하는 간격 (초)
const COVER_CHECK_TIME := 0.15
## 쓰러지거나 일어나는 시간, 맞고 움찔하는 시간 (초)과 그 각도 (rad)
const FALL_TIME := 0.4
const FLINCH_TIME := 0.25
const FLINCH_ANGLE := 0.14
## 맞고 밀려나는 거리 (m)와 속도 (m/s), 누운 등이 바닥에 묻히지 않게 띄우는 높이 (m)
const RECOIL := 0.25
const RECOIL_SPEED := 2.5
const LIE_HEIGHT := 0.18

## 외형. 앞이 +Z인 뼈대 장면이다
var outfit: PackedScene
## 순환 경로. at은 지점(X, Z), face는 일할 때 볼 방향(도, 북 0 · 서 90 · 남 180), task는 할 일, time은 걸리는 초
var route: Array = []
var walk_speed := 0.8
## 시작할 때 0번 지점의 일을 이미 해 온 시간 (초)
var head_start := 0.0
## 이 인물에게 보일 때만 모델을 띄운다
var target: Character
## 숨으러 갈 때 확인할 길과 엄폐 자리. 자리는 {at: 설 곳, face: 엄폐물 쪽 방향}이고 crew.gd가 채운다
var walkways: Walkways
var spots: Array[Dictionary] = []
## 자신을 포함한 회수반과 그 안에서의 순서
var peers: Array[Worker] = []
var order := 0

var task := Task.WALK
## 지금 일을 시작한 뒤 지난 시간과 끝나는 시간 (초)
var elapsed := 0.0
var duration := 0.0
var carrying := false
var speed := 0.0

var reaction := Reaction.NONE
## 마지막으로 들은 총성 뒤 지난 시간 (초)
var quiet := 0.0
## 총성이 난 순간 눈에 보인 쏜 사람의 위치. 보지 못했으면 Vector3.INF
var threat := Vector3.INF
## 숨으러 가는 자리 또는 숨어 있는 자리. 없으면 Vector3.INF
var shelter := Vector3.INF
## 일을 멈춘 자리와 그때 보던 방향. 반응하는 동안에만 뜻이 있다
var home := Vector3.INF
var home_yaw := 0.0
## 웅크린 정도 (0~1)
var crouch := 0.0
## 맨손에 맞은 충격과 의식
var trauma := preload("res://src/combat/trauma.gd").new()

## 쓰러진 정도와 움찔한 정도 (0~1), 아직 밀려날 거리
var _fall := 0.0
var _upright := Basis.IDENTITY
var _flinch := 0.0
var _recoil := Vector3.ZERO
## 지금 일하는 곳, 걷는 중이면 가고 있는 곳
var _stop := 0
## 숨을 곳까지 남은 지점들과, 돌아갈 때 거꾸로 밟을 지점들
var _path := PackedVector3Array()
var _trail := PackedVector3Array()
var _hide_yaw := 0.0
## 숨을 곳을 정할 때까지 남은 시간. 정할 일이 없으면 음수다
var _decide_in := -1.0
var _rethink := 0.0
var _cover_check := 0.0
var _blocked := 0.0
## 가려지는 자리를 지나게 되어 곧 멈추는 중인지
var _stopping := false

@onready var _model: WorkerModel = $Model


func _ready() -> void:
	# 순찰병처럼 인물이 움직인 다음, 카메라보다 먼저 움직인다
	process_physics_priority = 5
	_model.setup(outfit)
	# 원본의 +Z 방향 보정과 키 배율은 쓰러지고 일어난 뒤에도 유지한다.
	_upright = _model.basis
	reset()


## 처음 자리와 할 일로 되돌린다
func reset() -> void:
	_stop = 0
	position = _point(0)
	rotation.y = deg_to_rad(route[0].face)
	speed = 0.0
	carrying = false
	_calm_down()
	trauma.reset()
	_fall = 0.0
	_flinch = 0.0
	_recoil = Vector3.ZERO
	crouch = 0.0
	_begin_task()
	elapsed = head_start
	_model.hide()
	_model.reset(head_start * 2.1)
	_align_with_pavement()
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	trauma.tick(delta)
	var down: bool = trauma.down()
	if down:
		_lie()
	_fall = move_toward(_fall, 1.0 if down else 0.0, delta / FALL_TIME)
	_flinch = move_toward(_flinch, 0.0, delta / FLINCH_TIME)
	var push := _recoil.limit_length(RECOIL_SPEED * delta)
	position += push
	_recoil -= push
	if down or _fall > 0.0:
		speed = 0.0
	elif reaction != Reaction.NONE:
		_react(delta)
	elif task == Task.WALK:
		_walk(delta)
	else:
		_work(delta)
	crouch = move_toward(crouch, _crouch_goal(), CROUCH_RATE * delta)
	if _fall < 1.0:
		_model.animate(delta, speed, task, elapsed, duration, carrying, reaction != Reaction.NONE, crouch)
	_align_with_pavement()
	# 순찰병과 같은 기준으로, 담장이나 차 너머에 있으면 상자까지 함께 숨긴다
	_model.visible = _target_sees_me()


## 주차장 서쪽 보도는 평평한 충돌 바닥보다 18mm 높다. 경계석 한 걸음에 걸쳐 표시만 맞춘다.
## 쓰러질 때는 발을 축으로 뒤로 눕힌다
func _align_with_pavement() -> void:
	_model.position.y = 0.018 * smoothstep(12.32, 12.81, -position.x) + LIE_HEIGHT * _fall * _fall
	if _fall > 0.0:
		_model.basis = Basis(Vector3.UP.cross(trauma.fall_direction), PI * 0.5 * _fall * _fall) * _upright
	else:
		_model.basis = Basis(Vector3.RIGHT, FLINCH_ANGLE * _flinch) * _upright


func _walk(delta: float) -> void:
	var goal := _point(_stop)
	var left := position.distance_to(goal)
	if left < 0.01:
		position = goal
		speed = 0.0
		if _turn(deg_to_rad(route[_stop].face), delta):
			_begin_task()
		return
	var way := goal - position
	if _someone_ahead(way):
		speed = move_toward(speed, 0.0, ACCELERATION * 2.0 * delta)
	elif left < 0.05 or _turn(atan2(-way.x, -way.z), delta):
		# 지점 앞에서 줄여 멈춘다
		speed = move_toward(speed, clampf(sqrt(2.0 * ACCELERATION * left), 0.1, walk_speed), ACCELERATION * delta)
	position = position.move_toward(goal, speed * delta)


func _begin_task() -> void:
	task = route[_stop].task
	duration = route[_stop].time
	elapsed = 0.0


func _work(delta: float) -> void:
	elapsed = minf(elapsed + delta, duration)
	# 손이 물건에 닿는 한가운데에서 상자가 옮겨진다
	if elapsed >= duration * 0.5:
		if task == Task.LOAD:
			carrying = true
		elif task == Task.UNLOAD:
			carrying = false
	if elapsed >= duration:
		_stop = (_stop + 1) % route.size()
		task = Task.WALK


## 들리는 거리에서 총이 발사됐다. 수평 거리는 crew.gd가 확인한다.
## 하던 일은 task와 elapsed, carrying을 그대로 둔 채 멈춘다
func hear_shot(shooter: Node3D) -> void:
	if not trauma.down():
		_alarm(shooter, _sees(shooter))


## 맨손 폭행의 피해자(direct)이거나 이를 본 목격자다. 등 뒤에서 맞아도 때린 사람을 안다
func assaulted(who: Node3D, direct: bool, power := 0.0, lethal := false) -> void:
	var was_down: bool = trauma.down()
	if direct:
		trauma.hit(false, power, lethal)
	if was_down or not is_instance_valid(who):
		return
	_alarm(who, true)
	if not direct:
		return
	_flinch = 1.0
	if reaction != Reaction.ALERT:
		_decide_in = REACT_TIME
	var away := (global_position - who.global_position) * Vector3(1, 0, 1)
	away = away.normalized() * RECOIL if away.length() > 0.01 else global_basis.z * RECOIL
	if not trauma.down() and walkways != null and _leg_open(position, position + away):
		_trail.append(position)
		_recoil = away


## 쓰러진 동안 하던 반응을 거둔다. 깨어나 일어서면 ALERT에서 숨을 곳부터 다시 정한다
func _lie() -> void:
	if reaction == Reaction.NONE:
		# 맞은 적 없이 쓰러져 있으면 밖에서 되살린 상태라 곧바로 눕힌다
		home = position
		home_yaw = rotation.y
		_fall = 1.0
	reaction = Reaction.ALERT
	quiet = 0.0
	shelter = Vector3.INF
	_path.clear()
	_decide_in = REACT_TIME + REACT_STAGGER * order


func _alarm(shooter: Node3D, seen: bool) -> void:
	quiet = 0.0
	if reaction == Reaction.NONE or reaction == Reaction.RETURN:
		if reaction == Reaction.NONE:
			home = position
			home_yaw = rotation.y
		# 돌아가던 중이면 home과 남은 _trail은 그대로 쓴다
		reaction = Reaction.ALERT
		speed = 0.0
		threat = Vector3.INF
		_decide_in = REACT_TIME + REACT_STAGGER * order
	if not seen:
		return
	var first_sighting := not threat.is_finite()
	threat = shooter.global_position + Vector3.UP * THREAT_HEIGHT
	# 소리만 듣고 움직이다가 사수를 처음 봤다면, 가던 자리가 안전한지 바로 확인한다.
	if reaction in [Reaction.FLEE, Reaction.HIDE] and _decide_in < 0.0:
		if (first_sighting or _rethink <= 0.0) and not _is_hidden_at(shelter):
			_decide_in = REACT_TIME


func _calm_down() -> void:
	reaction = Reaction.NONE
	quiet = 0.0
	threat = Vector3.INF
	shelter = Vector3.INF
	home = Vector3.INF
	speed = 0.0
	_path.clear()
	_trail.clear()
	_decide_in = -1.0
	_rethink = 0.0
	_cover_check = 0.0
	_blocked = 0.0
	_stopping = false


func _react(delta: float) -> void:
	quiet += delta
	_rethink = maxf(_rethink - delta, 0.0)
	if _decide_in >= 0.0:
		_decide_in -= delta
		if _decide_in < 0.0:
			_decide()
	match reaction:
		Reaction.FLEE:
			_flee(delta)
		Reaction.HIDE:
			_turn(_hide_yaw, delta)
			if quiet >= QUIET_TIME:
				reaction = Reaction.RETURN
				shelter = Vector3.INF
				_decide_in = -1.0
		Reaction.RETURN:
			_go_back(delta)


func duck_amount() -> float:
	return crouch


func _crouch_goal() -> float:
	if trauma.down():
		return 0.0
	match reaction:
		Reaction.ALERT:
			return 0.45
		Reaction.FLEE:
			return 0.4
		Reaction.HIDE:
			return 1.0
	return 0.0


## 이미 엄폐했거나 안전하게 갈 곳이 없으면 그 자리에 웅크린다
func _decide() -> void:
	_rethink = RETHINK_TIME
	var path := PackedVector3Array()
	if not _is_sheltered():
		path = _find_path()
	if path.is_empty():
		_hide()
		return
	_trail.append(position)
	_path = path
	shelter = path[-1]
	reaction = Reaction.FLEE
	_cover_check = 0.0
	_blocked = 0.0
	_stopping = false


func _hide() -> void:
	reaction = Reaction.HIDE
	speed = 0.0
	shelter = position
	_path.clear()
	_hide_yaw = rotation.y
	var nearest := SHELTERED_DISTANCE
	for spot in spots:
		var at: Vector3 = spot.at
		if position.distance_to(at) < nearest:
			nearest = position.distance_to(at)
			var face: Vector3 = spot.face
			if carrying:
				# 상자가 차체나 수거함 안으로 들어가지 않도록 엄폐물에 등을 댄다.
				face = -face
			_hide_yaw = atan2(-face.x, -face.z)


func _flee(delta: float) -> void:
	if threat.is_finite() and not _stopping:
		_cover_check -= delta
		if _cover_check <= 0.0:
			_cover_check = COVER_CHECK_TIME
			# 지금부터 줄여 설 자리가 이미 가려져 있으면 더 가지 않는다
			var rest := position.move_toward(_path[0], speed * speed / (2.0 * FLEE_ACCELERATION))
			if _is_hidden_at(rest) and not _is_taken(rest):
				_stopping = true
				_path = PackedVector3Array([rest])
				shelter = rest
	if _move_to(_path[0], FLEE_SPEED, FLEE_ACCELERATION, delta):
		if _path.size() == 1:
			_hide()
			return
		_trail.append(_path[0])
		_path.remove_at(0)
	elif _blocked > BLOCKED_LIMIT:
		_hide()


## 온 길을 거꾸로 밟아 멈췄던 자리와 방향으로 돌아간 다음 하던 일을 잇는다
func _go_back(delta: float) -> void:
	if not _trail.is_empty():
		if _move_to(_trail[-1], RETURN_SPEED, ACCELERATION, delta):
			_trail.remove_at(_trail.size() - 1)
		return
	speed = 0.0
	if _turn(home_yaw, delta):
		position = home
		rotation.y = home_yaw
		_calm_down()


## 확인된 직선을 따라 한 틱만큼 간다. 닿았으면 true
func _move_to(goal: Vector3, top_speed: float, acceleration: float, delta: float) -> bool:
	var left := position.distance_to(goal)
	if left < 0.01:
		position = goal
		return true
	var way := goal - position
	_turn(atan2(-way.x, -way.z), delta, FLEE_TURN_SPEED)
	if _someone_ahead(way) or _peer_ahead(way):
		_blocked += delta
		speed = move_toward(speed, 0.0, acceleration * 2.0 * delta)
	else:
		_blocked = 0.0
		# 몸을 돌리는 동안에는 천천히, 지점 앞에서는 줄여 멈춘다
		var pace := top_speed * clampf((-basis.z).dot(way / left), 0.15, 1.0)
		pace = minf(pace, maxf(sqrt(2.0 * acceleration * left), 0.1))
		speed = move_toward(speed, pace, acceleration * (1.0 if speed < pace else 2.0) * delta)
	position = position.move_toward(goal, speed * delta)
	return false


## 총성이 난 순간 쏜 사람이 이 사람의 시야 안에 있고 가려지지 않았는지. 등 뒤의 기척은 보는 것으로 치지 않는다
func _sees(shooter: Node3D) -> bool:
	if not is_instance_valid(shooter) or not shooter.is_inside_tree():
		return false
	var offset := (shooter.global_position - global_position) * Vector3(1, 0, 1)
	if offset.length() < 0.01 or offset.length() > Sight.RANGE or (-global_basis.z).angle_to(offset) > Sight.HALF_ANGLE:
		return false
	var who := shooter as Character
	var height := who.height if who != null else Sight.EYE_HEIGHT / 0.93
	var eye := global_position + Vector3.UP * lerpf(Sight.EYE_HEIGHT, CROUCHED_EYE_HEIGHT, crouch)
	var space := get_world_3d().direct_space_state
	return Sight.is_clear(space, eye, shooter.global_position + Vector3.UP * height * 0.93) \
			or Sight.is_clear(space, eye, shooter.global_position + Vector3.UP * height * 0.66)


## 위협을 봤으면 거기서 가려져 있는지, 소리만 들었으면 엄폐물 곁인지
func _is_sheltered() -> bool:
	if threat.is_finite():
		return _is_hidden_at(position)
	for spot in spots:
		if position.distance_to(spot.at) < SHELTERED_DISTANCE:
			return true
	return false


## at에 웅크리면 본 위협으로부터 온몸이 가려지는지
func _is_hidden_at(at: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	# 훤히 드러난 자리는 한 번만 재고 거른다
	if Sight.is_clear(space, threat, at + Vector3.UP * CROUCHED_HEIGHT * 0.5):
		return false
	return is_zero_approx(Sight.exposure(space, threat, at, CROUCHED_HEIGHT))


## 숨으러 갈 길. 가까운 자리부터 곧장 갈 수 있는 곳을 고르고, 없으면 몇 곳만 돌아가는 길을 찾는다.
## 한 번 정할 때만 부른다. 갈 곳이 없으면 비어 있다
func _find_path() -> PackedVector3Array:
	if walkways == null:
		return PackedVector3Array()
	var near: Array[Dictionary] = []
	for spot in spots:
		var at: Vector3 = spot.at
		if position.distance_to(at) <= SHELTER_RANGE and home.distance_to(at) <= SHELTER_RANGE and not _is_taken(at):
			near.append(spot)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return position.distance_squared_to(a.at) < position.distance_squared_to(b.at))
	var tries := 0
	var detours := PackedVector3Array()
	for spot in near:
		var at: Vector3 = spot.at
		if threat.is_finite() and not _is_hidden_at(at):
			continue
		if _leg_open(position, at):
			return PackedVector3Array([at])
		if detours.size() < MAX_DETOURS:
			detours.append(at)
		tries += 1
		if tries >= MAX_TRIES:
			break
	for at in detours:
		var path := _path_around(at)
		if not path.is_empty():
			return path
	return PackedVector3Array()


## 장애물을 돌아 goal까지 가는 지점들. 너무 멀거나 중간이 막히면 비어 있다
func _path_around(goal: Vector3) -> PackedVector3Array:
	var space := get_world_3d().direct_space_state
	var path := PackedVector3Array()
	var at := position
	var length := 0.0
	for i in MAX_LEGS:
		var step := walkways.next(space, at, goal)
		length += at.distance_to(step)
		if at.distance_to(step) < 0.05 or length > PATH_LIMIT or not _leg_open(at, step):
			break
		path.append(step)
		if step.distance_to(goal) < 0.01:
			return path
		at = step
	return PackedVector3Array()


## 한 구간을 곧장 걸어도 되는지. 장애물과 동료, 눈에 보인 위협을 피한다
func _leg_open(from: Vector3, to: Vector3) -> bool:
	if threat.is_finite():
		var danger := threat * Vector3(1, 0, 1)
		var closest := Geometry3D.get_closest_point_to_segment(danger, from, to)
		if closest.distance_to(danger) < minf(from.distance_to(danger), KEEP_AWAY) - 0.05:
			return false
	for peer in peers:
		if peer == self:
			continue
		var gap := Geometry3D.get_closest_point_to_segment(peer.position, from, to).distance_to(peer.position)
		if gap < minf(PEER_GAP, from.distance_to(peer.position) - 0.01):
			return false
	var space := get_world_3d().direct_space_state
	# 몸이 이미 닿아 있던 물체는 can_walk가 놓칠 수 있어, 가로지르지 않는지 가운데 선으로도 확인한다
	return walkways.can_walk(space, from, to) \
			and Sight.is_clear(space, from + Vector3.UP * 0.6, to + Vector3.UP * 0.6)


## 동료가 있거나, 숨으러 가거나, 돌아올 자리인지
func _is_taken(at: Vector3) -> bool:
	for peer in peers:
		if peer != self and minf(at.distance_to(peer.position), minf(at.distance_to(peer.shelter), at.distance_to(peer.home))) < PEER_SPACE:
			return true
	return false


## 앞선 순서의 동료가 앞을 지나는 중이면 먼저 보낸다. 순서가 있어 서로 기다리다 멈추지 않는다
func _peer_ahead(way: Vector3) -> bool:
	for peer in peers:
		var offset := peer.position - position
		if peer.order < order and peer.speed > 0.05 and offset.length() < YIELD_DISTANCE and offset.dot(way) > 0.0:
			return true
	return false


## 다 돌았으면 true
func _turn(yaw: float, delta: float, turn_speed := TURN_SPEED) -> bool:
	rotation.y = rotate_toward(rotation.y, yaw, turn_speed * delta)
	return absf(angle_difference(rotation.y, yaw)) < 0.01


func _point(index: int) -> Vector3:
	var at: Vector2 = route[index].at
	return Vector3(at.x, 0.0, at.y)


func _someone_ahead(way: Vector3) -> bool:
	if target == null:
		return false
	var offset := (target.global_position - global_position) * Vector3(1, 0, 1)
	return offset.length() < YIELD_DISTANCE and offset.dot(way) > 0.0


func _target_sees_me() -> bool:
	if target == null:
		return false
	var from := target.global_position + Vector3.UP * target.height * 0.93
	var space := get_world_3d().direct_space_state
	# 웅크린 작업자의 서 있을 때 머리 높이로 검사하면 차 뒤에서도 몸과 상자가 드러난다.
	var head := lerpf(Sight.EYE_HEIGHT, CROUCHED_EYE_HEIGHT, crouch)
	var chest := lerpf(1.1, CROUCHED_HEIGHT * 0.66, crouch)
	# 누우면 머리와 가슴도 모델을 따라 바닥 가까이로 옮겨 잰다
	var base := global_position + Vector3.UP * LIE_HEIGHT * _fall * _fall
	var up := _model.global_basis.y.normalized()
	return Sight.is_clear(space, from, base + up * head) \
			or Sight.is_clear(space, from, base + up * chest)
