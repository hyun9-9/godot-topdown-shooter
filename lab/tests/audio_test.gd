extends "res://tests/move_test.gd"
## 사운드 시스템 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 버스, 소리 팩 파일, 변형 고르기와 피치, 동시 재생 제한, BGM·환경음 전환, 음량 저장,
## 게임 동작과 소리의 연결, 슬라이드 마찰음(따라가기, 재질 전환, 멈춤), 사운드 테스트 화면을 확인한다. (소리가 실제로 들리는지는 확인하지 못한다)

const Sfx := preload("res://scripts/sfx.gd")

var mixer: Node


func _count(event: StringName) -> int:
	return int(mixer.counts.get(event, 0))


func _tap(action: String) -> void:
	Input.action_press(action)
	await _steps(2)
	Input.action_release(action)
	await _steps(2)


func _run() -> void:
	await process_frame
	mixer = root.get_node_or_null("AudioManager")
	var buses_ok := mixer != null
	for bus in [&"BGM", &"SFX", &"Ambience"]:
		var index := AudioServer.get_bus_index(bus)
		buses_ok = buses_ok and index > 0 and AudioServer.get_bus_send(index) == &"Master"
	_check("audio manager and buses", buses_ok, "%d buses" % AudioServer.bus_count)
	if mixer == null:
		quit(1)
		return
	mixer.settings_path = "user://audio_test_settings.cfg"

	# 1) 소리 팩: 이벤트마다 변형 파일이 하나 이상 있고 모두 읽힌다. 변형 수는 파일을 세어 정한다
	var files := 0
	var missing := 0
	for event: StringName in mixer.all_events():
		if mixer.variation_count(event) == 0:
			missing += 1
		for number in range(1, mixer.variation_count(event) + 1):
			files += 1
			if not (load(mixer.variation_path(event, number)) is AudioStream):
				missing += 1
	for track in mixer.BGM_TRACKS:
		files += 1
		missing += 0 if ResourceLoader.exists(mixer.PACK + "bgm/%s.wav" % track) else 1
	for track in mixer.AMBIENCE_TRACKS:
		files += 1
		missing += 0 if ResourceLoader.exists(mixer.PACK + "ambience/%s.wav" % track) else 1
	_check("sound pack files", files == 256 and missing == 0, "%d files, %d missing" % [files, missing])
	_check("weather and field", mixer.variation_count(&"weather/thunder") == 2 and mixer.variation_count(&"field/latch") == 2 and mixer.variation_count(&"field/tools") == 2,"thunder, latches, tools")
	_check("melee and blast", mixer.variation_count(&"melee/punch") == 4 and mixer.variation_count(&"melee/stomp") == 4
			and mixer.variation_count(&"melee/knife")==3 and mixer.variation_count(&"melee/pipe")==3
			and mixer.variation_count(&"melee/swing") == 3 and mixer.variation_count(&"combat/blast") == 1, "4 punches, 4 boots, 3 knives, 3 pipes, 3 swings, 1 blast")
	_check("building sounds", mixer.variation_count(&"door/open") == 1 and mixer.variation_count(&"door/close") == 1
			and mixer.variation_count(&"items/search") == 3, "two door cues and three searches")
	_check("parking sounds", mixer.variation_count(&"combat/raise") == 2 and mixer.variation_count(&"combat/report") == 4
			and mixer.variation_count(&"combat/pass") == 2 and mixer.variation_count(&"combat/brass") == 3,
			"2 raise, 4 reports, 2 passes, 3 brass")

	# 1-2) 변형 수는 재질마다 다를 수 있다: 번호가 이어서 있는 파일까지만 세고, 고를 때 그 안에서만 고른다
	var few := &"surface/wood/slide"
	var picked := {}
	for i in 12:
		picked[int(mixer.pick(few).get("number", 0))] = true
	var beyond: Dictionary = mixer.pick(few, 0.0, mixer.variation_count(few) + 1)
	_check("variation counts follow the files", mixer.variation_count(few) == 2 and mixer.variation_count(&"surface/gravel/walk") == 4
			and mixer.variation_count(&"surface/gravel/slide") == 4 and mixer.variation_count(&"surface/concrete/walk") == 5
			and mixer.variation_count(&"combat/shot") == 4 and picked.keys().size() == 2 and picked.has(1) and picked.has(2) and beyond.is_empty(),
		"wood slide %d, gravel walk %d, gravel slide %d, concrete walk %d, picks %s" % [mixer.variation_count(few), mixer.variation_count(&"surface/gravel/walk"),
			mixer.variation_count(&"surface/gravel/slide"), mixer.variation_count(&"surface/concrete/walk"), picked.keys()])

	# 2) 변형 고르기: 바로 앞의 것을 되풀이하지 않고, 변형을 골고루 쓰며, 피치가 범위 안에서 바뀐다
	var picks := []
	var pitches := []
	for i in 16:
		picks.append(mixer.play(&"combat/shot", Vector3(0, 0, -5)))
		pitches.append(mixer.last_pitch)
		# 테스트는 게임 시간을 빨리 돌리지만 소리는 실제 시간으로 흐른다. 실제 시간으로 기다려야 겹치지 않는다
		OS.delay_msec(190)
		await physics_frame
		await process_frame
	var repeats := 0
	for i in range(1, picks.size()):
		if picks[i] == picks[i - 1]:
			repeats += 1
	var used := {}
	for pick in picks:
		used[pick] = true
	# 16번 고르는 동안 변형 4개 중 하나가 한 번도 안 나올 수도 있다 (약 0.7%). 3개 이상 나오면 통과로 본다
	_check("variations without repeats", repeats == 0 and used.size() >= 3 and not used.has(0) and pitches.min() >= 0.96 and pitches.max() <= 1.04 and pitches.max() - pitches.min() > 0.01,
		"picks %s, pitch %.3f to %.3f" % [picks, pitches.min(), pitches.max()])

	# 3) 같은 소리가 한꺼번에 너무 많이 겹치지 않는다
	OS.delay_msec(900)
	for f in 3:
		await physics_frame
		await process_frame
	var burst := 0
	for i in 12:
		if mixer.play(&"combat/shot", Vector3.ZERO) > 0:
			burst += 1
	_check("overlap limit", burst == 6, "%d of 12 played at once" % burst)

	# 고정 틱 검사가 실제 오디오보다 빠를 때 앞선 여섯 발이 다음 검사의 재생 자리를 점유하지 않게 한다.
	for speaker: AudioStreamPlayer3D in mixer._pool_3d:
		speaker.stop()
	await physics_frame

	# 4) BGM과 환경음: 바꾸면 서서히 넘어가고 반복 재생된다
	mixer.play_bgm("menu", 0.1)
	for f in 20:
		await physics_frame
	var first: String = mixer.current_bgm
	mixer.play_bgm("combat", 0.2)
	mixer.play_ambience("wind", 0.1)
	for f in 40:
		await physics_frame
	var music_on := 0
	for speaker: AudioStreamPlayer in mixer._music:
		if speaker.playing:
			music_on += 1
	var loops: bool = (load(mixer.PACK + "bgm/combat.wav") as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD
	mixer.stop_bgm(0.1)
	mixer.stop_ambience(0.1)
	for f in 20:
		await physics_frame
	_check("bgm and ambience", first == "menu" and music_on == 1 and loops and not mixer.is_bgm_playing() and mixer.current_ambience == "",
		"menu -> combat, %d track playing after the crossfade, loops %s, stopped %s" % [music_on, loops, not mixer.is_bgm_playing()])

	# 4-2) BGM을 빠르게 잇달아 바꿔도 마지막 곡만 남아 제 음량으로 난다 (앞의 페이드가 새 곡을 멈추지 않는다)
	mixer.play_bgm("combat", 0.5)
	for f in 6:
		await physics_frame
	mixer.play_bgm("intense", 0.5)
	for f in 6:
		await physics_frame
	mixer.play_bgm("menu", 0.5)
	for f in 60:
		await physics_frame
	var live := []
	var full := true
	for speaker: AudioStreamPlayer in mixer._music:
		if speaker.playing:
			live.append(speaker.stream.resource_path.get_file())
			full = full and absf(speaker.volume_db) < 0.5
	_check("quick bgm changes", live == ["menu.wav"] and full and mixer.current_bgm == "menu", "playing %s at full volume %s, current %s" % [live, full, mixer.current_bgm])
	mixer.stop_bgm(0.1)
	for f in 20:
		await physics_frame

	# 5) 음량: 버스에 반영되고, 저장했다가 다시 읽힌다
	mixer.set_volume(&"BGM", 0.5)
	var half_db := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"BGM"))
	mixer.set_volume(&"BGM", 0.1, false)
	mixer.load_settings()
	var restored: float = mixer.get_volume(&"BGM")
	mixer.set_volume(&"SFX", 0.0, false)
	var muted := AudioServer.is_bus_mute(AudioServer.get_bus_index(&"SFX"))
	mixer.set_volume(&"SFX", 1.0, false)
	_check("volume settings", absf(half_db + 6.02) < 0.05 and absf(restored - 0.5) < 0.001 and muted and FileAccess.file_exists(mixer.settings_path),
		"50%% = %.1f dB, restored %.0f%% from the file, 0%% mutes %s" % [half_db, restored * 100.0, muted])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(mixer.settings_path))
	mixer.set_volume(&"BGM", mixer.DEFAULT_VOLUMES[&"BGM"], false)

	# 6) 게임 동작에 소리가 붙어 있다
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	ch = p.get_node("Character")
	w = p.get_node("Weapon")
	cam = main.get_node("CameraRig/Camera3D")
	sk = ch.get_node("Model/Skeleton3D")
	await _steps(40)
	var backdrop := "%s + %s" % [mixer.current_bgm, mixer.current_ambience]
	var before := {}
	for event in [&"combat/shot", &"combat/empty", &"weapon/mag_out", &"weapon/mag_in", &"weapon/charge", &"movement/vault", &"ui/select", &"ui/click", &"destruction/wood", &"surface/wood/impact", &"surface/concrete/land"]:
		before[event] = _count(event)
	Input.action_press("fire")
	await _steps(13)
	Input.action_release("fire")
	await _steps(10)
	await _tap("reload")
	await _steps(int(w.reload_time * 60.0) + 20)
	w.ammo = 0
	w.reserve_ammo = 0
	await _tap("fire")
	w.reset()
	await _tap("camera_switch")
	await _tap("debug_tuning")
	await _tap("debug_tuning")
	var plank: Node3D = main.get_node("Props/Fence1").get_child(0)
	for dx in [-0.09, 0.0, 0.09]:      # 울타리: 세 발 모두 맞는 소리가 나고, 윗부분이 잘려 떨어질 때 부서지는 소리가 한 번 난다
		plank.take_bullet(plank.global_position + Vector3(dx, 1.06 - plank.size.y * 0.5, 0.0), Vector3.FORWARD)
	p.global_position = Vector3(-2.5, 0.05, 3.6)
	await _steps(20)
	Input.action_press("move_back")
	await _steps(3)
	await _tap("vault")
	await _steps(60)
	Input.action_release("move_back")
	var got := {}
	for event in before:
		got[event] = _count(event) - int(before[event])
	_check("game events play sounds", backdrop == "combat + outdoor" and got[&"combat/shot"] == 3 and got[&"combat/empty"] == 1 and got[&"weapon/mag_out"] == 1 and got[&"weapon/mag_in"] == 1
			and got[&"weapon/charge"] == 1 and got[&"movement/vault"] == 1 and got[&"ui/select"] == 1 and got[&"ui/click"] == 2 and got[&"destruction/wood"] == 1 and got[&"surface/wood/impact"] == 3 and got[&"surface/concrete/land"] == 1,
		"backdrop %s, %s" % [backdrop, got])

	# 6-2) 재질: 밟는 바닥과 맞은 물체의 재질에 따라 소리가 달라진다
	var feet = p.get_node("Footsteps")
	var surface_before := {}
	for event in [&"surface/concrete/walk", &"surface/metal/walk", &"surface/wood/run", &"surface/concrete/slide", &"surface/wood/impact", &"surface/metal/impact"]:
		surface_before[event] = _count(event)
	await _reset()
	Input.action_press("move_right")
	await _steps(50)
	var floor_material: StringName = feet.last_material
	Input.action_release("move_right")
	p.global_position = Vector3(-11.6, 0.05, 11.5)   # 금속 바닥 칸 (x -12 ~ -8)
	await _steps(20)
	Input.action_press("move_right")
	await _steps(45)
	var pad_material: StringName = feet.last_material
	Input.action_release("move_right")
	p.global_position = Vector3(-7.8, 0.05, 11.5)    # 나무 바닥 칸 (x -8 ~ -4)
	await _steps(20)
	Input.action_press("run")
	Input.action_press("move_right")
	await _steps(32)
	var deck_material: StringName = feet.last_material
	Input.action_release("move_right")
	Input.action_release("run")
	await _reset()
	Input.action_press("run")
	Input.action_press("move_right")
	await _steps(60)
	await _tap("slide")
	await _steps(70)
	Input.action_release("move_right")
	Input.action_release("run")
	p.global_position = Vector3(4, 0.05, 0)          # 나무 상자 앞
	await _steps(30, Vector3(0, 0, -3))
	Input.action_press("fire")
	await _steps(2, Vector3(0, 0, -3))
	Input.action_release("fire")
	await _steps(8, Vector3(0, 0, -3))
	var crate_hit: String = w.last_hit_collider.name if w.last_hit_collider else "nothing"
	main.get_node("Props/Drum1").take_bullet(main.get_node("Props/Drum1").global_position, Vector3.RIGHT)
	var surface_got := {}
	for event in surface_before:
		surface_got[event] = _count(event) - int(surface_before[event])
	_check("sounds follow the material", floor_material == &"concrete" and pad_material == &"metal" and deck_material == &"wood" and surface_got[&"surface/concrete/walk"] >= 2 and surface_got[&"surface/metal/walk"] >= 2
			and surface_got[&"surface/wood/run"] >= 1 and surface_got[&"surface/concrete/slide"] == 1 and crate_hit == "Crate1" and surface_got[&"surface/wood/impact"] == 1 and surface_got[&"surface/metal/impact"] == 1,
		"floor %s, metal pad %s, wood pad %s, bullet hit %s, %s" % [floor_material, pad_material, deck_material, crate_hit, surface_got])

	# 6-3) 슬라이드 마찰음: 캐릭터를 따라가고, 슬라이드가 끝나면 바로 줄며 멈춘다
	var slide_voice = feet.slide_sound
	await _reset()
	var slides_before := _count(&"surface/concrete/slide")
	var starts_before: int = slide_voice.starts
	var stops_before: int = slide_voice.stops
	Input.action_press("run")
	Input.action_press("move_right")
	await _steps(60)
	var slide_from: Vector3 = p.global_position
	await _tap("slide")
	await _steps(26)                 # 0.5초쯤 미끄러진 때
	var mid_playing: bool = slide_voice.is_playing() and p.is_sliding
	var mid_travel: float = p.global_position.distance_to(slide_from)
	var mid_gap: float = slide_voice.global_position.distance_to(p.global_position)
	var mid_gain: float = slide_voice.gain
	var mid_position: float = slide_voice.playback_position()
	var guard := 0
	while p.is_sliding and guard < 120:
		await _steps(1)
		guard += 1
	var playing_at_end: bool = slide_voice.is_playing()
	await _steps(9)                  # 0.15초 뒤
	var silent_after: bool = slide_voice.is_silent()
	Input.action_release("move_right")
	Input.action_release("run")
	_check("slide sound follows and stops", mid_playing and mid_travel > 1.0 and mid_gap < 0.15 and mid_gain > 0.95 and not playing_at_end and silent_after
			and _count(&"surface/concrete/slide") - slides_before == 1 and slide_voice.starts - starts_before == 1 and slide_voice.stops - stops_before == 1
			and absf(mid_position - 0.5) < 0.1,
		"playing mid-slide %s after %.1fm (sound at %.2fs), %.2fm from the player, gain %.2f, stopped at the end %s, silent 0.15s later %s" % [mid_playing, mid_travel, mid_position, mid_gap, mid_gain, not playing_at_end, silent_after])

	# 6-4) 미끄러지다가 다른 재질 위로 넘어가면 그 재질의 마찰음으로 넘어간다 (나무 칸 → 금속 칸)
	await _reset()
	p.global_position = Vector3(-1.0, 0.05, 11.5)
	await _steps(10)
	var wood_before := _count(&"surface/wood/slide")
	var metal_before := _count(&"surface/metal/slide")
	var swaps_before: int = slide_voice.swaps
	Input.action_press("run")
	Input.action_press("move_left")
	guard = 0
	while p.global_position.x > -6.0 and guard < 200:
		await _steps(1)
		guard += 1
	await _tap("slide")
	var slide_began_on: StringName = feet.slide_material
	guard = 0
	while p.is_sliding and guard < 120:
		await _steps(1)
		guard += 1
	Input.action_release("move_left")
	Input.action_release("run")
	_check("slide sound changes with the floor", slide_began_on == &"wood" and feet.slide_material == &"metal" and slide_voice.swaps - swaps_before == 1
			and _count(&"surface/wood/slide") - wood_before == 1 and _count(&"surface/metal/slide") - metal_before == 1,
		"began on %s, ended on %s at x %.1f, %d change" % [slide_began_on, feet.slide_material, p.global_position.x, slide_voice.swaps - swaps_before])

	# 6-5) 벽에 막혀 미끄러지지 못하면 마찰음이 작아진다
	await _reset()
	var block := StaticBody3D.new()
	var block_shape := CollisionShape3D.new()
	block_shape.shape = BoxShape3D.new()
	block_shape.shape.size = Vector3(0.4, 2.0, 4.0)
	block.add_child(block_shape)
	main.add_child(block)
	block.global_position = Vector3(-7.4, 1.0, 11.5)
	p.global_position = Vector3(-1.0, 0.05, 11.5)
	await _steps(10)
	Input.action_press("run")
	Input.action_press("move_left")
	guard = 0
	while p.global_position.x > -5.6 and guard < 200:
		await _steps(1)
		guard += 1
	await _tap("slide")
	await _steps(30)
	var blocked_sliding: bool = p.is_sliding
	var blocked_speed: float = p.get_horizontal_speed()
	var blocked_gain: float = slide_voice.gain
	Input.action_release("move_left")
	Input.action_release("run")
	block.queue_free()
	_check("blocked slide goes quiet", blocked_sliding and blocked_speed < 0.3 and blocked_gain < 0.15, "still sliding %s, speed %.2f, gain %.2f" % [blocked_sliding, blocked_speed, blocked_gain])
	await _reset()

	# 7) 싸움이 길어지면 긴박한 BGM으로 넘어갔다가, 식으면 돌아온다
	var game_audio = main.get_node("GameAudio")
	game_audio.heat = 40.0
	await _steps(10)
	var hot: String = mixer.current_bgm
	game_audio.heat = 0.0
	await _steps(10)
	_check("bgm follows the fight", hot == "intense" and mixer.current_bgm == "combat", "%s when hot, %s when calm" % [hot, mixer.current_bgm])
	main.queue_free()
	await _frames_plain(5)

	# 8) 사운드 테스트 화면: 모든 소리에 버튼이 있고, 누르면 난다
	var screen: Control = load("res://scenes/sound_test.tscn").instantiate()
	root.add_child(screen)
	await _frames_plain(5)
	var absent := []
	for event: StringName in mixer.all_events():
		for key in ["%s:play" % event, "%s:x5" % event, "%s:%d" % [event, mixer.variation_count(event)]]:
			if not screen.buttons.has(key):
				absent.append(key)
	for key in ["bgm:menu", "bgm:combat", "bgm:intense", "bgm:stop", "ambience:indoor", "ambience:outdoor", "ambience:wind", "ambience:stop", "file:explosion.wav", "file:grenade_bounce.wav"]:
		if not screen.buttons.has(key):
			absent.append(key)
	# 빼낸 예전 발소리 파일은 목록에 없어야 한다
	var stale: bool = screen.buttons.has("file:footstep_1.wav") or screen.buttons.has("file:footstep_2.wav")
	var glass := _count(&"destruction/glass")
	screen.buttons["destruction/glass:play"].pressed.emit()
	screen.buttons["destruction/glass:2"].pressed.emit()
	var second: int = mixer.last_variation[&"destruction/glass"]
	var boom_before := int(mixer.counts.get("res://assets/audio/explosion.wav", 0))
	screen.buttons["file:explosion.wav"].pressed.emit()
	screen.buttons["bgm:intense"].pressed.emit()
	screen.buttons["ambience:indoor"].pressed.emit()
	screen.sliders[&"Ambience"].value = 0.6
	await _frames_plain(5)
	_check("sound test screen", absent.is_empty() and not stale and _count(&"destruction/glass") - glass == 2 and second == 2 and int(mixer.counts.get("res://assets/audio/explosion.wav", 0)) - boom_before == 1
			and mixer.current_bgm == "intense" and mixer.current_ambience == "indoor" and absf(mixer.get_volume(&"Ambience") - 0.6) < 0.001,
		"%d buttons, missing %s, glass played %d (variation %d), bgm %s, ambience %s, ambience volume %.0f%%" % [screen.buttons.size(), absent, _count(&"destruction/glass") - glass, second, mixer.current_bgm, mixer.current_ambience, mixer.get_volume(&"Ambience") * 100.0])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(mixer.settings_path))

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)


func _frames_plain(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame
