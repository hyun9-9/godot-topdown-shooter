extends Node3D
## 인물이 손에 드는 장비. CivilianModel의 자식으로 붙이면 모델이 뼈를 움직인 다음에 팔을 덧잡는다.
## 장비는 늘 오른손 뼈에서 자리를 구한다. 총은 두 팔을 풀어 -Z를 겨누고, 둔기와 칼은 휘두르는 손을 따른다.
## 장비의 로컬 축: 원점은 손아귀 가운데, -Z는 손가락이 뻗는 쪽(총구), +Y는 엄지 쪽이다.
const IDS: Array[String] = ["fist", "pistol", "rifle", "pipe", "knife"]
const GUNS: Array[String] = ["pistol", "rifle"]
## 원본 뼈대(+Z 정면)와 게임(-Z 정면)을 잇는 회전. civilian_model.gd와 같다
const TURN := Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)
## 총을 들어 올리는 시간 (초), 반동이 돌아오는 빠르기 (1/s), 손바닥뼈에서 손아귀 가운데까지 (m)
const RAISE_TIME := 0.18
const KICK_RATE := 24.0
const PALM_DEPTH := 0.032
## 둔기와 칼을 곧게 세운 자세에서 손가락 쪽으로 눕히는 각도 (rad)와, 체형만큼 소총을 내미는 거리 (m)
const MELEE_TILT := 0.6
const BULK := {"slim": 0.0, "normal": 0.005, "muscular": 0.02, "chubby": 0.03, "heavy": 0.05}
## 색, 금속성, 거칠기
const PALETTE := {
	"steel": [Color(0.56, 0.57, 0.59), 0.9, 0.32], "gunmetal": [Color(0.13, 0.14, 0.16), 0.75, 0.38],
	"polymer": [Color(0.055, 0.058, 0.062), 0.0, 0.72], "olive": [Color(0.23, 0.25, 0.17), 0.0, 0.8],
	"rubber": [Color(0.03, 0.03, 0.032), 0.0, 0.95], "iron": [Color(0.33, 0.33, 0.32), 0.7, 0.55],
	"rust": [Color(0.34, 0.16, 0.08), 0.2, 0.93], "tape": [Color(0.42, 0.36, 0.25), 0.0, 0.9],
	"wood": [Color(0.27, 0.14, 0.07), 0.0, 0.62], "brass": [Color(0.72, 0.53, 0.22), 0.9, 0.35],
	"edge": [Color(0.86, 0.88, 0.9), 0.95, 0.14], "glass": [Color(0.35, 0.09, 0.07), 0.3, 0.08],
}
## 부품: [크기, 자리, 재질, X축 기울기, 개수, 간격]. 크기가 Vector3면 상자, Vector2(반지름, 길이)면 앞뒤로 누운 원기둥이다.
## _slide는 반동에 밀리는 부품이다. 둔기와 칼도 -Z로 뻗게 만들어 손에서 세운다. 칼날은 -Y 쪽이다
const PARTS := {
	"pistol": [[Vector3(0.026, 0.022, 0.15), Vector3(0, 0.05, -0.045), "polymer"], [Vector3(0.028, 0.1, 0.044), Vector3(0, 0, 0.005), "polymer", -0.22],
		[Vector3(0.032, 0.066, 0.032), Vector3(0, -0.002, 0.006), "rubber", -0.22], [Vector3(0.03, 0.01, 0.05), Vector3(0, -0.053, 0.017), "gunmetal", -0.22],
		[Vector3(0.01, 0.004, 0.052), Vector3(0, 0.012, -0.045), "gunmetal"], [Vector3(0.01, 0.03, 0.004), Vector3(0, 0.026, -0.07), "gunmetal"],
		[Vector3(0.007, 0.024, 0.006), Vector3(0, 0.028, -0.04), "steel", 0.25],
		[Vector2(0.0075, 0.04), Vector3(0, 0.076, -0.14), "steel"], [Vector2(0.005, 0.002), Vector3(0, 0.076, -0.1602), "rubber"]],
	"pistol_slide": [[Vector3(0.028, 0.03, 0.185), Vector3(0, 0.076, -0.052), "gunmetal"], [Vector3(0.0286, 0.014, 0.032), Vector3(0, 0.0845, -0.06), "steel"],
		[Vector3(0.0296, 0.022, 0.0025), Vector3(0, 0.076, 0.01), "polymer", 0.0, 5, Vector3(0, 0, 0.006)],
		[Vector3(0.006, 0.009, 0.008), Vector3(-0.008, 0.0955, 0.028), "polymer", 0.0, 2, Vector3(0.016, 0, 0)],
		[Vector3(0.004, 0.008, 0.008), Vector3(0, 0.095, -0.135), "brass"]],
	"rifle": [[Vector3(0.036, 0.045, 0.17), Vector3(0, 0.062, -0.045), "gunmetal"], [Vector3(0.034, 0.038, 0.2), Vector3(0, 0.102, -0.06), "gunmetal"],
		[Vector3(0.03, 0.1, 0.042), Vector3(0, 0, 0.008), "rubber", -0.3], [Vector3(0.024, 0.09, 0.055), Vector3(0, 0, -0.1), "polymer", 0.12],
		[Vector3(0.0236, 0.07, 0.054), Vector3(0, -0.07, -0.114), "polymer", 0.28], [Vector3(0.01, 0.004, 0.052), Vector3(0, 0.012, -0.045), "gunmetal"],
		[Vector3(0.007, 0.024, 0.006), Vector3(0, 0.028, -0.04), "steel", 0.25], [Vector3(0.042, 0.046, 0.2), Vector3(0, 0.098, -0.26), "olive"],
		[Vector3(0.0428, 0.01, 0.026), Vector3(0, 0.106, -0.326), "rubber", 0.0, 4, Vector3(0, 0, 0.044)],
		[Vector3(0.018, 0.008, 0.01), Vector3(0, 0.124, -0.142), "polymer", 0.0, 9, Vector3(0, 0, 0.021)],
		[Vector2(0.009, 0.14), Vector3(0, 0.1, -0.41), "steel"], [Vector2(0.014, 0.045), Vector3(0, 0.1, -0.475), "gunmetal"],
		[Vector2(0.007, 0.002), Vector3(0, 0.1, -0.4978), "rubber"], [Vector3(0.006, 0.036, 0.01), Vector3(0, 0.137, -0.345), "gunmetal"],
		[Vector3(0.014, 0.02, 0.03), Vector3(0, 0.135, -0.06), "gunmetal"], [Vector2(0.019, 0.07), Vector3(0, 0.158, -0.06), "polymer"],
		[Vector2(0.015, 0.072), Vector3(0, 0.158, -0.06), "glass"], [Vector2(0.013, 0.13), Vector3(0, 0.09, 0.1), "gunmetal"],
		[Vector3(0.032, 0.06, 0.1), Vector3(0, 0.075, 0.17), "olive"], [Vector3(0.034, 0.1, 0.016), Vector3(0, 0.066, 0.228), "rubber"]],
	"rifle_slide": [[Vector3(0.022, 0.01, 0.014), Vector3(0.024, 0.108, -0.05), "steel"]],
	"pipe": [[Vector2(0.014, 0.62), Vector3(0, 0, -0.2), "iron"], [Vector2(0.0162, 0.17), Vector3.ZERO, "tape"],
		[Vector2(0.0168, 0.004), Vector3(0, 0, -0.07), "rubber", PI * 0.5, 6, Vector3(0, 0, 0.028)],
		[Vector2(0.0143, 0.035), Vector3(0, 0, -0.17), "rust", PI * 0.5, 3, Vector3(0, 0, -0.105)], [Vector2(0.018, 0.016), Vector3(0, 0, 0.108), "iron"],
		[Vector2(0.021, 0.045), Vector3(0, 0, -0.488), "iron"], [Vector2(0.019, 0.075), Vector3(0, -0.026, -0.5), "iron", 0.0],
		[Vector2(0.022, 0.014), Vector3(0, -0.06, -0.5), "rust", 0.0]],
	"knife": [[Vector3(0.018, 0.028, 0.115), Vector3.ZERO, "wood"], [Vector3(0.0195, 0.007, 0.007), Vector3(0, 0, -0.036), "brass", 0.0, 3, Vector3(0, 0, 0.036)],
		[Vector3(0.021, 0.032, 0.012), Vector3(0, 0, 0.062), "steel"], [Vector3(0.024, 0.046, 0.009), Vector3(0, 0, -0.061), "steel"],
		[Vector3(0.004, 0.026, 0.15), Vector3(0, 0, -0.14), "steel"], [Vector3(0.0046, 0.004, 0.11), Vector3(0, 0.005, -0.13), "gunmetal"],
		[Vector3(0.002, 0.006, 0.15), Vector3(0, -0.015, -0.14), "edge"], [Vector3(0.0036, 0.0184, 0.0184), Vector3(0, 0, -0.215), "edge", PI * 0.25]],
}
const TIPS := {"pistol": Vector3(0, 0.076, -0.165), "rifle": Vector3(0, 0.1, -0.505), "pipe": Vector3(0, 0, -0.515), "knife": Vector3(0, 0, -0.228)}

