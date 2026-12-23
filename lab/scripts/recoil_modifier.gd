extends SkeletonModifier3D
## 사격 반동. 애니메이션 결과 위에 가슴 뼈(Spine2)를 뒤로 살짝 젖힌다.
## kick()을 부르면 반동이 더해지고, 시간이 지나면 저절로 돌아온다.

## 한 발에 젖혀지는 각도 (도)
@export var kick_degrees := 6.0
## 반동이 쌓일 수 있는 최대 각도 (도)
@export var max_degrees := 11.0
## 클수록 빨리 원래 자세로 돌아온다
@export var recover_sharpness := 14.0
@export var bone_name := "mixamorig_Spine2"

## 현재 반동 크기 (0 = 없음, 1 = 한 발 분량)
var amount := 0.0

var _bone := -1


func _ready() -> void:
	_bone = get_skeleton().find_bone(bone_name)


func kick() -> void:
	amount = minf(amount + 1.0, max_degrees / kick_degrees)


func _process(delta: float) -> void:
	amount = lerpf(amount, 0.0, 1.0 - exp(-recover_sharpness * delta))


func _process_modification() -> void:
	if _bone < 0 or amount < 0.001:
		return
	var skeleton := get_skeleton()
	var pose := skeleton.get_bone_global_pose(_bone)
	# Mixamo 캐릭터는 스켈레톤 공간에서 +Z를 보므로, X축 기준 음의 회전이 뒤로 젖히는 방향이다
	pose.basis = Basis(Vector3.RIGHT, -deg_to_rad(kick_degrees * amount)) * pose.basis
	skeleton.set_bone_global_pose(_bone, pose)
