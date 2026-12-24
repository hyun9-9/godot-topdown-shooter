extends SceneTree
## Godot 4.7.2 · --headless --path game --fixed-fps 60 --script res://tests/evacuation_test.gd
## 103동의 실제 총알 발사 사건으로 거리와 시야, 엄폐, 연속 발사, 작업 복귀를 확인한다.

const Worker := preload("res://src/salvage/worker.gd")
const Crew := preload("res://src/salvage/crew.gd")
const Sight := preload("res://src/patrol/sight.gd")
const Guard := preload("res://src/patrol/guard.gd")
const Lot := preload("res://src/world/parking_lot.gd")

var lot: Lot
var scout: Worker
var carrier: Worker
var gunner: Guard
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	current_scene.get_node("LocalPlayer").set_physics_process(false)
	lot = current_scene.map
	scout = lot.crew.get_node("ScoutMale")
	carrier = lot.crew.get_node("CarrierFemale")
	gunner = lot.patrol.get_node("Center")
	for guard in lot.patrol.guards:
		guard.set_physics_process(false)
	await physics_frame
	await _ears_and_eyes()
	await _seen_threat()
	await _carry_and_resume()
	await _hidden_by_car()
	await _restart()
	print("evacuation_test: ", "FAIL" if failed else "PASS")
	quit(int(failed))


## 발사 방향은 테스트할 작업자, 플레이어와 무관한 위쪽으로 둔다.
func _shot(at: Vector3, shooter: Node3D = null) -> void:
	var muzzle := at + Vector3.UP * 1.4
	if shooter != null:
		shooter.position = at
	lot.bullets.fire(shooter, muzzle, muzzle, Vector3.UP, 110.0, 17.0)


func _ears_and_eyes() -> void:
	var bus := AudioServer.get_bus_index("Master")
	var muted := AudioServer.is_bus_mute(bus)
	AudioServer.set_bus_mute(bus, true)
	lot.configure_listener(null)
	_shot(scout.position + Vector3.LEFT * (Crew.HEARING_DISTANCE + 0.1))
	_check(scout.reaction == Worker.Reaction.NONE, "out of earshot")
	_shot(scout.position + Vector3.LEFT * (Crew.HEARING_DISTANCE - 0.1))
	_check(scout.reaction == Worker.Reaction.ALERT, "hears a shot with audio muted and no listener")
	AudioServer.set_bus_mute(bus, muted)
	lot.configure_listener(scout.target)
	var first := Vector3.INF
	for source: Vector3 in [Vector3(5.8, 0, 5.9), Vector3(5.8, 0, 14)]:
		current_scene.restart()
		scout.position = Vector3(5.8, 0, 11.3)
		scout.rotation.y = 0.0
		_shot(source, gunner)
		_check(not scout.threat.is_finite(), "behind a car or behind the worker, only heard")
		await _ticks(100)
		_check(scout.reaction == Worker.Reaction.HIDE and scout.position.distance_to(scout.home) > 1.0, "seeks nearby cover")
		if first.is_finite():
			_check(first.is_equal_approx(scout.shelter), "unseen shooter position cannot change destination")
		first = scout.shelter
	_check(not lot.patrol.detected, "neutral workers do not alert the patrol")


