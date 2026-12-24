extends Node
## 인물 한 명의 체력. 판정 결과만 갖고, 움찔하는 동작이나 화면 표시는 신호를 받은 쪽이 한다.

## 충격을 받았을 때. direction은 피해가 나아가는 세계 방향이다 (쏜 쪽의 반대)
signal hurt(amount: float, direction: Vector3)
signal died(direction: Vector3)

@export var maximum := 100.0
## 마지막으로 맞고 이만큼 지나면 회복을 시작한다 (초)와 회복 빠르기 (1/s)
@export var recovery_delay := 5.0
@export var recovery_rate := 8.0

var current := 0.0
## 도착해서 이번 시도가 끝났는지. 더는 다치지 않는다
var safe := false

var _since_hurt := 0.0


func _ready() -> void:
	reset()


func reset() -> void:
	current = maximum
	safe = false
	_since_hurt = 0.0


func _physics_process(delta: float) -> void:
	if not is_alive() or current >= maximum:
		return
	_since_hurt += delta
	if _since_hurt >= recovery_delay:
		current = minf(current + recovery_rate * delta, maximum)


func is_alive() -> bool:
	return current > 0.0


func apply(amount: float, direction: Vector3, impact := true) -> void:
	if not is_alive() or safe or amount <= 0.0:
		return
	current = maxf(current - amount, 0.0)
	_since_hurt = 0.0
	# 출혈과 탈수로 체력이 줄 때마다 총에 맞은 듯이 움찔하지 않는다.
	if impact:
		hurt.emit(amount, direction)
	if not is_alive():
		died.emit(direction)
