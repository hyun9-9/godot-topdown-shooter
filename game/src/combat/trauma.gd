extends RefCounted
## NPC 한 명의 맨손 피해. 서 있으면 반드시 먼저 기절하고, 쓰러진 뒤 거듭 맞아야만 죽는다.

const MAX_HP := 100.0
## 처음 상태에서 보통은 3대, 방호구를 입었으면 4대에 기절한다
const DAMAGE := 34.0
const ARMORED_DAMAGE := 26.0
## 기절하면 이 체력에서 시작해 방호구와 관계없이 2대에 죽는다
const DOWN_HP := 30.0
const DOWN_DAMAGE := 15.0
## 더 맞지 않으면 깨어나기까지의 시간 (초)과 깨어난 체력
const DOWN_TIME := 8.0
const WAKE_HP := 55.0
## 마지막으로 맞거나 깨어난 뒤 회복을 시작하기까지의 시간 (초)과 초당 회복량
const REGEN_DELAY := 4.0
const REGEN_RATE := 5.0

## 0이면 죽었다
var hp := MAX_HP
## 깨어나기까지 남은 시간 (초). 의식이 있거나 죽었으면 0이다
var remaining := 0.0
## 누운 몸이 뻗는 방향. 인물의 로컬 좌표다.
var fall_direction := Vector3.BACK

## 회복을 시작하기까지 남은 시간 (초)
var _regen_wait := 0.0


## 쓰러져 있는지. 죽은 경우도 포함한다
func down() -> bool:
	return dead() or remaining > 0.0


func dead() -> bool:
	return hp <= 0.0


func reset() -> void:
	hp = MAX_HP
	fall_direction = Vector3.BACK
	remaining = 0.0
	_regen_wait = 0.0


func hit(armored: bool, power := 0.0, lethal := false) -> void:
	if dead():
		return
	_regen_wait = REGEN_DELAY
	if remaining > 0.0:
		hp = maxf(hp - (power if power > 0 else DOWN_DAMAGE), 0.0)
		remaining = 0.0 if dead() else DOWN_TIME
		return
	if power > 0.0:
		hp = maxf(0.0, hp - power * (0.73 if armored else 1.0))
	else:
		hp -= ARMORED_DAMAGE if armored else DAMAGE
	if lethal:
		return
	# 아무리 약해져 있어도 선 채로 맞아서는 죽지 않는다
	if hp <= 0.0:
		hp = DOWN_HP
		remaining = DOWN_TIME


## 깨어난 틱에만 true다
func tick(delta: float) -> bool:
	if dead() or delta <= 0.0:
		return false
	if remaining > 0.0:
		remaining = maxf(remaining - delta, 0.0)
		if remaining > 0.0:
			return false
		hp = WAKE_HP
		_regen_wait = REGEN_DELAY
		return true
	var healing := maxf(delta - _regen_wait, 0.0)
	_regen_wait = maxf(_regen_wait - delta, 0.0)
	hp = minf(hp + REGEN_RATE * healing, MAX_HP)
	return false


func snapshot() -> Dictionary:
	return {"direction": fall_direction, "hp": hp, "remaining": remaining, "regen_wait": _regen_wait}


## 값이 하나라도 잘못됐으면 아무것도 바꾸지 않고 false를 돌려준다
func restore(data: Dictionary) -> bool:
	if not (_valid(data.get("hp"), MAX_HP) and _valid(data.get("remaining"), DOWN_TIME)
			and _valid(data.get("regen_wait"), REGEN_DELAY)):
		return false
	var new_hp := float(data["hp"])
	var new_remaining := float(data["remaining"])
	# 기절 중이면 살아 있고 체력이 DOWN_HP를 넘을 수 없다
	if new_remaining > 0.0 and (new_hp <= 0.0 or new_hp > DOWN_HP):
		return false
	var way: Variant = data.get("direction", Vector3.BACK)
	if not way is Vector3 or not way.is_normalized() or not is_zero_approx(way.y):
		return false
	fall_direction = way
	hp = new_hp
	remaining = new_remaining
	_regen_wait = float(data["regen_wait"])
	return true


## JSON을 거치면 정수가 섞일 수 있어 int도 받는다
static func _valid(value: Variant, limit: float) -> bool:
	if not (value is float or value is int):
		return false
	var number := float(value)
	return is_finite(number) and number >= 0.0 and number <= limit