var equipped: String = "fist"
var model: Node3D
var skeleton: Skeleton3D
var _mount: Node3D = Node3D.new()
var _weapons: Dictionary[String, Node3D] = {}
var _materials: Dictionary[String, StandardMaterial3D] = {}
var _block: BoxMesh = BoxMesh.new()
var _rod: CylinderMesh = CylinderMesh.new()
var _bones: Dictionary = {}
var _fingers: Dictionary = {}
## 기본 자세에서 각 팔뼈가 뻗은 방향 (게임 기준)과 손목의 원래 회전, 손목에서 손아귀까지의 거리 (m)
var _along: Dictionary[int, Vector3] = {}
var _wrists: Dictionary[int, Quaternion] = {}
var _palm: float = 0.08
## 총을 든 정도, 권총(0)에서 소총(1) 자세로 넘어간 정도, 반동의 크기와 빠르기
var _raise: float = 0.0
var _long: float = 0.0
var _kick: float = 0.0
var _kick_speed: float = 0.0
var loading := false
var _load_blend := 0.0


func _init() -> void:
	# 모델의 _process가 뼈를 놓은 다음에 돈다. 매 프레임 직접 놓으므로 물리 보간은 끈다
	process_priority = 1
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_mount)

## 장비를 바꿔 든다. fist는 맨손이다
func equip(id: String) -> void:
	if id not in IDS:
		push_error("Unknown held item: %s" % id)
		return
	if id != "fist" and not _weapons.has(id):
		_build(id)
	if id in GUNS and _raise <= 0.0:
		_long = 1.0 if id == "rifle" else 0.0
	if equipped != id:
		loading = false
		_kick = 0.0
		_kick_speed = 0.0
	equipped = id
	for key: String in _weapons:
		_weapons[key].visible = key == id

