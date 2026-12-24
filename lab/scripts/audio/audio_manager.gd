extends Node
## 게임의 모든 소리를 맡는 오디오 관리자. 프로젝트 설정의 자동 로드 "AudioManager"로 올라간다.
## 다른 스크립트는 scripts/sfx.gd의 Sfx.play() / Sfx.play_at() / Sfx.manager()로 부른다.
##
## - 버스: Master 아래에 BGM, SFX, Ambience (default_bus_layout.tres. 없으면 여기서 만든다)
## - 효과음: 이벤트 이름("combat/shot")으로 부르면 그 폴더의 변형 중 하나를 골라(바로 앞에 낸 것은 피한다)
##   피치를 조금 바꿔서 낸다. 위치를 주면 3D 소리, 안 주면 위치 없는 소리(UI)
## - 소리 내는 노드는 미리 만들어 두고 돌려 쓰며, 같은 이벤트가 동시에 너무 많이 겹치지 않게 막는다
## - BGM과 환경음은 반복 재생하고, 바꿀 때 서서히 넘어간다
## - 버스 음량은 user://audio_settings.cfg에 저장한다

const PACK := "res://assets/audio/pack/"
const BUSES: Array[StringName] = [&"BGM", &"SFX", &"Ambience"]
## 저장된 값이 없을 때의 버스 음량 (0~1)
const DEFAULT_VOLUMES := {&"Master": 1.0, &"BGM": 0.3, &"SFX": 1.0, &"Ambience": 0.35}
## 이벤트 → [변형 개수(최대), 기본 음량(dB), 피치 변화 폭(±), 동시에 겹칠 수 있는 수]
## 실제 변형 수는 variation_count()가 파일을 세어 정한다 (01부터 이어서 있는 데까지)
const EVENTS := {
	&"weather/rain": [1, -12.0, 0.0, 1],
	&"weather/eaves": [1, -12.0, 0.0, 1],
	&"weather/thunder": [2, -11.0, 0.022, 1],
	&"field/kit": [2, -14.0, 0.05, 2],
	&"field/latch": [2, -14.0, 0.05, 2],
	&"field/cloth": [2, -15.0, 0.05, 2],
	&"field/tools": [2, -14.0, 0.055, 2],
	&"door/open": [1, -13.0, 0.026, 2],
	&"door/close": [1, -11.0, 0.026, 2],
	&"items/search": [3, -12.0, 0.03, 2],
	&"melee/pipe": [3, -6.0, 0.04, 3],
	&"melee/knife": [3, -7.0, 0.035, 3],
	&"melee/swing": [3, -14.0, 0.06, 2],
	&"melee/punch": [4, -6.5, 0.055, 3],
	&"melee/stomp": [4, -5.0, 0.045, 2],
	&"combat/blast": [1, -5.0, 0.04, 2],
	&"combat/shot": [4, -7.0, 0.04, 6],
	&"combat/empty": [4, -8.0, 0.05, 2],
	&"combat/casing": [4, -22.0, 0.08, 3],
	# 주차장용 효과음은 사운드 테스트에서 기존 shot, casing과 따로 비교한다.
	&"combat/raise": [2, -9.0, 0.025, 2],
	&"combat/report": [4, -4.0, 0.02, 6],
	&"combat/pass": [2, -11.0, 0.04, 3],
	&"combat/brass": [3, -23.0, 0.05, 4],
	&"weapon/mag_out": [3, -9.0, 0.05, 2],
	&"weapon/mag_in": [3, -9.0, 0.05, 2],
	&"weapon/charge": [3, -9.0, 0.05, 2],
	&"weapon/swap": [3, -9.0, 0.05, 2],
	&"movement/vault": [4, -9.0, 0.06, 2],
	&"movement/gear": [4, -22.0, 0.08, 3],
	&"character_hit/body": [4, -8.0, 0.06, 3],
	&"character_hit/armor": [4, -8.0, 0.06, 3],
	&"destruction/wood": [3, -5.0, 0.06, 4],
	&"destruction/glass": [3, -5.0, 0.06, 4],
	&"destruction/metal": [3, -5.0, 0.06, 4],
	&"ui/click": [2, -10.0, 0.0, 3],
	&"ui/select": [2, -10.0, 0.0, 3],
	&"ui/confirm": [2, -10.0, 0.0, 2],
	&"ui/cancel": [2, -10.0, 0.0, 2],
	&"ui/warning": [2, -10.0, 0.0, 2],
}
## 재질별 행동 소리 (pack/surface/<재질>/<행동>/). 이벤트 이름은 "surface/metal/walk" 꼴
const SURFACE_MATERIALS: Array[StringName] = [&"concrete", &"metal", &"wood", &"grass", &"sand", &"gravel"]
## 행동 → [변형 개수(최대), 기본 음량(dB), 피치 변화 폭(±), 동시에 겹칠 수 있는 수]
## 재질마다 변형 수가 다를 수 있다 (나무 슬라이드는 2개, 자갈 걷기는 4개). variation_count() 참고
const SURFACE_ACTIONS := {
	&"walk": [5, -13.0, 0.06, 4],
	&"run": [5, -9.0, 0.06, 4],
	&"land": [5, -6.0, 0.05, 2],
	&"slide": [5, -8.0, 0.04, 1],
	&"impact": [5, -8.0, 0.06, 5],
}
const BGM_TRACKS: Array[String] = ["menu", "combat", "intense"]
const AMBIENCE_TRACKS: Array[String] = ["indoor", "outdoor", "wind"]
## 3D 소리의 기준 거리. 듣는 쪽(카메라)이 16m 위에 있어서 크게 잡는다
const UNIT_SIZE := 32.0
const POOL_3D := 20
const POOL_FLAT := 8
const SILENT_DB := -60.0
## 끝날 때 믹서가 멈춘 소리를 정리하도록 기다리는 시간 (믹스 한 번은 보통 10~25ms)
const EXIT_MIX_WAIT_MS := 100

