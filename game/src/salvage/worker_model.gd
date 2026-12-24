extends Node3D
## 회수반의 표시 전용 모델. worker.gd가 정한 속도와 할 일을 자세로 옮긴다.
## 걷기와 손 뻗기는 공용 동작(motion.gd)을 쓰고, 고개 돌리기와 상자를 받쳐 든 팔, 총성에 웅크린 몸만 덧씌운다.

const Motion := preload("res://assets/character/salvage_light/motion.gd")
const Worker := preload("res://src/salvage/worker.gd")

## 원본 키 약 1.68m를 민간인(1.75m)에 맞춘다
const SCALE := 1.05
## 상자를 들고 있을 때 팔을 뻗은 정도 (0~1)
const HOLD := 0.62
## 손바닥에서 상자 한가운데까지 (원본 크기 기준, m)
const LOAD_OFFSET := Vector3(0, 0.05, 0.1)
## 완전히 웅크렸을 때 뼈마다 앞으로 숙이는 각도 (rad). 다리의 합이 0이라 발바닥은 바닥과 나란하다
const CROUCH_BODY := {"Spine": 0.3, "Spine2": 0.2, "Head": -0.2}
const CROUCH_LEG := {"UpLeg": -1.2, "Leg": 2.0, "Foot": -0.8}

var rig: Skeleton3D

var _motion: Motion
## 상자를 든 자세로 넘어간 정도 (0~1)
var _hold := 0.0
## 하던 일의 손동작을 거둔 정도 (0~1)와 그동안 지난 시간 (초)
var _pause := 0.0
var _pause_time := 0.0
## 웅크리느라 고친 뼈의 원래 회전과 뼈대의 원래 위치. 다음 동작을 계산하기 전에 되돌린다
var _bent: Dictionary[int, Quaternion] = {}
var _rig_position := Vector3.ZERO
## 다리를 굽힐 뼈가 모두 있는지
var _has_legs := true

@onready var _load: Node3D = $Load


func setup(outfit: PackedScene) -> void:
	# 원본은 +Z가 앞이다. motion.gd가 뼈대의 변환을 다시 쓰므로 방향과 크기는 이 노드에서 맞춘다
	rotation.y = PI
	scale = Vector3.ONE * SCALE
	rig = outfit.instantiate()
	add_child(rig)
	_motion = Motion.new(rig)
	for side: String in ["Left", "Right"]:
		for part: String in CROUCH_LEG:
			_has_legs = _has_legs and rig.find_bone(side + part) >= 0


func reset(offset: float) -> void:
	_straighten()
	_pause = 0.0
	_pause_time = 0.0
	_hold = 0.0
	_load.hide()
	_motion.reset(offset)


## paused면 하던 일의 손동작을 거두고, crouch(0~1)만큼 웅크린다. 상자는 계속 들고 있다
func animate(delta: float, speed: float, task: Worker.Task, elapsed: float, duration: float, carrying: bool,
		paused := false, crouch := 0.0) -> void:
	_straighten()
	_pause = move_toward(_pause, 1.0 if paused else 0.0, delta * 5.0)
	_pause_time = _pause_time + delta if paused else 0.0
	var effort := 0.0
	if task != Worker.Task.WALK:
		effort = smoothstep(0.0, 0.7, elapsed) * smoothstep(0.0, 0.7, duration - elapsed) * (1.0 - _pause)
	var reach := 0.0
	match task:
		Worker.Task.LOOK:
			reach = 0.22 * effort
		Worker.Task.WORK:
			reach = effort * (0.8 + 0.2 * sin(elapsed * 4.2))
		Worker.Task.LOAD, Worker.Task.UNLOAD:
			reach = effort
	_hold = move_toward(_hold, 1.0 if carrying else 0.0, delta * 2.5)
	_motion.animate(delta, speed / SCALE, maxf(reach, HOLD * _hold), 0.0)
	if task == Worker.Task.LOOK:
		_twist("Spine2", 0.22 * effort * sin(elapsed * 1.7))
		_twist("Head", 0.6 * effort * sin(elapsed * 1.7))
	if crouch > 0.0:
		_crouch_down(crouch)
	# 웅크리면 상자가 무릎에 파묻히지 않도록 팔을 몸 쪽으로 들어 올린다.
	_hold_arms(maxf(reach, HOLD) + 0.22 * crouch)
	_load.visible = carrying
	if carrying:
		_load.position = rig.transform * (_hand("Left") + _hand("Right")) * 0.5 + LOAD_OFFSET


## 몸을 숙이고 무릎을 굽힌 다음, 발이 들린 만큼 뼈대를 내린다. 숨어 있는 동안 고개를 조금씩 돌려 살핀다
func _crouch_down(amount: float) -> void:
	_rig_position = rig.position
	for bone: String in CROUCH_BODY:
		_pitch(bone, CROUCH_BODY[bone] * amount)
	if _has_legs:
		var floor_height := _lowest_foot()
		for side: String in ["Left", "Right"]:
			for part: String in CROUCH_LEG:
				_pitch(side + part, CROUCH_LEG[part] * amount)
		rig.position.y -= _lowest_foot() - floor_height
	_twist("Head", 0.3 * smoothstep(0.5, 1.0, amount) * sin(_pause_time * 1.3))


func _straighten() -> void:
	if _bent.is_empty():
		return
	for index in _bent:
		rig.set_bone_pose_rotation(index, _bent[index])
	_bent.clear()
	rig.position = _rig_position


## 뼈의 축이 어디를 향하든 모델의 좌우 축으로 돌린다. 양수면 위쪽이 앞으로 기운다
func _pitch(bone: String, angle: float) -> void:
	var index := rig.find_bone(bone)
	if index < 0:
		return
	var pose := rig.get_bone_pose_rotation(index)
	_bent[index] = pose
	var axis := rig.basis.inverse() * Vector3.RIGHT
	var parent := rig.get_bone_parent(index)
	if parent >= 0:
		axis = rig.get_bone_global_pose(parent).basis.orthonormalized().inverse() * axis
	rig.set_bone_pose_rotation(index, Quaternion(axis.normalized(), angle) * pose)


func _lowest_foot() -> float:
	var left := rig.transform * rig.get_bone_global_pose(rig.find_bone("LeftFoot")).origin
	var right := rig.transform * rig.get_bone_global_pose(rig.find_bone("RightFoot")).origin
	return minf(left.y, right.y)


func _twist(bone: String, yaw: float) -> void:
	var index := rig.find_bone(bone)
	rig.set_bone_pose_rotation(index, rig.get_bone_pose_rotation(index) * Quaternion(Vector3.UP, yaw))


## 걸음에 따라 흔들리던 팔을 양쪽이 같은 자세로 모은다. 각도는 motion.gd에서 멈춰 서서 손을 뻗을 때와 같다
func _hold_arms(reach: float) -> void:
	if _hold <= 0.0:
		return
	for side: String in ["Left", "Right"]:
		var outward := 1.0 if side == "Left" else -1.0
		var index := rig.find_bone(side + "Arm")
		var held := Quaternion.from_euler(Vector3(-1.32 * reach, -outward * 0.36 * reach, -outward * 0.21))
		rig.set_bone_pose_rotation(index, rig.get_bone_pose_rotation(index).slerp(held, _hold))


func _hand(side: String) -> Vector3:
	return rig.get_bone_global_pose(rig.find_bone(side + "HandMiddle1")).origin