## 한 발의 반동. 총이 뒤로 밀리고 총구가 들렸다가 돌아온다
func kick() -> void:
	if equipped in GUNS:
		_kick_speed = minf(_kick_speed + KICK_RATE * exp(1.0), KICK_RATE * exp(1.0) * 1.5)

## 총구의 월드 좌표. 둔기와 칼은 끝, 맨손은 오른손이다
func muzzle() -> Vector3:
	if equipped != "fist":
		return _weapons[equipped].to_global(TIPS[equipped])
	return model.to_global(_spot(_bones["RightHand"])) if _bind() else global_position

func _process(delta: float) -> void:
	if equipped == "fist" and _raise <= 0.0:
		return
	if not _bind():
		return
	# 임계 감쇠의 정확한 해라서 프레임이 끊겨도 튀지 않는다
	var pull: float = (_kick_speed + KICK_RATE * _kick) * delta
	_kick = (_kick + pull) * exp(-KICK_RATE * delta)
	_kick_speed = (_kick_speed - pull * KICK_RATE) * exp(-KICK_RATE * delta)
	var armed: bool = equipped in GUNS
	_load_blend = move_toward(_load_blend,1. if loading and armed else 0.,delta/.19)
	_raise = move_toward(_raise, 1.0 if armed and not _is_busy() else 0.0, delta / RAISE_TIME)
	if armed:
		_long = move_toward(_long, 1.0 if equipped == "rifle" else 0.0, delta / RAISE_TIME)
		(_weapons[equipped].get_node("Slide") as Node3D).position.z = 0.03 * clampf(_kick, 0.0, 1.0)
	# 손목은 모델이 건드리지 않아 여기서 되돌린다. 맨손이면 원래 동작 그대로다
	for wrist: int in _wrists:
		skeleton.set_bone_pose_rotation(wrist, _wrists[wrist])
	var weight: float = smoothstep(0.0, 1.0, _raise)
	if weight > 0.0:
		_aim(weight)
	# 오른손 뼈의 지금 자리에서 장비의 자리를 구한다
	var hand: int = _bones["RightHand"]
	var turn: Basis = TURN * _pose(hand) * skeleton.get_bone_global_rest(hand).basis.orthonormalized().inverse() * TURN
	var frame: Basis = turn * _frame(_along[hand], Vector3.DOWN)
	_mount.transform = transform.affine_inverse() * Transform3D(frame, _spot(hand) - frame.z * _palm - frame.x * PALM_DEPTH)
	if weight > 0.0:
		_support(weight)
	if equipped != "fist":
		_curl("Right", 1.0, 1.0, armed)

