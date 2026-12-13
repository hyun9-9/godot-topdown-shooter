extends Node3D
## 탑다운 추적 카메라. 리그가 대상을 부드럽게 따라가고,
## 자식 Camera3D는 pitch 각도와 거리만큼 뒤·위에 놓인다. Tab으로 시점을 바꾸고, 마우스 휠로 당기거나 민다.

const Sfx := preload("res://scripts/sfx.gd")

## 시점 프리셋: [이름, 기울기(도), 거리(m)]
const PRESETS := [
	["TACTICAL", 65.0, 16.0],
	["TOP", 88.0, 20.0],
	["CLOSE", 45.0, 8.0],
]

@export var target_path: NodePath
@export_range(30.0, 89.0) var pitch_deg := 65.0
@export var distance := 16.0
## 클수록 빨리 따라붙는다
@export var follow_sharpness := 8.0
## 시점을 바꿀 때 각도와 거리가 따라가는 빠르기
@export var view_sharpness := 6.0
## 우클릭 조준 중의 카메라 거리 배율. 1.0 = 확대 없음, 0.5 = 절반 거리(두 배 확대)
@export_range(0.2, 1.0) var aim_zoom := 0.85
## 조준 중에 카메라가 조준 방향 앞쪽으로 나가는 정도. 캐릭터 → 조준점 거리에 곱한다
@export_range(0.0, 0.9) var aim_lookahead := 0.45
## 카메라가 앞으로 나가는 최대 거리 (m)
@export var aim_lookahead_max := 5.0
## 조준 확대가 들어가고 빠지는 빠르기
@export var aim_zoom_sharpness := 9.0
## 마우스 휠 한 칸에 곱해지는 거리 배율. 작을수록 한 칸에 많이 움직인다
@export_range(0.5, 0.98) var wheel_zoom_step := 0.9
## 휠로 당기고 밀 수 있는 범위 (시점 프리셋의 거리에 곱하는 배율)
@export var wheel_zoom_min := 0.45
@export var wheel_zoom_max := 1.4
## 폭발로 가장 세게 흔들릴 때 카메라가 움직이는 거리 (m). 0이면 흔들지 않는다
@export var shake_distance := 0.22

var preset_index := 0
## 휠로 정한 거리 배율. 1.0 = 프리셋 거리 그대로, 작을수록 가깝다
var wheel_zoom := 1.0

var _pitch := 65.0
var _distance := 16.0
## 0 = 평소, 1 = 조준 확대가 다 들어간 상태
var _aim := 0.0
var _wheel := 1.0
## 흔들림 (0~1). 폭발이 더하고 금방 잦아든다
var _shake := 0.0

@onready var target: Node3D = get_node(target_path)
@onready var cam: Camera3D = $Camera3D


func _ready() -> void:
	add_to_group("camera_rig")
	_pitch = pitch_deg
	_distance = distance
	_apply_offset()
	global_position = target.global_position


func _apply_offset() -> void:
	var p := deg_to_rad(_pitch)
	var d := get_current_distance()
	cam.position = Vector3(0.0, sin(p) * d, cos(p) * d)
	cam.rotation = Vector3(-p, 0.0, 0.0)


## 휠을 위로 굴리면 당기고 아래로 굴리면 민다. 마우스가 UI(튜닝 패널) 위에 있으면 움직이지 않는다.
func _unhandled_input(event: InputEvent) -> void:
	if get_viewport().gui_get_hovered_control() != null:
		return
	if event.is_action_pressed("zoom_in"):
		wheel_zoom = maxf(wheel_zoom * wheel_zoom_step, wheel_zoom_min)
	elif event.is_action_pressed("zoom_out"):
		wheel_zoom = minf(wheel_zoom / wheel_zoom_step, wheel_zoom_max)


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed("camera_switch"):
		set_preset((preset_index + 1) % PRESETS.size())
		Sfx.play(self, &"ui/select")
	var v := 1.0 - exp(-view_sharpness * delta)
	_pitch = lerpf(_pitch, pitch_deg, v)
	_distance = lerpf(_distance, distance, v)
	_wheel = lerpf(_wheel, wheel_zoom, v)
	var aiming: bool = target.get("is_aiming") == true
	_aim = lerpf(_aim, 1.0 if aiming else 0.0, 1.0 - exp(-aim_zoom_sharpness * delta))
	_apply_offset()
	if _shake > 0.001:
		cam.position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake_distance * _shake * _shake
		_shake = maxf(_shake - delta * 2.2, 0.0)
	var t := 1.0 - exp(-follow_sharpness * delta)
	global_position = global_position.lerp(target.global_position + _lookahead(), t)


## 조준 중에는 캐릭터가 아니라 쏘려는 방향 앞쪽을 화면 가운데에 둔다.
## 카메라가 나가면 커서 밑의 조준점도 같이 멀어지지만, 배율이 1보다 작아서 한 점으로 수렴한다.
func _lookahead() -> Vector3:
	var aim_point: Variant = target.get("aim_point")
	if aim_point == null or _aim < 0.001:
		return Vector3.ZERO
	var offset: Vector3 = aim_point - target.global_position
	offset.y = 0.0
	return (offset * aim_lookahead).limit_length(aim_lookahead_max) * _aim


## 지금 실제로 적용된 카메라 거리 (조준 확대와 휠 포함)
func get_current_distance() -> float:
	return _distance * lerpf(1.0, aim_zoom, _aim) * _wheel


## 카메라를 흔든다 (0~1, 폭발이 부른다)
func shake(strength: float) -> void:
	_shake = clampf(maxf(_shake, strength), 0.0, 1.0)


## 휠로 바꾼 거리를 되돌린다 (F9)
func reset_zoom() -> void:
	wheel_zoom = 1.0


func set_preset(index: int) -> void:
	preset_index = index
	pitch_deg = PRESETS[index][1]
	distance = PRESETS[index][2]


func get_preset_name() -> String:
	return PRESETS[preset_index][0]
