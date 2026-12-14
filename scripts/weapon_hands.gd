extends SkeletonModifier3D
## 두 손을 총의 "잡는 자리"에 붙인다. 총이 조준을 따라 돌거나 숙어도 손이 총에서 떨어지지 않는다.
##
## 총마다 잡는 자리를 정의 파일(assets/weapons/<이름>.json)에 적는다. 손마다 세 가지:
##   palm    손바닥 한가운데가 닿는 점        (총 기준 좌표: +X 오른쪽, +Y 위, 총구가 -Z)
##   fingers 손가락이 뻗는 방향
##   facing  손바닥이 보는 방향 (총 쪽)
## 총을 바꾸면 set_weapon()에 새 정의를 넘긴다. 손뼈의 축은 뼈대의 기본 자세에서 읽으므로 뼈대가 달라도 정의는 그대로 쓴다.
##
## 동작
##   오른손은 손목 위치를 유지하며 방향을 맞춘다. 조립식 캐릭터의 대기 자세에서는 조끼를 피하도록 팔도 움직인다.
##           손목에서 총 중심까지의 거리(rifle_offset)는 정의에서 계산해 캐릭터에 넣는다.
##   왼손:   손목을 잡는 자리로 옮기고(어깨-팔꿈치-손목 두 마디 IK) 손의 방향을 총에 맞춘다.
## 재장전, 슬라이드, 넘기, 던지기, 전술 질주, 총을 멘 동안에는 손이 모션대로 움직여야 하므로 힘을 뺀다.
## 뼈대의 맨 뒤(조준 오프셋 뒤)에 붙인다. scripts/character_assembly.gd가 붙인다.

const PREFIX := "mixamorig_"
const WEAPON_DIR := "res://assets/weapons/"

var rifle: Node3D
## 0 = 모션 그대로, 1 = 완전히 적용
var weight := 1.0
## 힘이 들어오고 빠지는 빠르기
var sharpness := 12.0
## 손목에서 손바닥 한가운데까지: 손목~가운뎃손가락 첫 마디 거리의 이 비율만큼 손가락 쪽으로
var palm_along := 0.75
## 뼈에서 손바닥 겉면까지의 두께 (m)
var palm_depth := 0.016

var _character: Node3D
var _player: Node
var _amount := 0.0
var _hands := {}      # side -> {arm, fore, hand, axes(Basis: 손뼈 기준 손가락·손바닥·옆 방향), length}
var _grips := {}      # side -> Transform3D (총 기준 손목의 자리와 방향)


## 정의 파일을 읽는다. 없거나 잘못됐으면 빈 Dictionary.
static func read_weapon(weapon_name: String) -> Dictionary:
	var path := WEAPON_DIR + weapon_name + ".json"
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _ready() -> void:
	_character = rifle.get_parent()
	_player = _character.get_parent()
	var skeleton := get_skeleton()
	for side in ["Left", "Right"]:
		var hand := skeleton.find_bone(PREFIX + side + "Hand")
		var to_hand := skeleton.get_bone_global_rest(hand).affine_inverse()
		var middle: Vector3 = to_hand * skeleton.get_bone_global_rest(skeleton.find_bone(PREFIX + side + "HandMiddle1")).origin
		var index: Vector3 = to_hand * skeleton.get_bone_global_rest(skeleton.find_bone(PREFIX + side + "HandIndex1")).origin
		var pinky: Vector3 = to_hand * skeleton.get_bone_global_rest(skeleton.find_bone(PREFIX + side + "HandPinky1")).origin
		var fingers := middle.normalized()
		var across := index - pinky
		# 손바닥이 보는 쪽: 왼손은 손가락 x 가로, 오른손은 가로 x 손가락 (기본 자세에서 둘 다 아래를 본다)
		var facing := (fingers.cross(across) if side == "Left" else across.cross(fingers)).normalized()
		_hands[side] = {
			"arm": skeleton.find_bone(PREFIX + side + "Arm"), "fore": skeleton.find_bone(PREFIX + side + "ForeArm"), "hand": hand,
			"axes": _frame(fingers, facing), "length": middle.length(),
		}


