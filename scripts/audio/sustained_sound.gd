extends Node3D
## 캐릭터가 들고 다니는 지속음 (슬라이드 마찰음). 한 번 내고 잊는 효과음과 달리 소리가 나는 동안
## 자리를 옮길 수 있고, 다른 소리로 짧게 겹쳐 넘기거나(바닥 재질이 바뀔 때) 중간에 서서히 멈출 수 있다.
## 재생기 두 개를 번갈아 쓴다. 낼 소리(스트림, 음량, 피치)는 오디오 관리자의 pick()이 골라 준 것을 받는다.
## 이 노드의 global_position을 옮기면 소리도 따라간다.
## 재생 위치는 오디오 서버에 묻지 않고 게임 시간으로 직접 센다 (start부터 흐른 시간 x 피치).

const SILENT := 0.001

## 0~1. 소리 전체에 곱하는 크기 (슬라이드가 벽에 막혀 느려지면 줄인다)
var gain := 1.0
## 시작한 횟수, 다른 소리로 넘긴 횟수, 멈춘 횟수 (테스트용)
var starts := 0
var swaps := 0
var stops := 0

var _voices: Array[AudioStreamPlayer3D] = []
var _levels: Array[float] = [0.0, 0.0]      # 지금 크기 (0~1)
var _targets: Array[float] = [0.0, 0.0]     # 가려는 크기
var _rates: Array[float] = [0.0, 0.0]       # 초당 변하는 양
var _bases: Array[float] = [0.0, 0.0]       # 기본 음량 (dB)
var _active := 0
var _engaged := false           # start부터 stop까지
var _clock := 0.0               # 지금 소리의 재생 위치 (초)


func _init(bus: StringName = &"SFX", unit_size := 32.0) -> void:
	for i in 2:
		var voice := AudioStreamPlayer3D.new()
		voice.bus = bus
		voice.unit_size = unit_size
		add_child(voice)
		_voices.append(voice)


## 소리를 처음부터 낸다. 나고 있던 소리가 있으면 짧게 줄이며 끊는다
func start(stream: AudioStream, volume_db := 0.0, pitch := 1.0) -> void:
	_fade(_active, 0.03)
	_active = 1 - _active
	_engaged = true
	_clock = 0.0
	_begin(_active, stream, volume_db, pitch, 0.0, 0.0)
	starts += 1


## 나고 있는 소리를 같은 재생 위치에서 다른 소리로 넘긴다 (crossfade 초 동안 겹친다). 나고 있지 않으면 아무것도 하지 않는다
func swap(stream: AudioStream, volume_db := 0.0, pitch := 1.0, crossfade := 0.06) -> void:
	if not is_playing():
		return
	_fade(_active, crossfade)
	_active = 1 - _active
	_begin(_active, stream, volume_db, pitch, _clock, crossfade)
	swaps += 1


## fade 초 동안 줄이며 멈춘다
func stop(fade := 0.1) -> void:
	if is_playing():
		stops += 1
	_engaged = false
	for i in 2:
		_fade(i, fade)


## 소리를 내는 중인지: start 뒤부터 stop 전까지 (멈추려고 줄이는 중이면 false. 음원이 끝까지 다 나서 조용해도 true)
func is_playing() -> bool:
	return _engaged


## 완전히 조용한지 (줄이며 멈추는 것까지 끝났는지)
func is_silent() -> bool:
	return not _voices[0].playing and not _voices[1].playing


## 지금 나는 소리의 재생 위치 (초)
func playback_position() -> float:
	return _clock


func _begin(index: int, stream: AudioStream, volume_db: float, pitch: float, from: float, fade_in: float) -> void:
	var voice := _voices[index]
	voice.stop()
	_bases[index] = volume_db
	_targets[index] = 1.0
	_levels[index] = 0.0 if fade_in > 0.0 else 1.0
	_rates[index] = 1.0 / maxf(fade_in, 0.001)
	if stream == null or from >= stream.get_length():
		return                  # 넘겨받을 자리가 이미 소리의 끝이면 낼 것이 없다
	voice.stream = stream
	voice.pitch_scale = pitch
	voice.volume_db = volume_db + linear_to_db(maxf(_levels[index] * gain, SILENT))
	voice.play(from)


func _fade(index: int, time: float) -> void:
	_targets[index] = 0.0
	_rates[index] = 1.0 / maxf(time, 0.001)


func _process(delta: float) -> void:
	if _engaged:
		_clock += delta * _voices[_active].pitch_scale
	for i in 2:
		var voice := _voices[i]
		if not voice.playing:
			continue
		_levels[i] = move_toward(_levels[i], _targets[i], _rates[i] * delta)
		if _targets[i] <= 0.0 and _levels[i] <= 0.0:
			voice.stop()
			continue
		voice.volume_db = _bases[i] + linear_to_db(maxf(_levels[i] * gain, SILENT))
