extends CharacterBody3D
## 인물 한 명. 의도를 받아 물리 틱마다 이동, 충돌, 자세를 판정하고 결과를 상태로 남긴다.
##
## 맞으면 체력(health.gd)에서 깎고 움찔한다. 쓰러진 뒤에는 revive()할 때까지 의도를 따르지 않는다.
##
## 키보드, 마우스, 카메라는 모른다. 조종하는 쪽(지금은 player/local_player.gd)은 아래 "의도" 값만 채운다.
## 나중에 NPC나 다른 참가자가 조종해도 같은 값을 넣으면 판정이 같다.

const Health := preload("res://src/combat/health.gd")

## 발을 디뎠다. radius는 소리가 들리는 수평 거리 (m)
signal footstep(origin: Vector3, radius: float)
## 입력 예약을 실제 도약으로 바꾼 순간에만 보낸다.
signal jumped
## 행동 소음에는 실제 동작의 소리를 쓴다. 순찰대만 발걸음과 같은 반경으로 듣는다.
signal disturbance(origin:Vector3,radius:float)

## 새 인물, 불러오기, 수면 뒤 직전 호흡 재생을 정리한다.
signal stamina_reset

enum State { IDLE, WALK, RUN, CROUCH, DOWN }

## 발소리가 들리는 거리 (m)
const SPRINT_RADIUS := 10.0
const RUN_RADIUS := 8.0
const WALK_RADIUS := 3.5
const CROUCH_RADIUS := 1.4
## 한 걸음의 길이 (m)
const SPRINT_STRIDE := 1.48
const RUN_STRIDE := 1.23
const WALK_STRIDE := 0.6
const CROUCH_STRIDE := 0.4

## 이보다 느리면 멈춘 것으로 본다 (m/s)
const MOVING_SPEED := 0.1
const WORLD_LAYER := 1
const CHARACTER_LAYER := 2
## 맞은 높이를 키에 대한 비율로 나눈 부위. 머리는 더, 다리는 덜 다친다
const HEAD_FROM := 0.86
const LEGS_BELOW := 0.42
const HEAD_DAMAGE := 1.5
const LEG_DAMAGE := 0.6
## 다리 피해 1당 보행 부상도와 초당 회복량. 소총 한 발의 영향은 약 4초지만 피가 나는 동안에는 훨씬 더디게 낫는다
const LIMP_PER_DAMAGE := 0.045
const LIMP_RECOVERY := 0.11
const BLEEDING_LIMP_RECOVERY := 0.016
## 보행 부상이 가장 심할 때의 감속 비율
const LIMP_SLOWDOWN := 0.3
## 몸 가운데에서 이보다 가까이 맞으면 총알 방향으로 어느 다리인지 정한다 (m)
const LEG_CENTER := 0.02
## 통증을 0에서 1까지 채우는 피해량과 다리를 맞은 뒤의 최소 통증
const FULL_PAIN_DAMAGE := 40.0
const LEG_PAIN := 0.28
## 통증의 초당 회복량. 피가 나는 동안에는 더디게 줄고 BLEEDING_PAIN까지만 내려간다
const PAIN_RECOVERY := 0.04
const BLEEDING_PAIN_RECOVERY := 0.012
const BLEEDING_PAIN := 0.18
## 실제로 달리는 동안 보행 부상과 통증이 낫는 비율
const RUN_HEALING := 0.6
## 제 속도를 다 낼 때 초당 쓰는 스태미나. 덜 나아간 만큼 덜 쓴다
const SPRINT_COST := 0.2
const RUN_COST := 0.035
## 달리기를 멈추고 이 시간(초)이 지나면 회복한다. 아래는 가만히 있을 때와 걸을 때의 초당 회복량이다
const RECOVERY_DELAY := 0.8
const STILL_RECOVERY := 0.16
const WALK_RECOVERY := 0.1
## 지친 뒤 다시 달리려면 이만큼 회복하고, 달리려는 의도도 한 번 거둬야 한다
const RESUME_STAMINA := 0.35
## 갈증이 가장 심할 때 더 쓰는 비율과 피로가 가장 심할 때 덜 회복하는 비율
const THIRST_COST := 0.3
const FATIGUE_SLOWDOWN := 0.4
## 보행 부상, 통증, 출혈로 달릴 때 더 쓰는 비율. 절뚝여 느려져도 시간당 비용은 건강할 때보다 크다
const LIMP_COST := 0.72
const PAIN_COST := 0.45
const BLEEDING_COST := 0.2
## 보행 부상, 통증, 출혈로 덜 회복하는 비율과 모두 겹쳐도 남는 회복 비율
const LIMP_REST_LOSS := 0.22
const PAIN_REST_LOSS := 0.32
const BLEEDING_REST_LOSS := 0.25
const MIN_REST := 0.45
## 숨 한 번의 길이 (초). 편히 쉴 때와 가장 숨찰 때
const REST_BREATH := 3.5
const HARD_BREATH := 1.15
## 숨찬 정도가 몸 상태를 늦게 따라가는 시간 (초)
const BREATH_LAG := 1.2
## 통증이 숨을 가쁘게 하는 정도와 다친 다리로 달릴 때 더해지는 정도. 서 있을 때는 살짝만 가쁘다
const PAIN_BREATH_LOAD := 0.15
const LIMP_BREATH_LOAD := 0.2

