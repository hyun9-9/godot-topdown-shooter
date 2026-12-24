extends Camera3D
## 쿼터뷰 추적 카메라. 각도와 거리는 맵마다 고정이고 위치만 인물을 부드럽게 따라간다.
##
## 인물과 같은 물리 틱에서 움직이고, 화면에는 물리 보간(project.godot)이 그 사이를 채운다.

const Character := preload("res://src/character/character.gd")

@export var target_path: NodePath
@export_range(-89.0, -10.0, 0.5, "degrees") var pitch := -48.0
@export_range(-180.0, 180.0, 0.5, "degrees") var yaw := 45.0
@export var distance := 13.0
## 화면 한가운데에 둘 높이 (m). 웅크려도 화면이 출렁이지 않게 고정한다
@export var focus_height := 0.9
## 따라가는 빠르기 (1/s). 클수록 바짝 붙는다
@export_range(0.1, 30.0, 0.1, "or_greater") var follow_rate := 7.0

## 맞았을 때 화면이 밀리는 거리 (m)와 흔들리는 빠르기 (rad/s), 잦아드는 빠르기 (1/s)
const JOLT_DISTANCE := 0.13
const JOLT_RATE := 38.0
const JOLT_DECAY := 13.0

## 아래 화면 길이(px)의 기준이 되는 화면 높이. 다른 해상도에서는 화면 높이에 비례한다
const REFERENCE_HEIGHT := 720.0
## 웅크렸을 때 인물이 움직여도 화면이 멈춰 있는 영역의 절반 (px). 전체는 32x24다
const DEAD_ZONE_HALF := Vector2(16.0, 12.0)
## 달릴 때 인물을 화면 중심보다 진행 방향 뒤쪽에 두는 거리 (px)
const RUN_TRAIL := 20.0
## 앞서 보는 위치가 변하는 빠르기 (m/s). 최대 약 1m를 0.3초에 옮긴다
const LEAD_SPEED := 3.5

## 끄면 흔들리지 않는다. 피격은 몸동작과 화면 표시로 알 수 있다
var shake_enabled := true
var punch_zoom := 0.0
## 자세에 맞춘 추적을 쓰는 맵인지. main.gd가 맵을 열 때 정한다
var adaptive := false
## 비교용 스위치. 웅크렸을 때의 고정 영역과 달릴 때의 앞서 보기를 따로 끌 수 있다
var dead_zone_enabled := true
var run_lead_enabled := true

@onready var target: Character = get_node(target_path)

var _focus := Vector3.ZERO
var _lead := Vector3.ZERO
var _jolt := Vector3.ZERO
var _jolt_time := INF


func _ready() -> void:
	# 인물이 움직인 다음에 따라간다
	process_physics_priority = 10
	set_view(yaw, pitch, distance)


func _physics_process(delta: float) -> void:
	_lead = _lead.move_toward(_wanted_lead(delta), LEAD_SPEED * delta)
	var gap := _goal() + _lead - _focus
	_focus += (gap - _held(gap)) * (1.0 - exp(-follow_rate * delta))
	_jolt_time += delta
	punch_zoom *= exp(-14.0 * delta)
	_place()


## 맵에 맞는 각도와 거리로 바꾸고 곧바로 인물에게 맞춘다
func set_view(new_yaw: float, new_pitch: float, new_distance: float) -> void:
	yaw = new_yaw
	pitch = new_pitch
	distance = new_distance
	rotation_degrees = Vector3(pitch, yaw, 0.0)
	snap()


## 중간 과정 없이 인물에게 바로 맞춘다 (시작할 때, 순간 이동한 뒤)
func snap() -> void:
	_jolt_time = INF
	_lead = Vector3.ZERO
	_focus = _goal()
	_place()
	reset_physics_interpolation()


## 맞은 힘이 나아가는 세계 방향으로 화면을 짧게 민다. strength는 0~1
func jolt(direction: Vector3, strength: float) -> void:
	if not shake_enabled:
		return
	# 앞뒤로 움직여도 보이지 않으므로 화면 평면에 눕힌다
	var seen := global_basis.inverse() * direction
	_jolt = global_basis * Vector3(seen.x, seen.y, 0.0).normalized() * JOLT_DISTANCE * strength
	_jolt_time = 0.0


func set_shake(value: bool) -> void:
	shake_enabled = value
	_jolt_time = INF


func _goal() -> Vector3:
	return target.global_position + Vector3.UP * focus_height


## 달릴 때 앞서 볼 거리. 입력이 아니라 충돌 뒤 실제로 움직인 속도를 쓰므로 막히면 0이 된다
func _wanted_lead(delta: float) -> Vector3:
	if not adaptive or not run_lead_enabled or target.state != Character.State.RUN or follow_rate <= 0.0:
		return Vector3.ZERO
	var moved := target.get_real_velocity() * Vector3(1, 0, 1)
	var speed := moved.length()
	if speed < Character.MOVING_SPEED:
		return Vector3.ZERO
	# 부드럽게 따라가느라 늘 뒤처지는 시간만큼 먼저 메운다
	var lag := delta / (exp(follow_rate * delta) - 1.0) if delta > 0.0 else 0.0
	# 화면 위아래로는 바닥이 눌려 보이므로, 어느 쪽으로 달려도 화면에서 같은 거리가 되게 한다
	var way := moved / speed
	var seen := Vector2(way.dot(global_basis.x), way.dot(global_basis.y)).length()
	var trail := RUN_TRAIL * _meters_per_pixel() / seen * minf(speed / target.run_speed, 1.0)
	return moved * lag + way * trail


## 벌어진 거리 중 고정 영역 안이라 따라가지 않을 몫. 바닥을 따라 재서 확대나 축소가 생기지 않는다.
## 자세를 바꾸는 동안에는 충돌체 높이에 맞춰 고정 영역을 천천히 열고 닫는다.
func _held(gap: Vector3) -> Vector3:
	if not adaptive or not dead_zone_enabled:
		return Vector3.ZERO
	var crouch := clampf(inverse_lerp(target.stand_height, target.crouch_height, target.height), 0.0, 1.0)
	var half := DEAD_ZONE_HALF * _meters_per_pixel() * crouch
	var right := global_basis.x
	var ahead := Vector3.UP.cross(right)
	half.y /= ahead.dot(global_basis.y)
	return right * clampf(gap.dot(right), -half.x, half.x) + ahead * clampf(gap.dot(ahead), -half.y, half.y)


## 화면 중심 깊이에서 기준 화면의 1px에 해당하는 거리 (m). fov가 세로 기준이라 해상도와 무관하다
func _meters_per_pixel() -> float:
	return 2.0 * distance * tan(deg_to_rad(fov) * 0.5) / REFERENCE_HEIGHT


func _place() -> void:
	global_position = _focus + global_basis.z * distance * (1.0 - (punch_zoom if shake_enabled else 0.0))
	if _jolt_time < 0.5:
		# 카메라가 인물을 밀린 쪽으로 보이게 하려면 반대로 움직인다
		global_position -= _jolt * exp(-JOLT_DECAY * _jolt_time) * cos(JOLT_RATE * _jolt_time)
