extends Node
## 로컬 인물 한 명의 호흡. 이동 판정 직후 흉곽과 같은 주기로 재생한다.
## 소리만 재생하며 적의 청각이나 전역 난수에는 관여하지 않는다.

## 들숨(true) 또는 날숨(false)이 시작될 때 발생한다.
signal pulse(inhaling: bool)

const Character := preload("res://src/character/character.gd")
const PATH_FORMAT := "res://assets/audio/breath/%s/%s_%02d.wav"
const SEXES: Array[String] = ["male", "female"]
const KINDS: Array[String] = ["in", "out"]
const VARIATIONS := 3

const QUIET_LOAD := 0.14
const EXHALE_PHASE := 0.42
const MIN_DB := -34.0
const INHALE_MAX_DB := -17.0
const EXHALE_MAX_DB := -12.0
const PITCH_SPREAD := 0.03

var subject: Character
var _streams: Dictionary[String, AudioStream] = {}
var _rng := RandomNumberGenerator.new()
var _inhale_player: AudioStreamPlayer
var _exhale_player: AudioStreamPlayer
var _last_inhale := 0
var _last_exhale := 0
var _sex := ""
var _prev_phase := -1.0  # 음수면 아직 기준 위상이 없다는 뜻


func _init() -> void:
	_inhale_player = _make_player()
	_exhale_player = _make_player()
	_rng.randomize()
	_last_inhale = _rng.randi_range(1, VARIATIONS)
	_last_exhale = _rng.randi_range(1, VARIATIONS)


func _ready() -> void:
	process_physics_priority = 1
	subject.stamina_reset.connect(reset)
	# 고정된 12개 파일을 한 번만 불러온다.
	for sex in SEXES:
		for kind in KINDS:
			for number in range(1, VARIATIONS + 1):
				var path := PATH_FORMAT % [sex, kind, number]
				_streams[path] = load(path) as AudioStream


## 마지막 날숨과 같은 프레임에 종료해도 재생 참조가 믹서에 남지 않게 한다.
func _exit_tree() -> void:
	reset()
	_inhale_player.stream = null
	_exhale_player.stream = null
	_streams.clear()


func _physics_process(_delta: float) -> void:
	tick(subject.breath_load, subject.breath_phase, subject.get_node("Model").current_sex, subject.health.is_alive())


func tick(load_amount: float, phase: float, sex: String, alive: bool) -> void:
	if not alive:
		if _prev_phase >= 0.0:
			reset()
		return
	if sex != _sex:
		reset()
		_sex = sex

	var prev := _prev_phase
	_prev_phase = phase
	# 초기화 직후 첫 틱은 기준 위상만 기록한다.
	# 조용한 동안에도 위상은 계속 추적해 뒤늦은 오발동을 막는다.
	if prev < 0.0 or load_amount < QUIET_LOAD or not SEXES.has(sex):
		return

	if phase < prev:  # 톱니파가 되감기면 들숨
		_breathe(true, load_amount)
	elif prev < EXHALE_PHASE and phase >= EXHALE_PHASE:
		_breathe(false, load_amount)


## 재생 중인 숨을 멈추고 위상 기준을 지운다.
func reset() -> void:
	_prev_phase = -1.0
	# stop()은 엔진이 짧게 페이드아웃하므로 딸깍 소리가 나지 않는다.
	_inhale_player.stop()
	_exhale_player.stop()


func _breathe(inhaling: bool, load_amount: float) -> void:
	var player := _inhale_player if inhaling else _exhale_player
	var number := _next_variation(_last_inhale if inhaling else _last_exhale)
	if inhaling:
		_last_inhale = number
	else:
		_last_exhale = number

	var effort := clampf(inverse_lerp(QUIET_LOAD, 1.0, load_amount), 0.0, 1.0)
	player.stream = _streams.get(PATH_FORMAT % [_sex, "in" if inhaling else "out", number])
	player.volume_db = lerpf(MIN_DB, INHALE_MAX_DB if inhaling else EXHALE_MAX_DB, effort)
	player.pitch_scale = _rng.randf_range(1.0 - PITCH_SPREAD, 1.0 + PITCH_SPREAD)
	player.play()
	pulse.emit(inhaling)


## 직전 번호를 제외한 1..VARIATIONS 중 하나를 고른다.
func _next_variation(last: int) -> int:
	return (last - 1 + _rng.randi_range(1, VARIATIONS - 1)) % VARIATIONS + 1


func _make_player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = &"SFX"
	add_child(player)
	return player