## 세계 안에서 인물을 구분하는 ID. 조종하는 사람이나 계정과는 별개다
@export var character_id: StringName

@export_group("Speed")
@export var walk_speed := 2.2
@export var run_speed := 4.8
@export var sprint_speed := 6.5
@export var crouch_speed := 1.2
@export var acceleration := 18.0
@export var deceleration := 24.0
## 바라보는 방향을 바꾸는 빠르기 (rad/s)
@export var turn_speed := 12.0

@export_group("Body")
@export var stand_height := 1.75
@export var crouch_height := 1.2
## 앉고 일어설 때 키가 변하는 빠르기 (m/s)
@export var height_speed := 3.5

# 의도: 조종하는 쪽이 채운다
## 가려는 방향. 세계 좌표의 수평 벡터이고 길이는 0~1
var move_direction := Vector3.ZERO
## 바라볼 방향. 세계 좌표의 수평 벡터이고, 0이면 보던 쪽을 유지한다
var look_direction := Vector3.ZERO
var wants_run := false
## 전력 질주. wants_run이 없어도 달린다
var wants_sprint := false
## 겨누기. 달리기와 전력 질주를 막고 걷거나 웅크려 움직인다. 바라볼 쪽은 look_direction으로 따로 채운다
var wants_aim := false
var wants_crouch := false

## 백운시에서 한 번 누른 입력만 보관한다. 착지 전에 예약해도 새 도약이
## 바닥 판정을 갱신하기 전까지 jumping이 연속 발동을 막는다.
const COYOTE := 0.100
const JUMP_BUFFER := 0.120
const JUMP_EPSILON := 0.000001  # 정확히 경계인 틱을 부동소수점 오차로 놓치지 않는다.
const JUMP_SPEED := 3.15
const JUMP_COST := 0.05
var jumping := false
var landing_number := 0
var landed_fast := false
var _jump_left := 0.0
var _off_floor := INF
var _push_speed := Vector3.ZERO

# 몸 상태: 생존 수치를 맡은 쪽이 0~1로 채운다. 절반을 넘으면서부터 영향을 준다
## 피로. 심할수록 스태미나가 더디게 찬다
var fatigue := 0.0
## 갈증. 심할수록 달릴 때 스태미나를 더 쓴다
var thirst := 0.0
## 치료하지 않은 출혈이 있는지. 구역(district)의 상태를 비춘 값이라 여기서는 지우기만 하고 시작하지 않는다
var bleeding := false