## 모델이 준비된 뒤 한 번만 뼈를 찾는다
func _bind() -> bool:
	if not _bones.is_empty():
		return true
	model = get_parent() as Node3D
	if model == null or model.get("skeleton") == null or (model.get("_ids") as Dictionary).is_empty():
		return false
	skeleton = model.get("skeleton")
	_bones = model.get("_ids")
	_fingers = model.get("_fingers")
	for side: String in ["Left", "Right"]:
		var chain: Array[int] = [_bones[side + "Arm"], _bones[side + "ForeArm"], _bones[side + "Hand"], _bones.get(side + "HandMiddle1", -1)]
		for i: int in 3:
			# 가운뎃손가락 뼈가 없으면 손은 아래팔과 나란하다고 본다
			var from: int = i if chain[i + 1] >= 0 else i - 1
			var line: Vector3 = skeleton.get_bone_global_rest(chain[from + 1]).origin - skeleton.get_bone_global_rest(chain[from]).origin
			_along[chain[i]] = (TURN * line).normalized()
		_wrists[chain[2]] = skeleton.get_bone_pose_rotation(chain[2])
		if chain[3] >= 0:
			_palm = 0.95 * _spot(chain[2]).distance_to(_spot(chain[3]))
	return true

## 쓰러지거나 손을 들거나 팔을 쓰는 동작에는 겨누는 자세를 내준다
func _is_busy() -> bool:
	var acting: float = maxf(maxf(model.get("_punch_left"), model.get("_stomp_left")), model.get("_push_left"))
	return model.get("hands_up") or model.get("_falling") or acting > 0.0 or float(model.get("rummage")) >= 0.0

