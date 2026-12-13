extends SkeletonModifier3D
## 조준 오프셋. 몸통이 아직 커서 쪽으로 다 돌지 못했을 때, 그 차이만큼 척추를 비틀어
## 상체와 총이 먼저 커서를 향하게 한다. 각도는 척추 뼈 여러 개에 나눠서 준다.
## 총을 내릴 때(조준도 사격도 하지 않을 때)는 두 팔을 어깨에서 아래로 돌린다.

@export var bone_names: Array[String] = ["mixamorig_Spine", "mixamorig_Spine1", "mixamorig_Spine2"]

## 비틀 각도 (라디안, 위에서 봤을 때 반시계가 +). character_anim.gd가 매 프레임 넣는다
var angle := 0.0

## 총을 내린 정도 (0 = 겨눔, 1 = 다 내림). character_anim.gd가 매 프레임 넣는다
var lower := 0.0
## 다 내렸을 때 두 팔이 내려가는 각도 (도)
@export var lower_arm_deg := 30.0
@export var arm_names: Array[String] = ["mixamorig_LeftArm", "mixamorig_RightArm"]

var _bones: Array[int] = []
var _arms: Array[int] = []


func _ready() -> void:
	for bone_name in bone_names:
		var index := get_skeleton().find_bone(bone_name)
		if index >= 0:
			_bones.append(index)
	for arm_name in arm_names:
		var index := get_skeleton().find_bone(arm_name)
		if index >= 0:
			_arms.append(index)


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if not _bones.is_empty() and absf(angle) >= 0.0005:
		var step := Basis(Vector3.UP, angle / _bones.size())
		for bone in _bones:
			# 부모 뼈를 돌리면 자식도 따라 도므로, 뼈마다 같은 각도를 더하면 위로 갈수록 누적된다
			var pose := skeleton.get_bone_global_pose(bone)
			pose.basis = step * pose.basis
			skeleton.set_bone_global_pose(bone, pose)
	if lower > 0.001:
		# 뼈대는 +Z를 보고 서 있다. (비튼 뒤의) 가로축을 중심으로 돌리면 앞으로 뻗은 팔이 아래로 내려간다
		var turn := Basis(Vector3.RIGHT.rotated(Vector3.UP, angle), deg_to_rad(lower_arm_deg) * lower)
		for arm in _arms:
			var pose := skeleton.get_bone_global_pose(arm)
			pose.basis = turn * pose.basis
			skeleton.set_bone_global_pose(arm, pose)