## 끄면 피치를 바꾸지 않는다 (사운드 테스트 화면에서 비교용)
var pitch_variation := true
## 음량 설정을 저장하는 파일
var settings_path := "user://audio_settings.cfg"
## 이벤트(또는 파일 경로)별로 낸 횟수
var counts := {}
## 이벤트별로 마지막에 낸 변형 번호 (1부터)
var last_variation := {}
## 마지막으로 낸 소리의 설명 (사운드 테스트 화면 표시용)
var last_played := ""
## 마지막으로 낸 소리의 피치
var last_pitch := 1.0
var current_bgm := ""
var current_ambience := ""

var _random := RandomNumberGenerator.new()
var _cache := {}
## 이벤트 → 실제 변형 수 (variation_count가 한 번 세어 둔 값)
var _variation_counts := {}
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_flat: Array[AudioStreamPlayer] = []
var _next_3d := 0
var _next_flat := 0
var _music: Array[AudioStreamPlayer] = []
var _air: Array[AudioStreamPlayer] = []
var _volumes := {}
## 진행 중인 BGM, 환경음 페이드 (&"bgm", &"ambience" → Tween)
var _fades := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_buses()
	for i in POOL_3D:
		var speaker := AudioStreamPlayer3D.new()
		speaker.bus = &"SFX"
		speaker.unit_size = UNIT_SIZE
		add_child(speaker)
		_pool_3d.append(speaker)
	for i in POOL_FLAT:
		var speaker := AudioStreamPlayer.new()
		speaker.bus = &"SFX"
		add_child(speaker)
		_pool_flat.append(speaker)
	for i in 2:
		_music.append(_looping_player(&"BGM"))
		_air.append(_looping_player(&"Ambience"))
	for bus in DEFAULT_VOLUMES:
		set_volume(bus, DEFAULT_VOLUMES[bus], false)
	load_settings()


## 게임이 끝날 때(자동 로드는 씬보다 늦게 트리에서 나간다) 재생을 멈추고 믹서 스레드를 잠깐 기다린다.
## stop()은 멈추라는 표시만 하고, 재생 객체는 믹서가 다음 믹스에서 놓아준다. 기다리지 않고 끝나면
## 재생 중이던 BGM의 AudioStreamPlaybackWAV가 새는 것으로 남는다.
## --quit-after처럼 종료 알림 없이 끝나는 경우도 있어서 await가 아니라 여기서 바로 기다린다
func _exit_tree() -> void:
	_stop_fade(&"bgm")
	_stop_fade(&"ambience")
	_stop_all(_music)
	_stop_all(_air)
	_stop_all(_pool_flat)
	for speaker in _pool_3d:
		speaker.stop()
	OS.delay_msec(EXIT_MIX_WAIT_MS)


