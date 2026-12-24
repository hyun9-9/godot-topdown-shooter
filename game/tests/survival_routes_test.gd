extends SceneTree
## 주차장 검문 도중 같은 시점에 도주한다. 같은 시드에서 엄폐, 차 모서리, 노출, 직진을 비교한다.
## 60Hz 고정 검사. 뒤에 -- --sample 을 붙이면 세 난이도에서 각 경로를 여섯 번씩 반복한다.

const Guard := preload("res://src/patrol/guard.gd")
const Checkpoint := preload("res://src/patrol/checkpoint.gd")
const Patrol := preload("res://src/patrol/patrol.gd")
const Character := preload("res://src/character/character.gd")

## 이동 키를 바꿀 물리 틱과 방향. 시간은 검문 중 손을 든 뒤 47틱째가 기준이다.
## 차 남쪽을 돌아 뒤로 가려면 일찍 방향을 꺾어야 한다. 차 옆에 멈추면 사선에 남는다.
const ROUTES := {
	"behind": {0: Vector3.LEFT, 11: Vector3.BACK, 72: Vector3.LEFT, 137: Vector3.ZERO},
	"beside": {0: Vector3.LEFT, 23: Vector3.BACK, 53: Vector3.LEFT, 110: Vector3.ZERO},
	"open": {0: Vector3.LEFT, 33: Vector3.ZERO},
	"door": {0: Vector3.FORWARD},
}
const WINDOW := 261
const TIMEOUT := 740

var _character: Character
var _patrol: Patrol
var _shots := 0
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("survival_routes_test: ", message)
		_failed = true


func _run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	var user := current_scene.get_node("LocalPlayer")
	user.set_physics_process(false)
	_character = user.character
	_patrol = current_scene.map.patrol
	current_scene.map.bullets.fired.connect(func(_o, _d, _s): _shots += 1)
	var sample := "--sample" in OS.get_cmdline_user_args()
	var count := 6 if sample else 1
	var levels := [Patrol.Difficulty.NORMAL]
	if sample:
		_test_alignment()
		levels = [Patrol.Difficulty.EASY, Patrol.Difficulty.NORMAL, Patrol.Difficulty.HARD]
	for level: int in levels:
		current_scene.difficulty = level
		var averages := {}
		for path: String in ROUTES:
			var hp := 0.0
			var fired := 0
			var arrived := 0
			var survived := 0
			for iteration in count:
				for index in _patrol.guards.size():
					_patrol.guards[index].random_seed = 11 + iteration * 31 + index
				await _attempt(path)
				hp += _character.health.current
				fired += _shots
				arrived += int(current_scene.arrived)
				survived += int(_character.health.is_alive())
			averages[path] = hp / count
			print("survival_routes_test: %s %s n=%d HP=%.1f shots=%d alive=%d arrived=%d" % [
				Patrol.Difficulty.keys()[level], path, count, hp / count, fired, survived, arrived])
		if level == Patrol.Difficulty.NORMAL:
			_check(averages.behind > averages.beside, "차의 옆면에 걸릴 때보다 뒤로 숨는 편이 안전해야 한다")
			_check(averages.behind > averages.open, "엄폐의 이점")
	print("survival_routes_test: ", "FAIL" if _failed else "PASS")
	quit(int(_failed))


func _attempt(path: String) -> void:
	current_scene.restart()
	_shots = 0
	_character.look_direction = Vector3.FORWARD
	_character.move_direction = Vector3.FORWARD
	_character.wants_run = true
	var stop := -1
	var inspect := -1
	var fled := false
	var moves: Dictionary = ROUTES[path]
	for tick in TIMEOUT:
		await physics_frame
		match _patrol.checkpoint.phase:
			Checkpoint.Phase.STOP:
				if stop < 0:
					stop = tick
			Checkpoint.Phase.INSPECT:
				if inspect < 0:
					inspect = tick
			Checkpoint.Phase.FLED:
				fled = true
		if current_scene.arrived or not _character.health.is_alive():
			break
		if stop >= 0 and tick == stop + 30:
			_character.move_direction = Vector3.ZERO
		if inspect < 0:
			continue
		var elapsed := tick - inspect - 47
		if moves.has(elapsed):
			_character.move_direction = moves[elapsed]
		if elapsed >= WINDOW and path in ["behind", "beside"]:
			break
	_check(fled and inspect > stop and stop >= 0, path + " 검문 도중 도주")
	if path == "behind" and _character.health.is_alive():
		_check(_character.position.z > 5.75 and _character.position.x < -3.5, "승합차 뒤까지 이동")
	if path == "open":
		_check(_shots > 0, "노출된 인물에게 실제로 발사")


## 몸을 돌려 멈춘 뒤에도 조준점이 허용 각도 밖에 고정되면 계속 방아쇠를 못 당긴다.
## 총구 앞에 가림이나 동료가 전혀 없는 조건에서 수평 정렬만 분리해서 재현한다.
func _test_alignment() -> void:
	var shooter := _patrol.guards[0]
	var aim := shooter.marksman
	var missed := 0
	var trials := 0
	const STEP := 1.0 / 60.0
	for level in [Patrol.Difficulty.EASY, Patrol.Difficulty.NORMAL, Patrol.Difficulty.HARD]:
		current_scene.difficulty = level
		for distance: float in [2.5, 4.5, 8.0]:
			var muzzle := Vector3(0.0, 1.4, distance)
			for index in range(1, 201):
				trials += 1
				aim.reset(index)
				var ready := false
				for frame in 300:
					# 왼쪽으로 달리다 정면에서 멈춘다.
					var offset := maxf(20 - frame, 0) * STEP * 4.8
					var velocity := Vector3.LEFT * 4.8 if frame < 20 else Vector3.ZERO
					aim.track(muzzle, Vector3(offset, 1.2, 0), velocity, STEP)
					var direction := muzzle.direction_to(aim.aim) * Vector3(1, 0, 1)
					var facing := Vector3.FORWARD.angle_to(direction) < Guard.BODY_ALIGNMENT
					if aim.decide(facing and frame >= 20, STEP):
						ready = true
						break
				if not ready:
					missed += 1
	_check(missed == 0, "멈춘 표적을 놓친 조준 %d / %d" % [missed, trials])
	print("survival_routes_test: aim timeouts %d / %d" % [missed, trials])
