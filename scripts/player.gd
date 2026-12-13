class_name Player
extends CharacterBody3D
## 플레이어 이동과 조준.
## WASD 이동, Shift 달리기, Shift 두 번 전술 질주, Ctrl 앉기(달리는 중이면 슬라이드),
## 낮은 장애물 넘기(Space, 또는 달리다가 정면으로 부딪히면 자동), 우클릭 조준(카메라 확대, 걷는 속도로 제한).
## 몸통은 커서 쪽으로 천천히 돌고, 그 차이(aim_twist)만큼 상체와 총이 먼저 돈다.
## 원점은 발바닥, 앞쪽은 -Z.

## 슬라이드를 시작할 때 발생. duration = 예상 시간(초)
signal slide_started(duration: float)
signal slide_ended
## 장애물 넘기를 시작할 때 발생. duration = 걸리는 시간(초)
signal vault_started(duration: float)

## 넘기와 사격이 장애물로 보는 물리 레이어
const WORLD_MASK := 1

@export_group("Speed (m/s)")
@export var walk_speed := 3.0
@export var run_speed := 5.2
## 전술 질주의 최고 속도
@export var sprint_speed := 7.0
@export var crouch_speed := 2.0

@export_group("Feel")
## 목표 속도까지 붙는 가속도 (m/s²)
@export var acceleration := 20.0
## 키를 놓았을 때 감속도 (m/s²)
@export var deceleration := 26.0
## 클수록 몸통이 커서 쪽으로 빨리 돈다. 낮추면 상체가 먼저 도는 것이 더 잘 보인다
@export var turn_sharpness := 8.0
## 서기 ↔ 앉기 전환 속도 (초당). 4 = 0.25초
@export var posture_speed := 4.0
## true: Ctrl을 누를 때마다 앉기와 일어서기가 바뀐다. false: 누르고 있는 동안만 앉는다
@export var crouch_toggle := true

@export_group("Sprint")
## 앞으로(W)를 이 시간(초) 안에 두 번 누르면 달리기가 걸린다
@export var double_tap_time := 0.3
## 두 번 눌러 달리기를 거는 이동 키. 다른 방향 키도 넣으면 그쪽으로도 걸 수 있다
@export var run_tap_actions: Array[StringName] = [&"move_forward"]
## 달리기 → 질주로 넘어가는 속도 (초당)
@export var sprint_blend_speed := 3.0
## 질주 중 초당 줄어드는 스태미나 (전체 = 1.0)
@export var stamina_drain := 0.2
## 질주하지 않을 때 초당 차는 스태미나
@export var stamina_regen := 0.15

@export_group("Slide")
## 슬라이드를 시작할 수 있는 최소 속도
@export var slide_min_speed := 4.0
@export var slide_start_speed := 3.9
@export var slide_deceleration := 2.5
## 이 속도 밑으로 떨어지면 슬라이드가 끝난다
@export var slide_end_speed := 1.5

@export_group("Vault")
## 이 높이(m) 이하의 장애물만 넘는다
@export var vault_max_height := 1.2
@export var vault_min_height := 0.4
## 이 두께(m) 이하의 장애물만 넘는다
@export var vault_max_depth := 1.6
## 장애물까지 이 거리(m) 안에 있어야 넘기가 시작된다
@export var vault_reach := 1.0
## 넘는 데 걸리는 시간(초)
@export var vault_time := 0.6
## 모션만으로 넘을 수 있는 높이(m). 장애물이 이보다 높으면 그만큼 몸을 더 띄운다
@export var vault_clear_height := 0.6
## 달리다가 낮은 장애물에 정면으로 부딪히면 Space 없이도 넘는다
@export var auto_vault := true
## 자동으로 넘기 시작하는 최소 속도 (m/s)
@export var auto_vault_min_speed := 4.5
## 자동 넘기가 시작되는 장애물까지의 거리 (m)
@export var auto_vault_reach := 0.7

@export_group("Aim")
## 조준 평면 높이 (발 기준). 총구 높이와 같아야 커서 위치에 정확히 맞는다
@export var aim_height := 1.0
## 앉았을 때의 조준 평면 높이
@export var crouch_aim_height := 0.65
## 물리 소품(드럼통, 방호벽)을 몸으로 밀 때 소품이 밀려나는 속도 (m/s)
@export var push_speed := 1.4
## 상체가 몸통보다 먼저 돌 수 있는 최대 각도 (도)
@export var max_aim_twist_deg := 80.0

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var aim_point := Vector3.ZERO
## 지금 자세에서의 조준 평면 높이 (aim_height ~ crouch_aim_height)
var current_aim_height := 1.0

