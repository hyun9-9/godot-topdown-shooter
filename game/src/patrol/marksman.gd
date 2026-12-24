extends RefCounted
## 순찰병 한 명의 사격 판단: 겨누고, 짧게 점사하고, 쉬었다가 다시 겨눈다. 탄도와 총의 상태는 combat/에 있다.
##
## 조준점은 인물을 조금 늦게 따라가고 처음에는 크게 빗나가 있다. 그래서 가만히 서 있으면 곧 맞고,
## 방향을 바꾸며 달리면 많이 빗나간다. 맞았는지는 여기서 정하지 않는다.

const Firearm := preload("res://src/combat/firearm.gd")

enum Phase { IDLE, AIM, BURST, REST }

## 겨누기 시작해서 첫 발까지, 다음 점사 전에 다시 겨누는 시간 (초)
const AIM_TIME := 0.65
const REAIM_TIME := 0.4
const REST_TIME := 0.55
const BURST := Vector2i(2, 3)
## 이보다 오래 쏠 수 없으면 겨누기를 처음부터 다시 한다 (초)
const PATIENCE := 0.2
## 조준점이 표적을 따라가는 시간 상수 (초)와 움직임을 미리 내다보는 정도 (0이면 전혀, 1이면 정확히)
const LAG := 0.12
const LEAD := 0.42
## 첫 점사의 겨냥 오차 표준편차 (m). 거리에 따라 커지고, 계속 보면서 점사할수록 줄어든다
const ERROR := 0.16
const ERROR_BY_DISTANCE := 0.02
const LEARNING := 0.72
## 옆으로 움직이는 표적에 더하는 오차 (m / (m/s)). 여러 번 쏴도 줄지 않지만 표적이 멈추면 곧 사라진다
const ERROR_BY_SPEED := 0.12
## 그 오차가 표적의 지금 속도를 따라가는 시간 상수 (초)
const SETTLE := 0.15
## 좌우 오차의 한계 (도). 총구가 표적과 정렬됐다고 보는 각도(14도)보다 좁아야 가까운 표적도 쏠 수 있다
const ERROR_LIMIT := 10.0

var gun := Firearm.new()
var phase := Phase.IDLE
## 지금 총을 겨누는 세계 위치
var aim := Vector3.ZERO
## 난이도가 정하는 값: 첫 조준과 다시 겨누는 시간 (초), 겨냥 오차의 배율. patrol.gd가 넣고 reset해도 남는다.
## 시간은 다음 조준부터, 오차는 바로 바뀐다. 이미 시작한 조준은 처음 정한 시간을 채운다
var aim_time := AIM_TIME
var reaim_time := REAIM_TIME
var spread := 1.0
## 점사를 끝내고 다음 조준을 시작하기 전의 여유 (초). 진행 중인 점사와 대기 시간은 유지한다.
var rest_time := REST_TIME

## 지금 조준에 걸리는 전체 시간 (초)
var _aim_span := AIM_TIME
var _timer := 0.0
var _left := 0
var _bursts := 0
var _tracking := false
var _blocked := 0.0
## 점사마다 한 번 뽑는 빗나감 (표준편차 1)과, 서 있는 표적이라면 그만큼 빗나가는 거리 (m)
var _unit := Vector2.ZERO
var _error := Vector2.ZERO
## 표적이 옆으로 움직이는 속도를 부드럽게 따라간 값 (m/s)
var _sway := 0.0


func reset(random_seed: int) -> void:
	gun.reset(random_seed)
	lose()


## 표적을 놓쳤다. 다시 보이면 처음부터 겨눈다
func lose() -> void:
	phase = Phase.IDLE
	_timer = 0.0
	_left = 0
	_bursts = 0
	_tracking = false
	_blocked = 0.0


func is_busy() -> bool:
	return phase == Phase.AIM or phase == Phase.BURST


## 겨눈 정도 (0~1). 1이면 쏜다
func readiness() -> float:
	match phase:
		Phase.BURST:
			return 1.0
		Phase.AIM:
			return clampf(1.0 - _timer / _aim_span, 0.0, 1.0)
	return 0.0


## 보이는 부위를 따라 조준점을 옮긴다
func track(from: Vector3, point: Vector3, velocity: Vector3, delta: float) -> void:
	var sight := point - from
	var side := sight.cross(Vector3.UP).normalized()
	var speed := absf(velocity.dot(side))
	if not _tracking:
		_tracking = true
		aim = point
		_sway = speed
		_miss(from.distance_to(point))
	_sway = lerpf(_sway, speed, 1.0 - exp(-delta / SETTLE))
	var error := _error + _unit * (ERROR_BY_SPEED * _sway)
	# 가까우면 같은 오차도 각도가 커진다. 총구가 쏠 수 있는 각도 밖에 머물지 않게 묶는다
	var limit := Vector2(sight.x, sight.z).length() * tan(deg_to_rad(ERROR_LIMIT))
	var sideways := clampf(error.x * spread, -limit, limit)
	var travel := from.distance_to(point) / Firearm.BULLET_SPEED
	var goal := point + velocity * (LAG + travel) * LEAD + side * sideways + Vector3.UP * (error.y * spread)
	aim = aim.lerp(goal, 1.0 - exp(-delta / LAG))


## 이번 틱에 한 발 쏴야 하면 true. can_shoot은 멈춰 서서 총구가 표적과 정렬됐고 사선이 비었는지다
func decide(can_shoot: bool, delta: float) -> bool:
	_blocked = 0.0 if can_shoot else _blocked + delta
	if is_busy() and _blocked > PATIENCE:
		phase = Phase.IDLE
	_timer = maxf(_timer - delta, 0.0)
	if gun.reloading:
		phase = Phase.IDLE
		return false
	match phase:
		Phase.IDLE:
			if can_shoot and gun.ammo > 0:
				phase = Phase.AIM
				_aim_span = aim_time if _bursts == 0 else reaim_time
				_timer = _aim_span
		Phase.AIM:
			if can_shoot and _timer <= 0.0:
				phase = Phase.BURST
				_left = gun.random().randi_range(BURST.x, BURST.y)
		Phase.REST:
			if _timer <= 0.0:
				phase = Phase.IDLE
	return phase == Phase.BURST and can_shoot and gun.is_ready()


## 한 발 쐈다. 점사가 끝나면 오차를 줄여 다시 겨눈다
func shot(from: Vector3, point: Vector3, _velocity: Vector3) -> void:
	gun.spend()
	_left -= 1
	if _left > 0 and gun.ammo > 0:
		return
	phase = Phase.REST
	_timer = rest_time
	_bursts += 1
	_miss(from.distance_to(point))


## 다음 점사의 빗나감을 뽑는다. 표적이 움직여서 생기는 몫은 track이 그때그때 더한다
func _miss(distance: float) -> void:
	var size := (ERROR + ERROR_BY_DISTANCE * distance) * pow(LEARNING, _bursts)
	var random := gun.random()
	# 위아래보다 좌우로 더 빗나간다
	_unit = Vector2(random.randfn(), random.randfn() * 0.45).limit_length(2.0)
	_error = _unit * size