# 판정 결과: 다른 쪽은 읽기만 한다
var state := State.IDLE
## 가려는 쪽으로 전력 질주하고 있는지. 이때도 state는 RUN이다
var sprinting := false
## 웅크리고 있는지. 키를 뗐어도 머리 위가 막혀 있으면 true다
var crouched := false
## 지금 키 (m). 충돌체와 모델이 함께 이 값을 따른다
var height := 0.0
## 보행 부상도 (0~1). 다리에 맞을 때만 쌓이고 시간이 지나면 0으로 돌아온다
var limp := 0.0
## 다친 쪽. -1은 왼쪽, 1은 오른쪽이고 양쪽을 다치면 0에 가까워진다
var limp_side := 0.0
## 통증 (0~1). 맞으면 쌓이고 서서히 가라앉는다. 심할수록 달리기가 힘들고 스태미나가 더디게 찬다
var pain := 0.0
## 달릴 수 있는 여력 (0~1). 달려서 실제로 나아간 만큼 줄고, 쉬거나 걸으면 찬다
var stamina := 1.0
## 스태미나가 바닥나 달리지 못하는지. 달리려 해도 걷는다
var exhausted := false
## 숨찬 정도 (0~1). 줄어든 스태미나와 달리는 세기를 서서히 따라간다
var breath_load := 0.0
## 호흡 한 주기의 진행도 (0~1). 0에서 들이쉬고 0.42쯤부터 내쉰다. 소리와 자세가 함께 이 값을 따른다
var breath_phase := 0.0

## 걸음 진행도. 1이 되면 디딘다. 첫걸음은 반 보폭이라 0.5에서 시작한다
var _step_progress := 0.5
## 마지막으로 달린 뒤 지난 시간 (초)
var _rest_time := RECOVERY_DELAY
## 지금 판정하는 타격의 부위와 맞은 자리 (인물 기준, 발밑이 원점)
var _hit_part := &"torso"
var _hit_offset := Vector3.ZERO

@onready var health: Health = $Health
@onready var _shape: CollisionShape3D = $Shape
@onready var _capsule: CapsuleShape3D = _shape.shape
@onready var _model: Node3D = $Model


func _ready() -> void:
	_set_height(stand_height)
	health.hurt.connect(_on_hurt)
	health.died.connect(_on_died)


var armor := 0.0
## 현재 손에 보이는 장비. 소지품과 장탄은 Inventory에서 관리한다.
var held_weapon := "fist"
var climb:RefCounted
var driving := false
var sleep_left:=0.0
var faint:=0.0
var passenger:=0
var carried_by:=0:
	set(value):
		if value==carried_by:return
		carried_by=value
		if is_node_ready():
			collision_layer=0 if value or not health.is_alive() else CHARACTER_LAYER
			_model.position=Vector3(0,1.12,.24) if value else Vector3.ZERO
			_model.rotation.x=1.32 if value else 0.0
var arm_wound:=0.0
var fracture:=false
var panic:=0.0

func incapacity()->bool:
	return carried_by!=0 or sleep_left>0 or faint>0

func wound_part()->String:
	if _hit_part==&"head":return "head"
	if _hit_part==&"leg":return "foot" if _hit_offset.y<height*.125 else "leg"
	if absf(_hit_offset.x)>.19:return "arm"
	return "belly" if _hit_offset.y>0 and _hit_offset.y<height*.60 else "chest"


## 총알이나 타격에 맞았다. direction은 힘이 나아가는 세계 방향, point는 맞은 세계 위치다
func take_hit(damage: float, direction: Vector3, point: Vector3) -> void:
	if damage <= 0.0 or health.safe or not health.is_alive():
		return
	var part := (point.y - global_position.y) / height
	_hit_offset = global_basis.inverse() * (point - global_position)
	if part >= HEAD_FROM:
		damage *= HEAD_DAMAGE
		_hit_part = &"head"
	elif part < LEGS_BELOW:
		damage *= LEG_DAMAGE
		_hit_part = &"leg"
		_hit_offset.x = _leg_side(_hit_offset.x, (global_basis.inverse() * direction).x) * maxf(absf(_hit_offset.x), LEG_CENTER)
	health.apply(damage * (1.0 - armor), direction)
	_hit_part = &"torso"
	_hit_offset = Vector3.ZERO