var is_running := false
var is_sprinting := false
var is_crouching := false
var is_sliding := false
var is_vaulting := false
## 우클릭을 누르고 있는 동안 true
var is_aiming := false
## 커서 방향과 몸통 방향의 차이 (라디안, 반시계가 +, ±max_aim_twist_deg로 제한). 상체와 총이 이만큼 먼저 돈다
var aim_twist := 0.0
## 0 = 서 있음, 1 = 앉음
var posture := 0.0
## 0 = 달리기, 1 = 전술 질주
var sprint_blend := 0.0
var stamina := 1.0

var _clock := 0.0
var _last_tap_time := -10.0
var _last_tap_action := &""
## W 두 번으로 걸린 달리기. 이동 키를 모두 놓으면 풀린다
var _run_latched := false
## 스태미나가 바닥나 질주가 끊긴 상태. Shift를 놓았다가 다시 눌러야 풀린다
var _sprint_spent := false
## 앉기 입력 (전환식이면 Ctrl을 누를 때마다 바뀐다)
var _crouch_on := false
var _slide_direction := Vector3.ZERO
var _slide_speed := 0.0
var _vault_from := Vector3.ZERO
var _vault_to := Vector3.ZERO
var _vault_lift := 0.0
var vault_progress := 0.0

@onready var aim_marker: Node3D = $AimMarker
@onready var aim_arrow: Node3D = $AimArrow