func _seen_threat() -> void:
	current_scene.restart()
	scout.position = Vector3(5.5, 0, 10.5)
	scout.rotation.y = PI / 2.0
	_shot(Vector3(0.5, 0, 10.5), gunner)
	var remembered := scout.threat
	var start := scout.position
	var space := lot.get_world_3d().direct_space_state
	_check(remembered.is_finite(), "shooter in front and visible")
	gunner.position = Vector3(1.5, 0, 3.0)
	var elapsed := scout.elapsed
	var task := scout.task
	var worst := 0.0
	for tick in 210:
		var before := scout.position
		await physics_frame
		worst = maxf(worst, before.distance_to(scout.position))
		_check(lot.patrol.walkways.can_walk(space, before, scout.position), "clear of scenery")
		_check(scout.threat.is_equal_approx(remembered), "no tracking the shooter")
		_check(scout.task == task and scout.elapsed == elapsed, "task paused")
	_check(scout.reaction == Worker.Reaction.HIDE and scout.crouch > 0.99, "hides after running")
	_check(start.distance_to(scout.position) > 2.0 and worst < 0.05, "moves without teleporting")
	_check(is_zero_approx(Sight.exposure(space, remembered, scout.position, Worker.CROUCHED_HEIGHT)), "cover breaks the line of fire")
	print("evacuation_test: cover %.2f m from start" % scout.position.distance_to(start))
	_shot(Vector3(1.5, 0, 11.0))
	await _ticks(100)
	_check(scout.reaction == Worker.Reaction.HIDE, "second shot extends quiet period")
	for tick in 440:
		await physics_frame
		if scout.reaction == Worker.Reaction.RETURN and scout.position.distance_to(start) < 2.5:
			break
	_check(scout.reaction == Worker.Reaction.RETURN, "back after quiet")
	_shot(Vector3(1, 0, 11))
	_check(scout.home == start and scout.reaction == Worker.Reaction.ALERT, "new shot while returning")
	for tick in 800:
		await physics_frame
		if scout.reaction == Worker.Reaction.NONE:
			break
	_check(scout.reaction == Worker.Reaction.NONE and scout.position.is_equal_approx(start), "back at interruption point")
	_check(scout.task == task and scout.elapsed == elapsed, "resume the interrupted task")
	await _ticks(5)
	_check(scout.elapsed > elapsed, "task advances again")


func _carry_and_resume() -> void:
	current_scene.restart()
	await _ticks(350)
	var start := carrier.position
	var stop := carrier._stop
	_check(carrier.task == Worker.Task.WALK and carrier.carrying, "box in transit")
	_shot(Vector3(-10, 0, 11))
	var hid := false
	for tick in 700:
		await physics_frame
		_check(carrier.carrying and carrier.get_node("Model/Load").visible, "no lost box")
		hid = hid or carrier.reaction == Worker.Reaction.HIDE and carrier.crouch > 0.99
		if carrier.reaction == Worker.Reaction.NONE:
			break
	_check(hid and carrier.reaction == Worker.Reaction.NONE, "carrier crouches then resumes")
	_check(carrier.position.is_equal_approx(start) and carrier._stop == stop, "same route and stop")
	await _ticks(60)
	_check(carrier.position.distance_to(start) > 0.2, "continues moving")


## 흰 승용차 너머에서는 선 작업자의 머리만 보인다. 웅크리면 보이지 않아야 한다.
func _hidden_by_car() -> void:
	current_scene.restart()
	var worker: Worker = lot.crew.get_node("RetrieverMale")
	worker.target.position = Vector3(-6.2, 0, 6.0)
	await _ticks(3)
	_check(worker.get_node("Model").visible, "standing worker visible over the car")
	_shot(Vector3(-7.0, 0, 11.0))
	await _ticks(48)
	_check(worker.crouch > 0.99 and not worker.get_node("Model").visible, "crouched worker concealed")


func _restart() -> void:
	_shot(scout.position)
	await _ticks(30)
	current_scene.restart()
	for worker in lot.crew.workers:
		_check(worker.reaction == Worker.Reaction.NONE and not worker.home.is_finite(), "no pending evacuation")
		_check(not worker.threat.is_finite() and worker.crouch == 0 and not worker.carrying, "no leftover pose")
	current_scene.enter_map(&"TrainingYard")
	current_scene.enter_map(&"ParkingLot")
	await _ticks(2)
	lot = current_scene.map
	_shot(lot.crew.workers[0].position)
	_check(lot.crew.workers[0].reaction == Worker.Reaction.ALERT, "hears shots on revisiting")


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(ok: bool, reason: String) -> void:
	if not ok:
		if not failed:
			printerr("evacuation_test: FAIL ", reason, " scout ", scout.position, " carrier ", carrier.position)
		failed = true
