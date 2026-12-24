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
## 행동 소음에는 실제 동작의 소리를 쓴다. 순찰대만 발걸음과 같은 반경으로 듣는다.
signal disturbance(origin:Vector3,radius:float)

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
## 다리 피해 1당 보행 부상도와 초당 회복량. 소총 한 발의 영향은 약 4초다
const LIMP_PER_DAMAGE := 0.045
const LIMP_RECOVERY := 0.11
## 보행 부상이 가장 심할 때의 감속 비율
const LIMP_SLOWDOWN := 0.3
## 몸 가운데에서 이보다 가까이 맞으면 총알 방향으로 어느 다리인지 정한다 (m)
const LEG_CENTER := 0.02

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

## 걸음 진행도. 1이 되면 디딘다. 첫걸음은 반 보폭이라 0.5에서 시작한다
var _step_progress := 0.5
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
	health.apply(damage, direction)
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
	health.reset()
	_clear_limp()
	collision_layer = CHARACTER_LAYER
	state = State.IDLE
	velocity = Vector3.ZERO
	_step_progress = 0.5
	_clear_motion()
	_model.stand_up()


## 외형에만 반영하고 이동과 방향 전환은 그대로 허용한다.
func set_hands_up(value: bool) -> void:
	_model.hands_up = value


func _on_hurt(amount: float, direction: Vector3) -> void:
	if _hit_part == &"leg":
		var added := amount * LIMP_PER_DAMAGE
		limp_side = (limp_side * limp + signf(_hit_offset.x) * added) / (limp + added)
		limp = minf(limp + added, 1.0)
		_show_limp()
	_model.flinch(global_basis.inverse() * direction, clampf(amount / 25.0, 0.5, 1.4), _hit_part, _hit_offset)


func _on_died(direction: Vector3) -> void:
	state = State.DOWN
	_clear_motion()
	_clear_limp()
	# 쓰러진 자리의 선 캡슐에 총알이 맞지 않게 한다. 바닥과 벽에는 계속 닿는다
	collision_layer = 0
	_model.fall(global_basis.inverse() * _room_to_fall(direction), _hit_offset.x)


## 쓰러지거나 되살아날 때 질주와 겨누기 자세를 푼다
func _clear_motion() -> void:
	sprinting = false
	_model.sprinting = false
	_model.guarding = false


func _clear_limp() -> void:
	limp = 0.0
	limp_side = 0.0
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
	if state == State.DOWN:
		_slide_to_rest(delta)
		return
	if limp > 0.0:
		limp = move_toward(limp, 0.0, LIMP_RECOVERY * delta)
		if limp == 0.0:
			limp_side = 0.0
		_show_limp()
	_update_stance(delta)
	_move(delta)
	_turn(delta)
	_update_state()
	_model.sprinting = sprinting
	_model.guarding = wants_aim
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


func _move(delta: float) -> void:
	var speed := walk_speed
	if crouched:
		speed = crouch_speed
	elif wants_aim:
		speed = walk_speed
	elif wants_sprint:
		speed = sprint_speed
	elif wants_run:
		speed = run_speed
	# 부상 중에도 방향과 달리기는 자유롭게 바꿀 수 있다
	speed *= 1.0 - LIMP_SLOWDOWN * clampf(limp, 0.0, 1.0)
	# 길이를 1로 제한해서 대각선으로 가도 빨라지지 않는다
	var target := Vector3(move_direction.x, 0.0, move_direction.z).limit_length() * speed
	var planar := Vector3(velocity.x, 0.0, velocity.z)
	# 반대쪽으로 꺾을 때도 멈출 때처럼 제동해서, 돌아선 몸이 뒤로 미끄러지는 시간을 줄인다
	var braking := target.is_zero_approx() or planar.dot(target) < 0.0
	planar = planar.move_toward(target, (deceleration if braking else acceleration) * delta)
	velocity = Vector3(planar.x, velocity.y, planar.z)
	if not is_on_floor():
		velocity += get_gravity() * delta
	var from := global_position
	var grounded := is_on_floor()
	move_and_slide()
	# 순간이동은 빼고 이번 이동으로 실제 나아간 거리만 센다
	var moved := global_position - from
	_count_steps(Vector2(moved.x, moved.z).length(), grounded and is_on_floor(), delta)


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
		state = State.RUN if (wants_run or wants_sprint) and not wants_aim else State.WALK
	# 급히 돌아서며 아직 반대로 밀리는 동안은 질주로 치지 않는다
	sprinting = state == State.RUN and wants_sprint and velocity.dot(move_direction * Vector3(1, 0, 1)) > 0.0
