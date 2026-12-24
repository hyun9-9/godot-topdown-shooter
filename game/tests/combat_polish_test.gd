extends SceneTree
## 같은 인물과 같은 발사점에서 직격·스침·엄폐를 가르고, 난이도별 첫 조준과 부상 회복을 비교한다.
## godot --headless --path game --fixed-fps 60 --script res://tests/combat_polish_test.gd

const Character := preload("res://src/character/character.gd")
const Patrol := preload("res://src/patrol/patrol.gd")
const Firearm := preload("res://src/combat/firearm.gd")
const Marksman := preload("res://src/patrol/marksman.gd")
const Lot := preload("res://src/world/parking_lot.gd")
const Hud := preload("res://src/ui/combat_hud.gd")

var _actor: Character
var _lot: Lot
var _hud: Hud
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, note: String) -> void:
	if not ok:
		printerr("combat_polish_test: ", note)
		_failed = true


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	current_scene._unhandled_key_input(event)


func _run() -> void:
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	var user := current_scene.get_node("LocalPlayer")
	user.set_physics_process(false)
	_actor = user.character
	_hud = current_scene.get_node("CombatHud")
	_lot = current_scene.map
	await _difficulty()
	_lot.patrol.watch(null)
	await _miss_and_hit()
	await _reactions()
	await _injury()
	await _marks()
	print("combat_polish_test: ", "FAIL" if _failed else "PASS")
	quit(int(_failed))


func _stand() -> void:
	_actor.wants_run = false
	_actor.wants_crouch = false
	_actor.look_direction = Vector3.FORWARD
	_actor.move_direction = Vector3.ZERO
	current_scene.restart()
	_actor.position = Vector3.ZERO
	_actor.reset_physics_interpolation()
	await _ticks(4)


func _fire(at: Vector3, way := Vector3.FORWARD) -> void:
	_lot.bullets.fire(null, at, at, way, Firearm.BULLET_SPEED, Firearm.DAMAGE)


func _difficulty() -> void:
	var gun := _lot.patrol.guards[0].marksman
	_check(current_scene.difficulty == Patrol.Difficulty.NORMAL, "보통 시작")
	_check(gun.aim_time == Marksman.AIM_TIME and gun.reaim_time == Marksman.REAIM_TIME and gun.spread == 1.0, "기존 조준 유지")
	gun.decide(true, 1.0 / 60.0)
	gun.decide(true, 0.2)
	var progress := gun.readiness()
	_key(KEY_G)
	_check(current_scene.difficulty == Patrol.Difficulty.HARD and gun.readiness() == progress, "변경해도 진행 중 조준 보존")
	var delay := {}
	var error := {}
	for level in [Patrol.Difficulty.HARD, Patrol.Difficulty.EASY, Patrol.Difficulty.NORMAL]:
		current_scene.restart()
		_check(_lot.patrol.difficulty == level, "R 후 난이도 유지")
		var elapsed := 0
		var miss := 0.0
		for seed_id in range(1, 33):
			gun.reset(seed_id)
			var frames := 0
			while frames < 120:
				gun.track(Vector3(0, 0, 8), Vector3.ZERO, Vector3.ZERO, 1.0 / 60.0)
				if gun.decide(true, 1.0 / 60.0):
					break
				frames += 1
			_check(frames >= 30 and frames < 120, "피할 틈이 있는 첫 조준")
			elapsed = frames
			miss += gun.aim.length()
		delay[level] = elapsed
		error[level] = miss / 32.0
		_check(_lot.patrol.guards[1].marksman.spread == gun.spread, "순찰대 공통 난이도")
		_key(KEY_G)
	for sample: Dictionary in [delay, error]:
		_check(sample[Patrol.Difficulty.EASY] > sample[Patrol.Difficulty.NORMAL] and sample[Patrol.Difficulty.NORMAL] > sample[Patrol.Difficulty.HARD], "쉬울수록 늦고 덜 정확함")
	print("combat_polish_test: 첫 조준 틱 ", delay, " 8m 평균 오차 ", error)
	_key(KEY_F6)
	await _ticks(2)
	_key(KEY_F6)
	await _ticks(2)
	_lot = current_scene.map
	_check(_lot.patrol.difficulty == Patrol.Difficulty.HARD, "맵을 바꿔도 설정 유지")
	current_scene.difficulty = Patrol.Difficulty.NORMAL


