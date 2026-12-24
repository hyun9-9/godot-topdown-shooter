extends Node3D
## 원본 뼈대의 로컬 회전만 움직인다. 팔다리 배율과 스킨 바인드는 실험실과 같다.

signal appearance_changed

const Wardrobe := preload("res://src/character/wardrobe.gd")
const Pose := preload("res://src/character/soldier_pose.gd")
const Rig := preload("res://assets/character/skeleton.scn")
const SEXES := ["male", "female"]
const BUILDS := Wardrobe.Fit.BUILDS
const CLEARANCE := {"slim": 0.0, "normal": 0.04, "muscular": 0.15, "chubby": 0.18, "heavy": 0.31}
const STEP_FRONT := 0.43
## 움찔한 몸이 돌아오는 빠르기 (rad/s)와 가장 크게 기우는 각도 (rad)
const FLINCH_RATE := 13.0
const FLINCH_ANGLE := 0.6
## 머리에 맞아 고개가 꺾이는 빠르기 (rad/s)와 각도 (rad)
const SNAP_RATE := 18.0
const SNAP_ANGLE := 0.6
## 다리에 맞아 무릎이 풀렸다 버티는 빠르기 (1/s)와 골반이 내려앉는 깊이 (m)
const BUCKLE_RATE := 9.0
const BUCKLE_DROP := 0.2
## 몸통 중심에서 이만큼 빗맞으면 최대 비틀림을 적용한다 (m)
const GLANCE_REACH := 0.3
## 부상 자세로 바뀌는 속도 (1/s)와 성한 발을 앞당겨 딛는 보행 주기의 비율
const LIMP_BLEND := 3.0
const LIMP_HASTE := 0.12
## 쓰러지는 데 걸리는 시간 (초)과 누웠을 때 몸 가운데가 땅에서 뜨는 높이 (m)
const FALL_TIME := 0.85
## 쓰러지는 동안 몸통이 땅에 닿는 순간(0~1), 닿은 뒤 고개가 늘어지는 시간 (초), 무릎이 접히는 깊이
const FALL_IMPACT := 0.88
const SETTLE_TIME := 0.25
const FALL_FOLD := 0.75
const LYING_HEIGHT := {"slim": 0.16, "normal": 0.16, "muscular": 0.17, "chubby": 0.18, "heavy": 0.21}
## 두 손을 다 들거나 내리는 데 걸리는 시간 (초)
const HANDS_UP_TIME := 0.45
## 맨손을 앞으로 내밀어 막거나 내리는 데 걸리는 시간 (초)
const GUARD_TIME := 0.2
const TURN := Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)

var current_sex := "male"
var current_build := "normal"
## 검문에 순순히 따르며 두 손을 든다
var hands_up := false
## 인물이 판정한 전력질주와 맨손 경계 자세
var sprinting := false
var guarding := false
## 왼쪽(x)과 오른쪽(y) 다리가 아픈 정도 (0~1). 걸음과 선 자세에만 반영한다
var limp := Vector2.ZERO
## 상자나 선반을 뒤지는 진행도 (0~1). 밖에서 매 틱 이어 넣고, 뒤지지 않으면 -1이다
var rummage := -1.0
## 뒤지는 곳이 카운터(0.85 m)가 아니라 바깥의 낮은 선반(0.6 m)이다
var low_shelf := false
var skeleton: Skeleton3D
var wardrobe: Wardrobe
var _ids := {}
var _rest: Array[Transform3D] = []
var _from: Dictionary = {}
var _to: Dictionary = {}
var _fingers: Dictionary[int, Quaternion] = {}
var _hip_from := Vector3.ZERO
var _hip_to := Vector3.ZERO
var _thigh := 0.0
var _shin := 0.0
var _base_height := 0.0
var _phase := 0.0
var _time := 0.0
var _run := 0.0
## 조깅(0)에서 전력 질주(1)로 넘어간 정도
var _sprint := 0.0
var _hips_yaw := 0.0
var _backward := false
var _heading := Vector2.DOWN
## 맞은 힘에 밀린 상체의 기울기와 그 빠르기. x는 오른쪽, y는 뒤쪽
var _push_left := 0.0
var _flinch := Vector2.ZERO
var _flinch_speed := Vector2.ZERO
## 빗맞은 상체의 비틀림(y)과 꺾인 고개. 고개의 x는 오른쪽, y는 비틀림, z는 뒤쪽이다
var _twist := Recoil.new(FLINCH_RATE, 0.5)
var _snap := Recoil.new(SNAP_RATE, 0.9)
## 왼쪽과 오른쪽 무릎이 풀린 정도(y)와 밀린 쪽(x, z)
var _buckles: Array[Recoil] = [Recoil.new(BUCKLE_RATE, 1.5), Recoil.new(BUCKLE_RATE, 1.5)]
## 자세에 스며든 limp와, 아픈 다리를 피해 성한 쪽으로 기운 상체 (rad)
var _limp := Vector2.ZERO
var _limp_lean := 0.0
## 쓰러진 정도 (0~1)와 쓰러지는 쪽
var _fallen := 0.0
var _falling := false
var _fall_way := Vector3.BACK
## 등이나 가슴을 땅으로 돌리는 각도와 엎어지는지
var _fall_roll := 0.0
var _face_down := false
## 먼저 풀리는 다리 (-1 왼쪽, 1 오른쪽)와 땅에 닿은 뒤 늘어진 정도 (0~1)
var _slack := 1.0
var _settled := 0.0
var _knees: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## 손을 든 정도 (0~1)
var _hands_raised := 0.0
## 맨손을 앞으로 내밀어 막는 정도 (0~1)
var _guard := 0.0
var _start := 0.0
var _previous_speed := 0.0