## 손가락 방향과 손바닥 방향으로 직교 좌표계를 만든다 (열: 손가락, 손바닥, 옆).
static func _frame(fingers: Vector3, facing: Vector3) -> Basis:
	var x := fingers.normalized()
	var y := (facing - x * facing.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


## 총의 정의를 넣는다. 캐릭터의 rifle_offset(오른손 손목 기준 총 중심)도 여기서 맞춘다.
func set_weapon(definition: Dictionary) -> bool:
	if _hands.is_empty():
		_ready()
	_grips.clear()
	for side in ["Left", "Right"]:
		var entry = definition.get(side.to_lower() + "_hand")
		if not (entry is Dictionary and entry.get("palm") is Array and entry.get("fingers") is Array and entry.get("facing") is Array):
			return false
		var want := _frame(_vector(entry["fingers"]), _vector(entry["facing"]))
		var axes: Basis = _hands[side]["axes"]
		var basis := want * axes.transposed()                       # 손뼈의 손가락·손바닥 방향이 정의의 방향을 보게 하는 회전
		var palm_local: Vector3 = axes.x * float(_hands[side]["length"]) * palm_along + axes.y * palm_depth
		_grips[side] = Transform3D(basis, _vector(entry["palm"]) - basis * palm_local)
	if "rifle_offset" in _character:
		_character.rifle_offset = -(_grips["Right"] as Transform3D).origin
	return true


static func _vector(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


## 총 기준 손목의 자리 (테스트와 확인용)
func grip(side: String) -> Transform3D:
	return _grips.get(side, Transform3D.IDENTITY)


func amount() -> float:
	return _amount


func _process(delta: float) -> void:
	var wanted := weight * (1.0 - float(_player.get("sprint_blend")))
	for action in ["Reload", "Slide", "Vault"]:
		if _character.is_action_playing(action):
			wanted = 0.0
	wanted *= (1.0 - float(_character.get("left_held"))) * (1.0 - float(_character.get("slung")))
	_amount = lerpf(_amount, wanted, 1.0 - exp(-sharpness * delta))


func _process_modification() -> void:
	if rifle == null or _grips.is_empty() or _amount < 0.001:
		return
	var skeleton := get_skeleton()
	var to_skeleton := skeleton.global_transform.affine_inverse() * _character.global_transform * rifle.transform
	# 왼손: 잡는 자리로
	var left: Transform3D = to_skeleton * _grips["Left"]
	var now := skeleton.get_bone_global_pose(_hands["Left"]["hand"])
	var rotation := now.basis.orthonormalized().slerp(left.basis.orthonormalized(), _amount)
	_reach("Left", now.origin.lerp(left.origin, _amount), rotation)
	# 대기 시 옷과 겹치지 않게 이동한 소품에는 오른쪽 소매도 함께 따라간다.
	var right: Transform3D = to_skeleton * _grips["Right"]
	var hand: int = _hands["Right"]["hand"]
	var pose := skeleton.get_bone_global_pose(hand)
	if _character.lowered > 0.001 and not _character.idle_prop_clearance.is_zero_approx():
		var turn := pose.basis.orthonormalized().slerp(right.basis.orthonormalized(), _amount)
		_reach("Right", pose.origin.lerp(right.origin, _amount), turn)
		return
	pose.basis = pose.basis.orthonormalized().slerp(right.basis.orthonormalized(), _amount)
	skeleton.set_bone_global_pose(hand, pose)


## 손목이 target(뼈대 공간)에 오도록 팔을 다시 뻗고, 손의 방향을 basis로 둔다.
func _reach(side: String, target: Vector3, basis: Basis) -> void:
	var skeleton := get_skeleton()
	var upper: int = _hands[side]["arm"]
	var fore: int = _hands[side]["fore"]
	var hand: int = _hands[side]["hand"]
	var shoulder := skeleton.get_bone_global_pose(upper).origin
	var elbow := skeleton.get_bone_global_pose(fore).origin
	var wrist := skeleton.get_bone_global_pose(hand).origin
	var upper_length := shoulder.distance_to(elbow)
	var fore_length := elbow.distance_to(wrist)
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
	result.basis = basis
	skeleton.set_bone_global_pose(hand, result)


## 뼈를 돌려 from 방향이 to 방향을 보게 한다.
func _turn(bone: int, from: Vector3, to: Vector3) -> void:
	var skeleton := get_skeleton()
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Quaternion(from.normalized(), to.normalized())) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
