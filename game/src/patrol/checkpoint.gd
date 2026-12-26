extends RefCounted
## 순찰대가 함께 쓰는 검문 하나. 정지 요구 → 확인 → 통과 또는 도주를 판정한다.
## 무기를 들었으면 먼저 넣으라고 요구하고, 넣은 것을 보면 정지 요구로 이어 간다.
##
## 순찰병(guard.gd)은 대상을 직접 보고 있는 틱에만 report()로 본 자리를 알린다.
## 여기서는 그 자리만 쓰므로 가려진 인물의 실제 위치나 속도는 알 수 없다. 검문 중에는 손에 든 무기도 그 틱에만 본다.
## 순찰병이 모두 움직인 다음 patrol.gd가 틱마다 한 번 update()를 부른다.

const Character := preload("res://src/character/character.gd")

## CLEARED는 통과, FLED는 불응이다. FLED는 순찰병이 모두 진정하면 patrol.gd가 푼다.
## DISARM은 든 무기를 넣으라는 요구다. 기존 값이 밀리지 않게 끝에 둔다
enum Phase { IDLE, STOP, INSPECT, CLEARED, FLED, DISARM }

## 멈출 때까지 주는 시간과, 멈춘 것으로 볼 때까지 가만히 있을 시간 (초)
const STOP_TIME := 1.4
const STILL_TIME := 0.25
## 이미 서 있던 사람에게도 손바닥이 잠깐은 보인다
const MIN_ORDER_TIME := 0.5
## 무기를 넣을 때까지 주는 시간 (초). 그동안에도 움직임은 STOP_TIME까지만 봐준다
const DISARM_TIME := 2.8
## 가만히 있는 동안 허용하는 흔들림과, 확인받는 동안 허용하는 움직임 (m)
const STILL_DRIFT := 0.05
const INSPECT_DRIFT := 0.28
## 확인하는 데 걸리는 시간과, 다가오지 못하면 그 자리에서 확인하기까지의 시간 (초)
const INSPECT_TIME := 1.65
const APPROACH_TIME := 6.0
## 이어서 가려져도 되는 시간과, 검문 한 번에 가려져도 되는 시간의 합 (초).
## 순찰병이 대상을 놓치는 시간(LOSE_TIME)보다 짧아야 도주로 바뀐 다음 수색이 시작된다
const HIDDEN_TIME := 0.6
const HIDDEN_TOTAL := 1.5

## 검문할지. 꺼져 있으면(적대 순찰) 순찰병은 검문 없이 경고하고 싸운다
var enabled := true
var phase := Phase.IDLE
## 확인이 진행된 정도 (0~1). 가려지면 0으로 돌아간다
var progress := 0.0
## 검문받는 인물
var subject: Character
## 순찰대는 한 번에 한 명씩 검문한다. 먼저 통과한 사람의 기록은 다음 사람의 판정과 분리한다.
var _passed: Array[Character] = []
var _remote_ring := -1.0

## 지금 단계에서 흐른 시간. 무기를 넣어 DISARM에서 STOP으로 갈 때는 이어 간다
var _elapsed := 0.0
var _still := 0.0
var _hidden := 0.0
var _hidden_total := 0.0
## 멈춘 자리. 아직 보지 못했으면 Vector3.INF
var _anchor := Vector3.INF
## 이번 틱에 받은 보고
var _seen_at := Vector3.INF
var _checking := false


func reset() -> void:
	_passed.clear()
	end_order()


func end_order() -> void:
	_remote_ring = -1.0
	phase = Phase.IDLE
	progress = 0.0
	subject = null
	_elapsed = 0.0
	_still = 0.0
	_hidden = 0.0
	_hidden_total = 0.0
	_anchor = Vector3.INF
	_seen_at = Vector3.INF
	_checking = false


func forget(who: Character) -> void:
	_passed.erase(who)


## 손님은 방장이 보낸 표시만 사용한다. 자체 시간이나 시야로 판정하지 않는다.
func mirror(who: Character, state: Phase, ring: float, passed: Array[Character]) -> void:
	subject = who
	phase = state if who != null else Phase.IDLE
	_remote_ring = ring
	_passed.assign(passed)


## 발각한 순찰병이 부른다. 새로 정지를 요구했으면 true, 이미 검문이나 추격 중이면 false.
## 통과한 인물도 다시 무기를 들고 발각되면 새로 검문한다
func begin(who: Character) -> bool:
	if not enabled or is_cleared(who) or phase not in [Phase.IDLE, Phase.CLEARED]:
		return false
	end_order()
	forget(who)
	subject = who
	phase = Phase.DISARM if _is_armed(who) else Phase.STOP
	return true


## 폭행이 확인된 인물은 확인 중이거나 이미 통과했더라도 불응으로 본다
func provoke(who: Character) -> void:
	if enabled:
		end_order()
		subject = who
		_flee()


