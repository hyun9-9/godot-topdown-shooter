extends SkeletonModifier3D
## 원래 클립의 골반 이동과 손 짚는 동작 위에 옆으로 다리를 보내는 자세를 입힌다.
var player: CharacterBody3D
var bones := {}


func _ready() -> void:
	player = get_skeleton().get_parent().get_parent().get_parent()
	for label in ["Hips", "Spine1", "Spine2", "LeftUpLeg", "LeftLeg", "LeftFoot", "RightUpLeg", "RightLeg", "RightFoot"]:
		bones[label] = get_skeleton().find_bone("mixamorig_" + label)


func _process_modification() -> void:
	if not is_instance_valid(player) or not player.get("is_vaulting"):
		return
	var t: float = player.get("vault_progress")
	var swing := smoothstep(0.08, 0.40, t) * (1.0 - smoothstep(0.63, 0.94, t))
	var skeleton := get_skeleton()
	var pelvis := skeleton.get_bone_global_pose(bones.Hips)
	pelvis.basis = Basis(Vector3.UP, -0.55 * swing) * pelvis.basis
	skeleton.set_bone_global_pose(bones.Hips, pelvis)
	# 상체는 지지하는 쪽으로 기울고, 양 발은 반대쪽으로 빠진다.
	_aim_segment("Spine1", "Spine2", Vector3(-0.65, 0.9, 0.1), swing)
	_aim_segment("RightUpLeg", "RightLeg", Vector3(0.82, 0.37, 0.62), swing)
	_aim_segment("RightLeg", "RightFoot", Vector3(0.72, -0.18, -0.5), swing)
	var follow := smoothstep(0.15, 0.47, t) * (1.0 - smoothstep(0.69, 0.97, t))
	_aim_segment("LeftUpLeg", "LeftLeg", Vector3(0.65, 0.35, 0.83), follow)
	_aim_segment("LeftLeg", "LeftFoot", Vector3(0.90, -0.25, -0.55), follow)


func _aim_segment(parent: String, child: String, direction: Vector3, weight: float) -> void:
	var skeleton := get_skeleton()
	var index: int = bones[parent]
	var pose := skeleton.get_bone_global_pose(index)
	var end := skeleton.get_bone_global_pose(bones[child]).origin
	var rotation := Quaternion((end - pose.origin).normalized(), direction.normalized())
	pose.basis = Basis(Quaternion.IDENTITY.slerp(rotation, weight)) * pose.basis
	skeleton.set_bone_global_pose(index, pose)