## 한 번 밀리면 튀지 않고 돌아오는 임계 감쇠 반동
class Recoil:
	var value := Vector3.ZERO
	var speed := Vector3.ZERO
	var _rate := 1.0
	var _limit := 1.0

	func _init(rate: float, limit: float) -> void:
		_rate = rate
		_limit = limit

	## 1/rate초 뒤에 peak만큼 밀린다. 연달아 맞아도 limit을 넘지 않는다
	func push(peak: Vector3) -> void:
		speed = (speed + peak * _rate * exp(1.0)).limit_length(_limit * _rate * exp(1.0))

	func advance(delta: float) -> void:
		speed -= (value * _rate + speed * 2.0) * _rate * delta
		value += speed * delta

	func clear() -> void:
		value = Vector3.ZERO
		speed = Vector3.ZERO


func _ready() -> void:
	skeleton = Rig.instantiate()
	skeleton.basis = TURN
	add_child(skeleton)
	wardrobe = Wardrobe.new(skeleton, current_sex, current_build)
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i).trim_prefix(Pose.PREFIX)
		_ids[bone] = i
		_rest.append(skeleton.get_bone_global_rest(i))
		if Pose.BONE_SCALE.has(bone):
			skeleton.set_bone_pose_scale(i, Vector3.ONE * Pose.BONE_SCALE[bone])
		if "Hand" in bone and bone.right(1) in ["1", "2", "3"] and not "Thumb" in bone:
			_fingers[i] = skeleton.get_bone_pose_rotation(i)
	_base_height = _rest[_ids.Hips].origin.y - Pose.hip_drop(skeleton)
	_thigh = skeleton.get_bone_rest(_ids.LeftLeg).origin.length() * Pose.BONE_SCALE.LeftUpLeg
	_shin = skeleton.get_bone_rest(_ids.LeftFoot).origin.length() * Pose.BONE_SCALE.LeftUpLeg
	animate(Vector3.ZERO, false, 0.0, 0.0)
	_from = _to.duplicate()
	_hip_from = _hip_to
	_apply(1.0)


func set_appearance(sex: String, build: String) -> void:
	if sex not in SEXES or build not in BUILDS:
		push_error("Unknown appearance: %s, %s" % [sex, build])
		return
	current_sex = sex
	current_build = build
	if wardrobe:
		wardrobe.set_body(sex, build)
	appearance_changed.emit()


func _process(_delta: float) -> void:
	_apply(Engine.get_physics_interpolation_fraction() if is_physics_interpolated_and_enabled() else 1.0)


func _apply(weight: float) -> void:
	skeleton.set_bone_pose_position(_ids.Hips, _hip_from.lerp(_hip_to, weight))
	for i in _to:
		var from: Quaternion = _from[i]
		skeleton.set_bone_pose_rotation(i, from.slerp(_to[i], weight))


## 게임 기준(-Z 정면)의 회전을 원본(+Z 정면)의 각 뼈 로컬 축으로 옮긴다.
func _rotate(bone: String, rotation: Basis, parent := Basis.IDENTITY) -> void:
	var i: int = _ids[bone]
	var parent_id := skeleton.get_bone_parent(i)
	var basis := TURN * parent.transposed() * rotation * TURN * _rest[i].basis
	if parent_id >= 0:
		basis = _rest[parent_id].basis.inverse() * basis
	_to[i] = basis.orthonormalized().get_rotation_quaternion()


## 맞은 힘이 나아가는 쪽으로 맞은 부위가 밀렸다가 돌아온다. local_direction과 맞은 자리 offset은 인물 기준이다.
## part가 head면 고개가 꺾이고, leg면 offset 쪽 무릎이 풀리고, 나머지는 상체가 밀린다
func flinch(local_direction: Vector3, strength: float, part := &"torso", offset := Vector3.ZERO) -> void:
	var push := Vector2(local_direction.x, local_direction.z).normalized()
	# 몸의 축에서 벗어나 맞을수록 맞은 어깨나 뺨이 밀리는 쪽으로 돌아간다
	var glance := clampf((offset.z * push.x - offset.x * push.y) / GLANCE_REACH, -1.0, 1.0)
	var torso := strength
	if part == &"head":
		torso *= 0.45
		_snap.push(Vector3(push.x, glance * 0.8, push.y) * strength * SNAP_ANGLE)
	elif part == &"leg":
		torso *= 0.4
		# 뒤에서 맞으면(z가 음수) 오금이 접혀 더 깊이 내려앉는다
		_buckles[0 if offset.x < 0.0 else 1].push(Vector3(push.x, 1.0 - 0.25 * push.y, push.y) * strength)
	if part != &"leg":
		_twist.push(Vector3(0.0, glance * 0.5 * torso * FLINCH_ANGLE, 0.0))
	# 임계 감쇠라서 이 속도를 주면 1/FLINCH_RATE초 뒤에 FLINCH_ANGLE만큼 기운다
	_flinch_speed = (_flinch_speed + push * torso * FLINCH_ANGLE * FLINCH_RATE * exp(1.0)).limit_length(
			1.5 * FLINCH_ANGLE * FLINCH_RATE * exp(1.0))