## 몸통을 틀어 왼어깨를 앞세우고 오른손을 겨눌 자리로 옮긴다. 고개는 정면에 둔다
func _aim(weight: float) -> void:
	var neck: Basis = _pose(_bones["Neck"])
	# 개머리판을 어깨로 받고 목은 조준 방향을 유지한다.
	var brace := Basis(Vector3.RIGHT, _kick * lerpf(.014,.048,_long)*weight)
	_set_pose(_bones["Spine1"], brace * Basis(Vector3.UP, lerpf(-0.1, -0.48, _long) * weight) * _pose(_bones["Spine1"]), 1.0)
	_set_pose(_bones["Neck"], neck, 1.0)
	var shoulder: Vector3 = _spot(_bones["RightArm"])
	var elbow: Vector3 = _spot(_bones["RightForeArm"])
	var reach: float = shoulder.distance_to(elbow) + elbow.distance_to(_spot(_bones["RightHand"]))
	# 권총은 두 팔을 뻗어 가운데에, 소총은 개머리판이 오른어깨 앞에 닿게 든다
	var pistol: Vector3 = shoulder.lerp(_spot(_bones["LeftArm"]), 0.5) + Vector3(0.05, 0.04, -0.8 * reach - _palm)
	var grip: Vector3 = pistol.lerp(shoulder + Vector3(-0.045, -0.06, -0.3 - float(BULK[model.get("current_build")])), _long)
	grip += Vector3(0.0, 0.012, lerpf(0.05, 0.035, _long)) * _kick
	var mag := smoothstep(0.,1.,_load_blend)
	grip += Vector3(-.042,-.123,.118)*mag
	var way: Vector3 = Basis(Vector3.RIGHT, lerpf(0.2, 0.055, _long) * _kick + .34*mag) * Vector3.FORWARD
	_limb("Right", grip - way * _palm - Vector3.LEFT * PALM_DEPTH, way, Vector3.LEFT, Vector3(0.6, -1.0, 0.1), weight)

## 왼손은 권총을 쥔 오른손을 감싸거나 소총의 총열 덮개를 아래에서 받친다
func _support(weight: float) -> void:
	var gun: Transform3D = transform * _mount.transform
	var hold: Vector3 = gun * Vector3(-0.02, -0.012, -0.012).lerp(Vector3(0.0, 0.088, -0.25), _long)
	# 탄창을 꺼내는 동안 왼손이 총열에서 허리로 내려갔다가 다시 손잡이를 받친다.
	var belt := _spot(_bones["Hips"])+Vector3(-.165,.045,-.18)
	hold = hold.lerp(belt,smoothstep(.0,1.,_load_blend))
	var way: Vector3 = (gun.basis * Vector3(0.33, -0.12, -0.94).lerp(Vector3(0.67, 0.12, -0.73), _long)).normalized()
	var palm: Vector3 = -_frame(way, gun.basis * Vector3.RIGHT.lerp(Vector3(0.25, 0.97, 0.0), _long)).x
	_limb("Left", hold - way * _palm - palm * PALM_DEPTH, way, palm, Vector3(-0.45, -1.0, 0.1), weight)
	_curl("Left", lerpf(0.95, 0.7, _long), weight, false)

## 두 마디 팔을 풀어 손목을 wrist에 둔다. 팔꿈치는 pole 쪽으로 굽는다
func _limb(side: String, wrist: Vector3, along: Vector3, palm: Vector3, pole: Vector3, weight: float) -> void:
	var shoulder: Vector3 = _spot(_bones[side + "Arm"])
	var elbow: Vector3 = _spot(_bones[side + "ForeArm"])
	var upper: float = shoulder.distance_to(elbow)
	var fore: float = elbow.distance_to(_spot(_bones[side + "Hand"]))
	var way: Vector3 = shoulder.direction_to(wrist)
	var length: float = clampf(shoulder.distance_to(wrist), absf(upper - fore) + 0.02, (upper + fore) * 0.985)
	var angle: float = acos(clampf((upper * upper + length * length - fore * fore) / (2.0 * upper * length), -1.0, 1.0))
	var upper_way: Vector3 = way * cos(angle) + (pole - way * pole.dot(way)).normalized() * sin(angle)
	var fore_way: Vector3 = (way * length - upper_way * upper).normalized()
	# 팔꿈치 축에서 힘을 뺀 손바닥의 방향이 나온다. 아래팔은 손목이 도는 만큼의 절반을 나눠 돈다
	var loose: Vector3 = upper_way.cross(fore_way).normalized() * (-1.0 if side == "Right" else 1.0)
	_orient(_bones[side + "Arm"], upper_way, loose, weight)
	_orient(_bones[side + "ForeArm"], fore_way, loose.lerp(palm, 0.5), weight)
	_orient(_bones[side + "Hand"], along, palm, weight)

