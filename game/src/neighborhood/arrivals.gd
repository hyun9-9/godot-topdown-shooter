extends RefCounted
## 습격이 끝날 때마다 103동 2층에 외부 생존자가 찾아와 다음 습격까지 도움을 청한다.
## 개인 소지품끼리 하나씩 맞바꾸므로 자치회가 없어도 된다. 이름과 부탁은 난수 없이 습격 번호로 정한다.

## 자치회가 받아들일 수 있는 외부 생존자 수.
const MAX_SETTLED := 4
## 습격 번호 순서로 돌아가는 부탁과 그에 대한 답례.
const NEEDS := ["water", "bandage", "food"]
const REWARDS := {"water": "food", "bandage": "water", "food": "bandage"}
## District.ITEMS와 같은 이름. 서로 참조하지 않으려고 따로 둔다.
const LABELS := {"water": "식수", "bandage": "붕대", "food": "통조림"}
## 이름 수가 3의 배수가 아니라서 같은 이름이 늘 같은 물자를 찾지는 않는다.
const NAMES := ["미경", "상철", "은주", "영호", "정숙", "동욱", "혜진", "성민", "현숙", "재훈"]

## 도움을 받고 자치회에 정착한 외부 생존자 수. 자치회가 무너지면 0이 된다.
var settled := 0
## 기다리는 방문자가 찾아온 습격의 번호. 이미 도왔거나 아무도 없으면 0이다.
var pending := 0


## _assault()의 끝에서 한 번 부른다. 돕지 않은 방문자는 떠나고 새 방문자가 온다.
func after_attack(world) -> void:
	if not world.party.active:
		settled = 0
	pending = world.attacks


## 지금 말을 걸 수 있는 방문자가 있는지. 침입 부대가 수색하는 동안에는 숨어서 기다린다.
## 플레이어의 사망 여부는 help()만 확인한다.
func available(world) -> bool:
	return pending > 0 and pending == world.attacks and world.raid_level() == 0


## 방문자의 부탁. 말을 걸 수 없으면 빈 문자열이다.
func request(world) -> String:
	if not available(world):
		return ""
	var need := _need()
	var words := [_visitor(), LABELS[need], LABELS[REWARDS[need]]]
	return "생존자 %s   “%s 하나만 나눠 주세요. %s 하나로 갚을게요.”" % words


## 부탁받은 물자 하나를 주고 답례 하나를 받는다. 도울 수 없으면 아무것도 바꾸지 않는다.
func help(world) -> String:
	var life: Dictionary = world.life
	if life.dead or not available(world):
		return "지금은 도울 수 없다."
	var need := _need()
	if life[need] <= 0:
		return "%s 없음" % LABELS[need]
	var reward: String = REWARDS[need]
	var words := [_visitor(), LABELS[reward]]
	life[need] -= 1
	life[reward] += 1
	pending = 0
	var party: Dictionary = world.party
	if party.active and party.stock > 0 and world.integrity > 0 and settled < MAX_SETTLED:
		party.members += 1
		settled += 1
		return "%s 씨가 %s 하나로 보답하고 자치회에 합류했다." % words
	return "%s 씨가 %s 하나로 보답했다." % words


func snapshot() -> Dictionary:
	return {"pending": pending, "settled": settled}


## 키·형·범위가 맞지 않으면 아무것도 바꾸지 않고 false를 돌려준다.
## 이 기능이 없던 저장본은 {}로 받는다. 이번에는 방문자가 없고 다음 습격부터 찾아온다.
func restore(data: Variant, attacks: int) -> bool:
	if not data is Dictionary:
		return false
	var state: Dictionary = {"pending": 0, "settled": 0} if data.is_empty() else data
	var wave: Variant = state.get("pending")
	var count: Variant = state.get("settled")
	if state.size() != 2 or not wave is int or not count is int:
		return false
	# 기다리는 방문자는 언제나 마지막 습격 뒤에 온 사람이다.
	if wave not in [0, attacks] or count < 0 or count > MAX_SETTLED:
		return false
	pending = wave
	settled = count
	return true


func _need() -> String:
	return NEEDS[(pending - 1) % NEEDS.size()]


func _visitor() -> String:
	return NAMES[(pending - 1) % NAMES.size()]