## 맞은 다리. 한가운데면 총알이 들어온 쪽, 그것도 정면이면 이미 다친 쪽이다
func _leg_side(offset: float, push: float) -> float:
	if absf(offset) > LEG_CENTER:
		return signf(offset)
	if absf(push) > 0.1:
		return -signf(push)
	return -1.0 if limp_side < 0.0 else 1.0


## 다친 데 없이 일어선 처음 상태로 되돌린다
func revive() -> void:
	driving = false
	_model.show()
	fatigue = 0.0
	thirst = 0.0
	health.reset()
	_clear_injury()
	restore_stamina()
	collision_layer = CHARACTER_LAYER
	state = State.IDLE
	velocity = Vector3.ZERO
	_step_progress = 0.5
	_clear_motion()
	_model.stand_up()


## 저장 시 회복 대기 시간도 보관한다. 수면과 재시작은 이 지연 없이 시작한다.
func recovery_wait() -> float:
	return RECOVERY_DELAY - _rest_time


## 통증도 함께 불러온다. limp와 limp_side는 부르는 쪽이 먼저 채워 둔다
func load_stamina(data: Dictionary) -> void:
	stamina = data.get("stamina", 1.0)
	exhausted = data.get("exhausted", false) or stamina <= 0.0
	_rest_time = RECOVERY_DELAY - data.get("recovery_wait", 0.0)
	pain = data.get("pain", 0.0)
	_show_limp()
	_set_breath(data.get("breath_load", 0.0), data.get("breath_phase", 0.0))


## 푹 쉬고 난 뒤 스태미나와 호흡을 처음 상태로 되돌린다. 부상은 낫지 않으므로 rest_injury()를 따로 부른다
func restore_stamina() -> void:
	stamina = 1.0
	exhausted = false
	_rest_time = RECOVERY_DELAY
	_set_breath(0.0, 0.0)
	stamina_reset.emit()


## 자는 동안 흐른 시간(초)만큼 보행 부상과 통증을 가라앉힌다. 피가 멎지 않았으면 낫지 않는다
func rest_injury(seconds: float) -> void:
	if not bleeding and seconds > 0.0:
		_recover_injury(seconds)


## 외형에만 반영하고 이동과 방향 전환은 그대로 허용한다.
## 빗나가도 휘두른 힘은 돌아오지 않는다. 통증이 심할 때는 더 빨리 지친다.
func spend_punch(factor := 1.0) -> bool:
	return _spend((0.115 + 0.045 * pain) * factor)


func _spend(cost: float) -> bool:
	if exhausted or stamina < cost:
		return false
	stamina = maxf(0.0, stamina - cost)
	exhausted = stamina <= 0.0
	_rest_time = 0.0
	return true


func set_hands_up(value: bool) -> void:
	_model.hands_up = value


func _on_hurt(amount: float, direction: Vector3) -> void:
	sleep_left=0.0
	panic=minf(1,panic+.40)
	if _hit_part==&"head" and amount>=30:faint=3.5
	pain = minf(pain + amount / FULL_PAIN_DAMAGE, 1.0)
	if _hit_part == &"leg":
		pain = maxf(pain, LEG_PAIN)
		var added := amount * LIMP_PER_DAMAGE
		limp_side = (limp_side * limp + signf(_hit_offset.x) * added) / (limp + added)
		limp = minf(limp + added, 1.0)
		_show_limp()
	_model.flinch(global_basis.inverse() * direction, clampf(amount / 25.0, 0.5, 1.4), _hit_part, _hit_offset)