func _physics_process(delta: float) -> void:
	if is_vaulting:
		_update_vault(delta)
		_update_aim(delta)
		return
	_update_state(delta)
	if not is_sliding and is_on_floor():
		if Input.is_action_just_pressed("vault"):
			_try_vault(vault_reach)
		elif auto_vault and is_running and get_horizontal_speed() >= auto_vault_min_speed:
			_try_vault(auto_vault_reach)
	if is_vaulting:
		return
	_move(delta)
	_update_aim(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quit"):
		get_tree().quit()


func _update_state(delta: float) -> void:
	# 실제 시계가 아니라 게임 시간으로 잰다 (프레임이 끊겨도 두 번 누르기 판정이 흔들리지 않게)
	_clock += delta
	var now := _clock
	var moving := Input.get_vector("move_left", "move_right", "move_forward", "move_back") != Vector2.ZERO
	var run_held := Input.is_action_pressed("run")

	# W 두 번 = 달리기. 이동 키를 하나라도 누르고 있는 동안 이어지고, 모두 놓으면 풀린다.
	for action in run_tap_actions:
		if Input.is_action_just_pressed(action):
			if action == _last_tap_action and now - _last_tap_time <= double_tap_time:
				_run_latched = true
				_crouch_on = false
			_last_tap_action = action
			_last_tap_time = now
	if not moving:
		_run_latched = false
	if not run_held:
		_sprint_spent = false
	# 움직이면서 Shift를 누르면 앉아 있다가도 일어나 달린다
	if Input.is_action_just_pressed("run") and moving:
		_crouch_on = false

	# 달리는 중에 C = 슬라이드
	if Input.is_action_just_pressed("slide") and not is_sliding and is_on_floor() and get_horizontal_speed() >= slide_min_speed:
		is_sliding = true
		_slide_direction = Vector3(velocity.x, 0.0, velocity.z).normalized()
		_slide_speed = slide_start_speed
		_crouch_on = false
		slide_started.emit((slide_start_speed - slide_end_speed) / slide_deceleration)
	if is_sliding:
		_slide_speed -= slide_deceleration * delta
		if _slide_speed <= slide_end_speed:
			is_sliding = false
			slide_ended.emit()

	# Ctrl = 앉기. 전환식이면 누를 때마다 바뀌고, 아니면 누르고 있는 동안만 앉는다.
	if crouch_toggle:
		if Input.is_action_just_pressed("crouch") and not is_sliding:
			_crouch_on = not _crouch_on
			if _crouch_on:
				_run_latched = false
	else:
		_crouch_on = Input.is_action_pressed("crouch")

	is_aiming = Input.is_action_pressed("aim") and not is_sliding
	is_crouching = _crouch_on and not is_sliding
	# 달리기 = W 두 번(걸어 둠) 또는 Shift(누르는 동안). 조준 중에는 달리지 못한다
	is_running = (run_held or _run_latched) and moving and not is_crouching and not is_sliding and not is_aiming
	# 전술 질주 = W 두 번으로 건 달리기 위에 Shift
	is_sprinting = is_running and _run_latched and run_held and not _sprint_spent and stamina > 0.0

	if is_sprinting:
		stamina = maxf(stamina - stamina_drain * delta, 0.0)
		if stamina <= 0.0:
			_sprint_spent = true
	else:
		stamina = minf(stamina + stamina_regen * delta, 1.0)
	sprint_blend = move_toward(sprint_blend, 1.0 if is_sprinting else 0.0, sprint_blend_speed * delta)

	var target_posture := 1.0 if (is_crouching or is_sliding) else 0.0
	posture = move_toward(posture, target_posture, posture_speed * delta)
	current_aim_height = lerpf(aim_height, crouch_aim_height, posture)


## 수평 속도를 목표 속도로 move_toward. 카메라에 yaw가 없으니 화면 위 = -Z.
func _move(delta: float) -> void:
	if is_sliding:
		# 슬라이드 중에는 방향을 바꿀 수 없고 속도만 줄어든다
		velocity.x = _slide_direction.x * _slide_speed
		velocity.z = _slide_direction.z * _slide_speed
	else:
		var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var dir := Vector3(input.x, 0.0, input.y)
		var target_speed := walk_speed
		if is_crouching:
			target_speed = crouch_speed
		elif is_running:
			target_speed = lerpf(run_speed, sprint_speed, sprint_blend)

		var horizontal := Vector3(velocity.x, 0.0, velocity.z)
		var rate := acceleration if dir != Vector3.ZERO else deceleration
		horizontal = horizontal.move_toward(dir * target_speed, rate * delta)
		velocity.x = horizontal.x
		velocity.z = horizontal.z

	if not is_on_floor():
		velocity.y -= gravity * delta

	move_and_slide()
	# 드럼통 같은 물리 소품은 부딪힌 방향으로 밀어 준다
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var body := collision.get_collider() as RigidBody3D
		if body and not body.freeze:
			var push := -collision.get_normal()
			push.y = 0.0
			# 무게나 마찰과 상관없이 같은 속도로 밀리도록, 모자란 속도만큼만 더해 준다
			var lacking := push_speed - body.linear_velocity.dot(push)
			if lacking > 0.0:
				body.apply_central_impulse(push * lacking * body.mass)


## 카메라 → 커서 레이를 총구 높이 평면과 교차시켜 조준점을 구한다.
func _update_aim(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var mouse := get_viewport().get_mouse_position()
	var from := cam.project_ray_origin(mouse)
	var ray := cam.project_ray_normal(mouse)
	var query := PhysicsRayQueryParameters3D.create(from, from + ray * cam.far, 1, [get_rid()])
	var surface := get_world_3d().direct_space_state.intersect_ray(query)
	if surface.is_empty():
		var plane := Plane(Vector3.UP, global_position.y + current_aim_height)
		var fallback: Variant = plane.intersects_ray(from, ray)
		if fallback == null:
			return
		aim_point = fallback
	else:
		aim_point = surface.position
	aim_marker.global_position = aim_point

	var to_aim := aim_point - global_position
	to_aim.y = 0.0
	# 슬라이드와 넘기 중에는 몸이 커서가 아니라 진행 방향을 본다
	if is_sliding:
		to_aim = _slide_direction
	elif is_vaulting:
		to_aim = _vault_to - _vault_from
		to_aim.y = 0.0
	if to_aim.length_squared() < 0.04:
		_update_arrow(rotation.y + aim_twist)
		return
	var target_yaw := atan2(-to_aim.x, -to_aim.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-turn_sharpness * delta))
	# 몸통이 아직 못 돈 만큼은 상체가 비틀어서 채운다. 슬라이드와 넘기 중에는 비틀지 않는다
	var limit := deg_to_rad(max_aim_twist_deg)
	aim_twist = 0.0 if (is_sliding or is_vaulting) else clampf(wrapf(target_yaw - rotation.y, -PI, PI), -limit, limit)
	_update_arrow(target_yaw)


## 조준 중일 때 발밑에서 조준 방향을 가리키는 화살표
func _update_arrow(yaw: float) -> void:
	aim_arrow.visible = is_aiming
	aim_arrow.global_position = global_position + Vector3.UP * 0.03
	aim_arrow.global_rotation = Vector3(0.0, yaw, 0.0)


## 진행 방향 바로 앞에 넘을 수 있는 낮은 장애물이 있으면 넘기를 시작한다.
func _try_vault(reach: float) -> bool:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Vector3(input.x, 0.0, input.y).normalized()
	if dir == Vector3.ZERO:
		dir = -global_basis.z
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [get_rid()]
	var base := global_position

	# 1) 무릎 높이에서 앞으로: 장애물의 앞면
	var knee := base + Vector3.UP * 0.3
	var front := space.intersect_ray(PhysicsRayQueryParameters3D.create(knee, knee + dir * reach, WORLD_MASK, exclude))
	if front.is_empty():
		return false
	# 비스듬히 스치는 경우는 넘지 않는다 (진행 방향과 벽 면이 45° 안쪽으로 마주 볼 때만)
	if dir.dot(-front.normal) < 0.7:
		return false

	# 2) 앞면 바로 안쪽을 위에서 아래로: 장애물의 높이
	var above: Vector3 = front.position + dir * 0.1
	above.y = base.y + vault_max_height + 0.5
	var top := space.intersect_ray(PhysicsRayQueryParameters3D.create(above, Vector3(above.x, base.y - 0.1, above.z), WORLD_MASK, exclude))
	if top.is_empty():
		return false
	var height: float = top.position.y - base.y
	if height < vault_min_height or height > vault_max_height:
		return false

	# 3) 건너편에서 거꾸로: 장애물의 뒷면 (안 맞으면 너무 두꺼운 것)
	var beyond: Vector3 = front.position + dir * (vault_max_depth + 0.05)
	var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(beyond, front.position, WORLD_MASK, exclude))
	if back.is_empty():
		return false

	# 4) 착지할 자리가 비어 있는지
	var shape: CapsuleShape3D = $Collision.shape
	var landing: Vector3 = back.position + dir * (shape.radius + 0.25)
	landing.y = base.y
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, landing + Vector3.UP * (shape.height * 0.5 + 0.05))
	query.collision_mask = WORLD_MASK
	query.exclude = exclude
	if not space.intersect_shape(query, 1).is_empty():
		return false

	is_vaulting = true
	is_running = false
	is_sprinting = false
	is_crouching = false
	_crouch_on = false
	_vault_from = base
	_vault_to = landing
	_vault_lift = maxf(height - vault_clear_height, 0.0)
	vault_progress = 0.0
	velocity = Vector3.ZERO
	vault_started.emit(vault_time)
	return true


