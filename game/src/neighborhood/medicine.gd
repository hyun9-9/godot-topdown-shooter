extends RefCounted
## 상처의 감염과 약품. 상태는 life["medical"]의 숫자뿐이고, 방장이 살아 있는 인물에게만 tick()을 부른다.
## 명단(roster.gd)은 life를 얕게 복사한다. 남겨 둔 기록까지 변하지 않도록 medical은 고치지 않고 새 사전으로 바꾼다.

const Wounds:=preload("res://src/neighborhood/wounds.gd")
const ITEMS := ["disinfectant", "painkiller", "splint", "medkit"]
## 저장하는 값과 상한. toll은 1이 찰 때까지 모아 두는 체력 손실이고, analgesia와 splint는 남은 시간(초)이다.
## 시간의 상한은 아래 지속 시간을 조정해도 이전 저장본이 거부되지 않게 넉넉히 둔다.
const LIMITS := {"infection": 1.0, "toll": 1.0, "analgesia": 3600.0, "splint": 3600.0}

## 감염도(0~1)의 초당 변화. 출혈 중에는 오염되고, 지혈한 뒤에는 LATENT를 넘었으면 번지고 아니면 천천히 낫는다.
const CONTAMINATION := 1.0 / 240.0
const SPREAD := 1.0 / 600.0
const CLEARING := 1.0 / 1200.0
## 출혈 48초에 닿는다. 여기서 증상까지 약 3분, 다시 중증까지 약 3분이 걸린다.
const LATENT := 0.2
const SYMPTOMS := 0.5
const SEVERE := 0.8
## 중증일 때 초당 잃는 체력. 출혈(0.55)보다 훨씬 느려 약을 찾을 시간이 있다.
const DRAIN := 0.15
## 증상이 시작될 때와 가장 심할 때의 통증, 거기까지 차오르는 초당 속도
const FEVER_PAIN := 0.2
const WORST_PAIN := 0.5
const ACHE_RATE := 0.1

const ANALGESIA_SECONDS := 120.0
const SPLINT_SECONDS := 240.0
const MEDKIT_HEAL := 40.0
## 소독 한 번에 줄어드는 감염도. 늦게 손쓴 감염에는 한 번 더 필요하다.
const CLEANSE := 0.6
## 이 이하의 통증과 절뚝임에는 약을 쓰지 않고, 약도 여기까지만 누른다.
## 바로 0으로 만들면 character.gd가 모델의 절뚝임을 갱신하지 않으므로 나머지는 인물이 스스로 낫게 둔다.
const TRIVIAL := 0.1


## 60Hz로 부른다. 수면처럼 건너뛴 시간도 delta로 한 번에 받는다. 화면에는 아무것도 알리지 않는다.
static func tick(actor, life: Dictionary, delta: float) -> void:
	if delta <= 0.0 or not _alive(actor, life):
		return
	Wounds.tick(life,delta,actor.sleep_left>0)
	actor.arm_wound=Wounds.severity(life,"arm")
	actor.fracture=maxf(Wounds.severity(life,"leg"),Wounds.severity(life,"foot"))>.65 and life.get("medical",{}).get("splint",0)<=0
	actor.stamina=maxf(0,actor.stamina-delta*.036*Wounds.severity(life,"chest"))
	life.hunger=minf(1,life.get("hunger",0.0)+Wounds.severity(life,"belly")*delta/500.0)
	var state := _state(life)
	var infection: float = state.infection
	if life.get("bleeding", false):
		infection += CONTAMINATION * delta
	elif infection >= LATENT:
		infection += SPREAD * delta
	else:
		infection -= CLEARING * delta
	infection = clampf(infection, 0.0, 1.0)
	var analgesia: float = maxf(state.analgesia - delta, 0.0)
	var splint: float = maxf(state.splint - delta, 0.0)
	var toll: float = state.toll
	if infection >= SEVERE:
		toll += DRAIN * delta
	var loss := floorf(toll)
	state.infection = infection
	state.analgesia = analgesia
	state.splint = splint
	state.toll = toll - loss
	life["medical"] = state

	var pain: float = actor.pain
	if analgesia > 0.0:
		actor.pain = minf(pain, TRIVIAL)
	elif infection >= SYMPTOMS:
		# 인물이 통증을 가라앉히는 속도(초당 0.04)보다 빨리 채워, 열이 내릴 때까지 몸살을 유지한다.
		var ache := remap(infection, SYMPTOMS, 1.0, FEVER_PAIN, WORST_PAIN)
		actor.pain = maxf(pain, minf(pain + ACHE_RATE * delta, ache))
	if splint > 0.0:
		actor.limp = minf(actor.limp, TRIVIAL)
	# hurt를 내면 다시 피가 나고 움찔하므로 impact를 끈다. safe와 사망은 health.gd가 판정한다.
	if loss > 0.0:
		actor.health.apply(loss, Vector3.ZERO, false)