func _ensure_buses() -> void:
	for bus in BUSES:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, &"Master")


func _looping_player(bus: StringName) -> AudioStreamPlayer:
	var speaker := AudioStreamPlayer.new()
	speaker.bus = bus
	speaker.volume_db = SILENT_DB
	add_child(speaker)
	return speaker


# ------------------------------------------------------------------ 효과음

## 이벤트의 변형 파일 경로 (number는 1부터)
func variation_path(event: StringName, number: int) -> String:
	return "%s%s/%02d.wav" % [PACK, event, number]


## 이벤트의 실제 변형 수: 01.wav부터 번호가 이어서 있는 데까지 센다 (표에 적힌 수를 넘지 않는다).
## 소리를 골라 넣다 보면 재질마다 쓸 만한 변형의 수가 달라서, 표의 수를 그대로 믿지 않고 파일을 센다
func variation_count(event: StringName) -> int:
	if not _variation_counts.has(event):
		var spec := event_spec(event)
		var total := 0
		if not spec.is_empty():
			for number in range(1, int(spec[0]) + 1):
				if not ResourceLoader.exists(variation_path(event, number)):
					break
				total = number
		_variation_counts[event] = total
	return _variation_counts[event]


## 이벤트 소리를 낸다. at에 Vector3를 주면 그 자리에서 나는 3D 소리, null이면 위치 없는 소리.
## variation을 주면(1부터) 그 변형을 고정해서 낸다. 낸 변형 번호를 돌려주고, 못 냈으면 0.
func play(event: StringName, at: Variant = null, volume_db := 0.0, variation := 0) -> int:
	var spec := event_spec(event)
	if spec.is_empty():
		push_warning("AudioManager: 모르는 소리 이벤트 %s" % event)
		return 0
	if _playing(event) >= int(spec[3]):
		return 0
	var voice := pick(event, volume_db, variation)
	if voice.is_empty():
		return 0
	_emit(voice["stream"], event, at, voice["volume_db"], voice["pitch"])
	return voice["number"]


## 이벤트의 변형 하나를 골라 {stream, volume_db, pitch, number}로 돌려준다 (횟수와 마지막 변형도 기록한다).
## 소리를 직접 들고 다니는 쪽이 쓴다: 슬라이드 마찰음처럼 캐릭터를 따라가다가 중간에 멈춰야 하는 소리
## (scripts/audio/sustained_sound.gd). 겹침 한도는 보지 않는다. 모르는 이벤트거나 파일이 없으면 빈 사전
func pick(event: StringName, volume_db := 0.0, variation := 0) -> Dictionary:
	var spec := event_spec(event)
	if spec.is_empty():
		return {}
	var total := variation_count(event)
	if total == 0 or variation > total:
		return {}
	var number := variation
	if number <= 0:
		# 바로 앞에 낸 변형은 피한다
		number = _random.randi_range(1, total)
		if total > 1 and number == int(last_variation.get(event, 0)):
			number = number % total + 1
	var stream := _stream(variation_path(event, number))
	if stream == null:
		return {}
	var pitch := 1.0 + (_random.randf_range(-float(spec[2]), float(spec[2])) if pitch_variation else 0.0)
	last_pitch = pitch
	last_variation[event] = number
	counts[event] = int(counts.get(event, 0)) + 1
	last_played = "%s/%02d.wav   pitch %.2f   %.0f dB" % [event, number, pitch, float(spec[1]) + volume_db]
	return {"stream": stream, "volume_db": float(spec[1]) + volume_db, "pitch": pitch, "number": number}


