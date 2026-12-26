extends Node3D
## 순찰병 한 명. 정해진 경로를 걷고 멈춰 살피며, 보이는 만큼 위험도를 쌓아 스스로 상태를 바꾼다.
## 발각하면 정지를 요구하고, 쫓아가 멈춰 서서 겨눈 뒤 쏜다. 놓치면 마지막으로 본 곳을 살피고 경로로 돌아간다.
## 검문(checkpoint.gd) 중에는 공격하지 않고 다가가 확인하며, 대상이 응하지 않을 때만 싸운다.
##
## 충돌체가 없어 인물과 서로 밀거나 길을 막지 않는다. 경로는 장애물과 겹치지 않게 patrol.gd에서 정하고,
## 경로를 벗어나면 walkways.gd가 확인한 직선으로만 걷는다. 순찰 중 동료나 회수반이 길을 막으면 비켜 가거나 기다린다.
## navigator를 맡긴 지역(백운시)에서는 경로를 벗어난 동안의 걸음을 그 길찾기에 묻는다. 시야와 소리, 사격 판단은 같다.
## 추격과 수색은 눈으로 확인한 last_seen을 쓴다. 발소리는 멈춰서 돌아볼 방향만 정한다.
## 지점이 하나뿐인 순찰병은 초소다. 자리를 지키며 쏘기만 한다.

signal spotted
## 정지를 요구했다. 추격을 마치고 경로로 돌아오기 전에는 다시 찾아도 되풀이하지 않는다. origin은 머리의 위치
signal warned(origin: Vector3)
## 재장전을 시작했다. point는 총이 있는 곳
signal reloading(point: Vector3)