## side는 맞은 쪽(음수 왼쪽, 양수 오른쪽)이고 그쪽 다리가 먼저 풀린다. 0이면 쓰러지는 쪽을 따른다
func fall(local_direction: Vector3, side := 0.0) -> void:
	_falling = true
	# 든 팔은 튀지 않게 쓰러지는 동안 animate에서 풀린다
	hands_up = false
	_fall_way = (local_direction * Vector3(1, 0, 1)).normalized()
	_fall_roll = atan2(_fall_way.x, _fall_way.z)
	_face_down = absf(_fall_roll) > PI * 0.5
	if _face_down:
		_fall_roll = wrapf(_fall_roll + PI, -PI, PI)
	_slack = -1.0 if (_fall_way.x if is_zero_approx(side) else side) < 0.0 else 1.0


func stand_up() -> void:
	_run = 0.0
	_sprint = 0.0
	_guard = 0.0
	_start = 0.0
	_previous_speed = 0.0
	sprinting = false
	guarding = false
	_falling = false
	_fallen = 0.0
	_settled = 0.0
	hands_up = false
	_hands_raised = 0.0
	_push_left = 0.0
	_flinch = Vector2.ZERO
	_flinch_speed = Vector2.ZERO
	_twist.clear()
	_snap.clear()
	for buckle in _buckles:
		buckle.clear()
	limp = Vector2.ZERO
	_limp = Vector2.ZERO
	transform = Transform3D.IDENTITY
	animate(Vector3.ZERO, false, 0.0, 0.0)
	_from = _to.duplicate()
	_hip_from = _hip_to
	reset_physics_interpolation()


## 무릎이 먼저 꺾이고, 발을 축으로 몸이 넘어간다. 옆으로 밀려도 팔이 땅에 묻히지 않게 등이나 가슴 쪽으로 돌아 눕는다
func _topple(delta: float) -> void:
	_fallen = minf(_fallen + delta / FALL_TIME, 1.0)
	if _fallen >= FALL_IMPACT:
		_settled = minf(_settled + delta / SETTLE_TIME, 1.0)
	# 넘어갈수록 빨라지다가 몸통이 땅에 닿으면, 남은 몇 도만 무게에 눌려 튀지 않고 가라앉는다
	var drop := clampf(inverse_lerp(0.14, FALL_IMPACT, _fallen), 0.0, 1.0)
	var press := 1.0 - clampf(inverse_lerp(FALL_IMPACT, 1.0, _fallen), 0.0, 1.0)
	var tilt := PI * 0.5 * (0.94 * drop * drop + 0.06 * (1.0 - press * press))
	var lying := Basis(Vector3.UP.cross(_fall_way).normalized(), tilt) * Basis(Vector3.UP, _fall_turn())
	transform = Transform3D(lying, Vector3.UP * LYING_HEIGHT[current_build] * sin(tilt))


func _fall_turn() -> float:
	return _fall_roll * smoothstep(0.0, 0.8, _fallen)


## 쓰러지는 동안 무릎과 허리가 접힌 정도 (0~1). 서 있을 때와 다 누웠을 때는 0이다
func _fold() -> float:
	return smoothstep(0.0, 0.4, _fallen) * (1.0 - smoothstep(0.5, 1.0, _fallen))


## 엎어질 때 접힌 무릎이 땅을 뚫지 않게 몸을 받친다. 다 누우면 원래 높이로 돌아온다
func _rest_on_knees() -> void:
	var lowest := minf((transform * _knees[0]).y, (transform * _knees[1]).y)
	position.y += maxf(0.05 - lowest, 0.0) * (1.0 - smoothstep(0.85, 1.0, _fallen))


## 반대쪽보다 더 아픈 만큼 (0~1). 양쪽이 똑같이 아프면 피할 다리가 없어 0이다
func _favor(leg: int) -> float:
	return maxf(_limp[leg] - _limp[1 - leg], 0.0)


func _foot_phase(leg: int) -> float:
	return fposmod(_phase + 0.5 * leg + LIMP_HASTE * _favor(1 - leg), 1.0)


## 한 걸음 중 발을 딛고 있는 비율. 아픈 발은 짧게, 성한 발은 길게 딛는다
func _foot_planted(leg: int, planted: float) -> float:
	return planted * (1.0 - 0.2 * _favor(leg) + 0.08 * _favor(1 - leg))


## 팔꿈치를 한 번 굽혔다가 접촉 순간 양팔을 앞으로 뻗는다.
func push_off() -> void:
	_push_left = 0.44