## 검문 중이거나 이미 통과한 그 인물이 응하지 않겠다는 행동을 했다. 그 밖에는 아무 일도 없다
func refuse(who: Character) -> void:
	if subject == who and (is_active() or phase == Phase.CLEARED):
		_flee()


## 지금 who가 든 무기를 넣기를 기다리는지. 상태는 바꾸지 않는다
func accepts_stow(who: Character) -> bool:
	return phase == Phase.DISARM and subject == who and _is_armed(who)


## 정지나 무기 정리를 요구했거나 확인하는 중. 그동안 아무도 공격하지 않는다
func is_active() -> bool:
	return phase == Phase.STOP or phase == Phase.INSPECT or phase == Phase.DISARM


## 다시 무기를 들면 통과한 것으로 보지 않아, 순찰병이 직접 보고 새로 발각할 수 있다
func is_cleared(who: Character) -> bool:
	return _passed.has(who) and not _is_armed(who)


## 아직 검문할 수 있는 인물인지. 사라졌거나 쓰러졌거나 도착했으면 false
func has_subject() -> bool:
	return is_instance_valid(subject) and subject.is_inside_tree() \
			and subject.health.is_alive() and not subject.health.safe


## 다가가는 데 너무 오래 걸려, 보이는 자리에서 확인해야 하는지
func is_approach_over() -> bool:
	return phase == Phase.INSPECT and _elapsed >= APPROACH_TIME


## 대상을 직접 보고 있는 순찰병이 틱마다 부른다. checking은 멈춰 서서 확인하고 있는지
func report(at: Vector3, checking: bool) -> void:
	_seen_at = at
	_checking = _checking or checking


func update(delta: float) -> void:
	var at := _seen_at
	var checking := _checking
	_seen_at = Vector3.INF
	_checking = false
	if not is_active():
		return
	_elapsed += delta
	if not at.is_finite():
		_wait_hidden(delta)
		return
	_hidden = 0.0
	var armed := _is_armed(subject)
	if phase == Phase.DISARM and not armed:
		# _elapsed는 그대로 둔다. 무기를 넣었다고 움직일 시간을 새로 얻지 못한다
		phase = Phase.STOP
		_still = 0.0
	if armed and phase != Phase.DISARM:
		# 정지나 확인 중에 다시 무기를 들었다
		_flee()
	elif phase == Phase.INSPECT:
		_inspect(at, checking, delta)
	else:
		_wait_for_stop(at, delta)


## 아무에게도 보이지 않는다. 잠깐은 기다리지만 확인은 처음부터 다시 한다
func _wait_hidden(delta: float) -> void:
	progress = 0.0
	_still = 0.0
	_hidden += delta
	_hidden_total += delta
	if _hidden > HIDDEN_TIME or _hidden_total > HIDDEN_TOTAL:
		_flee()


## 제한 시간은 멈췄다 움직여도 다시 늘어나지 않는다. 시간 안에 멈춰 섰으면 STILL_TIME은 마저 기다린다.
## 무기를 든 동안에는 멈춰 서도 확인으로 넘어가지 않고, DISARM_TIME이 지나면 불응으로 본다
func _wait_for_stop(at: Vector3, delta: float) -> void:
	if _moved_from_anchor(at) > STILL_DRIFT:
		if _anchor.is_finite() and _elapsed >= STOP_TIME:
			_flee()
			return
		_anchor = at
		_still = 0.0
		return
	_still += delta
	if phase == Phase.DISARM:
		if _elapsed >= DISARM_TIME:
			_flee()
	elif _still >= STILL_TIME and _elapsed >= MIN_ORDER_TIME:
		phase = Phase.INSPECT
		_elapsed = 0.0


## 손바닥의 바깥 고리는 남은 정지 유예 시간, 돋보기는 검문 진행도다. DISARM에서는 무기를 넣을 남은 시간이다.
func indicator() -> float:
	if _remote_ring >= 0.0:
		return _remote_ring
	if phase == Phase.STOP:
		return maxf(0.0, 1.0 - _elapsed / STOP_TIME)
	if phase == Phase.DISARM:
		return maxf(0.0, 1.0 - _elapsed / DISARM_TIME)
	return progress


func _inspect(at: Vector3, checking: bool, delta: float) -> void:
	if _moved_from_anchor(at) > INSPECT_DRIFT:
		_flee()
	elif checking:
		progress = minf(progress + delta / INSPECT_TIME, 1.0)
		if progress >= 1.0:
			phase = Phase.CLEARED
			_passed.append(subject)


func _flee() -> void:
	forget(subject)
	phase = Phase.FLED
	progress = 0.0


## 손에 든 것만 본다. 가방에 든 무기는 알 수 없다
func _is_armed(who: Character) -> bool:
	return who.held_weapon != "fist"


## 멈춘 자리에서 벗어난 수평 거리. 앉거나 둘러보는 것은 치지 않는다
func _moved_from_anchor(at: Vector3) -> float:
	return INF if not _anchor.is_finite() else ((at - _anchor) * Vector3(1, 0, 1)).length()