## 재질별 행동 소리를 낸다. action: walk, run, land, slide, impact. 모르는 재질은 콘크리트로 낸다
func play_surface(action: StringName, material: StringName, at: Variant = null, volume_db := 0.0, variation := 0) -> int:
	if material not in SURFACE_MATERIALS:
		material = &"concrete"
	return play(surface_event(material, action), at, volume_db, variation)


## 재질별 행동 소리의 변형 하나를 골라 받는다 (pick 참고)
func pick_surface(action: StringName, material: StringName, volume_db := 0.0) -> Dictionary:
	if material not in SURFACE_MATERIALS:
		material = &"concrete"
	return pick(surface_event(material, action), volume_db)


func surface_event(material: StringName, action: StringName) -> StringName:
	return StringName("surface/%s/%s" % [material, action])


## 이벤트의 설정 [변형 개수, 기본 음량, 피치 폭, 겹침 한도]. 모르는 이벤트면 빈 배열
func event_spec(event: StringName) -> Array:
	if EVENTS.has(event):
		return EVENTS[event]
	var parts := String(event).split("/")
	if parts.size() == 3 and parts[0] == "surface" and StringName(parts[1]) in SURFACE_MATERIALS and SURFACE_ACTIONS.has(StringName(parts[2])):
		return SURFACE_ACTIONS[StringName(parts[2])]
	return []


## 모든 이벤트 이름 (일반 이벤트 다음에 재질별 이벤트)
func all_events() -> Array[StringName]:
	var names: Array[StringName] = []
	for event: StringName in EVENTS:
		names.append(event)
	for material in SURFACE_MATERIALS:
		for action: StringName in SURFACE_ACTIONS:
			names.append(surface_event(material, action))
	return names


## 팩에 없는 낱개 파일을 낸다 (폭발, 발소리 등). 냈으면 true
func play_file(path: String, at: Variant = null, volume_db := 0.0, pitch_range := 0.07) -> bool:
	var stream := _stream(path)
	if stream == null:
		return false
	var pitch := 1.0 + (_random.randf_range(-pitch_range, pitch_range) if pitch_variation else 0.0)
	_emit(stream, StringName(path), at, volume_db, pitch)
	counts[path] = int(counts.get(path, 0)) + 1
	last_played = "%s   pitch %.2f   %.0f dB" % [path.get_file(), pitch, volume_db]
	return true


func _stream(path: String) -> AudioStream:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]


func _playing(event: StringName) -> int:
	var total := 0
	for speaker in _pool_3d:
		if speaker.playing and speaker.get_meta(&"event", &"") == event:
			total += 1
	for speaker in _pool_flat:
		if speaker.playing and speaker.get_meta(&"event", &"") == event:
			total += 1
	return total


func _emit(stream: AudioStream, event: StringName, at: Variant, volume_db: float, pitch: float) -> void:
	if at is Vector3:
		var speaker := _free_3d()
		speaker.stream = stream
		speaker.volume_db = volume_db
		speaker.pitch_scale = pitch
		speaker.set_meta(&"event", event)
		speaker.global_position = at
		speaker.play()
	else:
		var speaker := _free_flat()
		speaker.stream = stream
		speaker.volume_db = volume_db
		speaker.pitch_scale = pitch
		speaker.set_meta(&"event", event)
		speaker.play()


## 쉬고 있는 노드를 고른다. 다 쓰는 중이면 가장 오래된 것을 끊고 쓴다
func _free_3d() -> AudioStreamPlayer3D:
	for i in _pool_3d.size():
		var speaker := _pool_3d[(_next_3d + i) % _pool_3d.size()]
		if not speaker.playing:
			_next_3d = (_next_3d + i + 1) % _pool_3d.size()
			return speaker
	_next_3d = (_next_3d + 1) % _pool_3d.size()
	return _pool_3d[_next_3d]


func _free_flat() -> AudioStreamPlayer:
	for i in _pool_flat.size():
		var speaker := _pool_flat[(_next_flat + i) % _pool_flat.size()]
		if not speaker.playing:
			_next_flat = (_next_flat + i + 1) % _pool_flat.size()
			return speaker
	_next_flat = (_next_flat + 1) % _pool_flat.size()
	return _pool_flat[_next_flat]


# ------------------------------------------------------------------ BGM과 환경음