func animate(local_velocity: Vector3, running: bool, crouch: float, delta: float) -> void:
	_push_left = maxf(0.0,_push_left-delta)
	_flinch_speed -= (_flinch * FLINCH_RATE + _flinch_speed * 2.0) * FLINCH_RATE * delta
	_flinch += _flinch_speed * delta
	_twist.advance(delta)
	_snap.advance(delta)
	for buckle in _buckles:
		buckle.advance(delta)
	_limp = _limp.move_toward(Vector2.ZERO if _falling else limp, LIMP_BLEND * delta)
	if _falling:
		_topple(delta)
		crouch = maxf(crouch * (1.0 - smoothstep(0.4, 1.0, _fallen)), FALL_FOLD * _fold()) + 0.06 * _fallen
	_from = _to.duplicate()
	_hip_from = _hip_to
	var velocity := Vector2(local_velocity.x, -local_velocity.z)
	var speed := velocity.length()
	var moving := smoothstep(0.05, 1.0, speed) * (1.0 - smoothstep(0.1, 0.6, _fallen))
	if speed > 0.05:
		_heading = velocity / speed
	# 가속과 제동 중에도 다리와 팔은 실제 속도를 따른다.
	var pace := smoothstep(1.45, 4.15, speed) * (1.0 - crouch) * moving
	_run = move_toward(_run, pace if running or speed > 2.35 else 0.0, delta * 7.0)
	var dash := smoothstep(4.8, 6.5, speed) if sprinting or speed > 4.85 else 0.0
	_sprint = move_toward(_sprint, dash * _run, delta * 6.0)
	var ready := guarding and not hands_up and not _falling and rummage < 0.0
	_guard = move_toward(_guard, 1.0 if ready else 0.0, delta / GUARD_TIME)
	var push := clampf((speed - _previous_speed) / maxf(delta * 18.0, 0.001), -1.0, 1.0)
	_start = lerpf(_start, push * _run, 1.0 - exp(-12.0 * delta))
	_previous_speed = speed
	_hands_raised = move_toward(_hands_raised, 1.0 if hands_up and not _falling else 0.0, delta / HANDS_UP_TIME)
	_time += delta
	# 한 주기는 두 걸음이다. 조깅은 1.95 Hz, 질주는 2.2 Hz
	var cadence := lerpf(1.05 + 0.36 * minf(speed, 2.2), lerpf(1.95, 2.2, _sprint), _run)
	var planted := lerpf(lerpf(0.60, 0.66, crouch), lerpf(0.28, 0.24, _sprint), _run)
	var step := speed / cadence * planted
	if speed > 0.05:
		_phase = fposmod(_phase + cadence * delta, 1.0)
	var angle := atan2(-_heading.x, _heading.y)
	if absf(angle) > deg_to_rad(110.0):
		_backward = true
	elif absf(angle) < deg_to_rad(70.0):
		_backward = false
	if _backward:
		angle = wrapf(angle + PI, -PI, PI)
	_hips_yaw = lerpf(_hips_yaw, clampf(angle, -0.95, 0.95) * moving, 1.0 - exp(-12.0 * delta))
	var lowest := lerpf(0.05, planted * 0.5, _run)
	var bob := -cos(TAU * 2.0 * (_phase - lowest)) * lerpf(0.016, lerpf(0.032, 0.026, _sprint), _run) * moving
	var drop := lerpf(0.041, lerpf(0.078, 0.084, _sprint), _run) * moving
	var height := lerpf(_base_height + wardrobe.ankle_height(0.0) - 0.077 - drop, 0.46, crouch) + bob * (1.0 - crouch * 0.4)
	_hip_to = Vector3(0.0, height, _rest[_ids.Hips].origin.z - 0.095 * crouch)
	# 골반도 조금 밀리고 무릎이 살짝 꺾인다. 원본 뼈대는 앞이 +Z라 좌우와 앞뒤가 뒤집힌다
	_hip_to += Vector3(-_flinch.x * 0.13, -_flinch.length() * 0.06, -_flinch.y * 0.13)
	# 달리면 디딘 발 위로 무게가 실리고 뜬 쪽 골반이 살짝 처진다. 다리를 절수록 이 흔들림은 절뚝임에 자리를 내준다
	var drive := _run * moving * (1.0 - crouch)
	var weight := cos(TAU * (_phase - lowest)) * drive * (1.0 - maxf(_limp.x, _limp.y))
	# 골반은 나가는 다리를 따라 어깨와 반대로 돌고, 앞으로 달리는 만큼 기운다. 뒤로 달리면 도는 쪽이 뒤집힌다
	var forward := _heading.dot(Vector2(-sin(_hips_yaw), cos(_hips_yaw)))
	var pelvis_yaw := -cos(TAU * (_phase + 0.06)) * drive * forward * lerpf(0.11, 0.16, _sprint)
	var pelvis_tilt := drive * maxf(forward, 0.0) * lerpf(0.07, 0.12, _sprint)
	# 아픈 다리로 디디는 동안 골반이 그쪽으로 내려앉고, 무게는 성한 다리로 옮긴다
	var ease_off := 1.0 - 0.6 * crouch
	var sink := 0.0
	var sway := 0.04 * _slack * _fold() - lerpf(0.018, 0.012, _sprint) * weight
	var roll := -0.22 * _slack * _fold() - lerpf(0.05, 0.07, _sprint) * weight
	_limp_lean = 0.0
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hurt: float = _limp[i]
		var favor := _favor(i)
		var at := _foot_phase(i) / _foot_planted(i, planted)
		var bearing := sin(PI * at) * moving if at < 1.0 else 0.0
		var buckle := _buckles[i].value.y
		sink += (0.05 * hurt * bearing + 0.014 * hurt * (1.0 - moving) + BUCKLE_DROP * buckle) * ease_off
		roll -= side * (0.13 * hurt * bearing + 0.07 * favor * (1.0 - moving) + 0.3 * buckle) * ease_off
		sway -= side * favor * lerpf(0.045, 0.03, moving) * ease_off
		_limp_lean += side * favor * (0.05 + 0.08 * bearing) * ease_off
	_hip_to += Vector3(-sway, -sink, 0.0)
	var hip := Basis.from_euler(Vector3(-0.24 * crouch - pelvis_tilt, _hips_yaw + pelvis_yaw, roll))
	_rotate("Hips", hip)
	_legs(hip, moving, crouch, planted, step)
	_upper_body(hip, moving, crouch)
	if _falling:
		_rest_on_knees()


