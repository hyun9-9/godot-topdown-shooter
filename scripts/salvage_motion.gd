extends RefCounted
## Blender Outfit 자세가 기준. 앞쪽은 +Z, 팔과 다리는 실제 이동 거리로 교차한다.

var rig: Skeleton3D
var bones := {}
var phase := 0.0
var breath := 0.0
var stride := 0.0
var _hips: Vector3
var _lift: float


func _init(model: Skeleton3D) -> void:
	rig = model
	for i in rig.get_bone_count():
		bones[rig.get_bone_name(i)] = i
	_hips = rig.get_bone_rest(bones.Hips).origin
	_lift = rig.position.y


func reset(offset: float) -> void:
	phase = offset
	breath = offset
	stride = 0.0
	rig.transform = Transform3D(Basis.IDENTITY, Vector3.UP * _lift)
	rig.reset_bone_poses()
	animate(0.0, 0.0, 0.0, 0.0)


func _rotate(bone: String, pitch: float, yaw := 0.0, roll := 0.0) -> void:
	rig.set_bone_pose_rotation(bones[bone], Quaternion.from_euler(Vector3(pitch, yaw, roll)))


func animate(delta: float, speed: float, reach: float, flinch: float) -> void:
	stride = move_toward(stride, clampf(speed / 1.8, 0.0, 1.1), delta * 7.0)
	phase += delta * speed * TAU / lerpf(0.85, 1.64, stride)
	breath += delta * 2.7
	var swing := sin(phase) * stride
	var bob := 0.036 * swing * swing
	rig.set_bone_pose_position(bones.Hips, _hips - Vector3.UP * (bob + 0.048 * reach))
	_rotate("Hips", 0.0, -0.095 * swing, 0.036 * swing)
	_rotate("Spine", 0.045 + stride * 0.14 + reach * 0.27 - flinch * 0.34, 0.22 * swing, 0.0)
	_rotate("Spine2", 0.018 * sin(breath), -0.12 * reach)
	_rotate("Head", -0.065 - 0.08 * stride, 0.13 * cos(breath * 0.55) * (1.0 - stride) - 0.1 * swing)
	_limb("Left", 1.0, swing, cos(phase) * stride, reach)
	_limb("Right", -1.0, -swing, -cos(phase) * stride, reach)


func _limb(side: String, sign_x: float, step: float, lift: float, reach: float) -> void:
	var knee := 0.13 * stride + 0.6 * maxf(0.0, lift)
	var hip := -0.53 * step - knee * 0.50
	_rotate(side + "UpLeg", hip, 0.0, -sign_x * 0.075 * stride)
	_rotate(side + "Leg", knee)
	_rotate(side + "Foot", -(hip + knee) * 0.82)
	_rotate(side + "Arm", 0.48 * step - 1.32 * reach, -sign_x * 0.36 * reach, -sign_x * 0.21)
	_rotate(side + "ForeArm", -0.21 - 0.38 * stride - 0.15 * reach, -sign_x * 0.12)


func fall(progress: float) -> void:
	var turn := smoothstep(0.0, 0.64, progress)
	rig.rotation.x = -1.57 * turn
	rig.position.y = lerpf(_lift, 0.36, turn) - smoothstep(0.70, 1.0, progress)