## 뼈가 along으로 뻗고 손바닥 쪽이 palm을 보게 한다. 기본 자세(T)의 손바닥은 아래를 본다
func _orient(bone: int, along: Vector3, palm: Vector3, weight: float) -> void:
	var turn: Basis = TURN * _frame(along, palm) * _frame(_along[bone], Vector3.DOWN).inverse() * TURN
	_set_pose(bone, turn * skeleton.get_bone_global_rest(bone).basis.orthonormalized(), weight)

func _set_pose(bone: int, goal: Basis, weight: float) -> void:
	var turned: Quaternion = (_pose(skeleton.get_bone_parent(bone)).inverse() * goal).orthonormalized().get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(turned, weight))

## 손가락을 손잡이에 감는다. 총을 쥔 검지는 덜 굽혀 방아쇠에 건다
func _curl(side: String, amount: float, weight: float, trigger: bool) -> void:
	for i: int in _fingers:
		var bone_name: String = skeleton.get_bone_name(i)
		if side in bone_name:
			var bent: Quaternion = _fingers[i] * Quaternion(Vector3.RIGHT, amount * (0.5 if trigger and "Index" in bone_name else 1.0))
			skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i).slerp(bent, weight))

func _frame(along: Vector3, palm: Vector3) -> Basis:
	var flat: Vector3 = (palm - along * palm.dot(along)).normalized()
	return Basis(-flat, along.cross(flat), -along)
func _pose(bone: int) -> Basis:
	return skeleton.get_bone_global_pose(bone).basis.orthonormalized()
func _spot(bone: int) -> Vector3:
	return skeleton.transform * skeleton.get_bone_global_pose(bone).origin

func _build(id: String) -> void:
	var root: Node3D = Node3D.new()
	var slide: Node3D = Node3D.new()
	slide.name = "Slide" # 반동에 밀리는 부품을 담는다
	root.add_child(slide)
	root.rotation.x = 0.0 if id in GUNS else PI * 0.5 - MELEE_TILT
	_mount.add_child(root)
	_weapons[id] = root
	for part: Array in PARTS[id]:
		_add(root, part)
	for part: Array in PARTS.get(id + "_slide", []):
		_add(slide, part)

func _add(parent: Node3D, part: Array) -> void:
	if not _materials.has(part[2]):
		var paint: StandardMaterial3D = StandardMaterial3D.new()
		paint.albedo_color = PALETTE[part[2]][0]
		paint.metallic = PALETTE[part[2]][1]
		paint.roughness = PALETTE[part[2]][2]
		_materials[part[2]] = paint
	var tube: bool = part[0] is Vector2
	for i: int in (part[4] if part.size() > 4 else 1):
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.mesh = _rod if tube else _block
		piece.material_override = _materials[part[2]]
		piece.position = part[1] + (part[5] * i if part.size() > 4 else Vector3.ZERO)
		piece.rotation.x = part[3] if part.size() > 3 else (PI * 0.5 if tube else 0.0)
		piece.scale = Vector3(part[0].x * 2.0, part[0].y * 0.5, part[0].x * 2.0) if tube else part[0]
		parent.add_child(piece)