func _legs(hip: Basis, moving: float, crouch: float, planted: float, step: float) -> void:
	var facing := Basis(Vector3.UP, _hips_yaw)
	var travel := Vector3(_heading.x, 0.0, -_heading.y)
	var forward := travel.dot(-facing.z)
	var still := 1.0 - moving
	# 앞으로 달릴 때만 무릎을 높이 차올리고 발을 몸 가운데로 모은다. 뒤로 뛰거나 앉으면 걷는 궤적 그대로다
	var drive := _run * moving * (1.0 - crouch) * maxf(forward, 0.0)
	var spread := lerpf(lerpf(0.11, 0.08, moving), 0.156, crouch) - 0.018 * drive
	var lift := lerpf(lerpf(0.06, 0.20, _run), 0.072, crouch)
	lift = lerpf(lift, lerpf(0.31, 0.42, _sprint), drive) * moving
	# 누우면 두 다리의 힘이 풀리고, 먼저 풀린 다리는 무릎이 옆으로 벌어져 접힌다
	var loose := smoothstep(0.45, 1.0, _fallen)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var prefix := "Left" if i == 0 else "Right"
		var hurt: float = _limp[i]
		var resting := _favor(i) * still * (1.0 - crouch)
		var buckle := _buckles[i].value * (1.0 - 0.6 * crouch)
		var bent := loose if side == _slack else 0.0
		var plant := _foot_planted(i, planted)
		var at := _foot_phase(i)
		var foot := _step_curve(at, plant).lerp(_stride_curve(at, plant), drive)
		var pitch := foot.z * forward * moving
		# 조깅은 발바닥 가운데로, 전력 질주는 앞꿈치로 딛는다
		pitch *= lerpf(lerpf(0.22, 0.08, _run), -0.05, _sprint) if pitch > 0.0 else lerpf(0.56, 0.78, _run)
		pitch *= 1.0 - 0.45 * hurt
		pitch -= 0.47 * crouch * still * float(i)
		# 아픈 발은 서 있을 때 뒤꿈치를 들어 무게를 싣지 않는다. 밑창을 잰 범위(-0.8)는 넘지 않는다
		pitch = maxf(pitch - 0.3 * resting - 0.5 * buckle.y, -0.8)
		var stance := facing * Vector3(side * spread, 0, side * lerpf(0.02, 0.14, crouch) * still)
		var contact := wardrobe.ankle_height(pitch)
		# 보폭도 딛는 시간에 맞춰야 디딘 발이 미끄러지지 않는다
		var ankle := stance + travel * foot.x * step * (plant / planted) + Vector3.UP * (contact + foot.y * lift * (1.0 - 0.5 * hurt))
		ankle.z += 0.035 + 0.055 * crouch - 0.05 * resting
		ankle += Vector3(buckle.x * 0.08, 0.17 * bent, buckle.z * 0.08)
		pitch -= 0.55 * loose
		var splay := side * (0.5 * loose + 0.8 * bent)
		var pivot := TURN * _hip_to + hip * TURN * (_rest[_ids[prefix + "UpLeg"]].origin - _rest[_ids.Hips].origin)
		var line := ankle - pivot
		var length := clampf(line.length(), 0.12, _thigh + _shin - 0.0001)
		var up := -line.normalized()
		var knee_yaw := _hips_yaw - side * lerpf(0.05, 0.36, crouch) - splay - 0.8 * buckle.x
		var right := up.cross(Basis(Vector3.UP, knee_yaw) * Vector3.BACK).normalized()
		var at_hip := acos(clampf((_thigh * _thigh + length * length - _shin * _shin) / (2.0 * _thigh * length), -1.0, 1.0))
		var at_knee := acos(clampf((_thigh * _thigh + _shin * _shin - length * length) / (2.0 * _thigh * _shin), -1.0, 1.0))
		var thigh := Basis(right, up, right.cross(up)) * Basis(Vector3.RIGHT, at_hip)
		var shin := thigh * Basis(Vector3.RIGHT, at_knee - PI)
		_knees[i] = pivot - thigh.y * _thigh
		# 원본 정강이와 허벅지가 수직에서 기울어진 만큼 보상한다.
		var upper := thigh * _vertical(prefix + "UpLeg", prefix + "Leg")
		var lower := shin * _vertical(prefix + "Leg", prefix + "Foot")
		_rotate(prefix + "UpLeg", upper, hip)
		_rotate(prefix + "Leg", lower, upper)
		# 떠 있는 발은 발목 힘을 빼고 정강이를 따라 접힌다. 들린 높이만큼만 섞으니 디딜 때의 각도는 그대로다
		var shank := atan2(shin.y.dot(facing.z), shin.y.y)
		pitch = lerpf(pitch, shank + 0.1, foot.y * drive)
		var toe_out := Basis(Vector3.UP, _hips_yaw - side * lerpf(0.12, 0.26, crouch) - splay * 0.8)
		_rotate(prefix + "Foot", toe_out * Basis(Vector3.RIGHT, pitch), lower)


