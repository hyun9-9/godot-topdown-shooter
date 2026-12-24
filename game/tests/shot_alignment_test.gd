extends SceneTree
const Patrol := preload("res://src/patrol/patrol.gd")
## 실제 주차장, 기존 소총, 점사, 궤적과 명중 신호를 한 발씩 연결해서 검사한다.
const Firearm := preload("res://src/combat/firearm.gd")
var failed := false
var shots := 0
var hits := 0
var metal := 0
var pending := {}
var fx: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	var player := current_scene.get_node("LocalPlayer")
	player.set_physics_process(false)
	var actor: Node = player.character
	var lot: Node = current_scene.map
	# 정지한 표적을 겨누는 기존 전투 검사는 적대 순찰로 진행한다.
	lot.patrol.orders = Patrol.Orders.ATTACK
	fx = lot.get_node("ShotFX")
	lot.bullets.fired.connect(_fired)
	lot.bullets.flew.connect(_flew)
	lot.bullets.struck.connect(_struck)
	for dodge in [false, true]:
		current_scene.restart()
		await physics_frame
		actor.look_direction = Vector3.FORWARD
		actor.move_direction = Vector3.FORWARD
		actor.wants_run = true
		for tick in 290:
			if tick == 89:
				actor.move_direction = Vector3.ZERO
			if dodge and tick == 205:
				actor.move_direction = Vector3.LEFT
			await physics_frame
		if dodge:
			_check(metal > 0 and actor.health.current == actor.health.maximum, "옆으로 달리면 차에 탄착")
		else:
			_check(hits > 0 and actor.health.current < actor.health.maximum, "노출된 민간인 피격")
		_check(pending.is_empty() and lot.bullets.flying.is_empty(), "점사 종료")
		current_scene.restart()
		_check(fx.get_child_count() == 0, "재시작 시 장면 정리")
	_test_low_wall(lot.patrol.guards[0], actor)
	await _test_roof(lot.patrol.guards[0], actor)
	print("shot_alignment_test: ", "FAIL" if failed else "PASS", ", ", shots, " shots, ", hits, " body, ", metal, " car")
	quit(1 if failed else 0)


func _test_low_wall(guard: Node3D, actor: Node3D) -> void:
	# 동쪽 담장은 서 있는 인물의 머리는 보이지만 총몸으로 칠 높이는 막힌다.
	var wall: Node3D = current_scene.map.get_node("Courtyard/Obstacles/Wall0")
	guard.global_position = wall.to_global(Vector3(0, -wall.position.y, 0.66))
	actor.global_position = wall.to_global(Vector3(0, -wall.position.y, -0.66))
	guard.look_at(actor.global_position)
	guard._watch(1.0 / 60.0)
	_check(guard.exposure > 0.0, "담장 위로 머리 노출")
	guard._strike()
	_check(actor.health.current == actor.health.maximum, "담장 너머 근접 공격 차단")
	guard.global_position -= wall.global_position * Vector3(1, 0, 1)
	actor.global_position -= wall.global_position * Vector3(1, 0, 1)
	guard._watch(1.0 / 60.0)
	guard._strike()
	_check(actor.health.current < actor.health.maximum, "같은 거리에서 장애물 없는 근접 공격")


func _test_roof(guard: Node3D, actor: Node3D) -> void:
	# 회색 승용차 지붕(1.47m) 너머로 눈에는 머리가 보여도 총구에서 쏠 수 없는 위치가 있다.
	current_scene.restart()
	actor.move_direction = Vector3.ZERO
	var before := shots
	for near_car in [true, false]:
		guard.route = [{"at": Vector2(5.8, -1.0 if near_car else 2.8), "looks": [0.0]}]
		guard.reset()
		actor.position = Vector3(5.8, 0, -5.98 if near_car else -5.78)
		for tick in 600:
			await physics_frame
			if shots > before:
				break
		_check(guard.exposure > 0.0 and guard.exposure < 0.5, "차 지붕 위로 일부 노출")
		if near_car:
			_check(shots == before, "총구에서 지붕에 막히면 발사 보류")
		else:
			_check(shots > before, "지붕 위 사선이 열리면 발사")
			guard.set_physics_process(false)
			for tick in 40:
				await physics_frame
	current_scene.restart()


func _fired(origin: Vector3, way: Vector3, shooter: Node3D) -> void:
	var model := shooter.get_node("Trooper")
	_check(model.muzzle_position().distance_to(origin) < 0.0001, "총구 위치")
	_check(way.dot(model.muzzle_direction()) > 0.99999, "총열 방향")
	_check(shooter.exposure > 0.0 and shooter.is_seen(), "서로 보일 때 발사")
	var muzzle := fx.get_child(-2) as Node3D
	_check(muzzle.has_node("Flash") and muzzle.global_position.distance_to(origin) < 0.0001, "섬광 위치")
	pending[origin] = {"way": way, "steps": 0}
	shots += 1


func _flew(start: Vector3, end: Vector3) -> void:
	# 빗나간 앞 탄과 뒤따르는 탄이 동시에 날 수 있다.
	_check(pending.has(start), "끊김 없이 이어지는 경로")
	if not pending.has(start):
		return
	var bullet: Dictionary = pending[start]
	_check(bullet.way.dot(start.direction_to(end)) > 0.99999, "발사 이후 방향 고정")
	_check(start.distance_to(end) <= Firearm.BULLET_SPEED / Engine.physics_ticks_per_second + 0.001, "틱당 이동 한계")
	var trail := fx.get_child(-1) as MeshInstance3D
	_check(trail != null and trail.to_global(Vector3.LEFT * 0.5).distance_to(start) < 0.0001, "궤적 시작")
	_check(trail != null and trail.to_global(Vector3.RIGHT * 0.5).distance_to(end) < 0.0001, "궤적 끝")
	bullet.steps += 1
	pending.erase(start)
	pending[end] = bullet


func _struck(end: Vector3, _normal: Vector3, kind: String, _victim: Node3D) -> void:
	_check(pending.has(end) and pending[end].steps > 1, "탄착점에서 궤적 종료")
	pending.erase(end)
	if kind == "metal":
		metal += 1
	elif kind == "flesh":
		hits += 1


func _check(ok: bool, label: String) -> void:
	if not ok:
		printerr("shot_alignment_test: ", label)
		failed = true
