extends Node3D
## 플레이어의 움직임을 AnimationTree 입력으로 바꿔 준다.
## 하체: 서기/앉기 블렌드 스페이스 두 개 (X = 몸이 향한 방향 기준 이동 방향(도), Y = 속도(m/s))를
##       Posture 값으로 섞는다.
## 상체: 필터가 걸린 별도 레이어(기본은 꺼짐) + 사격 반동 + 조준 오프셋(척추 비틀기)
## 동작: 재장전(상체만), 슬라이드와 넘기(전신)를 OneShot으로 한 번씩 재생

const PlayerScript := preload("res://scripts/player.gd")

## 행마다 Vector3(이동 속도, 모션의 원래 속도, 한 사이클 길이(초)). tools/build_character.gd가 채워 넣는다.
## 이동 속도 ÷ 모션의 원래 속도 = 발이 안 미끄러지는 재생 배율.
@export var standing_rows := PackedVector3Array()
@export var crouch_rows := PackedVector3Array()
## 동작 클립이 재생되는 길이(초): reload, slide, vault, throw. tools/build_character.gd가 채워 넣는다.
@export var action_lengths := {}
## 동작 클립에서 쓰기 시작하는 지점(초). 구간을 잘라 쓰는 동작만 들어 있다
@export var action_starts := {}
## 재생 배율 범위
@export var min_time_scale := 0.5
@export var max_time_scale := 2.5
## 클수록 방향 전환이 빨리 반영된다
@export var blend_sharpness := 12.0

## 상체를 따로 넣은 모션(Aim 입력)으로 덮어쓰는 정도. 0 = 하체 모션 그대로, 1 = 상체 전부 덮어씀.
## 기본값이 0인 이유: Mixamo 걷기 모션은 골반이 돌아가는 만큼 상체가 반대로 돌아 총구를 고정해 준다.
## 상체만 정지 자세로 덮으면 그 보정이 사라져 총구가 좌우로 20° 넘게 흔들린다 (걷기 모션 그대로면 2° 안팎).
## 재장전 같은 상체 전용 모션을 넣을 때 이 레이어를 쓴다.
@export_range(0.0, 1.0) var upper_body_blend := 0.0

## 조준 오프셋이 목표 각도를 따라가는 빠르기. 클수록 상체가 커서에 바로 붙는다
@export var aim_offset_sharpness := 30.0

@export_group("Rifle")
## 오른손 기준 소총 막대 중심의 위치 (오른쪽, 위, 앞쪽이 -Z)
@export var rifle_offset := Vector3(0.0, 0.03, -0.25)
## 반동 한 발 분량에 소총 막대가 뒤로 밀리는 거리 (m)
@export var rifle_kick_distance := 0.07
## 반동 한 발 분량에 총구가 위로 들리는 각도 (도)
@export var rifle_kick_pitch := 5.0

@export_group("Carry")
## 조준도 사격도 하지 않은 채 이 시간(초)이 지나면 총을 내린다
@export var lower_delay := 1.2
## 다 내렸을 때 총구가 아래로 숙는 각도와 왼쪽으로 도는 각도 (도)
@export var lower_pitch_deg := 38.0
@export var lower_yaw_deg := 16.0
## 총을 내리는 빠르기와 올리는 빠르기 (클수록 빠르다)
@export var lower_sharpness := 8.0
@export var raise_sharpness := 30.0
## 넘는 동안 소총을 가슴에 멜 때, 가슴 뼈 기준 소총 중심의 위치 (왼쪽, 위, 앞)
@export var slung_offset := Vector3(0.0, 0.0, 0.2)

## 던지는 동안 소총을 왼손으로 받칠 때, 왼손 기준 소총 중심의 위치 (오른쪽, 위, 앞쪽이 -Z)
@export var left_hand_offset := Vector3(0.0, -0.02, 0.03)

## 0 = 겨눈 자세, 1 = 총을 다 내린 자세
var lowered := 0.0
## 대기 모션에서 두꺼운 조끼와 손이 겹치지 않게 하는 표시용 여유 (모델 공간).
var idle_prop_clearance := Vector3.ZERO
## 0 = 오른손으로 든 상태, 1 = 왼손으로 받친 상태 (오른손으로 수류탄을 던지는 동안)
var left_held := 0.0
## 0 = 손에 든 상태, 1 = 가슴에 멘 상태 (두 손을 짚고 넘는 동안)
var slung := 0.0

## 디버그 표시용 현재 입력값
var blend_direction := 0.0
var blend_speed := 0.0
var time_scale := 1.0
## 초당 걸음 사이클 수 (한 사이클 = 왼발과 오른발 한 번씩)
var cadence := 0.0

var _local_velocity := Vector3.ZERO
var _thrower: Node

