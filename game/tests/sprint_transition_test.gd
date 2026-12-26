extends "res://tests/movement_test.gd"
## godot --headless --path game --fixed-fps 60 --script res://tests/sprint_transition_test.gd
## 실제 훈련장 입력으로 같은 출발점에서 제동, 탈진, 탈진 한 틱 전 해제와 조준 복귀를 비교한다.

var _last_torso := INF
var _max_step := 0.0
var _max_bend := 0.0


func _initialize() -> void:
	OS.add_logger(_errors)
	await process_frame
	root.size = Vector2i(SCREEN)
	await _start_sprint()
	await _stride_ticks(120)
	var spent := _player.stamina
	_check(_player.sprinting and spent > 0.0 and spent < 1.0, "2초 전력질주")
	_hold([])
	await _stride_ticks(150)
	_check(not _player.exhausted and _player.stamina > spent and _player.state == Character.State.IDLE, "정지 후 회복")
	var limit := await _reverse_until_tired()
	await _ease_off(limit)
	print("torso step %.2f deg  lower spine %.2f deg" % [_max_step, _max_bend])
	_check(_max_step < 2.0, "제동·탈진·직전 해제 때 상체 각도가 한 틱에 튐")
	_check(_max_bend < 14.0, "전력질주 기울기가 허리 한 마디에 몰림")
	await _look_back()
	_hold([])
	unload_current_scene()
	await process_frame
	OS.remove_logger(_errors)
	print("sprint_transition_test: ", "PASS" if _failures == 0 else "FAIL")
	quit(int(_failures != 0))


func _start_sprint() -> void:
	await _restart()
	_camera.set_view(0, -35.0, 8.0)
	_put(Vector3(-11, 0, -9))
	_last_torso = INF
	_hold([KEY_D, KEY_ALT])


func _reverse_until_tired() -> int:
	await _start_sprint()
	await _stride_ticks(180)
	_hold([KEY_A, KEY_ALT])
	var tick := 180
	while tick < 380 and not _player.exhausted:
		await _stride_ticks(1)
		tick += 1
	_check(_player.exhausted and _player.stamina == 0.0 and not _player.sprinting, "소진 시 질주 종료")
	await _stride_ticks(120)
	_check(_player.exhausted and _player.state == Character.State.WALK, "계속 눌러도 보행")
	return tick


func _ease_off(limit: int) -> void:
	await _start_sprint()
	await _stride_ticks(180)
	_hold([KEY_A, KEY_ALT])
	await _stride_ticks(limit - 181)
	var reserve := _player.stamina
	_check(_player.sprinting and reserve > 0.0 and reserve <= Character.SPRINT_COST / 60.0, "한 틱분 이하 잔량")
	_hold([KEY_A])
	await _stride_ticks(1)
	_check(_player.stamina == reserve and not _player.exhausted, "탈진 직전 해제")
	await _stride_ticks(120)
	_check(not _player.exhausted and _player.state == Character.State.WALK and _player.stamina > reserve, "걸으면서 회복")
	print("exhaustion tick ", limit, " avoided with ", reserve, " remaining")


# 인물 진행 방향 기준으로 골반부터 목까지의 기울기와 첫 척추 뼈의 상대 회전을 구분한다.
func _stride_ticks(count: int) -> void:
	var model := _player.get_node("Model")
	var rig: Skeleton3D = model.skeleton
	var hips: int = model._ids.Hips
	var spine: int = model._ids.Spine
	var neck: int = model._ids.Neck
	var rest := rig.get_bone_rest(spine).basis.orthonormalized()
	for tick in count:
		await physics_frame
		model._apply(1.0)
		var axis := rig.get_bone_global_pose(neck).origin - rig.get_bone_global_pose(hips).origin
		var angle := rad_to_deg(atan2(axis.z, axis.y))
		if is_finite(_last_torso):
			_max_step = maxf(_max_step, absf(angle - _last_torso))
		_last_torso = angle
		var relative := Basis(rig.get_bone_pose_rotation(spine)) * rest.inverse()
		_max_bend = maxf(_max_bend, absf(rad_to_deg(relative.get_euler().x)))


func _look_back() -> void:
	await _start_sprint()
	var model := _player.get_node("Model")
	var previous := {}
	var hands := 0.0
	var knees := 0.0
	var screen_step := 0.0
	var last := _camera.unproject_position(_player.global_position)
	for tick in range(1, 125):
		if tick == 51:
			_point(SCREEN * Vector2(0.1, 0.5))
			_aim(true)
		if tick == 97:
			_check(_player.global_basis.z.x > 0.9, "뒤를 조준")
			_aim(false)
		await physics_frame
		model._apply(1.0)
		var rig: Skeleton3D = model.skeleton
		# 인물 자체의 이동량은 빼고, 몸을 돌릴 때 생기는 관절 이동은 포함한다.
		for key: String in ["LeftHand", "RightHand", "LeftLeg", "RightLeg"]:
			var point := rig.global_transform * rig.get_bone_global_pose(model._ids[key]).origin - _player.global_position
			var step := point.distance_to(previous.get(key, point))
			if key.ends_with("Hand"):
				hands = maxf(hands, step)
			else:
				knees = maxf(knees, step)
			previous[key] = point
		var center := _camera.unproject_position(_player.global_position)
		screen_step = maxf(screen_step, last.distance_to(center))
		last = center
	print("per tick  hands %.2f cm  knees %.2f cm  origin %.2f px" % [hands * 100.0, knees * 100.0, screen_step])
	_check(hands < 0.16 and knees < 0.16 and screen_step < 9.0, "조준 전환 중 관절과 화면 연속성")
	_check(_player.sprinting and _player.global_basis.z.x < -0.99, "이동 방향으로 복귀")