func _on_died(direction: Vector3) -> void:
	state = State.DOWN
	_clear_motion()
	_clear_injury()
	_set_breath(0.0, 0.0)
	# 쓰러진 자리의 선 캡슐에 총알이 맞지 않게 한다. 바닥과 벽에는 계속 닿는다
	collision_layer = 0
	_model.fall(global_basis.inverse() * _room_to_fall(direction), _hit_offset.x)


## 쓰러지거나 되살아날 때 질주와 겨누기 자세를 푼다
func _clear_motion() -> void:
	reset_impulses()
	sprinting = false
	_model.sprinting = false
	_model.guarding = false


## 쓰러지거나 되살아날 때 보행 부상, 통증, 출혈을 모두 지운다
func _clear_injury() -> void:
	sleep_left=0
	faint=0
	panic=0
	arm_wound=0
	fracture=false
	passenger=0
	carried_by=0
	bleeding = false
	pain = 0.0
	limp = 0.0
	limp_side = 0.0
	_model.pain = 0.0
	_show_limp()


## 흐른 시간만큼 보행 부상과 통증을 가라앉힌다. 피가 나는 동안에는 더디고 통증이 남는다
func _recover_injury(seconds: float) -> void:
	limp = move_toward(limp, 0.0, (BLEEDING_LIMP_RECOVERY if bleeding else LIMP_RECOVERY) * seconds)
	if limp == 0.0:
		limp_side = 0.0
	# 이미 BLEEDING_PAIN보다 덜 아프면 그대로 둔다. 회복하면서 통증이 늘지 않는다
	var lowest := minf(pain, BLEEDING_PAIN) if bleeding else 0.0
	pain = move_toward(pain, lowest, (BLEEDING_PAIN_RECOVERY if bleeding else PAIN_RECOVERY) * seconds)
	_show_limp()


## 모델에는 왼쪽(x)과 오른쪽(y) 다리가 아픈 정도로 나눠 넘긴다
func _show_limp() -> void:
	_model.limp = limp * Vector2(1.0 - maxf(limp_side, 0.0), 1.0 + minf(limp_side, 0.0))


## 맞은 방향으로 쓰러지되 벽이나 차가 있으면 가장 가까운 빈 쪽으로 돌린다
func _room_to_fall(direction: Vector3) -> Vector3:
	var way := (direction * Vector3(1, 0, 1)).normalized()
	if way.is_zero_approx():
		way = global_basis.z
	var from := global_position + Vector3.UP * 0.3
	for turn: float in [0.0, 40.0, -40.0, 80.0, -80.0, 120.0, -120.0, 180.0]:
		var other := way.rotated(Vector3.UP, deg_to_rad(turn))
		var query := PhysicsRayQueryParameters3D.create(from, from + other * (height + 0.2), WORLD_LAYER)
		if get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			return other
	return way


func _physics_process(delta: float) -> void:
	panic=move_toward(panic,0,delta*.12)
	faint=maxf(0,faint-delta)
	if driving or carried_by:
		reset_impulses()
	elif not _push_speed.is_zero_approx():
		# 보행 속도, 발소리와 별도로 같은 캡슐을 쓸어 벽 앞에서 멈춘다.
		# 오르막 바닥을 벽으로 잘못 판정하지 않게 지면의 접평면을 따른다.
		var motion := _push_speed.slide(get_floor_normal()) if is_on_floor() else _push_speed
		if move_and_collide(motion * delta):
			_push_speed = Vector3.ZERO
		else:
			_push_speed = _push_speed.move_toward(Vector3.ZERO, 19.0 * delta)
	# 수면 자세가 이동 입력을 지우기 전에 기상 의도를 반영한다.
	if sleep_left > 0 and move_direction.length() > 0.1:
		sleep_left = 0.0
	if carried_by and health.is_alive():
		velocity=Vector3.ZERO
		return
	if health.is_alive() and (faint>0 or sleep_left>0):
		wants_crouch=true
		velocity.x=0
		velocity.z=0
		move_direction=Vector3.ZERO
		wants_aim=false
	if passenger or fracture or incapacity():
		wants_run=false
		wants_sprint=false
	if driving:
		state = State.IDLE if health.is_alive() else State.DOWN
		sprinting = false
		return
	if is_instance_valid(climb):
		if health.is_alive() and climb.step(self,delta):
			_model.climbing=true
			_model.guarding=false
			_model.sprinting=false
			_turn(delta)
			_model.animate(Vector3.ZERO,false,0.,delta)
			return
		climb=null
		_model.climbing=false
	if state == State.DOWN:
		_slide_to_rest(delta)
		return
	if limp > 0.0 or pain > 0.0:
		# state는 지난 틱에 실제로 움직인 결과라, 벽에 막혀 제자리면 달리는 것으로 치지 않는다
		_recover_injury(delta * (RUN_HEALING if state == State.RUN else 1.0))
	_update_stance(delta)
	_move(delta)
	_turn(delta)
	_update_state()
	_model.sprinting = sprinting
	_model.guarding = wants_aim
	_model.pain = pain
	# 부딪혀 멈췄으면 걷는 동작도 멈추도록, 바라던 속도가 아니라 충돌 뒤의 속도를 넘긴다
	var crouch_amount := inverse_lerp(stand_height, crouch_height, height)
	_model.animate(global_basis.inverse() * velocity, state == State.RUN, crouch_amount, delta)