func _vertical(parent: String, child: String) -> Basis:
	var direction: Vector3 = TURN * (_rest[_ids[child]].origin - _rest[_ids[parent]].origin)
	return Basis(Quaternion(direction.normalized(), Vector3.DOWN))


func _step_curve(at: float, planted: float) -> Vector3:
	if at < planted:
		var t := at / planted
		return Vector3(STEP_FRONT - t, 0.0, maxf(0.0, 1.0 - t / 0.18) - smoothstep(0.55, 1.0, t))
	var t := (at - planted) / (1.0 - planted)
	return Vector3(lerpf(STEP_FRONT - 1.0, STEP_FRONT, smoothstep(0.0, 1.0, t)), sin(PI * t), lerpf(-1.0, 1.0, smoothstep(0.15, 0.95, t)))


## 앞으로 달리는 발의 궤적. 땅을 떠날 때와 닿을 때 모두 뒤로 흐르고 있어 발끝이 부드럽게 떨어지고,
## 앞으로 뻗은 발은 딛기 직전에 몸 쪽으로 거둬들인다
func _stride_curve(at: float, planted: float) -> Vector3:
	if at < planted:
		var t := at / planted
		# 뒤꿈치는 천천히 들리기 시작해, 발끝이 떨어지는 순간에도 계속 들리는 중이다
		var push := clampf((t - 0.4) / 0.6, 0.0, 1.0)
		return Vector3(STEP_FRONT - t, 0.0, 1.0 - smoothstep(0.0, 0.25, t) - push * push * (2.25 - 1.25 * push))
	var u := (at - planted) / (1.0 - planted)
	var sweep := 0.22 * (1.0 - planted) / planted
	var reach := bezier_interpolate(STEP_FRONT - 1.0, STEP_FRONT - 1.0 - sweep, STEP_FRONT + sweep, STEP_FRONT, u)
	# 뒤꿈치가 엉덩이 쪽으로 감겨 올라간 뒤, 무릎을 앞세우며 서서히 내려온다
	var rise := bezier_interpolate(0.0, 0.25, 1.0, 1.0, u / 0.4) if u < 0.4 else bezier_interpolate(1.0, 1.0, 0.27, 0.0, (u - 0.4) / 0.6)
	return Vector3(reach, rise, lerpf(-1.0, 1.0, smoothstep(0.15, 0.95, u)))