@onready var player: PlayerScript = get_parent()
@onready var tree: AnimationTree = $AnimationTree
@onready var model: Node3D = $Model
@onready var skeleton: Skeleton3D = $Model/Skeleton3D
@onready var rifle: Node3D = $Rifle
@onready var recoil: Node = $Model/Skeleton3D/RecoilModifier
@onready var aim_offset: Node = $Model/Skeleton3D/AimOffsetModifier
@onready var _right_hand := skeleton.find_bone("mixamorig_RightHand")
@onready var _chest := skeleton.find_bone("mixamorig_Spine2")
@onready var _left_hand := skeleton.find_bone("mixamorig_LeftHand")
@onready var _weapon: Node3D = player.get_node("Weapon")


func _ready() -> void:
	var weapon := player.get_node("Weapon")
	weapon.fired.connect(recoil.kick)
	# 쏘는 순간에는 기다리지 않고 바로 겨눈 자세로 돌아온다
	weapon.fired.connect(func() -> void: lowered = 0.0)
	# 모디파이어(반동, 조준 오프셋)가 적용된 포즈는 화면에 그린 뒤 되돌려진다.
	# 그래서 마지막 모디파이어가 끝난 순간에 손 위치를 읽어 소총 막대를 맞춘다.
	aim_offset.modification_processed.connect(_update_rifle)
	weapon.reload_started.connect(func(duration: float) -> void: _play_action("Reload", "reload", duration))
	player.slide_started.connect(func(duration: float) -> void: _play_action("Slide", "slide", duration))
	player.slide_ended.connect(func() -> void: _stop_action("Slide"))
	player.vault_started.connect(func(duration: float) -> void: _play_action("Vault", "vault", duration))
	_thrower = player.get_node_or_null("GrenadeThrower")
	if _thrower:
		_thrower.throw_started.connect(func(duration: float) -> void: _play_action("Reload", "throw", duration))