func _slide_to_rest(delta: float) -> void:
	var planar := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, deceleration * 0.5 * delta)
	velocity = Vector3(planar.x, velocity.y, planar.z)
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
	# 달리던 사람은 미끄러지는 동안 발이 몇 걸음 더 헛디딘다
	_model.animate(global_basis.inverse() * velocity, false, inverse_lerp(stand_height, crouch_height, height), delta)


## 웅크리기는 달리기보다 우선한다. 덜 일어선 상태에서 머리 위가 막히면 다시 웅크린다.
func _update_stance(delta: float) -> void:
	var blocked := height < stand_height and test_move(global_transform, Vector3.UP * (stand_height - height))
	crouched = wants_crouch or blocked
	_set_height(move_toward(height, crouch_height if crouched else stand_height, height_speed * delta))


func _set_height(value: float) -> void:
	height = value
	_capsule.height = value
	_shape.position.y = value * 0.5


func recoil(direction: Vector3, amount: float) -> void:
	if driving or carried_by or not health.is_alive():
		return
	var way := (direction * Vector3(1, 0, 1)).normalized()
	_push_speed = (_push_speed + way * clampf(amount * 0.05, 0.7, 2.7)).limit_length(3.0)


func reset_impulses() -> void:
	climb=null
	_model.climbing=false
	_jump_left = 0.0
	_off_floor = INF
	jumping = false
	_push_speed = Vector3.ZERO
	_model.airborne = false
	_model.landing = 0.0
	_model.air_blend = 0.0


func _can_jump() -> bool:
	return not climb and stamina >= JUMP_COST and health.is_alive() and not (driving or passenger or incapacity() or fracture
			or wants_crouch or crouched or exhausted or health.safe)


func request_jump(stance_changed := false) -> void:
	# 원격 인물은 방금 받은 일어서기와 도약을 같이 처리한다. 천장과 체력 등은
	# _update_stance가 끝난 뒤 _move에서 방장이 다시 판정한다.
	if _can_jump() or (stance_changed and crouched and not wants_crouch):
		_jump_left = JUMP_BUFFER + JUMP_EPSILON


func cancel_jump_input() -> void:
	_jump_left = 0.0


func _try_jump() -> bool:
	if _jump_left <= 0.0 or jumping or not (is_on_floor() or _off_floor <= COYOTE + JUMP_EPSILON):
		return false
	if test_move(global_transform, Vector3.UP * 0.08) or not _spend(JUMP_COST):
		return false
	_jump_left = 0.0
	_off_floor = INF
	jumping = true
	velocity.y = JUMP_SPEED
	jumped.emit()
	return true