func _miss_and_hit() -> void:
	var camera := current_scene.get_node("QuarterCamera")
	await _stand()
	_fire(Vector3(0.38, 1.6, 5))
	await _ticks(5)
	_check(_hud._passes.size() == 1 and _hud._hits.is_empty() and _actor.health.current == 100.0, "근접 통과는 흰 표시만")
	_check(camera._jolt_time < 0.15, "가까운 탄만 약하게 반응")
	var right: Vector2 = camera.unproject_position(Vector3.RIGHT) - camera.unproject_position(Vector3.ZERO)
	_check(not _hud._passes.is_empty() and right.dot(_hud._passes[0].toward) > 0.0, "실제로 지나간 쪽")
	await _ticks(15)
	_check(_hud._passes.is_empty(), "스침 표시 소멸")
	_key(KEY_F9)
	_fire(Vector3(-0.38, 1.6, 5))
	await _ticks(5)
	_check(is_inf(camera._jolt_time) and _hud._passes.size() == 1, "F9를 끄면 표시만")
	_key(KEY_F9)
	await _stand()
	_fire(Vector3(1.1, 1.6, 5))
	await _ticks(5)
	_check(is_inf(camera._jolt_time) and _hud._passes.size() == 1, "먼 스침은 표시만")
	await _stand()
	_fire(Vector3(0, 1.2, 5))
	await _ticks(5)
	_check(_hud._hits.size() == 1 and _hud._passes.is_empty(), "직격과 스침을 구별")
	var before: Vector3 = camera._jolt
	_lot.passed_by.emit(_actor.global_position + Vector3.RIGHT * 0.38, 0.38)
	_check(camera._jolt == before, "스침이 피격 반동을 덮지 않음")
	current_scene.restart()
	_check(_hud._hits.is_empty() and _hud._passes.is_empty() and is_inf(camera._jolt_time), "재시작 시 반동 제거")


## 카메라가 흔들리지 않아도 피격 부위가 뼈의 움직임으로 구분되어야 한다.
func _reactions() -> void:
	var skeleton: Skeleton3D = _actor.get_node("Model").skeleton
	var head := skeleton.find_bone("mixamorig_Head")
	var hip := skeleton.find_bone("mixamorig_Hips")
	var angles: Array[float] = []
	var drops: Array[float] = []
	for height: float in [1.2, 1.65, 0.4]:
		await _stand()
		await process_frame
		var before := skeleton.get_bone_pose_rotation(head)
		var waist := skeleton.get_bone_global_pose(hip).origin.y
		_actor.take_hit(17, Vector3.RIGHT, Vector3(-0.14, height, 0.0))
		await _ticks(5)
		await process_frame
		angles.append(before.angle_to(skeleton.get_bone_pose_rotation(head)))
		drops.append(waist - skeleton.get_bone_global_pose(hip).origin.y)
	_check(angles[1] > angles[0] + 0.05, "머리 직격은 목과 고개가 더 꺾임")
	_check(drops[2] > drops[0] + 0.025 and _actor.limp_side < 0, "다리 직격은 맞은 쪽 무릎이 꺾임")
	_actor.take_hit(500.0, Vector3.LEFT, _actor.position + Vector3.UP)
	await _ticks(68)
	_check(_actor.state == Character.State.DOWN and _actor.limp == 0.0, "쓰러지면 보행 동작 해제")
	var wrist := skeleton.find_bone("mixamorig_LeftHand")
	var at := skeleton.global_transform * skeleton.get_bone_global_pose(wrist).origin
	_check(at.y > 0.02, "바닥에 닿은 손목의 높이")
	await _ticks(65)
	await process_frame
	var settled := skeleton.global_transform * skeleton.get_bone_global_pose(wrist).origin
	_check(at.distance_to(settled) < 0.001, "쓰러진 뒤 숨쉬는 동작도 정지")
	print("combat_polish_test: 몸통·머리·다리 피격 시 고개 회전 ", angles, " 골반 하강 ", drops)


