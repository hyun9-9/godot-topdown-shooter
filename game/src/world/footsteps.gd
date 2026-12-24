extends Node3D
## 103동 노면에 발이 닿은 소리. 순찰병의 청각과 별개로 같은 걸음 신호를 재생한다.

signal stepped(at: Vector3, running: bool)

const Character := preload("res://src/character/character.gd")
const ShotFX := preload("res://assets/combat/shot_fx.gd")
const Surface := preload("res://src/audio/surface.gd")
const PATH := "res://assets/audio/pack/surface/%s/%s/%02d.wav"
const MATERIALS: Array[StringName] = [&"concrete", &"metal", &"wood", &"grass", &"gravel", &"sand"]

## 이 발소리만 키우거나 줄이는 값(dB). 순찰병 소리의 균형을 맞출 때 쓴다.
var gain_db := 0.0
## 확인용: 마지막 걸음의 재질과 지금까지 낸 걸음 수
var last_material := &""
var steps := 0

# 재질별 소리 묶음. 발소리 노드마다 따로 두어 각자 직전에 낸 소리를 피한다.
var _walk: Dictionary[StringName, AudioStreamRandomizer] = {}
var _run: Dictionary[StringName, AudioStreamRandomizer] = {}
var _voices: Array[AudioStreamPlayer3D] = []
var _next := 0
var _pitch := RandomNumberGenerator.new()


func _ready() -> void:
	for material in MATERIALS:
		# 자갈 걷기만 녹음이 네 개다.
		_walk[material] = _load_bank(material, "walk", 4 if material == &"gravel" else 5)
		_run[material] = _load_bank(material, "run", 5)
	# 한 걸음의 꼬리가 다음 걸음과 겹칠 수 있다. 교대로 쓰고 소리는 디딘 위치에 둔다.
	for i in 2:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = &"SFX"
		voice.unit_size = 2.0
		voice.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
		voice.tree_exiting.connect(voice.stop)
		add_child(voice)
		_voices.append(voice)


## 물리 프레임 안에서 부른다. material을 주면 그 재질로, 비우면 발밑을 훑어 정한다.
func play_step(origin: Vector3, radius: float, material: StringName = &"") -> void:
	if not is_inside_tree():
		return
	ShotFX.prepare_audio_shutdown(get_tree().root)
	if material == &"":
		material = Surface.at(get_world_3d().direct_space_state, origin)
	# 소리 팩에 없는 이름이면 콘크리트로 낸다.
	if not _walk.has(material):
		material = Surface.DEFAULT
	last_material = material
	steps += 1
	var voice := _voices[_next]
	_next = (_next + 1) % _voices.size()
	voice.stop()
	voice.global_position = origin
	var running := radius >= Character.RUN_RADIUS
	voice.stream = _run[material] if running else _walk[material]
	var gain := -13.0
	if running:
		gain = -9.0
	elif radius <= Character.CROUCH_RADIUS:
		gain = -21.0
	gain += gain_db
	voice.volume_db = gain
	voice.max_db = gain
	# 같은 녹음도 걸음마다 음높이가 조금씩 다르게 들린다.
	voice.pitch_scale = _pitch.randf_range(0.97, 1.03)
	voice.play()
	stepped.emit(origin, running)


func reset() -> void:
	for voice in _voices:
		voice.stop()
	_next = 0
	last_material = &""
	steps = 0


## 한 재질의 걷기 또는 뛰기 녹음 묶음. 같은 녹음을 연달아 고르지 않는다.
func _load_bank(material: StringName, gait: String, count: int) -> AudioStreamRandomizer:
	var bank := AudioStreamRandomizer.new()
	bank.playback_mode = AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS
	for i in range(1, count + 1):
		bank.add_stream(-1, load(PATH % [material, gait, i]))
	return bank