func _move(delta: float) -> void:
	var speed := walk_speed
	if crouched:
		speed = crouch_speed
	elif wants_aim or exhausted:
		speed = walk_speed
	elif wants_sprint:
		speed = sprint_speed
	elif wants_run:
		speed = run_speed
	if passenger:speed*=.61
	# 부상 중에도 방향과 달리기는 자유롭게 바꿀 수 있다
	speed *= 1.0 - LIMP_SLOWDOWN * clampf(limp, 0.0, 1.0)
	# 길이를 1로 제한해서 대각선으로 가도 빨라지지 않는다
	var target := Vector3(move_direction.x, 0.0, move_direction.z).limit_length() * speed
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	# 반대쪽으로 꺾을 때도 멈출 때처럼 제동해서, 돌아선 몸이 뒤로 미끄러지는 시간을 줄인다
	var braking := target.is_zero_approx() or planar.dot(target) < 0.0
	planar = planar.move_toward(target, (deceleration if braking else acceleration) * delta)
	velocity = Vector3(planar.x, velocity.y, planar.z)
	if not _can_jump():
		cancel_jump_input()
	var launched := _try_jump()
	if not launched and not is_on_floor():
		velocity += get_gravity() * delta
	var from := global_position
	var grounded := is_on_floor()
	if grounded and jumping:
		# 오르막을 전력질주하면 같은 틱에 지면이 발보다 빨리 높아질 수 있다.
		# 이륙할 때만 경사 위쪽 성분을 줄여 발을 뗀다. 옆걸음과 도약 높이는 유지한다.
		var normal := get_floor_normal()
		var uphill := Vector3(-normal.x, 0.0, -normal.z)
		var excess := velocity.dot(uphill) - JUMP_SPEED * normal.y / 3.0
		if excess > 0.0 and not uphill.is_zero_approx():
			velocity -= uphill * (excess / uphill.length_squared())
	move_and_slide()
	_jump_left = maxf(0.0, _jump_left - delta)
	if is_on_floor():
		# 급경사를 뛰어오르면 상승하는 중에도 비탈에 닿을 수 있다. 이 속도가 남으면
		# 멈추는 순간 입력 없이 다시 튀어 오른다. 착지 예약은 속도를 지운 뒤 실행한다.
		velocity.y = 0.0
		_off_floor = INF
		if jumping:
			jumping = false
			if not launched:
				_model.landing = 1.0
				landing_number = (landing_number + 1) & 255
				landed_fast = Vector2(velocity.x, velocity.z).length() > run_speed + 0.1
				footstep.emit(global_position, landing_radius())
		# 착지와 같은 틱에 소비해 다음 틱까지 기다리다 만료되지 않게 한다.
		_try_jump()
	elif grounded and not jumping:
		_off_floor = 0.0
	else:
		_off_floor += delta
	_model.airborne = jumping
	# 순간이동은 빼고 이번 이동으로 실제 나아간 거리만 센다
	var moved := global_position - from
	var distance := Vector2(moved.x, moved.z).length()
	_count_steps(distance, grounded and is_on_floor(), delta)
	_update_stamina(distance, delta)


func landing_radius() -> float:
	return SPRINT_RADIUS if landed_fast else RUN_RADIUS


## 지면에서 실제로 이동한 만큼 센다. 짧게 끊어 걸어도 이미 내디딘 거리는 남긴다.
func _count_steps(distance: float, grounded: bool, delta: float) -> void:
	if health.safe or not grounded or delta <= 0.0:
		_step_progress = 0.5
		return
	var speed := distance / delta
	if speed < MOVING_SPEED:
		_step_progress = maxf(_step_progress, 0.5)
		return
	var stride := WALK_STRIDE
	var radius := WALK_RADIUS
	# 달리다가 키를 놓거나 몸을 낮춰도 속도가 실제로 줄어야 조용해진다.
	if speed > run_speed + 0.1:
		stride = SPRINT_STRIDE
		radius = SPRINT_RADIUS
	elif speed > walk_speed + 0.1:
		stride = RUN_STRIDE
		radius = RUN_RADIUS
	elif crouched and speed <= crouch_speed + 0.1:
		stride = CROUCH_STRIDE
		radius = CROUCH_RADIUS
	_step_progress += distance / stride
	if _step_progress >= 1.0:
		_step_progress = fmod(_step_progress, 1.0)
		footstep.emit(global_position, radius)