## 넘는 동안은 충돌 없이 출발점 → 착지점으로 직접 옮긴다. 위아래 움직임은 대부분 모션이 맡는다.
func _update_vault(delta: float) -> void:
	vault_progress = minf(vault_progress + delta / vault_time, 1.0)
	var pos := _vault_from.lerp(_vault_to, vault_progress)
	pos.y += sin(PI * vault_progress) * _vault_lift
	global_position = pos
	posture = move_toward(posture, 0.0, posture_speed * delta)
	current_aim_height = lerpf(aim_height, crouch_aim_height, posture)
	if vault_progress >= 1.0:
		is_vaulting = false
		# 넘기 전의 속도(슬라이드 포함)는 이어받지 않고 걷는 속도에서 다시 시작한다
		velocity = (_vault_to - _vault_from).normalized() * walk_speed


## 처음 상태로 되돌린다 (F9)
func reset_to(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	is_sliding = false
	is_vaulting = false
	posture = 0.0
	sprint_blend = 0.0
	stamina = 1.0
	_run_latched = false
	_sprint_spent = false
	_crouch_on = false
	is_aiming = false
	aim_twist = 0.0


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## HUD 표시용 상태 이름
func get_state_name() -> String:
	if is_vaulting:
		return "VAULT"
	if is_sliding:
		return "SLIDE"
	if get_horizontal_speed() <= 0.05:
		return "CROUCH" if is_crouching else "IDLE"
	if is_crouching:
		return "CROUCH WALK"
	if is_sprinting:
		return "SPRINT"
	return "RUN" if is_running else "WALK"

