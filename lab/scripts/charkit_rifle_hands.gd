extends SkeletonModifier3D
## 소총을 총알이 나가는 자리로 옮기고, 두 손을 소총에 붙인다 (팔마다 어깨-팔꿈치-손목 두 마디 IK).
##
## 왜 필요한가: 모션은 X Bot의 팔 길이와 어깨 폭으로 만들어져 있다. 비율이 다른 캐릭터에 그대로 틀면
## 소총(오른손에 붙어 있다)이 총알이 나가는 자리(Weapon 노드)에서 벗어나고, 왼손은 소총에서 떨어진다.
## 그래서 애니메이션과 다른 모디파이어(반동, 조준 오프셋)가 끝난 뒤에
##   1. 소총을 shift만큼 옮기고  2. 오른손을 같은 만큼 따라 옮기고  3. 왼손을 소총의 left_grip에 댄다.
## 걸을 때의 흔들림과 사격 반동은 그대로 남는다 (옮기는 거리만 더하기 때문).
## 재장전·슬라이드·넘기와 전술 질주 중에는 손이 모션대로 움직여야 하므로 힘을 뺀다.
## scripts/charkit_character.gd가 뼈대 맨 뒤에 붙이고 값을 채운다.

const PREFIX := "mixamorig_"

var rifle: Node3D
## 소총을 옮길 거리 (캐릭터 기준: 오른쪽 +X, 위 +Y, 앞 -Z). 서 있을 때와 앉았을 때
var stand_shift := Vector3.ZERO
var crouch_shift := Vector3.ZERO
## 왼손(손목)이 올 자리 (소총 기준, 앞이 -Z)
var left_grip := Vector3.ZERO
## 0 = 모션 그대로, 1 = 완전히 적용
var weight := 1.0
## 힘이 들어오고 빠지는 빠르기
var sharpness := 10.0

var _character: Node3D
var _player: Node
var _amount := 0.0
var _written := Vector3.INF
var _arms := {}


func _ready() -> void:
	var skeleton := get_skeleton()
	for side in ["Left", "Right"]:
		_arms[side] = [skeleton.find_bone(PREFIX + side + "Arm"), skeleton.find_bone(PREFIX + side + "ForeArm"), skeleton.find_bone(PREFIX + side + "Hand")]
	_character = rifle.get_parent()
	_player = _character.get_parent()


func _process(delta: float) -> void:
	var wanted := weight * (1.0 - float(_player.get("sprint_blend")))
	for action in ["Reload", "Slide", "Vault"]:
		if _character.is_action_playing(action):
			wanted = 0.0
	_amount = lerpf(_amount, wanted, 1.0 - exp(-sharpness * delta))


func _process_modification() -> void:
	# character_anim.gd가 이번 프레임의 소총 위치를 새로 정했을 때만 옮긴다 (같은 값을 두 번 더하지 않게)
	if rifle == null or _amount < 0.001 or rifle.position.is_equal_approx(_written):
		return
	var skeleton := get_skeleton()
	var to_skeleton := skeleton.global_transform.affine_inverse() * _character.global_transform
	# 상체가 커서 쪽으로 비틀려 있으면 옮기는 방향도 같이 돈다
	var twist := Basis(Vector3.UP, rifle.rotation.y)
	var shift := twist * stand_shift.lerp(crouch_shift, float(_player.get("posture"))) * _amount
	rifle.position += shift
	_written = rifle.position

	var right_hand := skeleton.get_bone_global_pose(_arms["Right"][2]).origin
	_reach("Right", right_hand + to_skeleton.basis * shift)
	var left_hand := skeleton.get_bone_global_pose(_arms["Left"][2]).origin
	_reach("Left", left_hand.lerp(to_skeleton * (rifle.transform * left_grip), _amount))


## 손목이 target(뼈대 공간)에 오도록 팔을 다시 뻗는다. 손의 방향은 모션 그대로 둔다.
func _reach(side: String, target: Vector3) -> void:
	var skeleton := get_skeleton()
	var upper: int = _arms[side][0]
	var fore: int = _arms[side][1]
	var hand: int = _arms[side][2]
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var elbow := skeleton.get_bone_global_pose(fore).origin
	var hand_pose := skeleton.get_bone_global_pose(hand)
	var upper_length := shoulder.distance_to(elbow)
	var fore_length := elbow.distance_to(hand_pose.origin)
	var reach := target - shoulder
	# 팔이 닿는 범위 안으로 (완전히 펴지거나 접히면 팔꿈치 방향을 잃는다)
	var distance := clampf(reach.length(), absf(upper_length - fore_length) + 0.01, (upper_length + fore_length) * 0.995)
	var direction := reach.normalized()
	# 팔꿈치가 굽는 방향은 지금 모션의 방향을 그대로 쓴다
	var bend := (elbow - shoulder) - direction * (elbow - shoulder).dot(direction)
	if bend.length() < 0.001:
		bend = Vector3.DOWN - direction * Vector3.DOWN.dot(direction)
	bend = bend.normalized()
	var along := (upper_length * upper_length - fore_length * fore_length + distance * distance) / (2.0 * distance)
	var height := sqrt(maxf(upper_length * upper_length - along * along, 0.0))
	var new_elbow := shoulder + direction * along + bend * height
	var new_wrist := shoulder + direction * distance

	_turn(upper, elbow - shoulder, new_elbow - shoulder)
	var fore_origin := skeleton.get_bone_global_pose(fore).origin
	_turn(fore, skeleton.get_bone_global_pose(hand).origin - fore_origin, new_wrist - fore_origin)
	var result := skeleton.get_bone_global_pose(hand)
	result.basis = hand_pose.basis
	skeleton.set_bone_global_pose(hand, result)


## 뼈를 돌려 from 방향이 to 방향을 보게 한다.
func _turn(bone: int, from: Vector3, to: Vector3) -> void:
	var skeleton := get_skeleton()
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Quaternion(from.normalized(), to.normalized())) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