## 달려서 실제로 나아간 만큼만 쓰고, 달리지 않으면 잠시 뒤부터 회복한다. 의도 값은 바꾸지 않는다.
func _update_stamina(distance: float, delta: float) -> void:
	if delta <= 0.0:
		return
	var speed := distance / delta
	var wants_fast := wants_run or wants_sprint
	var effort := 0.0
	if wants_fast and speed >= MOVING_SPEED and not (crouched or wants_aim or exhausted):
		effort = minf(speed / sprint_speed, 1.0)
		var cost := SPRINT_COST * effort if wants_sprint else RUN_COST * minf(speed / run_speed, 1.0)
		cost *= 1.0 + LIMP_COST * limp + PAIN_COST * pain + (BLEEDING_COST if bleeding else 0.0)
		stamina = maxf(stamina - cost * (1.0 + THIRST_COST * smoothstep(0.5, 1.0, thirst)) * delta, 0.0)
		exhausted = stamina <= 0.0
		_rest_time = 0.0
	else:
		_rest_time = minf(_rest_time + delta, RECOVERY_DELAY)
		if _rest_time >= RECOVERY_DELAY:
			var gain := STILL_RECOVERY if speed < MOVING_SPEED else WALK_RECOVERY
			gain *= maxf(1.0 - LIMP_REST_LOSS * limp - PAIN_REST_LOSS * pain - (BLEEDING_REST_LOSS if bleeding else 0.0), MIN_REST)
			stamina = minf(stamina + gain * (1.0 - FATIGUE_SLOWDOWN * smoothstep(0.5, 1.0, fatigue)) * delta, 1.0)
		# 다 회복해도 의도를 거둘 때까지는 걷는다. 누른 채로 갑자기 다시 뛰쳐나가지 않는다
		if stamina >= RESUME_STAMINA and not wants_fast:
			exhausted = false
	# 스태미나가 20% 남으면 이미 가장 숨차다. 늦게 따라가므로 잠깐 뛴 정도로는 거칠어지지 않는다
	var target := lerpf(smoothstep(0.0, 0.8, 1.0 - stamina), 1.0, (0.3 + LIMP_BREATH_LOAD * limp) * effort + PAIN_BREATH_LOAD * pain)
	var amount := lerpf(breath_load, target, 1.0 - exp(-delta / BREATH_LAG))
	_set_breath(amount, fmod(breath_phase + delta / lerpf(REST_BREATH, HARD_BREATH, amount), 1.0))


## 호흡은 여기서만 바꾼다. 모델은 animate() 전에 같은 값을 받아 소리와 어긋나지 않는다
func _set_breath(amount: float, phase: float) -> void:
	breath_load = amount
	breath_phase = phase
	_model.breath_load = amount
	_model.breath_phase = phase


func _turn(delta: float) -> void:
	if Vector2(look_direction.x, look_direction.z).is_zero_approx():
		return
	# 앞은 -Z다
	var yaw := atan2(-look_direction.x, -look_direction.z)
	rotation.y = rotate_toward(rotation.y, yaw, turn_speed * delta)


func _update_state() -> void:
	if crouched:
		state = State.CROUCH
	elif Vector2(velocity.x, velocity.z).length() < MOVING_SPEED:
		state = State.IDLE
	else:
		state = State.RUN if (wants_run or wants_sprint) and not (wants_aim or exhausted) else State.WALK
	# 급히 돌아서며 아직 반대로 밀리는 동안은 질주로 치지 않는다
	sprinting = state == State.RUN and wants_sprint and velocity.dot(move_direction * Vector3(1, 0, 1)) > 0.0