const AimLine := preload("res://src/patrol/aim_line.gd")
const Bullets := preload("res://src/combat/bullets.gd")
const Character := preload("res://src/character/character.gd")
const Checkpoint := preload("res://src/patrol/checkpoint.gd")
const Firearm := preload("res://src/combat/firearm.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Marksman := preload("res://src/patrol/marksman.gd")
const Sight := preload("res://src/patrol/sight.gd")
const VisionFan := preload("res://src/patrol/vision_fan.gd")
const Walkways := preload("res://src/patrol/walkways.gd")

## RETURN은 벗어난 경로로 돌아가는 중이고, LISTEN은 발소리가 난 쪽을 살피는 중이다
enum State { PATROL, SUSPECT, ALERT, SEARCH, RETURN, LISTEN }

const WALK_SPEED := 1.35
const ACCELERATION := 3.0
const TURN_SPEED := 2.4
const ALERT_TURN_SPEED := 6.0
## 이만큼 차면 멈춰서 돌아보고, 1이면 발각이다
const SUSPECT_AT := 0.35
const CALM_AT := 0.1
## 안 보이기 시작하고 위험도가 줄기까지 (초)와 줄어드는 빠르기 (1/s)
const FORGET_DELAY := 0.6
const FORGET_RATE := 0.25
## 발각 뒤 이만큼 안 보이면 놓친 것으로 본다 (초)
const LOSE_TIME := 0.7
const SEARCH_TIME := 3.5
## 마지막으로 본 곳까지 이만큼 걸려도 닿지 못하면 그 자리에서 살핀다 (초)
const SEARCH_TRAVEL := 12.0
## 발소리 쪽으로 돌아선 뒤 살피는 시간 (초)과, 가로막힌 소리가 들리는 거리의 비율
const LISTEN_TIME := 2.0
const MUFFLED := 0.65
## 소리의 방향은 이 간격으로만 어림한다
const HEARING_STEP := deg_to_rad(15.0)

## 정지를 요구하고 기다리는 시간. 한 번 경고한 인물을 다시 찾았을 때는 짧다 (초)
const WARNING_TIME := 1.1
const REWARNING_TIME := 0.35
## 달리는 인물(4.8m/s)보다는 느리고 걷는 인물(2.2m/s)보다는 빠르다
const CHASE_SPEED := 3.6
const CHASE_ACCELERATION := 9.0
const SEARCH_SPEED := 2.2
const RETURN_SPEED := 1.8
## 이 안에서 멈춰 쏘고, 쏜 다음에는 이만큼까지 다가선다 (m)
const FIRE_DISTANCE := 8.5
const STAND_OFF := 4.5
## 사선이 막혀 쏠 자리를 찾을 때는 더 다가간다 (m)
const CLOSE_IN := 2.0
## 총을 겨눌 수 있는 가장 짧은 수평 거리 (m)
const MIN_AIM := 1.35
## 몸과 총구가 표적에서 이만큼 벗어나면 쏘지 않는다
const BODY_ALIGNMENT := deg_to_rad(14.0)
const MUZZLE_ALIGNMENT := deg_to_rad(4.0)
## 사선 옆으로 다른 사람과 띄울 거리와, 표적 뒤로 살필 거리 (m)
const LANE_WIDTH := 0.45
const LANE_BEYOND := 4.0
## 노릴 부위의 순서: 어깨, 허리, 머리, 정강이 (Sight.HEIGHTS의 번호)
const AIM_ROWS: Array[int] = [2, 1, 3, 0]
## 코앞의 인물은 쏘지 않고 개머리판으로 친다 (m, 초)
const STRIKE_DISTANCE := 1.5
const STRIKE_REACH := 1.75
const STRIKE_WINDUP := 0.45
const STRIKE_REST := 1.2
const STRIKE_DAMAGE := 25.0
## 걷다가 다른 사람과 이보다 가까워지면 비켜 간다 (m)
const PERSONAL_SPACE := 0.85
## 순찰 중 앞길을 살피는 거리와, 길에서 이보다 가까운 사람을 막아선 것으로 보는 간격 (m).
## 기본 동선은 순찰 경로와 0.9m 이상 떨어져 있어 여기에 걸리지 않는다
const LOOK_AHEAD := 3.0
const BLOCKING_GAP := 0.7
## 순찰 중에는 한 걸음도 다른 사람과 이보다 가까워지지 않는다 (m)
const CLOSEST_GAP := 0.69
## 비켜 갈 수 없을 때 기다리는 간격과, 비켜 걷는 빠르기 (m, m/s)
const WAIT_GAP := 1.0
const PASS_SPEED := 1.0
## 비켜 간 뒤 이만큼 앞의 경로를 보고 돌아온다 (m)
const REJOIN_DISTANCE := 1.0
## 이보다 빠르면 걷는 사람으로 본다 (m/s). 한 틱에 WARP_DISTANCE(m)보다 멀리 옮겨지면 걸은 것이 아니다
const MOVING_SPEED := 0.15
const WARP_DISTANCE := 0.5
## 진행 방향에서 옆으로 이만큼(사인값) 넘게 벗어나 걸으면 가로지르는 것으로 본다
const CROSSING_SLANT := 0.5
## 가로지르는 사람이 이 시간 안에 앞길에 들어서면 멈춰 기다린다 (초).
## 그 전에 건널 자리를 CROSSING_MARGIN(m)만큼 지나칠 수 있으면 그대로 걷는다
const CROSSING_TIME := 1.2
const CROSSING_MARGIN := 0.35
## 함께 쫓을 때 대상이 이만큼 뒤에 있을 자리까지만 앞질러 간다 (초)
const INTERCEPT_TIME := 0.25
## 본 움직임이 이보다 빠르면 걷거나 달린 것이 아니라 옮겨진 것으로 본다 (m/s)
const INTERCEPT_MAX_SPEED := 6.0
## 걷던 방향에서 이만큼 벗어나면 방향을 바꾼 것으로 본다
const INTERCEPT_TURN := deg_to_rad(12.0)
## 검문할 때 다가서는 거리와, 멈춰 선 뒤 다시 다가가지 않는 여유 (m)
const INSPECT_DISTANCE := 2.6
const INSPECT_SLACK := 0.35
## navigator로 걸을 때 목표 곁에 닿았다고 보는 거리와, 떠난 자리로 곧장 들어서는 거리 (m)
const NEAR_GOAL := 0.35
const HOME_REACH := 0.9
## 이만큼 나아가지 못하면 닫힌 문 앞처럼 더 갈 수 없는 곳으로 본다 (초)
const STALL_TIME := 0.7
## 한 틱에 오르내리는 높이의 한계 (m)와, 건물을 돌아 마지막으로 본 곳까지 가는 시간 (초)
const STEP_RISE := 0.12
const DETOUR_TRAVEL := 40.0

## 순환 경로. at은 지점(X, Z), looks는 도착해서 차례로 볼 방향(도, 북 0 · 서 90 · 남 180), hold는 방향마다 머무는 초
var route_origin := Vector3.ZERO
var route: Array = []
## 시작할 때 0번 지점에서 다음 지점 쪽으로 이미 걸어온 거리 (m)
var head_start := 0.0
## 살필 인물
var target: Character
## 지역 수비대는 조준 대상과 화면을 바라보는 인물이 다를 수 있다.
var observer: Character
## 쏜 총알을 맡길 곳과 경로 밖에서 걸을 길
var bullets: Bullets
var walkways: Walkways
## 지역이 맡기는 길찾기. (순찰병, 목표, 이번 틱의 이동량)을 받아 이번 틱에 설 자리를 돌려준다. 비어 있으면 walkways로 걷는다
var navigator := Callable()
## 순찰 지점을 지금 선 땅의 높이로 본다. 비탈에 세운 순찰대만 켠다
var follows_ground := false
## 높이가 이보다 차이 나는 인물은 보지 않는다 (m)
var sight_height := 1.85
## 가려던 곳으로 나아가지 못한 시간 (초)과, 떠난 자리로 돌아가기 전에 들를 출구. 없으면 Vector3.INF
var stall := 0.0
var way_out := Vector3.INF
## 동료와 함께 쓰는 검문. 없으면 검문하지 않는다
var checkpoint: Checkpoint
## 쏘거나 걸을 때 피할 사람들. 동료 목록에는 자신도 들어 있다
var comrades: Array[Node] = []
var bystanders: Array[Node] = []
## 이 동료도 같은 대상을 발각해 보고 있을 때만 대상의 조금 앞으로 간다. 없으면 늘 대상에게 곧장 간다.
## 같은 틱의 시야를 읽으므로 이 순찰병보다 먼저 트리에 있어야 한다
var intercept_lead: Guard
## 총의 퍼짐과 겨냥 오차를 재현하는 값
var random_seed := 1
## 조준선을 그릴지 (F7 검수용)
var debug_aim := false:
	set(value):
		debug_aim = value
		if not value and is_node_ready():
			_aim_line.hide()

var state := State.PATROL
## 위험도 (0~1)
var gauge := 0.0
## 지금 이 순찰병에게 실제로 보이는 몸의 비율
var exposure := 0.0
## 시야 거리 안이지만 장애물에 완전히 가려졌는지
var covered := false
var last_seen := Vector3.ZERO
## 발소리가 난 어림한 자리. LISTEN이 아니면 Vector3.INF
var last_heard := Vector3.INF
## 이번 틱에 앞질러 가는 자리. 앞지르지 않으면 Vector3.INF. 걷는 데만 쓰고 겨냥이나 수색에는 쓰지 않는다
var intercept_point := Vector3.INF
var speed := 0.0
## 계단을 오르내리는 중인지. 그동안 스스로 보고 듣고 움직이지 않으며 walk_stairs로만 걷는다
var stair_walking := false
var marksman := Marksman.new()

var _next := 0
var _looks: Array = []
var _hold := 0.0
var _unseen := 0.0
var _search := 0.0
## 남은 살피는 시간과 이번 틱에 판정할 발소리
var _listen := 0.0
var _step_origin := Vector3.INF
var _step_radius := 0.0
var _rows: Array[PackedVector3Array] = []
var _warning := 0.0
var _warned := false
## 마지막으로 본 곳에 닿아 둘러보는 중인지와 그때 보던 방향, 가는 데 걸린 시간
## 열린 방 확인은 실제 목격 좌표와 구분한다.
var sweep:=preload("res://src/world/town_sweep.gd").new()
var _room_check := Vector3.INF
var _searching := false
var _search_yaw := 0.0
var _travel := 0.0
## 경로에서 벗어났는지와 벗어난 자리
var _strayed := false
var _left_at := Vector3.ZERO
var _way := Vector3.ZERO
var _goal := Vector3.INF
## navigator를 따라 마지막으로 걸은 방향
var _course := Vector3.ZERO
var _repath := 0.0
var _has_shot := false
var _windup := 0.0
var _strike_rest := 0.0
const UNSTEADY := 0.82
var stumble := 0.0
var _push := Vector3.ZERO
## 맞고 움찔하는 시간과, 다시 멈칫하기까지의 간격 (초). 연달아 맞아도 공격이 계속 미뤄지지 않는다
const FLINCH_TIME := 0.2
const STAGGER_REST := 1.2
## 쓰러지거나 일어나는 시간 (초)과, 누운 몸이 바닥에 묻히지 않게 띄울 높이 (m)
const FALL_TIME := 0.4
const LYING_LIFT := 0.16
var trauma := preload("res://src/combat/trauma.gd").new()
var _downed := false
## 넘어진 정도 (0~1)
var _fall := 0.0
var _flinch := 0.0
var _stagger := 0.0
## 순찰 중 비켜 가고 있는 사람과 그 사람을 지나는 쪽 (진행 방향의 오른쪽 1, 왼쪽 -1). 다 지날 때까지 바꾸지 않는다
var _passing: Node3D
var _pass_side := 1.0
## 다른 사람들의 직전 위치와, 거기서 잰 속도 (m/s)
var _last_positions: Dictionary[Node3D, Vector3] = {}
var _velocities: Dictionary[Node3D, Vector3] = {}
## 마지막으로 실제로 본 인물과 그 물리 틱
var _sighted: Character
var _sight_frame := -1
## 연달아 본 위치로 잰 대상의 수평 속도 (m/s)와 걷던 방향. 멈추거나 방향을 바꾼 틱의 속도는 0이다
var _seen_velocity := Vector3.ZERO
var _seen_way := Vector3.ZERO

@onready var fan: VisionFan = $VisionFan
@onready var _model: Node3D = $Trooper
@onready var _aim_line: AimLine = $AimLine


func _ready() -> void:
	# 인물이 움직인 다음에 보고, 카메라보다 먼저 움직인다
	process_physics_priority = 5
	reset()


## 처음 자리와 상태로 되돌린다
func reset() -> void:
	sweep=preload("res://src/world/town_sweep.gd").new()
	state = State.PATROL
	gauge = 0.0
	exposure = 0.0
	covered = false
	last_seen = Vector3.ZERO
	_room_check = Vector3.INF
	last_heard = Vector3.INF
	speed = 0.0
	_unseen = 0.0
	_search = 0.0
	_listen = 0.0
	_step_origin = Vector3.INF
	_rows = []
	_warning = 0.0
	_warned = false
	_searching = false
	_travel = 0.0
	_strayed = false
	_goal = Vector3.INF
	_course = Vector3.ZERO
	stall = 0.0
	way_out = Vector3.INF
	_repath = 0.0
	_has_shot = false
	_windup = 0.0
	_strike_rest = 0.0
	stumble = 0.0
	trauma.reset()
	$SearchLight.show()
	fan.set_shown(debug_aim)
	_downed = false
	_fall = 0.0
	_flinch = 0.0
	_stagger = 0.0
	_passing = null
	_pass_side = 1.0
	_last_positions.clear()
	_velocities.clear()
	intercept_point = Vector3.INF
	_sighted = null
	_sight_frame = -1
	_seen_velocity = Vector3.ZERO
	_seen_way = Vector3.ZERO
	marksman.reset(random_seed)
	_looks = []
	_next = 1 % route.size()
	position = _point(0)
	position.y = route_origin.y
	if route.size() > 1:
		position = position.move_toward(_point(_next), head_start)
		rotation.y = _yaw_to(_point(_next))
	else:
		rotation.y = deg_to_rad(route[0].looks[0])
	_model.hide()
	_model.position = Vector3.ZERO
	_model.basis = Basis.IDENTITY
	_model.reset_weapon()
	_model.set_motion(0.0, false)
	_aim_line.hide()
	reset_physics_interpolation()


## 밀린 동안 총과 근접 공격은 중단한다. 이동할 자리마다 벽과 사람을 확인한다.
func shoved(direction: Vector3) -> void:
	if trauma.down():
		return
	stumble = UNSTEADY
	_push = (direction * Vector3(1,0,1)).normalized()
	_windup = 0.0
	_strike_rest = STRIKE_REST
	speed = 0.0
	if not _strayed:
		_left_at = position
		_strayed = true
	doorway_changed()
	_lower_weapon()


func _recoil(delta: float) -> void:
	var rush := maxf(0.0,1.0 - (UNSTEADY-stumble)/0.36)
	stumble = maxf(0.0,stumble-delta)
	var step := position + _push * rush * 5.0 * delta
	if rush > 0 and _can_shift(step):
		var room := true
		for person: Node3D in comrades + bystanders:
			if person != self and person.global_position.distance_to(step)<0.70:
				room=false
				break
		if room:
			position=step
	_model.set_motion(rush*2.1,true)
	_model.visible = _target_sees_me()
	_place_model()
	_model.rotation.x = -0.23*sin(PI*stumble/UNSTEADY)


## 맨손 폭행을 직접 당했거나(direct) 눈으로 확인했다. 검문을 끝내고 바로 쫓는다
func assaulted(who: Character, direct: bool, power := 0.0, lethal := false) -> void:
	var awake := not trauma.down()
	if direct:
		trauma.hit(true, power, lethal)
	if not awake:
		return
	if checkpoint != null:
		checkpoint.provoke(who)
	if trauma.down():
		_collapse()
		return
	if direct:
		_flinch = FLINCH_TIME
		if _stagger <= 0.0:
			_stagger = STAGGER_REST
	if stair_walking or who != target or not _is_threat():
		return
	last_seen = who.global_position
	_room_check = Vector3.INF
	_unseen = 0.0
	gauge = 1.0
	if state != State.ALERT:
		state = State.ALERT
		_warning = REWARNING_TIME
		spotted.emit()
		if not _warned:
			warned.emit(eye())
		_warned = true


func _collapse() -> void:
	_downed = true
	$SearchLight.hide()
	fan.set_shown(false)
	stand_down()
	speed = 0.0
	_flinch = 0.0
	_stagger = 0.0
	_passing = null


## 깨어나면 누가 어디 있는지 모르는 채 제자리에서 둘러본다
func _wake() -> void:
	_downed = false
	$SearchLight.show()
	fan.set_shown(debug_aim)
	if stair_walking:
		return
	state = State.SEARCH
	_search = SEARCH_TIME
	_searching = true
	_search_yaw = rotation.y
	last_seen = global_position - global_basis.z


func _physics_process(delta: float) -> void:
	trauma.tick(delta)
	if _downed and not trauma.down():
		_wake()
	elif trauma.down() and not _downed:
		# 저장에서 되살린 기절과 죽음은 이미 누운 채로 시작한다
		_collapse()
		_fall = 1.0
	_flinch = maxf(_flinch - delta, 0.0)
	_stagger = maxf(_stagger - delta, 0.0)
	_fall = move_toward(_fall, 1.0 if _downed else 0.0, delta / FALL_TIME)
	if _downed or _fall > 0.0:
		_hold_still()
		return
	if stair_walking:
		return
	_track_people(delta)
	_watch(delta)
	if stumble > 0.0:
		_recoil(delta)
		return
	if _stagger > STAGGER_REST - FLINCH_TIME:
		_hold_still()
		return
	_hear()
	_decide(delta)
	if state != State.LISTEN:
		last_heard = Vector3.INF
	if state != State.ALERT:
		_drop_intercept()
	if state != State.PATROL:
		_passing = null
	match state:
		State.PATROL:
			_patrol(delta)
		State.SUSPECT:
			_stop(delta)
			_turn(_yaw_to(last_seen), TURN_SPEED, delta)
		State.ALERT:
			if _is_holding_fire():
				_inspect(delta)
			else:
				_pursue(delta)
		State.SEARCH:
			_search_around(delta)
		State.RETURN:
			_return_to_route(delta)
		State.LISTEN:
			_listen_around(delta)
	_model.set_motion(speed, state not in [State.PATROL, State.RETURN, State.LISTEN])
	_model.visible = _target_sees_me()
	marksman.gun.tick(delta, speed)
	if marksman.gun.ammo == 0 or state != State.ALERT and marksman.gun.ammo <= Firearm.MAGAZINE / 2:
		if marksman.gun.reload():
			reloading.emit(_model.muzzle_position() - _model.muzzle_direction() * 0.48)
	if state == State.ALERT and not _is_holding_fire():
		_use_weapon(delta)
	else:
		_windup = 0.0
		_lower_weapon()
	_place_model()


func _hold_still() -> void:
	speed = 0.0
	_model.set_motion(0.0, not _downed)
	_model.visible = _target_sees_me()
	_place_model()


func eye() -> Vector3:
	return global_position + Vector3.UP * Sight.EYE_HEIGHT


func _watch(delta: float) -> void:
	exposure = 0.0
	covered = false
	_rows = []
	_seen_velocity = Vector3.ZERO
	if _is_threat():
		var offset := (target.global_position - global_position) * Vector3(1, 0, 1)
		if absf(target.global_position.y - global_position.y) <= sight_height and offset.length() <= Sight.RANGE:
			var rows := Sight.visible_rows(_space(), eye(), target.global_position, target.height)
			var open := Sight.shown(rows)
			covered = is_zero_approx(open)
			if Sight.in_view(-global_basis.z, offset):
				exposure = open
				_rows = rows
		if exposure > 0.0:
			_observe_motion(delta)
			_room_check = Vector3.INF
			last_seen = target.global_position
			_unseen = 0.0
			var running := target.state == Character.State.RUN
			gauge = minf(gauge + Sight.rate(exposure, offset.length(), target.crouched, running) * delta, 1.0)
			return
	_unseen += delta
	if _unseen > FORGET_DELAY:
		gauge = maxf(gauge - FORGET_RATE * delta, 0.0)


## 발소리를 받아 둔다. 들었는지는 이번 틱의 시야를 살핀 뒤 _hear에서 정한다
func hear_step(origin: Vector3, radius: float) -> void:
	if stair_walking or trauma.down():
		return
	if not is_physics_processing() or not is_inside_tree() or absf(origin.y - global_position.y) > 1.85:
		return
	_step_origin = origin
	_step_radius = radius


## 보이지 않는 인물의 발소리만 듣는다. 위험도와 last_seen은 건드리지 않는다
func _hear() -> void:
	var origin := _step_origin
	_step_origin = Vector3.INF
	if not origin.is_finite() or exposure > 0.0 or not _is_threat():
		return
	if state not in [State.PATROL, State.RETURN, State.LISTEN]:
		return
	var distance := ((origin - global_position) * Vector3(1, 0, 1)).length()
	if distance > _step_radius:
		return
	if distance > _step_radius * MUFFLED and not Sight.is_clear(_space(), eye(), origin + Vector3.UP * 0.3):
		return
	# 소리가 난 방향과 거리만 어림해 순찰 경로와 같은 좌표계에 남긴다.
	var yaw := snappedf(_yaw_to(get_parent_node_3d().to_local(origin)), HEARING_STEP)
	last_heard = position + Vector3.FORWARD.rotated(Vector3.UP, yaw) * maxf(roundf(distance), 1.0)
	_listen = LISTEN_TIME
	state = State.LISTEN


## 바로 앞 틱에도 본 대상만, 두 위치의 차이로 속도를 잰다. last_seen을 옮기기 전에 부른다.
## 다시 찾았거나 옮겨졌거나 멈췄거나 방향을 바꿨으면 속도를 0으로 두고 처음부터 다시 본다
func _observe_motion(delta: float) -> void:
	var frame := Engine.get_physics_frames()
	var consecutive := _sighted == target and _sight_frame == frame - 1 and delta > 0.0
	_sighted = target
	_sight_frame = frame
	var moved := target.global_position - last_seen
	if not consecutive or moved.length() > INTERCEPT_MAX_SPEED * delta:
		_seen_way = Vector3.ZERO
		return
	var velocity := moved * Vector3(1, 0, 1) / delta
	if velocity.length() <= MOVING_SPEED:
		_seen_way = Vector3.ZERO
	elif _seen_way.is_zero_approx() or _seen_way.angle_to(velocity) > INTERCEPT_TURN:
		_seen_way = velocity.normalized()
	else:
		_seen_velocity = velocity


## 이번 물리 틱에 who를 발각한 채 실제로 보고 있는지. 움직임이 멈춘 순찰병의 지난 시야는 치지 않는다
func is_tracking(who: Character) -> bool:
	return state == State.ALERT and exposure > 0.0 and target == who and _sighted == who and _is_threat() \
			and _sight_frame == Engine.get_physics_frames()


func _decide(delta: float) -> void:
	if state != State.ALERT and exposure > 0.0 and gauge >= 1.0:
		state = State.ALERT
		var first := not _warned
		_warning = WARNING_TIME if first else REWARNING_TIME
		_warned = true
		if checkpoint != null and checkpoint.enabled:
			# 정지 요구는 처음 발각한 한 명만 한다. 이미 불응한 인물은 다시 세우지 않고 쫓는다
			if checkpoint.begin(target):
				spotted.emit()
				warned.emit(eye())
			return
		spotted.emit()
		if first:
			warned.emit(eye())
		return
	match state:
		State.PATROL, State.RETURN:
			if exposure > 0.0 and gauge >= SUSPECT_AT:
				state = State.SUSPECT
		State.SUSPECT:
			if gauge <= CALM_AT:
				_calm_down()
		State.ALERT:
			if _unseen > LOSE_TIME:
				state = State.SEARCH
				_search = SEARCH_TIME
				_searching = false
				_travel = 0.0
		State.SEARCH:
			if exposure > 0.0:
				_searching = false
				_travel = 0.0
			elif _searching or _is_post():
				_search -= delta
			if _search <= 0.0:
				_calm_down()
		State.LISTEN:
			if exposure > 0.0 and gauge >= SUSPECT_AT:
				state = State.SUSPECT
			elif _listen <= 0.0 or not _is_threat():
				_calm_down()


func _calm_down() -> void:
	_room_check = Vector3.INF
	way_out = Vector3.INF
	state = State.RETURN if _strayed else State.PATROL
	_repath = 0.0


## 쫓거나 의심하던 일을 그만두고, 걷던 자리에서 이어서 경로로 돌아간다
func stand_down() -> void:
	if _fall <= 0.0:
		_model.rotation.x = 0
	if state not in [State.PATROL, State.RETURN]:
		_calm_down()
	gauge = 0.0
	exposure = 0.0
	covered = false
	last_seen = Vector3.ZERO
	_room_check = Vector3.INF
	_unseen = 0.0
	_sighted = null
	_sight_frame = -1
	last_heard = Vector3.INF
	_step_origin = Vector3.INF
	_rows = []
	_search = 0.0
	_searching = false
	_travel = 0.0
	_listen = 0.0
	_warning = 0.0
	_warned = false
	_windup = 0.0
	_strike_rest = 0.0
	stumble = 0.0
	_seen_velocity = Vector3.ZERO
	_seen_way = Vector3.ZERO
	_drop_intercept()
	_lower_weapon()


## 추격과 수색을 마치고 경로에 돌아와 있는지
func is_calm() -> bool:
	return state in [State.PATROL, State.LISTEN] and not _strayed and gauge < SUSPECT_AT


## 쓰러졌거나 이미 도착했거나 검문을 통과한 인물은 더 쫓지 않는다
func _is_threat() -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and target.health.is_alive() and not target.health.safe \
			and (checkpoint == null or not checkpoint.is_cleared(target))


## 검문이 끝날 때까지는 누구도 겨누거나 치지 않는다
func _is_holding_fire() -> bool:
	return checkpoint != null and checkpoint.is_active()


func _is_post() -> bool:
	return route.size() < 2


func _space() -> PhysicsDirectSpaceState3D:
	return get_world_3d().direct_space_state


## 걷기 → 멈춰 살핌 → 다음 지점 쪽으로 회전 → 걷기. 서 있거나 마주 오는 사람은 옆으로 비켜 가고, 자리가 없으면 기다린다.
## 가로지르는 사람은 먼저 보내고, 같은 쪽으로 걷는 사람은 앞지르지 않고 간격을 두고 따라간다
func _patrol(delta: float) -> void:
	if not _looks.is_empty():
		if _turn(deg_to_rad(_looks[0]), TURN_SPEED, delta):
			_hold -= delta
			if _hold <= 0.0:
				_looks.pop_front()
				_hold = _hold_time()
		return
	if route.size() < 2:
		_turn(deg_to_rad(route[0].looks[0]), TURN_SPEED, delta)
		return
	var goal := _point(_next)
	var left := position.distance_to(goal)
	if left < 0.01:
		speed = 0.0
		position = goal
		_looks = route[_next].get("looks", []).duplicate()
		_next = (_next + 1) % route.size()
		_hold = _hold_time()
		_passing = null
		return
	# 지점 앞에서 줄여 멈춘다
	var pace := clampf(sqrt(2.0 * ACCELERATION * left), 0.1, WALK_SPEED)
	var aim := goal
	var off_route := not _is_on_route(position)
	if _passing != null and (_has_passed() or _is_walking_off(_passing)):
		_passing = null
	if _passing == null:
		var ahead := _path_ahead()
		if off_route:
			aim = walkways.next(_space(), position, ahead[1])
		var blocker := _first_on(ahead)
		if blocker != null and (_is_walking_off(blocker) or not _start_passing(blocker)):
			pace = minf(pace, sqrt(2.0 * ACCELERATION * maxf(_gap(position, blocker) - WAIT_GAP, 0.0)))
	if _passing != null:
		var points := _pass_points(_passing, _pass_side)
		aim = points[0] if _pass_lateral() < PERSONAL_SPACE - 0.05 else points[1]
		pace = minf(pace, PASS_SPEED)
	pace = minf(pace, sqrt(2.0 * ACCELERATION * _room_before_crossing()))
	var detouring := off_route or _passing != null
	var facing := _turn(_yaw_to(aim), TURN_SPEED, delta)
	# 비켜 가거나 돌아오는 동안에는 몸을 마저 돌리면서 걷는다
	if facing or detouring and absf(angle_difference(rotation.y, _yaw_to(aim))) < 0.8:
		speed = move_toward(speed, pace, ACCELERATION * delta)
		if not _advance(aim, delta):
			_passing = null
	elif detouring:
		speed = move_toward(speed, 0.0, ACCELERATION * delta)


## 이전 지점에서 다음 지점으로 가는 방향
func _lane() -> Vector3:
	return _point(posmod(_next - 1, route.size())).direction_to(_point(_next))


## 이전 지점에서 along만큼 간 경로 위의 자리. 다음 지점을 넘지 않는다
func _route_at(along: float) -> Vector3:
	return _point(posmod(_next - 1, route.size())).move_toward(_point(_next), maxf(along, 0.0))


## at까지 경로를 따라 온 거리
func _along(at: Vector3) -> float:
	return (at - _point(posmod(_next - 1, route.size()))).dot(_lane())


func _is_on_route(at: Vector3) -> bool:
	return at.distance_to(_route_at(_along(at))) < 0.01


## 지금 자리에서 앞으로 걸을 길. 경로를 벗어나 있으면 조금 앞에서 경로로 돌아온다
func _path_ahead() -> PackedVector3Array:
	var along := _along(position)
	var path := PackedVector3Array([position])
	if not _is_on_route(position):
		path.append(_route_at(along + REJOIN_DISTANCE))
	path.append(_route_at(along + LOOK_AHEAD))
	return path


func _gap(at: Vector3, other: Node3D) -> float:
	return ((other.global_position - at) * Vector3(1, 0, 1)).length()


## 다른 사람들이 실제로 움직인 거리로 속도를 잰다. 틱마다 들쭉날쭉한 움직임은 고르게 편다
func _track_people(delta: float) -> void:
	for other: Node3D in comrades + bystanders:
		if other == self:
			continue
		var moved: Vector3 = (other.global_position - _last_positions.get(other, other.global_position)) * Vector3(1, 0, 1)
		if moved.length() > WARP_DISTANCE:
			moved = Vector3.ZERO
		var before: Vector3 = _velocities.get(other, Vector3.ZERO)
		_velocities[other] = before.lerp(moved / delta, minf(delta * 12.0, 1.0))
		_last_positions[other] = other.global_position


## other가 걸어가는 속도. 서 있으면 0이다. 순찰 중인 동료는 잠시 비켜 걷더라도 경로 방향으로 본다
func _heading(other: Node3D) -> Vector3:
	var velocity: Vector3 = _velocities.get(other, Vector3.ZERO)
	var guard := other as Guard
	if guard != null and guard.state == State.PATROL:
		velocity = guard._lane() * guard.speed
	return velocity if velocity.length() > MOVING_SPEED else Vector3.ZERO


## 가로지르거나 같은 쪽으로 걷고 있어 비켜 갈 상대가 아닌지. 서 있거나 마주 오면 false
func _is_walking_off(other: Node3D) -> bool:
	var heading := _heading(other)
	if heading.is_zero_approx():
		return false
	return _is_crossing(heading) or heading.dot(_lane()) > 0.0


func _is_crossing(heading: Vector3) -> bool:
	return absf(heading.dot(_lane().cross(Vector3.UP))) > heading.length() * CROSSING_SLANT


## 곧 앞길을 가로지를 사람과 WAIT_GAP을 두고 멈출 자리까지 남은 거리. 기다릴 사람이 없으면 INF
func _room_before_crossing() -> float:
	var room := INF
	var lane := _lane()
	var right := lane.cross(Vector3.UP)
	for other: Node3D in comrades + bystanders:
		if other == self:
			continue
		var heading := _heading(other)
		if heading.is_zero_approx() or not _is_crossing(heading):
			continue
		var offset := other.global_position - position
		var drift := heading.dot(right)
		# 앞길 한가운데까지 남은 옆 거리. 지나간 다음에는 음수다
		var left := -offset.dot(right) * signf(drift)
		var entering := maxf(left - BLOCKING_GAP, 0.0) / absf(drift)
		if left < -BLOCKING_GAP or entering > CROSSING_TIME:
			continue
		var ahead := offset.dot(lane) + heading.dot(lane) * maxf(left, 0.0) / absf(drift)
		var clearing := (ahead + CROSSING_MARGIN) / WALK_SPEED + (WALK_SPEED - speed) / ACCELERATION
		if ahead <= 0.0 or clearing < entering:
			continue
		room = minf(room, maxf(ahead - WAIT_GAP, 0.0))
	return room


## path를 막고 있는 가장 가까운 사람. 이미 등 뒤에 있는 사람은 막지 않는다
func _first_on(path: PackedVector3Array, ignored: Node3D = null) -> Node3D:
	var first: Node3D = null
	for other: Node3D in comrades + bystanders:
		if other == self or other == ignored:
			continue
		for i in path.size() - 1:
			if (other.global_position - path[i]).dot(path[i + 1] - path[i]) <= 0.0:
				continue
			var nearest := Geometry3D.get_closest_point_to_segment(other.global_position, path[i], path[i + 1])
			if _gap(nearest, other) < BLOCKING_GAP and (first == null or _gap(position, other) < _gap(position, first)):
				first = other
	return first


## 비켜 갈 쪽을 정한다. 이미 치우친 쪽, 똑바로 마주했으면 오른쪽부터 본다. 양쪽 다 막혔으면 false
func _start_passing(other: Node3D) -> bool:
	# 다음 지점을 차지하고 있으면 돌아갈 곳이 없다
	if _gap(_point(_next), other) < BLOCKING_GAP:
		return false
	var lateral := (position - other.global_position).dot(_lane().cross(Vector3.UP))
	var side := -1.0 if lateral < -0.05 else 1.0
	var sides: Array[float] = [side, -side]
	var guard := other as Guard
	if guard != null and guard._passing == self:
		# 상대가 먼저 비키기 시작했다. 마주 오면 서로 같은 손 쪽으로 비키고, 아니면 지나가게 기다린다
		sides.clear()
		if _lane().dot(guard._lane()) < -0.5:
			sides.append(guard._pass_side)
	for each in sides:
		if _can_pass(other, each):
			_passing = other
			_pass_side = each
			return true
	return false


## 옆으로 나가서 지나친 뒤 경로로 돌아올 때까지 벽과 차, 다른 사람에게 막히지 않는지
func _can_pass(other: Node3D, side: float) -> bool:
	if _is_wide_detour(other, side):
		return false
	var path := PackedVector3Array([position])
	path.append_array(_pass_points(other, side))
	path.append(_route_at(_along(path[2]) + REJOIN_DISTANCE))
	if _first_on(path, other) != null:
		return false
	for i in path.size() - 1:
		if not walkways.can_walk(_space(), path[i], path[i + 1]):
			return false
	return true


## other 앞에서 옆으로 나설 자리와, 그 옆을 지나 경로로 돌아오기 시작할 자리
func _pass_points(other: Node3D, side: float) -> PackedVector3Array:
	var lane := _lane()
	var aside := lane.cross(Vector3.UP) * side
	var beside := other.global_position + aside * maxf((position - other.global_position).dot(aside), PERSONAL_SPACE)
	var progress := (position - other.global_position).dot(lane)
	return PackedVector3Array([
		beside + lane * maxf(progress, -PERSONAL_SPACE),
		beside + lane * maxf(progress, _pass_length(other)),
	])


## other를 지나 더 걸을 거리. 다음 지점이 가까우면 그 옆까지만 간다
func _pass_length(other: Node3D) -> float:
	return minf(PERSONAL_SPACE, (_point(_next) - other.global_position).dot(_lane()))


## 비켜 가는 쪽으로 벌어진 거리
func _pass_lateral() -> float:
	return (position - _passing.global_position).dot(_lane().cross(Vector3.UP)) * _pass_side


## 움직이는 사람을 피하느라 경로에서 한없이 밀려나지 않게 한다
func _is_wide_detour(other: Node3D, side: float) -> bool:
	var from_route := (other.global_position - _point(_next)).dot(_lane().cross(Vector3.UP))
	return from_route * side + PERSONAL_SPACE > PERSONAL_SPACE * 2.0


## 다 지나쳤거나, 상대가 움직여 더는 이쪽으로 비켜 갈 까닭이 없는지
func _has_passed() -> bool:
	return (position - _passing.global_position).dot(_lane()) >= _pass_length(_passing) - 0.05 \
			or _gap(position, _passing) > LOOK_AHEAD + BLOCKING_GAP + 0.3 \
			or _gap(_point(_next), _passing) < BLOCKING_GAP \
			or _is_wide_detour(_passing, _pass_side)


## 순찰 중의 한 걸음. 다른 사람에게 너무 다가서거나, 경로 밖에서 벽과 차에 닿으면 그 자리에 멈추고 false
func _advance(to: Vector3, delta: float) -> bool:
	var at := position.move_toward(to, speed * delta)
	var open := _is_on_route(at) or walkways.can_walk(_space(), position, at)
	for other: Node3D in comrades + bystanders:
		if other != self and _gap(at, other) < minf(CLOSEST_GAP, _gap(position, other)):
			open = false
	if open:
		position = at
	else:
		speed = 0.0
	return open


## 하던 걸음을 줄여 멈춘다
func _stop(delta: float) -> void:
	_drop_intercept()
	speed = move_toward(speed, 0.0, (CHASE_ACCELERATION if _strayed else ACCELERATION) * delta)
	if _strayed:
		if _goal.is_finite():
			if navigator.is_valid():
				_follow(_goal, delta)
			else:
				_step(_way, delta)
	elif not _is_post():
		_advance(_point(_next), delta)


## 멈추기를 기다렸다가, 직접 보고 있을 때만 다가가 확인한다. 초소이거나 길이 막혔으면 보이는 자리에서 확인한다.
## 대상이 가려지면 제자리에서 마지막으로 본 쪽을 보고, 검문에 아무것도 알리지 않는다
func _inspect(delta: float) -> void:
	# 불응하면 다시 찾았을 때처럼 짧게 뜸을 들인 뒤 처음부터 겨눈다
	_warning = REWARNING_TIME
	_windup = 0.0
	_strike_rest = maxf(_strike_rest - delta, 0.0)
	var reach := INSPECT_DISTANCE + (INSPECT_SLACK if is_zero_approx(speed) else 0.0)
	var settled := false
	if exposure <= 0.0 or target != checkpoint.subject or _is_post() \
			or checkpoint.phase in [Checkpoint.Phase.STOP, Checkpoint.Phase.DISARM] \
			or checkpoint.is_approach_over() or _distance() <= reach:
		_stop(delta)
		settled = is_zero_approx(speed)
	else:
		settled = _go(last_seen, SEARCH_SPEED, delta, true)
	_turn(_yaw_to(last_seen), ALERT_TURN_SPEED, delta)
	if exposure > 0.0 and target == checkpoint.subject:
		checkpoint.report(last_seen, settled)


## 경고 → 쏠 자리까지 추격 → 멈춰 서서 사격. 총은 _use_weapon이 다룬다
func _pursue(delta: float) -> void:
	_warning = maxf(_warning - delta, 0.0)
	_strike_rest = maxf(_strike_rest - delta, 0.0)
	if _warning > 0.0 or _windup > 0.0:
		_stop(delta)
	elif exposure > 0.0 and _distance() < STRIKE_DISTANCE and _strike_path_open():
		_stop(delta)
		if _strike_rest <= 0.0:
			_windup = STRIKE_WINDUP
	elif _is_post() or _holds_ground():
		_stop(delta)
	else:
		var ahead := _find_intercept()
		# 예측을 시작하거나 취소할 때 이동 거리가 짧아도 길을 즉시 한 번만 갱신한다.
		if intercept_point.is_finite() or ahead.is_finite():
			_repath = 0.0
		intercept_point = ahead
		_go(ahead if ahead.is_finite() else last_seen, CHASE_SPEED, delta, exposure > 0.0)
		if exposure <= 0.0:
			return
	_turn(_yaw_to(last_seen), ALERT_TURN_SPEED, delta)
	if _windup > 0.0:
		_windup = maxf(_windup - delta, 0.0)
		if _windup <= 0.0:
			_strike()


## 동료와 함께 대상을 보고 있을 때 앞질러 갈 자리. 대상이 거기까지 가는 길이 지금 다 보이고,
## 대상과 자신 모두 곧장 걸어갈 수 있어야 한다. 아니면 Vector3.INF
func _find_intercept() -> Vector3:
	if _seen_velocity.is_zero_approx() or not is_instance_valid(intercept_lead):
		return Vector3.INF
	if not is_tracking(target) or not intercept_lead.is_tracking(target):
		return Vector3.INF
	var space := _space()
	var ahead := _seen_velocity * INTERCEPT_TIME
	var chest := Vector3.UP * target.height * Sight.HEIGHTS[2]
	for part: float in [0.5, 1.0]:
		var at := last_seen + ahead * part
		if not Sight.in_view(-global_basis.z, at - global_position) or not Sight.is_clear(space, eye(), at + chest):
			return Vector3.INF
	var point := last_seen + ahead
	if not walkways.can_walk(space, last_seen, point) or not walkways.can_walk(space, position, point):
		return Vector3.INF
	return point


## 멈추거나 수색으로 넘어갈 때도 감속하는 동안에는 실제로 본 자리 쪽으로만 걷는다.
func _drop_intercept() -> void:
	if intercept_point.is_finite():
		intercept_point = Vector3.INF
		_plan(last_seen)


## 멈춰 서서 쏠 때인지. 쏘고 쉬는 동안에는 더 다가선다
func _holds_ground() -> bool:
	if exposure <= 0.0:
		return false
	if marksman.is_busy():
		return true
	var distance := _distance()
	if distance < STRIKE_DISTANCE and not _strike_path_open():
		return false
	if not _has_shot:
		return distance <= CLOSE_IN
	var may_fire := marksman.phase == Marksman.Phase.IDLE and not marksman.gun.reloading and marksman.gun.ammo > 0
	return distance <= (FIRE_DISTANCE if may_fire else STAND_OFF)


func _distance() -> float:
	return ((last_seen - global_position) * Vector3(1, 0, 1)).length()


## 눈은 담장 위로 내다볼 수 있어도 총몸이 통과할 수는 없다. 준비와 타격 때 각각 확인한다.
func _strike_path_open() -> bool:
	return Sight.is_clear(_space(), global_position + Vector3.UP * 1.05, last_seen + Vector3.UP * target.height * 0.66)


func _strike() -> void:
	_strike_rest = STRIKE_REST
	var way := _flat_way(last_seen)
	if exposure > 0.0 and _distance() < STRIKE_REACH and (-global_basis.z).angle_to(way) < deg_to_rad(50.0) and _strike_path_open():
		target.take_hit(STRIKE_DAMAGE, way, target.global_position + Vector3.UP * target.height * 0.7)


## 문이 움직인 틱에는 예전 경로로 더 나아가지 않는다.
func doorway_changed() -> void:
	_repath = 0.0
	_goal = Vector3.INF


## 복도에서 열린 문을 확인했다. 안에 누가 있는지 모르는 상태로 문턱까지만 진입한다.
func check_room(inside: Vector3) -> void:
	if trauma.down() or state != State.PATROL or exposure > 0.0:
		return
	_room_check = inside
	state = State.SEARCH
	_search = SEARCH_TIME
	_searching = false
	_travel = 0.0
	_looks.clear()


## 마지막으로 본 곳까지만 가서 둘러본다. 초소는 제자리에서 그쪽을 살핀다
func _search_around(delta: float) -> void:
	var destination := _room_check if _room_check.is_finite() else last_seen
	if not _is_post() and not _searching:
		_travel += delta
		if exposure > 0.0:
			_turn(_yaw_to(last_seen), ALERT_TURN_SPEED, delta)
		if _go(destination, SEARCH_SPEED, delta, exposure > 0.0) or _travel > (DETOUR_TRAVEL if sweep.door>=0 or navigator.is_valid() else SEARCH_TRAVEL):
			_searching = true
			_search_yaw = rotation.y
		return
	_stop(delta)
	var elapsed := SEARCH_TIME - _search
	var yaw := _yaw_to(last_seen) + sin(elapsed * 2.2) * deg_to_rad(22.0)
	if not _is_post():
		yaw = _search_yaw + sin(elapsed * 1.9) * deg_to_rad(80.0)
	_turn(yaw, TURN_SPEED, delta)


## 멈춰서 소리 난 쪽으로 돌아선 다음 좌우를 잠깐 살핀다. 또 들리면 그쪽부터 다시 본다
func _listen_around(delta: float) -> void:
	_stop(delta)
	var yaw := _yaw_to(last_heard)
	if _listen >= LISTEN_TIME and not _turn(yaw, TURN_SPEED, delta):
		return
	_listen -= delta
	_turn(yaw + sin((LISTEN_TIME - _listen) * PI) * deg_to_rad(22.0), TURN_SPEED, delta)


func _return_to_route(delta: float) -> void:
	if navigator.is_valid() and not way_out.is_finite() and _is_beside(_left_at):
		# 길찾기가 남긴 마지막 걸음이다. 떠난 자리에 정확히 서야 순찰을 이어 간다
		speed = move_toward(speed, 1.0, CHASE_ACCELERATION * delta)
		_turn(_yaw_to(_left_at), ALERT_TURN_SPEED, delta)
		position = position.move_toward(_left_at, speed * delta)
	else:
		_go(way_out if way_out.is_finite() else _left_at, RETURN_SPEED, delta)
	if position.distance_to(_left_at) < 0.05:
		position = _left_at
		speed = 0.0
		state = State.PATROL
		_strayed = false
		_warned = false


## 장애물을 돌아 goal로 간다. 더 갈 수 없는 곳까지 갔으면 true. facing_away면 가는 쪽을 보지 않는다
func _go(goal: Vector3, top_speed: float, delta: float, facing_away := false) -> bool:
	if not _strayed:
		_strayed = true
		_left_at = position
	if navigator.is_valid():
		return _go_around(goal, top_speed, delta, facing_away)
	_repath -= delta
	if _repath <= 0.0 or goal.distance_to(_goal) > 0.4 or position.distance_to(_way) < 0.03:
		_plan(goal)
	var left := position.distance_to(_way)
	if left < 0.03:
		speed = 0.0
		return true
	var pace := top_speed
	if not facing_away:
		# 가는 쪽으로 몸을 돌리는 동안에는 천천히 걷는다
		_turn(_yaw_to(_way), ALERT_TURN_SPEED, delta)
		pace *= clampf((-global_basis.z).dot(_flat_way(_way)), 0.2, 1.0)
	speed = move_toward(speed, pace, CHASE_ACCELERATION * delta)
	_step(_way, delta)
	return false


## goal까지 곧장 걸어갈 다음 지점을 새로 정한다
func _plan(goal: Vector3) -> void:
	_goal = goal
	_repath = 0.25
	if navigator.is_valid():
		_way = goal
		return
	_way = sweep.next(position,goal,state==State.RETURN) if sweep.door>=0 else walkways.next(_space(), position, goal)


## navigator가 고른 길로 한 틱 걷는다. 목표 곁에 닿았거나 닫힌 문 앞처럼 한동안 더 갈 수 없으면 true
func _go_around(goal: Vector3, top_speed: float, delta: float, facing_away: bool) -> bool:
	if goal.distance_to(_goal) > PERSONAL_SPACE:
		stall = 0.0
	_goal = goal
	if ((goal - position) * Vector3(1, 0, 1)).length() < NEAR_GOAL and absf(goal.y - position.y) < 1.0:
		speed = 0.0
		stall += delta
		return true
	var pace := top_speed
	if not facing_away and not _course.is_zero_approx():
		# 가는 쪽으로 몸을 돌리는 동안에는 천천히 걷는다
		pace *= clampf((-global_basis.z).dot(_course), 0.2, 1.0)
	speed = move_toward(speed, pace, CHASE_ACCELERATION * delta)
	if _follow(goal, delta):
		stall = 0.0
	else:
		speed = 0.0
		stall += delta
	if not facing_away and not _course.is_zero_approx():
		# 한 틱의 걸음은 _yaw_to가 무시할 만큼 짧아 1m로 늘려 넘긴다
		_turn(_yaw_to(position + _course), ALERT_TURN_SPEED, delta)
	return stall >= STALL_TIME


## 이번 틱에 설 자리를 navigator에 물어 옮긴다. 돌려받은 자리가 멀어도 한 걸음만 다가가 순간이동하지 않는다.
## 걸으려던 만큼 나아갔으면 true
func _follow(goal: Vector3, delta: float) -> bool:
	var meters := speed * delta
	if meters <= 0.0:
		return false
	var next: Vector3 = navigator.call(self, goal, meters)
	if not next.is_finite():
		return false
	var stride := ((next - position) * Vector3(1, 0, 1)).limit_length(meters * 1.2 + 0.01)
	var advanced := stride.length() > meters * 0.2
	if advanced:
		_course = stride.normalized()
		stride = _around_people(stride)
	position += stride + Vector3.UP * clampf(next.y - position.y, -STEP_RISE, STEP_RISE)
	return advanced


## 같은 층의 가까운 사람은 옆으로 비켜 걷는다. 비킬 자리가 벽이나 가구면 고른 길 그대로 간다
func _around_people(stride: Vector3) -> Vector3:
	var push := Vector3.ZERO
	for other: Node3D in comrades + bystanders:
		if other == self or absf(other.global_position.y - global_position.y) > 1.0 or ("trauma" in other and other.trauma.down()):
			continue
		var offset := (global_position - other.global_position) * Vector3(1, 0, 1)
		var gap := offset.length()
		if gap >= PERSONAL_SPACE or gap < 0.001:
			continue
		var around := offset.cross(Vector3.UP)
		push += (offset + around * (1.0 if around.dot(stride) >= 0.0 else -1.0)) / gap * (1.0 - gap / PERSONAL_SPACE) * 2.0
	if push.is_zero_approx():
		return stride
	var aside := (_course + push).normalized() * stride.length()
	return aside if _can_shift(position + aside) else stride


## 벽과 가구에 닿지 않고 to로 비켜설 수 있는지. navigator로 걷는 지역에서는 지금 선 층의 높이에서 본다
func _can_shift(to: Vector3) -> bool:
	if not navigator.is_valid():
		return walkways.can_walk(_space(), position, to)
	var level := walkways.elevation
	walkways.elevation = position.y
	var open := walkways.can_walk(_space(), position, to)
	walkways.elevation = level
	return open


## at이 바로 곁에 트여 있어 길을 찾지 않고 들어설 수 있는지. 낮은 가벽 너머는 아니다
func _is_beside(at: Vector3) -> bool:
	if ((at - position) * Vector3(1, 0, 1)).length() > HOME_REACH or absf(at.y - position.y) > 0.6:
		return false
	var space := _space()
	return Sight.is_clear(space, eye(), at + Vector3.UP * Sight.EYE_HEIGHT) \
			and Sight.is_clear(space, global_position + Vector3.UP * 0.4, at + Vector3.UP * 0.4)


## 확인된 직선을 따라 한 틱만큼 걷는다. 앞에 사람이 있으면 벽에 닿지 않는 만큼만 비켜 간다
func _step(to: Vector3, delta: float) -> void:
	var push := Vector3.ZERO
	var way := _flat_way(to)
	for other: Node3D in comrades + bystanders:
		var offset := (position - other.global_position) * Vector3(1, 0, 1)
		var gap := offset.length()
		if other == self or gap >= PERSONAL_SPACE or gap < 0.001:
			continue
		var around := offset.cross(Vector3.UP)
		push += (offset + around * (1.0 if around.dot(way) >= 0.0 else -1.0)) / gap * (1.0 - gap / PERSONAL_SPACE) * 2.0
	if sweep.door<0 and not push.is_zero_approx():
		var aside := position + (way + push).normalized() * speed * delta
		if walkways.can_walk(_space(), position, aside):
			position = aside
			_repath = 0.0
			return
	position = position.move_toward(to, speed * delta)


func _use_weapon(delta: float) -> void:
	if exposure <= 0.0 or _distance() < STRIKE_DISTANCE or _windup > 0.0:
		# 보이지 않으면 바로 사격을 멈춘다. 총은 잠깐 겨눈 채 둔다
		_has_shot = false
		marksman.decide(false, delta)
		if exposure > 0.0 or _unseen > Marksman.PATIENCE:
			_lower_weapon()
		_aim_line.hide()
		return
	var muzzle: Vector3 = _model.muzzle_position()
	var part := _exposed_part(muzzle)
	_has_shot = part.is_finite() and _lane_is_empty(muzzle, part)
	if not part.is_finite():
		part = last_seen + Vector3.UP * target.height * Sight.HEIGHTS[2]
	var velocity := target.velocity * Vector3(1, 0, 1)
	marksman.track(muzzle, part, velocity, delta)
	_model.aim_at_point(_in_front(marksman.aim))
	var steady := _warning <= 0.0 and speed < 0.3 and _has_shot
	if marksman.decide(steady and _is_aligned(marksman.aim), delta):
		_shoot(part, velocity)
	# 조준선은 검수할 때 겨누는 동안만 그린다. 점사 중에는 이미 발사된 탄의 궤적만 보여 준다.
	var show_aim := debug_aim and marksman.phase == Marksman.Phase.AIM and _has_shot and is_seen()
	_aim_line.point(_model.muzzle_position(), marksman.aim, marksman.readiness() if show_aim else 0.0)


func _shoot(part: Vector3, velocity: Vector3) -> void:
	var muzzle: Vector3 = _model.muzzle_position()
	var way := marksman.gun.scatter(muzzle.direction_to(marksman.aim))
	_model.aim_at_point(_in_front(muzzle + way * muzzle.distance_to(marksman.aim)))
	# 총알은 실제 총열이 향한 쪽으로 나간다
	muzzle = _model.muzzle_position()
	way = _model.muzzle_direction()
	var breech := Vector3(global_position.x, muzzle.y, global_position.z)
	if not Sight.is_clear(_space(), breech, muzzle) or (-global_basis.z).angle_to(way) > BODY_ALIGNMENT * 2.0:
		return
	bullets.fire(self, breech, muzzle, way, Firearm.BULLET_SPEED, Firearm.DAMAGE)
	_model.kick()
	marksman.shot(muzzle, part, velocity)


func _lower_weapon() -> void:
	marksman.lose()
	_has_shot = false
	_model.clear_aim()
	_aim_line.hide()


## 눈에 보이면서 총구에서도 막히지 않은 부위. 없으면 Vector3.INF
func _exposed_part(muzzle: Vector3) -> Vector3:
	var space := _space()
	for i in AIM_ROWS:
		if _rows[i].is_empty():
			continue
		var middle := Vector3.ZERO
		for point in _rows[i]:
			middle += point / _rows[i].size()
		if Sight.is_clear(space, muzzle, middle):
			return middle
		for point in _rows[i]:
			if Sight.is_clear(space, muzzle, point):
				return point
	return Vector3.INF


## 표적까지, 그리고 표적 바로 뒤에 동료나 회수반이 없는지
func _lane_is_empty(muzzle: Vector3, part: Vector3) -> bool:
	var way := ((part - muzzle) * Vector3(1, 0, 1)).normalized()
	var reach := ((part - muzzle) * Vector3(1, 0, 1)).length()
	for other: Node3D in comrades + bystanders:
		# 바닥에 누운 동료·주민은 사선을 막지 않는다.
		if other == self or ("trauma" in other and other.trauma.down()):
			continue
		var offset := (other.global_position - muzzle) * Vector3(1, 0, 1)
		var along := offset.dot(way)
		if along < 0.0 or along > reach + LANE_BEYOND or (offset - way * along).length() > LANE_WIDTH + along * 0.04:
			continue
		if along < reach or Sight.is_clear(_space(), part, other.global_position + Vector3.UP):
			return false
	return true


func _is_aligned(point: Vector3) -> bool:
	var muzzle: Vector3 = _model.muzzle_position()
	var way := muzzle.direction_to(point)
	return (-global_basis.z).angle_to(way * Vector3(1, 0, 1)) < BODY_ALIGNMENT \
			and way.angle_to(_model.muzzle_direction()) < MUZZLE_ALIGNMENT


## 총을 겨눌 수 있는 가장 가까운 거리보다 앞에 둔 조준점
func _in_front(point: Vector3) -> Vector3:
	var offset := (point - global_position) * Vector3(1, 0, 1)
	var short := MIN_AIM - offset.length()
	return point if short <= 0.0 else point + (offset.normalized() if offset.length() > 0.01 else -global_basis.z) * short


func _flat_way(to: Vector3) -> Vector3:
	return ((to - position) * Vector3(1, 0, 1)).normalized()


## 다 돌았으면 true
func _turn(yaw: float, turn_speed: float, delta: float) -> bool:
	rotation.y = rotate_toward(rotation.y, yaw, turn_speed * delta)
	return absf(angle_difference(rotation.y, yaw)) < 0.01


func _hold_time() -> float:
	return route[posmod(_next - 1, route.size())].get("hold", 1.2)


func _point(index: int) -> Vector3:
	var at: Vector2 = route[index].at
	var spot := route_origin + Vector3(at.x, 0.0, at.y)
	if follows_ground:
		spot.y = position.y
	return spot


func _yaw_to(at: Vector3) -> float:
	var way := at - position
	return rotation.y if Vector2(way.x, way.z).length() < 0.01 else atan2(-way.x, -way.z)


## 서쪽 보도는 충돌 바닥보다 18mm 높아 표시만 올린다(worker.gd와 같다). 칠 때는 몸을 앞으로 내지른다
func _place_model() -> void:
	var lunge := 0.0
	if _windup > 0.0:
		lunge = 0.12 * sin(PI * (1.0 - _windup / STRIKE_WINDUP))
	elif _strike_rest > STRIKE_REST - 0.2:
		lunge = -0.3 * sin(PI * (STRIKE_REST - _strike_rest) / 0.2)
	var tilt := _fall * _fall * PI * 0.5
	_model.position = Vector3(0.0, 0.018 * smoothstep(12.32, 12.81, -global_position.x) + LYING_LIFT * sin(tilt), lunge)
	if tilt > 0.0:
		_model.basis = Basis(Vector3.UP.cross(trauma.fall_direction), tilt)
	else:
		var pulse := sin(PI * _flinch / FLINCH_TIME)
		_model.basis = Basis(Vector3.RIGHT, 0.16 * pulse)
		if _flinch > 0.0 and navigator.is_valid():
			# 백운시 경비대의 장비를 포함한 외형에만 적용한다. 발과 피격 판정은 그대로 둔다.
			var height := 1.0 - 0.024 * pulse
			var width := 1.0 / sqrt(height)
			_model.basis = _model.basis.scaled_local(Vector3(width, height, width))


## 조종 중인 인물에게 이 순찰병이 보이는지
func is_seen() -> bool:
	return visible and _model.visible


func _target_sees_me() -> bool:
	var viewer := observer if is_instance_valid(observer) else target
	if not is_instance_valid(viewer) or not viewer.is_inside_tree():
		return false
	var from := viewer.global_position + Vector3.UP * viewer.height * 0.93
	var space := get_world_3d().direct_space_state
	if _downed:
		# 발을 축으로 뒤로 누웠으므로 발치와 가슴께를 본다
		var low := global_position + Vector3.UP * 0.3
		return Sight.is_clear(space, from, low) or Sight.is_clear(space, from, low + global_basis.z * 1.3)
	return Sight.is_clear(space, from, eye()) or Sight.is_clear(space, from, global_position + Vector3.UP * 1.1)


## 층을 오갈 때 사라진 대상의 좌표를 넘기지 않고, 순찰 경로에 돌아갈 자리만 보존한다.
func return_point() -> Vector3:
	return _left_at if _strayed else position


func next_waypoint() -> int:
	return _next


func restore_route(index: int, back: Vector3) -> void:
	_next = index % route.size()
	_left_at = back
	_strayed = not position.is_equal_approx(back)
	if _strayed:
		state = State.RETURN


## 다른 층에서 보낸 시간만큼 복도 순찰선을 따라 선행 배치한다. 대상의 위치는 사용하지 않는다.
func join_patrol(seconds: float) -> void:
	if trauma.down():
		return
	for step in route.size():
		var goal := _point(_next)
		var duration := position.distance_to(goal) / WALK_SPEED
		rotation.y = _yaw_to(goal)
		if seconds < duration:
			position = position.move_toward(goal, seconds * WALK_SPEED)
			return
		position = goal
		seconds -= duration
		var pause: float = route[_next].get("hold", 0.0)
		_looks = route[_next].get("looks", []).duplicate()
		_next = (_next + 1) % route.size()
		if seconds < pause and not _looks.is_empty():
			_hold = pause - seconds
			return
		_looks.clear()
		seconds = maxf(seconds - pause, 0.0)


## 계단에 들어선다. 지금 자리와 방향, 속도, 총알은 그대로 두고 하던 공격과 경계, 확인을 모두 잊는다.
## finish_stairs를 부를 때까지 walk_stairs로만 움직인다
func begin_stairs() -> void:
	# 앞지르던 자리를 먼저 지워 stand_down이 길을 다시 잡지 않게 한다
	intercept_point = Vector3.INF
	stand_down()
	# 순찰 상태가 아니어야 방 확인을 맡지 않고, 동료가 옛 경로 대신 실제로 걷는 방향을 읽는다
	state = State.RETURN
	stair_walking = true
	_strayed = false
	_passing = null
	_looks.clear()
	_last_positions.clear()
	_velocities.clear()
	doorway_changed()


## 계단을 걷는 한 틱. to는 이번 틱에 설 자리이고, 지금 자리와 같으면 서 있는다. 겨누거나 쏘지 않는다
func walk_stairs(to: Vector3, delta: float) -> void:
	if trauma.down():
		return
	var step := to - position
	var pace := step.length() / delta if delta > 0 else 0.0
	if pace > MOVING_SPEED:
		# 한 틱의 걸음은 _yaw_to가 무시할 만큼 짧아 1m로 늘려 넘긴다. 서지 않고 꺾으므로 빨리 돈다
		_turn(_yaw_to(position + step.normalized()), ALERT_TURN_SPEED, delta)
	position = to
	speed = move_toward(speed, pace, CHASE_ACCELERATION * delta)
	_model.set_motion(speed, false)
	_model.visible = _target_sees_me()
	marksman.gun.tick(delta, speed)
	_place_model()


## 계단을 벗어나 새 경로를 순찰한다. 지금 자리와 방향, 총알은 그대로 이어 간다.
## 첫 지점은 이미 통과한 계단 끝이다. 복도 쪽 둘째 지점으로 나간다.
func finish_stairs(new_origin: Vector3, new_route: Array) -> void:
	# 계단에서 밀쳐졌더라도 새 층까지 이어지지 않게 한 번 더 비운다
	begin_stairs()
	stair_walking = false
	state = State.PATROL
	route_origin = new_origin
	route = new_route
	_next = 1 % route.size()
	if _is_post():
		# 초소는 순찰로 걷지 않으므로 경로로 돌아가는 걸음으로 자리까지 간다
		restore_route(0, _point(0))
	# 경로 위에서는 몸을 다 돌린 뒤에 걷는다. 크게 돌아야 하면 제자리걸음하다 튀어 나가지 않게 멈춰서 시작한다
	if _is_on_route(position) and (-global_basis.z).dot(_flat_way(_point(_next))) < 0.98:
		speed = 0.0


## 백운시 부동 원점 변경. 지점은 옮기고 속도, 방향과 경계 단계는 그대로 둔다.
func shift_origin(offset:Vector3) -> void:
	position-=offset
	route_origin-=offset
	last_seen-=offset
	last_heard-=offset
	intercept_point-=offset
	_step_origin-=offset
	_room_check-=offset
	_left_at-=offset
	way_out-=offset
	_way-=offset
	_goal-=offset
	marksman.aim-=offset
	for actor in _last_positions:_last_positions[actor]-=offset
	_repath=0
	reset_physics_interpolation()
