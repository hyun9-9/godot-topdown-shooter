extends SceneTree
## Godot 4.7.2 · --headless --path game --fixed-fps 60 --script res://tests/parking_camera_test.gd
## 실제 주차장에서 캐릭터의 물리 이동 뒤에 화면 좌표로 확인한다.

const Camera := preload("res://src/player/quarter_camera.gd")
const Character := preload("res://src/character/character.gd")
var camera: Camera
var player: Character
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	camera = current_scene.get_node("QuarterCamera")
	var input := current_scene.get_node("LocalPlayer")
	input.set_physics_process(false)
	player = camera.target
	for size in [Vector2i(640, 360), Vector2i(1280, 720), Vector2i(1600, 900)]:
		root.size = size
		await physics_frame
		await _peek()
		await _lead()
	await _compare_modes()
	await _reverse_and_stop()
	await _blocked()
	await _reset_and_switch()
	print("parking_camera_test: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


## 그림과 무관하게 캐릭터의 가슴 높이를 720p 기준으로 투영한다
func _offset() -> Vector2:
	var screen := root.get_visible_rect().size
	var point := player.global_position + Vector3.UP * camera.focus_height
	return (camera.unproject_position(point) - screen * 0.5) * (720.0 / screen.y)


func _start() -> void:
	player.move_direction = Vector3.ZERO
	player.wants_run = false
	player.wants_crouch = false
	current_scene.restart()


func _peek() -> void:
	_start()
	player.wants_crouch = true
	await _ticks(15)
	var start := camera.global_position
	for direction: Vector3 in [camera.global_basis.x, Vector3.UP.cross(camera.global_basis.x)]:
		player.move_direction = direction
		await _ticks(9)
		player.move_direction = Vector3.ZERO
		await _ticks(12)
		_check(_offset().length() > 6.0, "peek actually moves the character")
		_check(start.distance_to(camera.global_position) < 0.001, "no creep in crouch window")
		player.move_direction = -direction
		await _ticks(9)
		player.move_direction = Vector3.ZERO
		await _ticks(12)
		_check(start.distance_to(camera.global_position) < 0.001, "peek back")
	player.move_direction = camera.global_basis.x
	await _ticks(42)
	player.move_direction = Vector3.ZERO
	await _ticks(65)
	_check(start.distance_to(camera.global_position) > 0.4, "follows outside the window")
	_check(absf(_offset().x - 16.0) < 0.5, "stops at edge")
	player.wants_crouch = false
	await _ticks(60)
	_check(_offset().length() < 0.5, "centres after standing")


func _lead() -> void:
	for axis: Vector2 in [Vector2.RIGHT, Vector2.UP]:
		_start()
		var way := camera.global_basis.x * axis.x + camera.global_basis.x.cross(Vector3.UP) * axis.y
		player.move_direction = way
		player.look_direction = -way
		player.wants_run = true
		await _ticks(60)
		var at := _offset()
		_check((at + axis * 20.0).length() < 2.0, "lead follows travel at %s, got %s" % [root.size, at])
		print(root.size, " ", axis, " body offset (720p) ", at)


## 한쪽 옵션을 바꿔도 나머지 동작은 유지한다.
func _compare_modes() -> void:
	camera.run_lead_enabled = false
	await _peek()
	_start()
	player.wants_run = true
	player.move_direction = camera.global_basis.x
	await _ticks(60)
	_check(_offset().x > 35.0, "original follow when lead is off")
	camera.run_lead_enabled = true
	camera.dead_zone_enabled = false
	_start()
	player.wants_crouch = true
	player.move_direction = camera.global_basis.x
	await _ticks(60)
	_check(_offset().x < 12.0, "original crouch when window is off")
	await _lead()
	camera.dead_zone_enabled = true


func _reverse_and_stop() -> void:
	_start()
	var right := camera.global_basis.x
	var angle := camera.global_basis
	player.move_direction = right
	player.wants_run = true
	await _ticks(45)
	player.move_direction = -right
	var previous := camera.global_position
	var step := 0.0
	for i in 84:
		await physics_frame
		step = maxf(step, previous.distance_to(camera.global_position))
		previous = camera.global_position
	_check(camera.global_basis == angle and step < 0.15, "no jump on reversal, max %.3f m" % step)
	_check(absf(_offset().x - 20) < 2.0, "lead changes side")
	player.move_direction = Vector3.ZERO
	await _ticks(75)
	_check(_offset().length() < 0.5, "no remaining lead after a stop")


func _blocked() -> void:
	_start()
	player.global_position = Vector3(0, 0, 7.5)
	camera.snap()
	player.wants_run = true
	player.move_direction = Vector3.RIGHT
	await _ticks(155)
	_check(player.global_position.x > 2.0 and player.state == Character.State.IDLE, "car blocks the run")
	_check(_offset().length() < 0.5, "holding run against a car cannot reveal extra ground")


func _reset_and_switch() -> void:
	_start()
	player.move_direction = camera.global_basis.x
	player.wants_run = true
	await _ticks(52)
	camera.jolt(Vector3.RIGHT, 1.0)
	_start()
	_check(_offset().length() < 0.1, "immediate reset")
	await _ticks(5)
	_check(_offset().length() < 0.1, "no residual lead or shake")
	current_scene.enter_map(&"TrainingYard")
	_check(_offset().length() < 0.1 and not camera.adaptive, "training yard uses original view")
	current_scene.enter_map(&"ParkingLot")
	_check(_offset().length() < 0.1 and camera.adaptive, "parking view restored")
	await _ticks(3)


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("parking_camera_test: ", message)
		failed = true
