extends CharacterBody3D
## 적 한 명. 대형과 체력은 분대가 관리하고 캐릭터는 자신의 이동과 동작을 계산한다.
const Motion := preload("res://scripts/salvage_motion.gd")
const WINDUP := 0.52
const RECOVERY := 1.05
const REACH := 1.05
const FALL_TIME := 1.3

signal touched(damage: int)

var badge: String
var max_hp: int
var hp: int
var chasing := false
var windup := 0.0
var hurt := 0.0
var home: Vector3
var motion: Motion

var _player: CharacterBody3D
var _route: Callable
var _end: Vector3
var _outbound: bool
var _speed: float
var _wait: float
var _cooldown: float
var _fall: float
var _index: int
var _waypoint: Vector3
var _repath: float


func setup(model: PackedScene, start: Vector2, patrol: Vector2, index: int,
		player: CharacterBody3D, route: Callable) -> void:
	_index = index
	_player = player
	_route = route
	home = Vector3(start.x, 0, start.y)
	_end = home + Vector3(patrol.x, 0, patrol.y)
	var role := index / 2
	badge = ["A", "B", "C"][role] + ("  M" if index % 2 == 0 else "  F")
	max_hp = 2 + role
	_speed = [2.65, 2.2, 1.8][role]
	name = model.resource_path.get_file().get_basename()
	motion_mode = MOTION_MODE_FLOATING
	axis_lock_linear_y = true
	collision_mask = 3
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.62
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.84
	add_child(collider)
	var rig := model.instantiate() as Skeleton3D
	add_child(rig)
	motion = Motion.new(rig)
	reset()


func reset() -> void:
	position = home
	rotation.y = atan2(-home.x, -home.z)
	velocity = Vector3.ZERO
	hp = max_hp
	chasing = false
	windup = 0.0
	hurt = 0.0
	_cooldown = 0.0
	_fall = 0.0
	_repath = 0.0
	_wait = 1.0 + 0.43 * _index
	_outbound = true
	visible = true
	collision_layer = 1
	collision_mask = 3
	motion.reset(_index * 2.1)


func take_hit(_point: Vector3) -> void:
	if hp <= 0 or not visible:
		return
	hp -= 1
	hurt = 0.22
	chasing = true
	windup = 0.0
	_cooldown = 0.32
	_repath = 0.0
	if hp == 0:
		velocity = Vector3.ZERO
		collision_layer = 0
		collision_mask = 0


func _clear_to_player() -> bool:
	var eye := Vector3.UP * 0.66
	var ray := PhysicsRayQueryParameters3D.create(global_position + eye,
			_player.global_position + eye, 1, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func tick(delta: float) -> void:
	if hp == 0:
		if visible:
			_fall += delta
			motion.fall(_fall / FALL_TIME)
			visible = _fall < FALL_TIME
		return
	var offset := _player.global_position - global_position
	offset.y = 0.0
	var distance := offset.length()
	hurt = maxf(0.0, hurt - delta)
	_wait = maxf(0.0, _wait - delta)
	_cooldown = maxf(0.0, _cooldown - delta)
	_repath -= delta
	if not chasing and distance < 3.65 and _clear_to_player():
		chasing = true
		_repath = 0.0
	elif chasing and distance > 11.0:
		chasing = false
		_outbound = false
		_repath = 0.0
		windup = 0.0

	var goal := _end if _outbound else home
	var pace := 0.72
	if chasing:
		goal = global_position + offset
		pace = _speed
		if windup > 0.0:
			windup = maxf(0.0, windup - delta)
			if windup == 0.0:
				_cooldown = RECOVERY
				if distance <= REACH and absf(_player.global_position.y - global_position.y) < 0.6 and _clear_to_player():
					touched.emit(8 + 2 * max_hp)
		elif distance < 0.94 and _cooldown <= 0 and _clear_to_player():
			windup = WINDUP
		if windup > 0 or _cooldown > RECOVERY - 0.27 or distance < 0.85:
			pace = 0.0
	elif global_position.distance_to(goal) < 0.16:
		_outbound = not _outbound
		_wait = 1.7 + _index * 0.22
		_repath = 0.0
		pace = 0.0
	elif _wait > 0.0:
		pace = 0.0
	if hurt > 0.0:
		pace = 0.0
	var direction := Vector3.ZERO
	if pace > 0:
		if _repath <= 0.0 or global_position.distance_to(_waypoint) < 0.12:
			_waypoint = _route.call(global_position, goal)
			_repath = 0.21
		direction = global_position.direction_to(_waypoint)
	var facing := offset if chasing and distance < 1.45 else direction
	if facing.length_squared() > 0.0001:
		rotation.y = rotate_toward(rotation.y, atan2(facing.x, facing.z), delta * 7.2)
	velocity = velocity.move_toward(direction * pace, delta * 15.0)
	move_and_slide()
	var reach := 0.0
	if windup > 0.0:
		reach = smoothstep(0.0, 1.0, 1.0 - windup / WINDUP)
	elif _cooldown > RECOVERY - 0.27:
		reach = (_cooldown - RECOVERY + 0.27) / 0.27
	motion.animate(delta, get_real_velocity().length(), reach, hurt / 0.22)