## 필요할 때만 하나를 쓰고 결과를 돌려준다. 거절하면 물건과 상태가 그대로다.
static func use(actor, life: Dictionary, kit, id: String) -> String:
	if id not in ITEMS:
		return "치료에 쓰는 물건이 아니다."
	var label: String = kit.LABELS[id]
	if not kit.bag.has(id):
		return "%s 없음" % label
	if not _alive(actor, life):
		return "지금은 쓸 수 없다."
	var state := _state(life)
	var refusal := _refusal(actor, life, state, id)
	if not refusal.is_empty():
		return refusal
	if not kit.consume(id):
		return "%s 없음" % label
	Wounds.treat(life,id)
	var result := ""
	match id:
		"disinfectant":
			result = _cleanse(state)
		"painkiller":
			state.analgesia = ANALGESIA_SECONDS
			actor.pain = minf(actor.pain, TRIVIAL)
			result = "%d초 동안 통증을 누른다." % ANALGESIA_SECONDS
		"splint":
			state.splint = SPLINT_SECONDS
			actor.fracture=false
			actor.limp = minf(actor.limp, TRIVIAL)
			result = "%d초 동안 다리를 받친다." % SPLINT_SECONDS
		"medkit":
			life["bleeding"] = false
			actor.pain = minf(actor.pain, TRIVIAL)
			actor.limp = minf(actor.limp, TRIVIAL)
			actor.health.current = minf(actor.health.current + MEDKIT_HEAL, actor.health.maximum)
			result = "체력 %d   %s" % [ceili(actor.health.current), _cleanse(state)]
	life["medical"] = state
	return "%s 사용   %s" % [label, result]


## 가방에 보이는 몸 상태 한 줄. 증상 전의 백분율은 발열까지 얼마나 왔는지를 뜻한다.
static func report(actor, life: Dictionary) -> String:
	if not _alive(actor, life):
		return "사망"
	var state := _state(life)
	var infection: float = state.infection
	var pain := roundi(actor.pain * 100.0)
	var limp := roundi(actor.limp * 100.0)
	var parts := PackedStringArray(["체력 %d" % ceili(actor.health.current)])
	if life.get("bleeding", false):
		parts.append("출혈")
	if infection >= SEVERE:
		parts.append("중증 감염(체력 감소)")
	elif infection >= SYMPTOMS:
		parts.append("감염(발열)")
	elif infection > 0.0:
		var stage := "잠복" if infection >= LATENT else "위험"
		parts.append("감염 %s %d%%" % [stage, ceili(infection / SYMPTOMS * 100.0)])
	if pain > 0:
		parts.append("통증 %d%%" % pain)
	if limp > 0:
		parts.append("절뚝임 %d%%" % limp)
	if state.analgesia > 0.0:
		parts.append("진통 %d초" % ceili(state.analgesia))
	if state.splint > 0.0:
		parts.append("부목 %d초" % ceili(state.splint))
	var injuries:=Wounds.report(life)
	if not injuries.is_empty():parts.append(injuries)
	if parts.size() == 1:
		parts.append("부상 없음")
	return " · ".join(parts)


## 이 기능이 없던 저장본과 빠진 값은 받는다. 모르는 키, 숫자가 아닌 값과 범위 밖의 값은 거부한다.
static func valid(life: Dictionary) -> bool:
	if not Wounds.valid(life):return false
	var medical: Variant = life.get("medical", {})
	if not medical is Dictionary:
		return false
	for key: Variant in medical:
		var value: Variant = medical[key]
		if not key is String or not LIMITS.has(key) or not (value is float or value is int):
			return false
		# NaN은 모든 비교가 거짓이라, 범위 밖인지가 아니라 범위 안인지를 묻는다.
		if not (value >= 0.0 and value <= LIMITS[key]):
			return false
	return true


static func _alive(actor, life: Dictionary) -> bool:
	return actor.health.is_alive() and not life.get("dead", false)


## 빠진 값을 0으로 채운 사본. 고친 뒤 life["medical"]에 통째로 넣는다.
static func _state(life: Dictionary) -> Dictionary:
	var saved: Dictionary = life.get("medical", {})
	var state := {}
	for key: String in LIMITS:
		state[key] = float(saved.get(key, 0.0))
	return state


static func _cleanse(state: Dictionary) -> String:
	var left: float = maxf(state.infection - CLEANSE, 0.0)
	state.infection = left
	return "감염이 남아 있다." if left > 0.0 else "상처가 깨끗하다."


## 쓸 이유가 없으면 그 까닭을, 써도 되면 빈 문자열을 돌려준다.
static func _refusal(actor, life: Dictionary, state: Dictionary, id: String) -> String:
	var bleeding: bool = life.get("bleeding", false)
	var infected: bool = state.infection > 0.0
	var hurting: bool = actor.pain > TRIVIAL
	var limping: bool = actor.limp > TRIVIAL or actor.fracture
	var weakened: bool = actor.health.current < actor.health.maximum
	match id:
		"disinfectant":
			if bleeding:
				return "지혈부터 해야 한다."
			if not infected:
				return "소독할 상처가 없다."
		"painkiller":
			if state.analgesia > 0.0:
				return "진통제 효과가 남아 있다."
			if not hurting:
				return "약을 먹을 만큼 아프지 않다."
		"splint":
			if state.splint > 0.0:
				return "이미 부목을 대고 있다."
			if not limping:
				return "부목을 댈 만큼 절지 않는다."
		"medkit":
			if not (bleeding or infected or hurting or limping or weakened):
				return "치료할 부상이 없다."
	return ""
