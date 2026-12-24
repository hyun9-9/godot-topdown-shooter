extends Node3D
## NPC 발소리. 실제 이동 거리로 걸음을 세고 공용 음원 풀로 재생한다.

## 걸음마다 발생한다. 장비 소리는 받는 쪽에서 처리한다.
signal stepped(at: Vector3, running: bool, geared: bool)

const Footsteps := preload("res://src/world/footsteps.gd")
const Character := preload("res://src/character/character.gd")

const POOL_SIZE := 8
const GAIN_DB := -4.0
const WALK_STRIDE := 0.76  # 걷기 보폭(m)
const RUN_STRIDE := 1.35  # 달리기 보폭(m)
const RUN_SPEED := 3.5  # 이 속도(m/s)부터 달리기
const IDLE_SPEED := 0.25  # 이보다 느리면(m/s) 제자리 흔들림으로 본다
const MAX_SPEED := 15.0  # 이보다 빠르면(m/s) 순간이동으로 본다
const MAX_DELTA := 0.25  # 이보다 길면(초) 잘못된 delta로 본다
const SMOOTHING := 20.0  # 속도 평활 세기(1/초)

## 지금까지의 총 걸음 수(테스트용). reset()해도 유지된다.
var count := 0

var _pool: Array[Footsteps] = []
var _next := 0
var _strides: Dictionary[int, Stride] = {}  # 인스턴스 id별 기록. 노드 참조는 두지 않는다.


func _ready() -> void:
	for _i in POOL_SIZE:
		var steps := Footsteps.new()
		steps.gain_db = GAIN_DB
		add_child(steps)
		_pool.append(steps)


## 매 물리 틱, NPC마다 한 번 호출한다.
func follow(who: Node3D, delta: float, geared: bool = false) -> void:
	if who == null or not who.is_inside_tree():
		return
	var id := who.get_instance_id()
	var at := who.global_position
	var stride: Stride = _strides.get(id)
	# 첫 위치, 순간이동·불러오기, 잘못된 delta(NaN 포함)는 기준 위치만 새로 잡는다.
	if (
		stride == null
		or not (delta > 0.0 and delta <= MAX_DELTA and stride.last.distance_to(at) <= MAX_SPEED * delta)
	):
		_strides[id] = Stride.new(at)
		return
	var moved := at - stride.last
	stride.last = at
	stride.seen = true
	# 속도를 벡터로 평활해 제자리 떨림은 서로 상쇄시킨다.
	stride.velocity = stride.velocity.lerp(moved / delta, 1.0 - exp(-SMOOTHING * delta))
	var speed := stride.velocity.length()
	if speed < IDLE_SPEED:
		return
	var running := speed >= RUN_SPEED
	stride.phase += moved.length() / (RUN_STRIDE if running else WALK_STRIDE)
	if stride.phase < 1.0:
		return
	stride.phase = fmod(stride.phase, 1.0)
	count += 1
	_pool[_next].play_step(at, Character.RUN_RADIUS if running else Character.WALK_RADIUS)
	_next = (_next + 1) % POOL_SIZE
	stepped.emit(at, running, geared)


## 물리 프레임 끝에 한 번 호출한다. 이번 프레임에 follow()되지 않은 기록을 지운다.
func tick() -> void:
	for id: int in _strides.keys():
		if _strides[id].seen:
			_strides[id].seen = false
		else:
			_strides.erase(id)


## 기록을 비우고 재생 중인 발소리를 모두 멈춘다.
func reset() -> void:
	_strides.clear()
	for steps in _pool:
		steps.reset()


## NPC 하나의 보폭 기록.
class Stride:
	var last: Vector3  # 직전 위치
	var velocity := Vector3.ZERO  # 평활한 속도
	var phase := 0.0  # 다음 걸음까지의 진행도(1이면 한 걸음)
	var seen := true  # 이번 프레임에 follow()되었는가

	func _init(at: Vector3) -> void:
		last = at
