extends SceneTree
## 화면 기준 8방향 입력으로 주차면과 가로등을 돌아갈 공간이 있는지 검사한다.
## 정확한 좌표를 따라가는 parking_test와 달리 실제 LocalPlayer를 거쳐 달린다.

const LIMIT := 1300
const DOOR := Vector3(0, 0, -12.6)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file("res://src/main.tscn") != OK:
		quit(1)
		return
	await scene_changed
	var failed := false
	for side in [0.0, -11.0, 11.0]:
		current_scene.restart()
		var points := [DOOR]
		if side != 0.0:
			points = [Vector3(side, 0, 13), Vector3(side, 0, -11), Vector3(0, 0, -11), DOOR]
		var ticks: int = await _follow(points)
		var success: bool = ticks < LIMIT and current_scene.arrived
		print("parking_input_test: x=%d, %d ticks, arrived=%s" % [side, ticks, success])
		failed = failed or not success
	# 화면 기준 8방향 키로 문턱을 넘고 층계를 돌아 좁은 세대 안까지 간다.
	current_scene.restart()
	current_scene.map.patrol.watch(null)
	var home = current_scene.building
	var entry := Vector3(0, 0, -13.28)
	failed = (await _follow([entry])) >= LIMIT or failed
	await _use()
	failed = not home.entrance.opened or home.inside or failed
	var route := [
		Vector3(0, 0, -17.3),
		Vector3(-5.1, 0, -17.4),
		Vector3(-5.1, 0, -22.64),
		Vector3(-2.71, 0, -22.64),
		Vector3(-2.71, 0, -17.4),
		Vector3(2.47, 0, -17.6)
	]
	failed = (await _follow(route)) >= LIMIT or home.level != 2 or home.landing.room_visible or failed
	await _use()
	failed = not home.district.rooms[2].open or failed
	failed = (await _follow([Vector3(2.47, 0, -20.6)])) >= LIMIT or not home.landing.room_visible or failed
	print("parking_input_test: 201 ", home.resident.position, " ", home._near())
	print("parking_input_test: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _follow(points: Array) -> int:
	var actor: CharacterBody3D = current_scene.get_node("LocalPlayer").character
	var right: Vector3 = current_scene.get_node("QuarterCamera").global_basis.x
	var ticks := 0
	for target: Vector3 in points:
		while ticks < LIMIT:
			var gap: Vector3 = (target - actor.global_position) * Vector3(1, 0, 1)
			if gap.length() < (0.17 if current_scene.building.entrance.opened else 0.41):
				break
			_press("run", gap.length() >= 1.0)
			if ticks % 3 == 0:
				var screen := Vector2(gap.dot(right), gap.dot(right.cross(Vector3.UP)))
				_direction(screen.normalized())
			await physics_frame
			ticks += 1
	_direction(Vector2.ZERO)
	Input.action_release("run")
	for i in 25:
		await physics_frame
	return ticks


func _direction(way: Vector2) -> void:
	_press("move_left", way.x < -0.37)
	_press("move_right", way.x > 0.37)
	_press("move_forward", way.y < -0.37)
	_press("move_back", way.y > 0.37)


func _press(action: StringName, active: bool) -> void:
	if active:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _use() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_E
		key.keycode = KEY_E
		key.pressed = pressed
		Input.parse_input_event(key)
		await physics_frame
