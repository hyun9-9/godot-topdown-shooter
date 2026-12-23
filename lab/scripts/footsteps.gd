extends Node
## 발소리와 몸에서 나는 소리. Player 노드의 자식으로 둔다.
## - 걸음: 걸음 주기(Character의 cadence, 초당 사이클)에 맞춰 한 사이클에 두 번. 밟고 있는 바닥의 재질에 따라 소리가 달라지고,
##   달리기부터는 달리는 소리와 장비 소리가 난다
## - 슬라이드: 캐릭터가 들고 다니는 전용 재생기(scripts/audio/sustained_sound.gd)로 마찰음을 낸다. 소리가 캐릭터를 따라가고,
##   미끄러지는 바닥의 재질이 바뀌면 그 재질의 소리로 넘어가고, 벽에 막혀 느려지면 작아지고, 슬라이드가 끝나면 짧게 줄이며 멈춘다
## - 장애물을 넘을 때 부딪히는 소리, 넘고 내려설 때 착지 소리

const Sfx := preload("res://scripts/sfx.gd")
const Surface := preload("res://scripts/audio/surface.gd")
const SustainedSound := preload("res://scripts/audio/sustained_sound.gd")
## 슬라이드 음원에서 마찰음이 이어지는 길이(초). 그 뒤는 사라지는 꼬리다.
## assets/audio/pack/surface/generate_slide.py의 BODY와 같아야 한다
const SLIDE_SOUND_BODY := 0.96

## 발소리의 기본 음량에 더하는 값 (dB)
@export var volume_db := 0.0
## 앉아 걸을 때 더 줄이는 양 (dB)
@export var crouch_quiet_db := -8.0
## 이 속도(m/s)부터 달리는 발소리와 장비 소리가 난다 (달리기와 질주)
@export var gear_from_speed := 4.5
## 장비 소리(movement/gear)의 기본 음량에 더하는 값 (dB)
@export var gear_volume_db := 0.0
@export_group("Slide")
## 슬라이드 마찰음의 기본 음량에 더하는 값 (dB)
@export var slide_volume_db := 0.0
## 슬라이드가 끝났을 때 마찰음이 사라지는 시간 (초)
@export var slide_fade_out := 0.1
## 미끄러지는 바닥의 재질이 바뀔 때 두 재질의 소리가 겹치는 시간 (초)
@export var slide_crossfade := 0.06

## 지금까지 낸 걸음 수 (테스트와 디버그용)
var steps := 0
## 장비 소리가 난 횟수
var rattles := 0
## 마지막 걸음에서 밟은 바닥의 재질
var last_material := &""
## 슬라이드 마찰음 재생기
var slide_sound: SustainedSound
## 지금(또는 마지막) 슬라이드 마찰음의 재질
var slide_material := &""

var _phase := 0.5
var _was_vaulting := false
var _slide_time := 0.0
var _slide_rate := 1.0

@onready var _player: CharacterBody3D = get_parent()
@onready var _character: Node = _player.get_node("Character")


func _ready() -> void:
	slide_sound = SustainedSound.new(&"SFX", Sfx.ManagerScript.UNIT_SIZE)
	slide_sound.name = "SlideSound"
	add_child(slide_sound)
	_player.vault_started.connect(func(_duration: float) -> void: Sfx.play(self, &"movement/vault", _player.global_position))
	_player.slide_started.connect(_on_slide_started)
	_player.slide_ended.connect(func() -> void: slide_sound.stop(slide_fade_out))


## 지금 발밑 바닥의 재질
func _floor() -> StringName:
	return Surface.under(_player, _player.global_position + Vector3.UP * 0.5)


func _on_slide_started(duration: float) -> void:
	slide_material = _floor()
	var voice := Sfx.pick_surface(self, &"slide", slide_material, slide_volume_db)
	if voice.is_empty():
		return
	# 슬라이드 시간을 기본값과 다르게 조정해 두었으면, 소리가 줄어드는 길이를 그 시간에 맞춘다 (조금 빠르거나 느리게 튼다)
	_slide_rate = clampf(SLIDE_SOUND_BODY / maxf(duration, 0.1), 0.8, 1.25)
	_slide_time = 0.0
	slide_sound.gain = 1.0
	slide_sound.global_position = _player.global_position
	slide_sound.start(voice["stream"], voice["volume_db"], float(voice["pitch"]) * _slide_rate)


## 슬라이드 중: 소리를 캐릭터 자리로 옮기고, 속도와 바닥 재질을 따라간다
func _follow_slide(delta: float) -> void:
	slide_sound.global_position = _player.global_position
	_slide_time += delta
	# 벽에 막혀 덜 미끄러지면 그만큼 작게 (실제 속도 / 지금쯤 나야 할 속도)
	var expected: float = maxf(_player.slide_start_speed - _player.slide_deceleration * _slide_time, 0.1)
	var target := clampf(_player.get_horizontal_speed() / expected, 0.0, 1.0)
	slide_sound.gain = move_toward(slide_sound.gain, target, delta * 8.0)
	# 다른 재질 위로 넘어가면 그 재질의 마찰음으로 넘긴다
	var ground := _floor()
	if ground != slide_material:
		slide_material = ground
		if slide_sound.is_playing():
			var voice := Sfx.pick_surface(self, &"slide", ground, slide_volume_db)
			if not voice.is_empty():
				slide_sound.swap(voice["stream"], voice["volume_db"], float(voice["pitch"]) * _slide_rate, slide_crossfade)


func _physics_process(delta: float) -> void:
	if _player.is_sliding:
		_follow_slide(delta)
	elif slide_sound.is_playing():
		slide_sound.stop(slide_fade_out)        # 신호 없이 슬라이드가 끝난 경우 (리셋 등)

	# 넘고 내려서는 순간의 착지 소리
	if _was_vaulting and not _player.is_vaulting:
		Sfx.play_surface(self, &"land", _floor(), _player.global_position)
	_was_vaulting = _player.is_vaulting

	var speed: float = _player.get_horizontal_speed()
	if speed < 0.5 or not _player.is_on_floor() or _player.is_sliding or _player.is_vaulting:
		_phase = 0.5              # 다시 걷기 시작하면 반 걸음 뒤에 첫 소리가 난다
		return
	_phase += float(_character.cadence) * 2.0 * delta
	if _phase >= 1.0:
		_phase -= 1.0
		steps += 1
		last_material = _floor()
		var running := speed >= gear_from_speed
		var quiet: float = crouch_quiet_db * float(_player.posture)
		Sfx.play_surface(self, &"run" if running else &"walk", last_material, _player.global_position, volume_db + quiet)
		if running:
			rattles += 1
			Sfx.play(self, &"movement/gear", _player.global_position, gear_volume_db)