## BGM을 바꾼다 ("menu", "combat", "intense"). 지금 곡은 서서히 줄고 새 곡이 서서히 커진다
func play_bgm(track: String, fade := 1.5) -> void:
	if track == current_bgm:
		return
	if _crossfade(_music, PACK + "bgm/%s.wav" % track, fade, &"bgm"):
		current_bgm = track


func stop_bgm(fade := 1.0) -> void:
	_fade_out(_music, fade, &"bgm")
	current_bgm = ""


## 환경음을 바꾼다 ("indoor", "outdoor", "wind")
func play_ambience(track: String, fade := 2.0) -> void:
	if track == current_ambience:
		return
	if _crossfade(_air, PACK + "ambience/%s.wav" % track, fade, &"ambience"):
		current_ambience = track


func stop_ambience(fade := 1.5) -> void:
	_fade_out(_air, fade, &"ambience")
	current_ambience = ""


## 지금 BGM이 실제로 재생 중인지 (테스트용)
func is_bgm_playing() -> bool:
	return _music.any(func(speaker: AudioStreamPlayer) -> bool: return speaker.playing)


func _crossfade(pair: Array[AudioStreamPlayer], path: String, fade: float, key: StringName) -> bool:
	var stream := _stream(path)
	if stream == null:
		return false
	if stream is AudioStreamWAV and stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = int(stream.get_length() * stream.mix_rate)
	_stop_fade(key)
	# 더 조용한 쪽을 새 곡에 쓴다
	var incoming := pair[0] if pair[0].volume_db <= pair[1].volume_db else pair[1]
	var outgoing := pair[1] if incoming == pair[0] else pair[0]
	incoming.stream = stream
	incoming.volume_db = SILENT_DB
	incoming.play()
	var tween := create_tween().set_parallel(true)
	_fades[key] = tween
	tween.tween_property(incoming, "volume_db", 0.0, maxf(fade, 0.01))
	if outgoing.playing:
		tween.tween_property(outgoing, "volume_db", SILENT_DB, maxf(fade, 0.01))
		tween.chain().tween_callback(outgoing.stop)
	return true


func _fade_out(pair: Array[AudioStreamPlayer], fade: float, key: StringName) -> void:
	_stop_fade(key)
	var tween: Tween = null
	for speaker in pair:
		if speaker.playing:
			if tween == null:
				tween = create_tween().set_parallel(true)
				_fades[key] = tween
			tween.tween_property(speaker, "volume_db", SILENT_DB, maxf(fade, 0.01))
	if tween != null:
		tween.chain().tween_callback(_stop_all.bind(pair))


func _stop_all(pair: Array[AudioStreamPlayer]) -> void:
	for speaker in pair:
		speaker.stop()


## 진행 중인 페이드를 끊는다. 곡을 빠르게 잇달아 바꾸면 앞의 페이드가 뒤의 페이드와 음량을 두고 다투다가,
## 끝나면서 새 곡을 멈춰 버리기 때문이다
func _stop_fade(key: StringName) -> void:
	var running: Tween = _fades.get(key)
	if running != null and running.is_valid():
		running.kill()
	_fades.erase(key)


# ------------------------------------------------------------------ 음량 설정

## 버스 음량을 정한다 (0~1). save를 끄면 파일에 쓰지 않는다
func set_volume(bus: StringName, linear: float, save := true) -> void:
	var index := AudioServer.get_bus_index(bus)
	if index == -1:
		return
	linear = clampf(linear, 0.0, 1.0)
	_volumes[bus] = linear
	AudioServer.set_bus_mute(index, linear <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.001)))
	if save:
		save_settings()


func get_volume(bus: StringName) -> float:
	return float(_volumes.get(bus, 1.0))


func save_settings() -> void:
	var file := ConfigFile.new()
	for bus in _volumes:
		file.set_value("volume", String(bus), _volumes[bus])
	file.save(settings_path)


func load_settings() -> void:
	var file := ConfigFile.new()
	if file.load(settings_path) != OK:
		return
	for bus in DEFAULT_VOLUMES:
		if file.has_section_key("volume", String(bus)):
			set_volume(bus, float(file.get_value("volume", String(bus))), false)