func _upper_body(hip: Basis, moving: float, crouch: float) -> void:
	var guard := smoothstep(0.0, 1.0, _guard) * (1.0 - 0.48 * crouch) * (1.0 - smoothstep(0.0, 1.0, _hands_raised))
	var breath := sin(_time * 1.8) * (1.0 - moving) * (1.0 - _fallen)
	# 달아날 때는 가슴을 깊이 숙인다. 원본 뼈대가 6도쯤 뒤로 젖혀져 있어 눈에 보일 기울기보다 그만큼 더 준다
	var flee := _run * moving * (1.0 - crouch)
	var lean := lerpf(0.105 * moving, lerpf(0.48, 0.70, _sprint) + 0.095 * _start, flee) * (1.0 - 0.35 * guard)
	var tilt := lean * maxf(_heading.y, 0.0) + 0.1 * guard * (1.0 - flee)
	# 옆이나 뒤로 달릴 때는 깊이 기울지 않는다
	var sidestep := minf(lean, 0.27)
	var pitch := -tilt - sidestep * clampf(_heading.y, -0.2, 0.0) - 0.78 * crouch + 0.008 * breath
	# 서 있을 때 상체가 골반 뒤로 젖혀지지 않도록 무게중심을 맞춘다.
	if current_build in ["chubby", "heavy"]:
		pitch -= (0.08 if current_build == "heavy" else 0.06) * (1.0 - moving) * (1.0 - crouch)
	var swing := cos(TAU * (_phase + 0.10 * _run)) * moving * (-1.0 if _backward else 1.0) * lerpf(0.55, 1.0, absf(_heading.y))
	var twist := swing * lerpf(lerpf(0.07, lerpf(0.15, 0.205, _sprint), _run), 0.05, crouch) * (1.0 - 0.6 * guard)
	# 뒤지는 세기는 양 끝에서 0이라 튀지 않는다. 쓰러지거나 밀치거나 손을 들면 그만큼 물러난다
	var search := 0.0
	var stir := 0.0
	var draw := 0.0
	if rummage >= 0.0:
		search = smoothstep(0.0, 0.24, rummage) * (1.0 - smoothstep(0.74, 1.0, rummage))
		search *= 1.0 - smoothstep(0.0, 0.10, 0.44 - _push_left) * smoothstep(0.0, 0.20, _push_left)
		search *= (1.0 - smoothstep(0.0, 0.25, _fallen)) * (1.0 - smoothstep(0.0, 1.0, _hands_raised))
		stir = sin(TAU * 3.5 * rummage) * smoothstep(0.2, 0.3, rummage) * (1.0 - smoothstep(0.46, 0.58, rummage))
		draw = smoothstep(0.48, 0.74, rummage)
		# 앞으로 숙이면 pitch가 음수다. 앉으면 허리가 이미 접혀 있어 더 숙이지 않는다
		pitch -= (0.5 if low_shelf else 0.24) * (1.0 - 0.3 * draw) * (1.0 - crouch) * search
		# 오른쪽 어깨는 손을 따라 들어갔다가 물건을 끌어낼 때 빠진다
		twist += (0.1 + 0.04 * stir - 0.14 * draw) * search
	var look := 0.36 * (1.0 - 0.5 * crouch) * search
	# 다리가 먼저 무너지는 동안 상체는 넘어가는 쪽의 반대로 처졌다가 뒤따라 넘어간다
	var fold := _fold()
	var way := Basis(Vector3.UP, -_fall_turn()) * _fall_way
	var chest := Basis.from_euler(Vector3(
			pitch + _flinch.y - 0.22 * fold * way.z,
			twist + _twist.value.y + 0.18 * _slack * fold,
			-sidestep * _heading.x * 0.5 - _flinch.x + _limp_lean + 0.25 * fold * way.x))
	var mid := hip.slerp(chest, 0.65)
	_rotate("Spine", mid, hip)
	_rotate("Spine1", chest, mid)
	# 고개는 목과 머리가 나눠 꺾인다. 땅에 닿은 뒤에는 머리만 옆으로 늘어져서 머리 높이가 그대로다
	var snap := _snap.value
	var loll := smoothstep(0.0, 1.0, _settled) * _slack * (0.9 if _face_down else 0.45)
	# 달릴 때 목은 숙인 가슴과 곧게 선 머리 사이를 이어 눈이 앞을 보게 한다
	var neck := Basis.from_euler(Vector3(pitch * lerpf(0.4, 0.5, flee) + snap.z * 0.5 - 0.3 * fold - 0.4 * look, snap.y * 0.5, -snap.x * 0.5))
	_rotate("Neck", neck, chest)
	_rotate("Head", Basis.from_euler(Vector3(pitch * lerpf(0.16, 0.03, flee) - 0.04 + snap.z - 0.45 * fold - look, snap.y + loll, -snap.x)), neck)
	var reach := lerpf(lerpf(0.38, lerpf(0.76, 0.87, _sprint), _run), 0.20, crouch)
	# 팔은 가슴에 매달려 있다. 숙인 만큼 되들어야 위팔이 몸 앞뒤로 고르게 오가고, 막거나 미는 손이 처지지 않는다
	var level := 0.74 * tilt
	var spread: float = CLEARANCE[current_build]
	if wardrobe.worn.has("vest") or wardrobe.worn.has("belt"):
		spread += 0.15
	var raised := smoothstep(0.0, 1.0, _hands_raised)
	# 달릴 때는 손을 가볍게 쥔다. 밀치거나 검문에 응할 때에는 다시 편다.
	var finger_bend := maxf(guard, flee * 0.65) * (1.0 - raised) * (1.0 - search)
	finger_bend *= 1.0 - smoothstep(0.0, 0.15, _push_left)
	var curl := Quaternion(Vector3.RIGHT, 0.23 + 0.52 * finger_bend)
	for i in _fingers:
		_to[i] = _fingers[i] * curl
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var prefix := "Left" if i == 0 else "Right"
		var forward := swing * side
		# 달리는 팔꿈치는 앞에서 접히고 뒤로 칠 때 조금 펴진다. 손은 앞에서 가슴 안쪽으로 모인다
		var arm_pitch := lerpf(lerpf(0.11, level, flee), 1.04, crouch) + forward * reach + 0.012 * breath
		var arm_out := lerpf(0.22 + spread, 0.48 + spread * 0.45, crouch)
		var bend := lerpf(lerpf(0.18 + 0.16 * moving, 1.48, flee), 0.60, crouch) + forward * lerpf(0.17, 0.215, flee)
		var elbow_out := -(0.11 + spread * 0.47)
		var elbow_in := lerpf(0.07, 0.18, flee) * forward
		var arm_yaw := 0.0
		var wrist := 0.0
		if guard > 0.0:
			# 맨손을 가슴 높이로 내밀어 막는다. 왼손을 조금 앞세우고 손바닥은 앞쪽 아래로 돌린다
			arm_pitch = lerpf(arm_pitch, 0.57 + level + 0.53 * crouch - 0.11 * side + 0.08 * forward, guard)
			arm_out = lerpf(arm_out, 0.16 + 0.7 * spread, guard)
			bend = lerpf(bend, 1.53 + 0.12 * side, guard)
			elbow_in = lerpf(elbow_in, 0.10, guard)
			wrist = 0.19 * guard
		if _push_left > 0.0 and not _falling:
			var age := 0.44 - _push_left
			var lift := smoothstep(0.0,0.10,age) * smoothstep(0.0,0.20,_push_left)
			var extend := smoothstep(0.055,0.16,age) * smoothstep(0.08,0.23,_push_left)
			arm_pitch = lerpf(arm_pitch,0.52 + 0.97*extend + level,lift)
			arm_out = lerpf(arm_out,0.15,lift)
			bend = lerpf(bend,1.64 - 1.49*extend,lift)
			elbow_out = lerpf(elbow_out,-0.18,lift)
			elbow_in = lerpf(elbow_in,0.0,lift)
			wrist = lerpf(wrist,0.0,lift)
		if _falling:
			# 힘이 빠진 팔은 몸보다 늦게 끌려가다 좌우가 어긋나게 떨어진다. 한 팔은 머리 쪽으로, 한 팔은 옆으로 놓인다
			var flung := side != _slack
			var slump := smoothstep(0.0, 0.25, _fallen)
			var lie := smoothstep(0.4 if flung else 0.55, 0.95, _fallen)
			var droop := (0.11 if _face_down else -0.11) * lie
			arm_pitch = lerpf(arm_pitch, 0.4 * fold * way.z + droop, slump)
			arm_out = minf(lerpf(arm_out, 0.22 + spread + 0.35 * fold, slump) + (1.2 if flung else 0.5) * lie, 1.9)
			arm_yaw = side * droop
			bend = lerpf(bend, 0.06 + 0.4 * fold, slump)
			elbow_out = lerpf(elbow_out, 0.6 if flung else 0.25, lie)
		var arm := chest * Basis.from_euler(Vector3(arm_pitch, arm_yaw, side * arm_out))
		var elbow := Basis.from_euler(Vector3(bend, side * elbow_in, side * elbow_out)) * Basis(Vector3.UP, side * wrist)
		if search > 0.0:
			# 왼손은 앞턱을 짚고 버틴다. 조금 늦게 들어간 오른손은 안을 헤집다가 쥔 물건을 몸 앞으로 끌어온다
			var hold := search * (1.0 if i == 0 else smoothstep(0.04, 0.28, rummage))
			var shoulder := TURN * _hip_to + hip * TURN * (_rest[_ids.Spine].origin - _rest[_ids.Hips].origin)
			shoulder += mid * TURN * (_rest[_ids.Spine1].origin - _rest[_ids.Spine].origin)
			shoulder += chest * TURN * (_rest[_ids[prefix + "Arm"]].origin - _rest[_ids.Spine1].origin)
			# 손목이 갈 자리 (m). 위에서 내려와 턱에 걸리지 않고, 장비와 체형만큼 몸에서 비켜난다
			var grip := Vector3(side * (0.22 + 0.3 * spread), (0.6 if low_shelf else 0.85) + 0.11, -0.38 - 0.22 * crouch)
			grip += Vector3(0.0, 0.24, 0.14) * (1.0 - hold)
			if i == 1:
				grip += Vector3(0.05 * stir - 0.13, 0.03 * stir * stir + 0.06, -0.08)
				grip = grip.lerp(shoulder + Vector3(-0.08, 0.12 * crouch - 0.28, -0.19 - 0.35 * spread), draw)
			# 다리처럼 두 마디로 푼다. 관절 사이 거리는 자세와 무관하니 배율이 반영된 지금 뼈대에서 잰다
			var joint := skeleton.get_bone_global_pose(_ids[prefix + "ForeArm"]).origin
			var upper := joint.distance_to(skeleton.get_bone_global_pose(_ids[prefix + "Arm"]).origin)
			var fore := joint.distance_to(skeleton.get_bone_global_pose(_ids[prefix + "Hand"]).origin)
			var line := grip - shoulder
			var length := clampf(line.length(), 0.2, (upper + fore) * 0.985)
			var up := -line.normalized()
			var right := (Vector3.RIGHT - up * up.x).normalized()
			var at_shoulder := acos(clampf((upper * upper + length * length - fore * fore) / (2.0 * upper * length), -1.0, 1.0))
			var at_elbow := acos(clampf((upper * upper + fore * fore - length * length) / (2.0 * upper * fore), -1.0, 1.0))
			# 팔꿈치는 몸통과 굽힌 무릎을 피해 벌어지고, 아래를 보던 손바닥은 끌어올 때 선다
			var flare := Basis(Vector3.UP, side * (0.4 + 1.2 * spread + 0.5 * crouch))
			var palm := Basis(Vector3.UP, side * 0.9 * (1.0 - draw * i))
			arm = arm.slerp(Basis(right, up, right.cross(up)) * flare * Basis(Vector3.RIGHT, -at_shoulder), hold)
			elbow = elbow.slerp(Basis(Vector3.RIGHT, PI - at_elbow) * palm, hold)
		if raised > 0.0:
			# 위팔은 옆으로 수평, 팔꿈치는 직각으로 위를 향한다. 이 축이면 손바닥이 앞을 본다
			var arm_up := chest * Basis(Vector3.BACK * side, Vector3.LEFT * side, Vector3.DOWN)
			arm = arm.slerp(arm_up, raised)
			elbow = elbow.slerp(Basis(Vector3.RIGHT, PI * 0.5), raised)
		var forearm := arm * elbow
		var lower := Basis(Vector3.BACK, -side * PI / 2.0)
		_rotate(prefix + "Arm", arm * lower, chest)
		_rotate(prefix + "ForeArm", forearm * lower, arm * lower)
