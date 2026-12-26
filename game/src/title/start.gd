extends Node3D
## 백운시를 선택하기 전에는 지도 구역과 주차장 물리 월드를 생성하지 않는다.
const Trip := preload("res://src/baegun/expedition.gd")
const Survivor := preload("res://src/baegun/survivor.gd")
const Audio := preload("res://src/audio/audio_manager.gd")
const Menu := preload("res://src/title/menu.gd")
const OPTIONS := "user://baegun-options.cfg"
var world: Trip
var menu: Menu
var options := ConfigFile.new()
var audio: Audio
var quick_session := false
var busy := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for arg in ["--parking","--korea","--indoor","--stairs","--walk","--family","--surfaces"]:
		if args.has(arg):
			legacy.call_deferred()
			return
	options.load(OPTIONS)
	audio = Audio.new()
	menu = Menu.new()
	add_child(audio)
	menu.shell = self
	add_child(menu)
	if "--baegun" in args:
		var point := 0
		for arg in args:
			if arg.begins_with("--site="):
				point = clampi(arg.trim_prefix("--site=").to_int()-1,0,18)
		begin.call_deferred(0,false,Survivor.DEFAULT,0,point,true)


func legacy() -> void:
	get_tree().change_scene_to_file("res://src/main.tscn")


func begin(slot: int, resume: bool, profile := Survivor.DEFAULT, origin := 0, site := 0, quick := false) -> void:
	if busy or world != null or slot < 0 or slot >= Survivor.SLOTS.size():return
	if not Survivor.valid(profile) or not origin in [0,1,2] or site < 0 or site > 18:return
	busy = true
	quick_session = quick
	menu.loading()
	await get_tree().process_frame
	await get_tree().process_frame
	world = Trip.new()
	world.name = "KoreaExplorer"
	world.campaign_mode = true
	world.start_site = site
	world.origin_choice = origin
	world.survival.save_path = Survivor.SLOTS[slot]
	world.pause_requested.connect(pause)
	add_child(world)
	var game := world.survival
	var issue := ""
	if resume:
		if not game.load_game():issue = "기록과 백업을 읽을 수 없어. 원본은 보존했어."
	else:
		game.profile = profile.duplicate()
		Survivor.skin(game.hero,profile)
		game._sync()
		if not quick and not game.save_game():
			issue = "저장하지 못했어. 남은 공간을 확인해 줘."
		else:
			game.note("%s    ·    F1 조작    F5 가족    Esc 메뉴" % profile.name)
	if issue != "":
		_dispose()
		menu.home(issue)
	else:
		options.set_value("play","slot",slot)
		options.save(OPTIONS)
		world.walk.camera.set_shake(shake())
		game.field.response.enabled = impact_enabled()
		world.survival.citylife.raid.optics.set_enabled(enhanced())
		get_tree().auto_accept_quit = quick_session
		# 월드 뷰와 첫 물리 틱의 일조가 준비되기 전에 회색 배경이나 기본 그림자를 드러내지 않는다.
		if DisplayServer.get_name() != "headless":
			await get_tree().physics_frame
			await get_tree().process_frame
		menu.hide()
		menu.clear_page()
	busy = false


func enhanced() -> bool:
	return options.get_value("play","enhanced",true) == true


func set_enhanced(value: bool) -> void:
	options.set_value("play","enhanced",value)
	options.save(OPTIONS)
	if world:
		world.survival.citylife.raid.optics.set_enabled(value)


func shake() -> bool:
	return options.get_value("play","shake",true) == true


func impact_enabled() -> bool:
	return options.get_value("play","impact",true) == true


func set_impact(value: bool) -> void:
	options.set_value("play","impact",value)
	options.save(OPTIONS)
	if world:world.survival.field.response.enabled=value


func set_shake(value: bool) -> void:
	options.set_value("play","shake",value)
	options.save(OPTIONS)
	if world:world.walk.camera.set_shake(value)


func mixer() -> Node:
	return world.survival.field.sound if world else audio


func pause() -> void:
	if busy or not world or world.survival.link.busy():return
	var field := world.survival.field
	world.walk.hero.cancel_jump_input()
	field.response.clear_view()
	field.primary = false
	field.stomp = false
	field.trigger = false
	world.process_mode = Node.PROCESS_MODE_DISABLED
	menu.paused()


func back() -> void:
	if world:
		menu.hide()
		world.process_mode = Node.PROCESS_MODE_ALWAYS


func leave() -> void:
	if not world or world.survival.link.busy():return
	if not world.survival.save_game("",world.survival.storage.life.dead):
		menu.paused("저장 실패  ·  안전한 장소와 여유 공간을 확인해 줘.")
		return
	_dispose()
	audio.load_settings()
	menu.home()


## 평상시 창을 닫아도 기록을 남긴다. 온라인 종료는 expedition과 session에서만 처리한다.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or not world or quick_session:return
	if world.survival.link.busy():return
	if world.survival.save_game("",world.survival.storage.life.dead):
		get_tree().quit()
	else:
		pause()
		menu.paused("저장하지 못했어. 안전한 곳에서 다시 시도해 줘.")


func _dispose() -> void:
	get_tree().auto_accept_quit = true
	get_viewport().disable_3d = world.previous_disable_3d
	process_mode = world.previous_mode
	remove_child(world)
	world.queue_free()
	world = null