## OneShot 동작을 재생한다. 클립이 duration 초에 맞춰 끝나도록 재생 속도를 맞춘다.
func _play_action(node: String, clip: String, duration: float) -> void:
	# 재장전과 던지기는 같은 상체 OneShot을 번갈아 쓴다 (둘은 동시에 일어나지 않는다)
	if node == "Reload" and not _use_upper_clip(clip):
		return
	tree.set("parameters/%sSpeed/scale" % node, action_lengths[clip] / maxf(duration, 0.05))
	tree.set("parameters/%s/request" % node, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


## 상체 OneShot(Reload)이 재생할 클립을 바꾼다. 그 모션이 라이브러리에 없으면 false
func _use_upper_clip(clip: String) -> bool:
	var slot := (tree.tree_root as AnimationNodeBlendTree).get_node(&"ReloadClip") as AnimationNodeAnimation
	if slot == null or not tree.has_animation(clip) or not action_lengths.has(clip):
		return false
	slot.animation = clip
	slot.use_custom_timeline = action_starts.has(clip)
	slot.stretch_time_scale = false
	slot.start_offset = action_starts.get(clip, 0.0)
	slot.timeline_length = action_lengths[clip]
	return true


func _stop_action(node: String) -> void:
	tree.set("parameters/%s/request" % node, AnimationNodeOneShot.ONE_SHOT_REQUEST_FADE_OUT)


func is_action_playing(node: String) -> bool:
	return tree.get("parameters/%s/active" % node)


func _physics_process(delta: float) -> void:
	# 월드 속도를 몸 기준(오른쪽 +X, 앞 -Z)으로 바꾼다
	var target := player.global_basis.inverse() * Vector3(player.velocity.x, 0.0, player.velocity.z)
	_local_velocity = _local_velocity.lerp(target, 1.0 - exp(-blend_sharpness * delta))

	var speed := _local_velocity.length()
	# 거의 멈췄을 때는 방향이 의미가 없으므로 마지막 방향을 유지한다
	if speed > 0.05:
		blend_direction = rad_to_deg(atan2(_local_velocity.x, -_local_velocity.z))
	# 슬라이드 중에는 다리를 움직이지 않는다 (전용 모션이 들어오기 전까지 앉은 자세로 미끄러진다)
	blend_speed = 0.0 if player.is_sliding else speed

	var posture := player.posture
	tree.set("parameters/Standing/blend_position", Vector2(blend_direction, minf(blend_speed, standing_rows[-1].x)))
	tree.set("parameters/Crouch/blend_position", Vector2(blend_direction, minf(blend_speed, crouch_rows[-1].x)))
	tree.set("parameters/Posture/blend_amount", posture)

	time_scale = 1.0
	cadence = 0.0
	if blend_speed > 0.1:
		# 서기와 앉기 각각에서 지금 섞이는 모션의 (원래 속도, 사이클 길이)를 구해 자세 값으로 섞는다
		var motion := _motion_at(standing_rows, blend_speed).lerp(_motion_at(crouch_rows, blend_speed), posture)
		time_scale = clampf(blend_speed / motion.x, min_time_scale, max_time_scale)
		cadence = time_scale / motion.y
	tree.set("parameters/TimeScale/scale", time_scale)
	tree.set("parameters/UpperBody/blend_amount", upper_body_blend)

	# 질주 중에는 소총을 위로 들고 뛰므로 상체를 비틀지 않는다
	var twist_target := player.aim_twist * (1.0 - player.sprint_blend)
	aim_offset.angle = lerp_angle(aim_offset.angle, twist_target, 1.0 - exp(-aim_offset_sharpness * delta))

	# 조준도 사격도 하지 않으면 총을 내린다. 질주 모션은 총을 따로 들고 뛰므로 그만큼 뺀다
	var relaxed: bool = not player.is_aiming and not player.is_vaulting and not player.is_sliding \
			and not _weapon.is_reloading and _weapon.time_since_shot() > lower_delay \
			and not (_thrower and _thrower.is_throwing)
	var lower_target := (1.0 - player.sprint_blend) if relaxed else 0.0
	var sharpness := lower_sharpness if lower_target > lowered else raise_sharpness
	lowered = lerpf(lowered, lower_target, 1.0 - exp(-sharpness * delta))
	aim_offset.lower = lowered
	# 오른손으로 수류탄을 던지는 동안에는 소총이 왼손에 남는다 (던지는 모션이 있을 때만)
	var tossing: bool = _thrower != null and _thrower.is_throwing and is_action_playing("Reload")
	left_held = move_toward(left_held, 1.0 if tossing else 0.0, delta / 0.12)
	# 두 손을 짚고 넘는 동안에는 소총을 가슴에 멘다
	slung = move_toward(slung, 1.0 if player.is_vaulting else 0.0, delta / 0.12)


## 이 속도에서 섞이고 있는 모션의 Vector2(원래 속도, 사이클 길이). 행 사이에서는 선형 보간한다.
func _motion_at(rows: PackedVector3Array, speed: float) -> Vector2:
	var motion := Vector2(rows[0].y, rows[0].z)
	for i in range(1, rows.size()):
		if speed > rows[i - 1].x:
			var t := clampf((speed - rows[i - 1].x) / (rows[i].x - rows[i - 1].x), 0.0, 1.0)
			motion = Vector2(lerpf(rows[i - 1].y, rows[i].y, t), lerpf(rows[i - 1].z, rows[i].z, t))
	return motion


## 소총 막대를 오른손 위치에 두고, 방향은 상체가 향한 쪽(몸통 정면 + 조준 오프셋)으로 맞춘다.
## 반동이 있으면 뒤로 밀리고 총구가 들린다. 총을 내렸으면 총구가 아래 왼쪽으로 숙고,
## 넘는 동안에는 손이 아니라 가슴에 붙는다.
func _update_rifle() -> void:
	var to_character := model.transform * skeleton.transform
	var hand := to_character * skeleton.get_bone_global_pose(_right_hand).origin
	var direction: Vector3 = _weapon.shot_direction()
	var pitch := asin(clampf(direction.y, -1.0, 1.0)) * (1.0 - lowered) - deg_to_rad(lower_pitch_deg) * lowered
	var yaw: float = aim_offset.angle + deg_to_rad(lower_yaw_deg) * lowered
	var facing := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var center := hand + facing * (rifle_offset + Vector3(0.0, 0.0, rifle_kick_distance * recoil.amount))
	if lowered > 0.0 and not idle_prop_clearance.is_zero_approx():
		center += Basis(Vector3.UP, aim_offset.angle) * to_character.basis * idle_prop_clearance * lowered
	if left_held > 0.001:
		var other := to_character * skeleton.get_bone_global_pose(_left_hand).origin
		center = center.lerp(other + facing * left_hand_offset, left_held)
	var held := Transform3D(Basis.from_euler(Vector3(pitch + deg_to_rad(rifle_kick_pitch * recoil.amount), yaw, 0.0)), center)
	if slung > 0.001:
		var chest := to_character * skeleton.get_bone_global_pose(_chest)
		var carried := Transform3D(chest.basis.orthonormalized() * _slung_basis(), chest * slung_offset)
		held = held.interpolate_with(carried, slung)
	rifle.transform = held


## 가슴에 멨을 때의 소총 방향 (가슴 뼈 기준: +X 왼쪽, +Y 위, +Z 앞).
## 총구는 왼쪽 아래를 향하고, 소총 윗면은 몸 바깥쪽을 본다.
func _slung_basis() -> Basis:
	var back := -Vector3(0.9, -0.38, 0.1).normalized()
	var out := Vector3(0.0, 0.2, 1.0)
	var up := (out - back * out.dot(back)).normalized()
	return Basis(up.cross(back), up, back)


