extends Node3D
## 실험실과 게임이 함께 쓰는 표시 전용 군인. 이동과 적 감지는 외부에서 처리한다.

const SCALE := 1.11
@onready var motion: AnimationPlayer = $Rig/AnimationPlayer
@onready var rifle: MeshInstance3D = $Rig/Rifle
@onready var _skeleton: Skeleton3D = $Rig/Skeleton3D
@onready var _chest := _skeleton.find_bone("mixamorig_Spine2")
@onready var _tip: Marker3D = $Rig/Rifle/Muzzle
# 사격 당시의 조준과 다음 물리 틱부터 보이는 반동을 구분한다.
const RETURN_TIME := 0.095
const MAX_TWIST := deg_to_rad(50.0)
var _elapsed := RETURN_TIME
var _target := Vector3.INF
var _base_rifle: Transform3D
var _base_chest: Transform3D
var _arms: Array[Vector3i] = []
const GRIPS := [Vector3(-0.05, -0.03, -0.08), Vector3(0, -0.03, 0.25)]
var _stride_speed := 1.0


func _ready() -> void:
	process_physics_priority = -1
	for side in ["mixamorig_Left", "mixamorig_Right"]:
		_arms.append(Vector3i(_skeleton.find_bone(side + "Arm"), _skeleton.find_bone(side + "ForeArm"), _skeleton.find_bone(side + "Hand")))
	motion.mixer_applied.connect(_capture_pose)
	$Rig.scale = Vector3.ONE * SCALE
	_stride_speed = float(motion.get_animation_library("").get_meta("walk_speed")) * SCALE
	set_motion(0.0, false)
	motion.advance(0.0)


func set_motion(speed: float, alert: bool) -> void:
	var walking := speed > 0.08
	var clip := "walk" if walking else "idle"
	if alert:
		clip += "_aim"
	motion.speed_scale = clampf(speed / _stride_speed, 0.15, 2.5) if walking else 1.0
	if motion.current_animation == clip:
		return
	# 같은 걸음에서 총을 들어도 바닥에 닿는 발은 바뀌지 않는다.
	var step := motion.current_animation_position if walking and motion.current_animation.begins_with("walk") else 0.0
	motion.play(clip, 0.16 if motion.is_playing() else 0.0)
	if step > 0.0:
		motion.seek(step)


func muzzle_position() -> Vector3:
	return _tip.global_position


func muzzle_direction() -> Vector3:
	return -_tip.global_basis.z.normalized()


func aim_at_point(point: Vector3) -> void:
	_target = point
	_pose()


func clear_aim() -> void:
	_target = Vector3.INF
	_pose()


func kick() -> void:
	_elapsed = 0.0


func reset_weapon() -> void:
	_target = Vector3.INF
	_elapsed = RETURN_TIME
	motion.stop()
	rifle.transform = Transform3D.IDENTITY
	set_motion(0.0, false)
	motion.advance(0.0)
	reset_physics_interpolation()


func _physics_process(delta: float) -> void:
	_elapsed = minf(RETURN_TIME, _elapsed + delta)


# 이동 클립이 갱신될 때마다 반동을 더하기 전의 자세를 저장한다.
# 같은 틱에 조준을 다시 해도 총과 양손의 자세가 누적해서 틀어지지 않는다.
func _capture_pose() -> void:
	# 소총 클립에는 위치와 회전만 있다. 조준 회전을 합성할 때 생긴 미세한 축척 오차가
	# 다음 프레임에 상속되면 긴 교전과 재시작 후 총열 길이가 달라진다.
	rifle.basis = rifle.basis.orthonormalized()
	for i in _arms.size():
		_grip(_arms[i], _skeleton.transform.affine_inverse() * (rifle.transform * GRIPS[i]))
	_base_chest = _skeleton.transform * _skeleton.get_bone_global_pose(_chest)
	_base_rifle = rifle.transform
	if _target.is_finite() or _elapsed < RETURN_TIME:
		_pose()


func _pose() -> void:
	var pivot := _base_chest.origin
	var turn := Basis.IDENTITY
	if _target.is_finite():
		# 총열 중심선은 가슴 중심과 어긋나 있다. 가슴을 중심으로 한 구와 총열 연장선의
		# 교점을 목표에 포개면 걷거나 가까운 대상을 겨눌 때에도 총구가 목표를 향한다.
		var goal: Vector3 = $Rig.to_local(_target) - pivot
		var forward := -_base_rifle.basis.z.normalized()
		var side := (_base_rifle * _tip.position - pivot).slide(forward)
		var reach := goal.length_squared() - side.length_squared()
		if reach > 0.0:
			var ray := side + forward * sqrt(reach)
			var q := Quaternion(ray.normalized(), goal.normalized())
			if q.get_angle() > MAX_TWIST:
				q = Quaternion.IDENTITY.slerp(q, MAX_TWIST / q.get_angle())
			turn = Basis(q)
	if _elapsed < RETURN_TIME:
		var t := _elapsed / RETURN_TIME
		var amount := sin(PI * t) * (1.0 - t) * 1.72
		turn = Basis(turn * Vector3.RIGHT, deg_to_rad(4.8) * amount) * turn
	rifle.transform = Transform3D(turn, pivot - turn * pivot) * _base_rifle
	var parent := _skeleton.get_bone_global_pose(_skeleton.get_bone_parent(_chest))
	var basis := (_skeleton.transform * parent).basis.inverse() * turn * _base_chest.basis
	_skeleton.set_bone_pose_rotation(_chest, basis.orthonormalized().get_rotation_quaternion())


# 개별 클립에는 실험실의 손 위치 보정이 들어 있다. 두 클립을 섞을 때 생기는 틈만
# charkit_rifle_hands의 두 마디 IK로 닫는다. 손목 방향과 뼈 길이는 건드리지 않는다.
func _grip(ids: Vector3i, point: Vector3) -> void:
	var hand := _skeleton.get_bone_global_pose(ids.z)
	if hand.origin.distance_squared_to(point) < 0.000001:
		return
	var upper := _skeleton.get_bone_global_pose(ids.x)
	var fore := _skeleton.get_bone_global_pose(ids.y)
	var arm := fore.origin - upper.origin
	var length := arm.length()
	var lower := hand.origin.distance_to(fore.origin)
	var reach := point - upper.origin
	var distance := clampf(reach.length(), absf(length - lower) + 0.01, (length + lower) * 0.995)
	var direction := reach.normalized()
	var bend := arm.slide(direction).normalized()
	if bend.is_zero_approx():
		return
	var span := (length * length - lower * lower + distance * distance) / (2.0 * distance)
	var elbow := direction * span + bend * sqrt(maxf(0.0, length * length - span * span))
	upper.basis = Basis(Quaternion(arm.normalized(), elbow.normalized())) * upper.basis
	_skeleton.set_bone_global_pose(ids.x, upper)
	fore = _skeleton.get_bone_global_pose(ids.y)
	var current := _skeleton.get_bone_global_pose(ids.z).origin - fore.origin
	fore.basis = Basis(Quaternion(current.normalized(), (direction * distance - elbow).normalized())) * fore.basis
	_skeleton.set_bone_global_pose(ids.y, fore)
	hand.origin = _skeleton.get_bone_global_pose(ids.z).origin
	_skeleton.set_bone_global_pose(ids.z, hand)