func _injury() -> void:
	await _stand()
	for y in [1.2, 1.65]:
		_actor.take_hit(17.0, Vector3.LEFT, Vector3.UP * y)
		_check(_actor.limp == 0.0, "상체 부상은 보행 유지")
	await _stand()
	_actor.health.safe = true
	_actor.take_hit(17.0, Vector3.FORWARD, Vector3.UP * 0.4)
	_check(_actor.limp == 0.0, "안전 상태에서 부상 없음")
	_actor.health.safe = false
	_fire(Vector3(0.12, 0.4, 5))
	await _ticks(5)
	var first := _actor.limp
	_check(first > 0.0 and first < 1.0 and is_equal_approx(_actor.health.current, 89.8), "다리 직격")
	_actor.take_hit(17.0, Vector3.FORWARD, Vector3(0.12, 0.4, 0))
	_check(_actor.limp > first and _actor.limp <= 1.0, "다리 연속 피격")
	_actor.move_direction = Vector3.FORWARD
	_actor.wants_run = true
	await _ticks(26)
	var speed := absf(_actor.velocity.z)
	_check(speed >= _actor.run_speed * 0.65 and speed < _actor.run_speed * 0.96, "감속 중에도 달리기 가능")
	_actor.move_direction = Vector3.ZERO
	# 처치 전에는 다리를 오래 절지만 지혈하면 기존 속도로 낫는다.
	await _ticks(245)
	_check(_actor.bleeding and _actor.limp > 0.7, "지혈 전에는 부상 유지")
	current_scene.building.district.life.bandage = 1
	_key(KEY_3)
	_check(not _actor.bleeding and _actor.limp > 0.7, "지혈 직후에는 부상 유지")
	for tick in 780:
		if is_zero_approx(_actor.limp):
			break
		await physics_frame
	_check(is_zero_approx(_actor.limp), "절뚝거림 회복")
	_actor.move_direction = Vector3.FORWARD
	await _ticks(22)
	_check(is_equal_approx(absf(_actor.velocity.z), _actor.run_speed), "달리기 속도 복귀")
	print("combat_polish_test: 다리 부상 ", speed, " 회복 ", absf(_actor.velocity.z))
	_actor.take_hit(17.0, Vector3.FORWARD, _actor.position + Vector3.UP * 0.4)
	current_scene.restart()
	_check(_actor.limp == 0.0, "재시작 직후 다리 회복")


func _marks() -> void:
	await _stand()
	var marks := _lot.impact_marks
	_fire(Vector3(0, 1.2, 5))
	await _ticks(6)
	_check(marks.get_child_count() == 1, "피격 지점에만 혈흔 한 묶음")
	if marks.get_child_count() != 1:
		return
	var blood := marks.get_child(0) as MeshInstance3D
	_check(blood.get_meta("kind") == "flesh" and blood.position.y > 0.0 and blood.position.y < 0.04, "바닥에 붙은 혈흔")
	_check(blood.position.distance_to(_actor.position) < 0.2, "피격자 발밑")
	var at := blood.position
	_actor.position = Vector3(0, 0, -2)
	_fire(Vector3(-1, 1.2, 4.5), Vector3.LEFT)
	_fire(Vector3(8.3, 0.7, 5.0), Vector3.RIGHT)
	await _ticks(4)
	_check(marks.get_child_count() == 3 and blood.position == at, "이동해도 혈흔과 탄흔 고정")
	var metal := false
	var wall := false
	for mark: MeshInstance3D in marks.get_children():
		match mark.get_meta("kind"):
			"metal":
				metal = mark.global_basis.y.normalized().x > 0.9 and absf(mark.position.x + 3.655) < 0.025
			"concrete":
				wall = mark.global_basis.y.normalized().x < -0.9 and absf(mark.position.x - 8.985) < 0.025
	_check(metal and wall, "승합차와 담장의 실제 면에 탄흔")
	_actor.health.safe = true
	marks.add_mark(_actor.position, Vector3.UP, "flesh", _actor)
	_check(marks.get_child_count() == 3, "안전한 인물은 혈흔 없음")
	for i in 70:
		marks.add_mark(Vector3(0.0, 0, i * 0.03), Vector3.UP, "concrete", _lot.get_node("Ground"))
	_check(marks.get_child_count() == 64 and not blood.is_inside_tree(), "가장 오래된 자국부터 정리")
	_lot.bullets.reset()
	_check(marks.get_child_count() == 64, "잔탄만 제거하면 흔적 유지")
	current_scene.restart()
	_check(marks.get_child_count() == 0, "재시작 시 모두 정리")
