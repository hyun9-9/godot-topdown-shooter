extends SceneTree
const Patrol := preload("res://src/patrol/patrol.gd")
## Godot 4.7.2 · --headless --path game --fixed-fps 60 --script res://tests/intercept_test.gd
## 103동의 실제 두 병사를 중앙 차로 양쪽에 세워, 한 명의 시야만 끊거나 차 뒤로 사라지는 장면을 만든다.

const Guard := preload("res://src/patrol/guard.gd")
const Character := preload("res://src/character/character.gd")

var center: Guard
var east: Guard
var player: Character
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	var local := current_scene.get_node("LocalPlayer")
	local.set_physics_process(false)
	player = local.character
	# 정지한 표적을 겨누는 기존 전투 검사는 적대 순찰로 진행한다.
	current_scene.map.patrol.orders = Patrol.Orders.ATTACK
	center = current_scene.map.patrol.get_node("Center")
	east = current_scene.map.patrol.get_node("East")
	for guard: Guard in [center, east]:
		var x := -1.6 if guard == center else 0.75
		guard.route = [{"at": Vector2(x, 8.0)}, {"at": Vector2(x, 7.4), "looks": [0.0], "hold": 600.0}]
		guard.head_start = 0.0
	await physics_frame
	await _from_patrol()
	await _break_contact()
	await _motion_changes()
	await _edge_of_cover()
	current_scene.restart()
	_check(not east.intercept_point.is_finite() and east.last_seen == Vector3.ZERO, "reset clears memory")
	print("intercept_test: ", "FAIL" if failed else "PASS")
	quit(int(failed))


## 경계도와 경고 시간을 그대로 두고 두 병사가 모두 발각한 뒤 옆으로 질주한다.
func _from_patrol() -> void:
	current_scene.restart()
	player.position = Vector3(-2.2, 0, -2.7)
	var start := -1
	var steps := 0
	var furthest := 0.0
	for tick in 440:
		if start < 0 and center.state == Guard.State.ALERT and east.state == Guard.State.ALERT:
			start = tick + 45
		if start >= 0:
			player.wants_run = true
			if tick == start:
				player.move_direction = Vector3.RIGHT
			elif tick == start + 60:
				player.move_direction = Vector3.LEFT
		var previous := player.position
		await physics_frame
		_check(not center.intercept_point.is_finite(), "only east can intercept")
		if not east.intercept_point.is_finite():
			continue
		steps += 1
		var lead := east.intercept_point - east.last_seen
		var motion := (player.position - previous) * Vector3(1, 0, 1)
		furthest = maxf(furthest, lead.length())
		_check(center.exposure > 0.0 and east.exposure > 0.0, "both have sight")
		_check(east.last_seen.is_equal_approx(player.position), "prediction never overwrites the sighting")
		_check(east._goal.is_equal_approx(east.intercept_point), "walk toward the intercept")
		_check(lead.dot(motion) > 0 and lead.length() <= motion.length() * 60.0 * 0.25 + 0.001, "quarter second limit")
	_check(steps > 3 and furthest > 0.5, "intercept used in a real chase")
	print("intercept_test: %d ticks with a lead, max %.3f m" % [steps, furthest])


## 검사할 틱에 사격하려고 멈추지 않도록 잠시 재장전시킨다.
func _chase() -> void:
	current_scene.restart()
	player.position = Vector3(-1, 0, -1)
	player.move_direction = Vector3.RIGHT
	player.wants_run = true
	for guard: Guard in [center, east]:
		guard.state = Guard.State.ALERT
		guard.marksman.gun.ammo = 0
		guard.marksman.gun.reload()
	for tick in 12:
		await physics_frame
	_check(east.intercept_point.is_finite(), "both moving in pursuit")


func _break_contact() -> void:
	await _chase()
	center.rotation.y = PI
	await physics_frame
	_check(center.exposure == 0.0 and east.exposure > 0.0, "only the center loses sight")
	_check(not east.intercept_point.is_finite() and east._goal.is_equal_approx(east.last_seen), "same tick cancellation")
	center.rotation.y = 0.0
	await physics_frame
	_check(east.intercept_point.is_finite(), "when both see again")
	center.set_physics_process(false)
	await physics_frame
	_check(not east.intercept_point.is_finite(), "stale teammate information rejected")
	center.set_physics_process(true)
	await physics_frame
	var memory := east.last_seen
	_check(east.intercept_point.is_finite(), "still moving before cover")
	player.position = Vector3(-6.5, 0, -3.0)
	player.velocity = Vector3.ZERO
	player.wants_run = false
	player.move_direction = Vector3.LEFT
	for tick in 54:
		if tick == 25:
			player.move_direction = Vector3.RIGHT
		await physics_frame
		_check(east.exposure == 0.0 and not east.intercept_point.is_finite(), "no prediction behind the car")
		_check(east.last_seen.is_equal_approx(memory) and east._goal.is_equal_approx(memory), "search the real sighting")
	_check(east.state == Guard.State.SEARCH, "search after lost contact")


func _motion_changes() -> void:
	await _chase()
	player.velocity = Vector3.ZERO
	player.move_direction = Vector3.ZERO
	await physics_frame
	_check(not east.intercept_point.is_finite(), "stop")
	player.position.x += 0.7
	await physics_frame
	_check(not east.intercept_point.is_finite(), "do not extrapolate a teleport")
	player.move_direction = Vector3.LEFT
	for tick in 6:
		await physics_frame
	_check(east.intercept_point.x < east.last_seen.x, "new direction")
	player.velocity = Vector3.ZERO
	player.move_direction = Vector3.RIGHT
	await physics_frame
	_check(not east.intercept_point.is_finite(), "no stale lead on reversal")
	player.health.safe = true
	await physics_frame
	_check(not east.intercept_point.is_finite(), "safe target")


func _edge_of_cover() -> void:
	await _chase()
	# 2-4-5의 이동 예측선만 가로막는 벽을 추가한다. 사수에게 인물은 여전히 보인다.
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.15, 2.2, 1.0)
	shape.shape = box
	wall.add_child(shape)
	wall.position = player.position + Vector3(0.95, 1.1, 0.0)
	current_scene.map.add_child(wall)
	for tick in 3:
		await physics_frame
	_check(east.exposure > 0.0 and center.exposure > 0.0, "still visible at the corner")
	_check(not east.intercept_point.is_finite(), "no extrapolation through a wall")
	wall.queue_free()


func _check(ok: bool, reason: String) -> void:
	if not ok:
		if not failed:
			printerr("intercept_test: FAIL ", reason, " east ", east.position, " seen ", east.last_seen, " goal ", east._goal, " lead ", east.intercept_point)
		failed = true
