extends RefCounted
## 군인 메시를 빚을 때의 기준 자세("설계 자세").
## T-포즈에서 (1) 팔다리를 BONE_SCALE만큼 줄이고 (2) 발이 땅에 닿게 골반을 내리고
## (3) 두 다리가 서로 붙어 버리지 않게 바깥으로 벌린 자세다.
## tools/dump_skeleton.gd(메시 생성용 관절 위치)와 tools/build_character.gd(스킨 바인드)가 같이 쓴다.

## 뼈대 비율. 이 뼈와 그 아래 뼈 전체의 길이를 줄인다 (1.0 = 원래 길이).
const BONE_SCALE := {
	"LeftUpLeg": 0.70, "RightUpLeg": 0.70,
	"LeftArm": 0.80, "RightArm": 0.80,
}
## 설계 자세에서 다리를 바깥으로 벌리는 각도. 메시를 빚을 때만 쓰고, 게임 안 자세와는 무관하다
const LEG_SPREAD_DEG := 20.0
const PREFIX := "mixamorig_"


## 설계 자세에서 골반이 내려가는 거리 (다리가 줄어든 만큼)
static func hip_drop(skeleton: Skeleton3D) -> float:
	var leg_y := skeleton.get_bone_global_rest(skeleton.find_bone(PREFIX + "LeftUpLeg")).origin.y
	return leg_y * (1.0 - BONE_SCALE["LeftUpLeg"])


## 뼈대를 설계 자세로 만든다. 끝나면 reset_bone_poses()로 되돌릴 것.
static func apply(skeleton: Skeleton3D) -> void:
	skeleton.reset_bone_poses()
	var hips := skeleton.find_bone(PREFIX + "Hips")
	skeleton.set_bone_pose_position(hips, skeleton.get_bone_rest(hips).origin - Vector3(0, hip_drop(skeleton), 0))
	for bone in BONE_SCALE:
		var index := skeleton.find_bone(PREFIX + bone)
		skeleton.set_bone_pose_scale(index, Vector3.ONE * BONE_SCALE[bone])
		if bone.ends_with("UpLeg"):
			# 모델 공간의 앞뒤 축(Z)으로 돌려 발이 바깥으로 가게 한다. 왼쪽이 +X
			var angle := deg_to_rad(LEG_SPREAD_DEG) * (1.0 if bone.begins_with("Left") else -1.0)
			var parent_basis := skeleton.get_bone_global_rest(skeleton.get_bone_parent(index)).basis.orthonormalized()
			var rest_basis := skeleton.get_bone_global_rest(index).basis.orthonormalized()
			var local := parent_basis.inverse() * Basis(Vector3(0, 0, 1), angle) * rest_basis
			skeleton.set_bone_pose_rotation(index, local.get_rotation_quaternion())


## 설계 자세에서 각 뼈의 모델 공간 변환. 뼈대가 씬 트리 밖에 있어도 되도록 직접 계산한다.
static func global_transforms(skeleton: Skeleton3D) -> Array[Transform3D]:
	apply(skeleton)
	var result: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		var parent := skeleton.get_bone_parent(i)  # 부모가 항상 앞 번호다
		var local := skeleton.get_bone_pose(i)
		result.append(local if parent < 0 else result[parent] * local)
	skeleton.reset_bone_poses()
	return result
