extends "res://src/audio/audio_manager.gd"
## 한 로컬 플레이어의 청취 환경. 순찰대의 소음 판단이나 무기 난수와 독립적이다.
const Walkers := preload("res://src/audio/walkers.gd")
const Bed := preload("res://src/audio/soundscape.gd")
const Worker := preload("res://src/salvage/worker.gd")
const Surface := preload("res://src/audio/surface.gd")

var walkers := Walkers.new()
var bed := Bed.new()
var rain_mix := preload("res://src/audio/rain_mix.gd").new()
var _warning := false
var _tasks := {}
var _wave := -1
var _music_enabled := false
var _gear_delay := 0.0
var _searching := false
var _fall := 0.0
var _down := false


func _ready() -> void:
	super()
	add_to_group(&"district_audio")
	# 본편 청취자는 캐릭터의 귀에 있다. 실험실의 16m 위 카메라와 거리가 다르다.
	for voice in _pool_3d:
		voice.unit_size = 2.0
		voice.max_distance = 19.0
		voice.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(walkers)
	add_child(bed)
	add_child(rain_mix)
	walkers.stepped.connect(gear)


func reset_world() -> void:
	_warning = false
	_wave = -1
	_gear_delay = 0.0
	_tasks.clear()
	_fall = 0.0
	_down = false
	_searching = false
	walkers.reset()
	for speaker in _pool_3d:
		speaker.stop()
	_stop_all(_pool_flat)
	bed.stop()
	rain_mix.stop()
	stop_bgm(0.0)


func gear(at: Vector3, running: bool, geared: bool) -> void:
	if not geared or not running or _gear_delay > 0.0:
		return
	_gear_delay = 0.31
	play(&"movement/gear", at, -3.0)


func toggle_music() -> void:
	_music_enabled = not _music_enabled
	play(&"ui/click", null, -16.0)
	if not _music_enabled:
		stop_bgm(0.45)


func _nearby(who: Node3D, ear: Vector3, delta: float, geared: bool) -> void:
	if who.global_position.distance_squared_to(ear) < 14.0 * 14.0 and absf(who.global_position.y - ear.y) < 4.4:
		walkers.follow(who, delta, geared)


func update_world(house: Node, lot: Node, delta: float) -> void:
	_gear_delay = maxf(0.0, _gear_delay - delta)
	var ear: Vector3 = house.resident.global_position
	# 쓰러진 몸이 닿을 때 한 번. 바로 재시작하면 이전 인물의 소리를 남기지 않는다.
	var down: bool = not house.resident.health.is_alive()
	if down and not _down:
		_fall = 0.34
	_down = down
	if down and _fall > 0:
		_fall -= delta
		if _fall <= 0:
			var mat := Surface.at(house.get_world_3d().direct_space_state, ear)
			play_surface(&"land", mat, ear, -4.0)
	var market: Node = house.market
	var store: bool = market.indoors(ear)
	var roof: bool = house.inside and house.level == 6
	var nearby: bool = house.entrance.opened and ear.distance_to(house.FRONT) < 3.25
	if store:
		for door in market.arcade.doors:
			if door.opened and door.global_position.distance_to(ear) < 3.25:
				nearby = true
	var field = house.main.field
	var premise: int = field.venues.inside(ear) if is_instance_valid(field.venues) else -1
	if premise>=0 and house.district.gates[premise]:
		nearby = ear.distance_to(field.venues.ENTRIES[premise].door)<3.25
	var enclosed: bool = (house.inside and not roof) or store or premise>=0
	if is_instance_valid(field.weather):
		rain_mix.blend(field.weather.rain,field.weather.wind,enclosed,nearby,delta)
	bed.update_zone(enclosed, roof or ear.z > 108, nearby, delta)
	for actor in house.main.room.avatars.values():
		if actor != house.resident:
			_nearby(actor,ear,delta,actor.armor>0.0)
	for guard in house.main.field.watch.guards:
		_nearby(guard,ear,delta,true)
	for guard in lot.patrol.guards:
		_nearby(guard, ear, delta, true)
	for worker: Worker in lot.crew.workers:
		_nearby(worker, ear, delta, true)
		var id := worker.get_instance_id()
		if _tasks.has(id) and _tasks[id] != worker.task and worker.global_position.distance_to(ear) < 10.0:
			if worker.task == Worker.Task.WORK:
				play(&"items/search", worker.global_position, -7.0)
			elif worker.task in [Worker.Task.LOAD, Worker.Task.UNLOAD]:
				play(&"surface/metal/land", worker.global_position, -15.0)
		_tasks[id] = worker.task
	for kin in house._residents.values():
		_nearby(kin, ear, delta, false)
	# 실내 수색대는 Sweep이 자기 보폭과 총기를 관리한다.
	walkers.tick()
	var now: bool = market.searching >= 0 or market.arcade.searching >= 0
	if now and not _searching:
		play(&"items/search", ear)
	if not now and _searching:
		var interrupted: bool = market.remaining > 0.0 if _searching_stall else market.arcade.remaining > 0.0
		if interrupted:
			for speaker in _pool_3d:
				if (
					speaker.get_meta(&"event", &"") == &"items/search"
					and speaker.global_position.distance_to(ear) < 2.4
				):
					speaker.stop()
		play(&"ui/cancel" if interrupted else &"ui/confirm", null, -14.0)
	_searching = now
	_searching_stall = market.searching >= 0
	var warning: bool = house.entered and house._until_attack() <= house.WARNING
	if warning and not _warning:
		play(&"ui/warning", null, -9.0)
	_warning = warning
	var wave: int = house.district.attacks
	if _wave >= 0 and _wave < wave and house.district.raid_level() > 0:
		play(&"destruction/metal", house.FRONT, -3.0)
	_wave = wave
	if _music_enabled:
		var track := "intense" if (lot.patrol.detected or house.district.raid_level() > 0) else "combat"
		if current_bgm != track:
			play_bgm(track, 1.25)


var _searching_stall := false
