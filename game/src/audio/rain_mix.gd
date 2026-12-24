extends Node
## 노출된 도로와 지붕 아래의 빗소리를 서로 다른 음원으로 잇는다.
const Wet := preload("res://assets/audio/pack/weather/rain/01.wav")
const Shelter := preload("res://assets/audio/pack/weather/eaves/01.wav")
var voices: Array[AudioStreamPlayer] = []
var exposure := 1.0
var amount := 0.0
var onset := false

func _ready() -> void:
	for source: AudioStreamWAV in [Wet,Shelter]:
		var clip: AudioStreamWAV = source.duplicate()
		clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
		clip.loop_begin = 0
		clip.loop_end = roundi(source.get_length()*source.mix_rate)-1
		var voice := AudioStreamPlayer.new()
		voice.stream = clip
		voice.bus = &"Ambience"
		voice.volume_linear = 0.0
		add_child(voice)
		voices.append(voice)

func blend(rain: float, wind: float, inside: bool, doorway: bool, seconds: float) -> void:
	var level := (0.15 if doorway else 0.018) if inside else 1.0
	exposure = move_toward(exposure,level,seconds*1.9)
	amount = move_toward(amount,clampf(rain,0,1),seconds*0.72)
	if amount <= 0.00001:
		if onset: stop()
		return
	if not onset:
		onset = true
		for voice in voices:
			voice.play()
	voices[0].volume_linear = amount*(0.42+0.16*wind)*sqrt(exposure)
	voices[1].volume_linear = amount*0.29*sqrt(1.0-exposure)

func thunder(strength: float) -> void:
	if onset and is_inside_tree():
		get_parent().play(&"weather/thunder",null,linear_to_db(clampf(strength,0.15,1.0)) - (1.0-exposure)*6.0)

func stop() -> void:
	for voice in voices:
		voice.stop()
		voice.volume_linear = 0.0
	onset = false
	amount = 0.0

func _exit_tree() -> void:
	stop()
