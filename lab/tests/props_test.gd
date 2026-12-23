extends "res://tests/shoot_test.gd"
## 8단계 2차 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 드럼통과 방호벽이 총에 맞으면 밀리고 쓰러지는지, 울타리는 맞은 자리만 부서지고 받침을 잃은 부분이 떨어지는지(뼈대 포함),
## 몸으로 밀 수 있는지, F9 리셋이 되돌리는지, 발소리가 걸음에 맞춰 나는지 확인한다.


func _tilt(body: Node3D) -> float:
	return rad_to_deg(body.global_basis.y.angle_to(Vector3.UP))


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	await process_frame
	root.add_child(main)
	var p: PlayerScript = main.get_node("Player")
	var w: WeaponScript = p.get_node("Weapon")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	var props := main.get_node("Props")
	var drum: RigidBody3D = props.get_node("Drum1")
	var barrier: RigidBody3D = props.get_node("Barrier1")
	var fence: Node3D = props.get_node("Fence1")
	await _frames(60)
	var cells: int = fence.cells_total()
	var frame_cells: int = fence.frame_cells_left()
	_check("props placed", props.get_child_count() == 8 and fence.planks_standing() == 8 and cells > 500 and fence.cells_left() == cells and frame_cells > 100 and _tilt(drum) < 2.0 and _tilt(barrier) < 2.0,
		"%d props, %d planks of %d cells, frame of %d cells, drum at height %.2fm" % [props.get_child_count(), fence.planks_standing(), cells, frame_cells, drum.global_position.y])

	# 1) 드럼통: 연사하면 밀리거나 넘어간다
	p.global_position = Vector3(10, 0.05, -2.5)
	await _frames(90)
	var start := drum.global_position
	_mouse(cam.unproject_position(start))
	await _frames(40)
	Input.action_press("fire")
	await _frames(36)
	Input.action_release("fire")
	await _frames(90)
	_check("drum reacts to bullets", start.distance_to(drum.global_position) > 0.08 or _tilt(drum) > 8.0,
		"moved %.2fm, tilted %.0f deg" % [start.distance_to(drum.global_position), _tilt(drum)])

	# 2) 방호벽: 쏘면 쓰러진다
	p.global_position = Vector3(5.5, 0.05, -6.0)
	await _frames(90)
	_mouse(cam.unproject_position(barrier.global_position + Vector3(0, 0.2, 0)))
	await _frames(40)
	Input.action_press("fire")
	await _frames(30)
	Input.action_release("fire")
	await _frames(120)
	_check("barrier falls over", _tilt(barrier) > 45.0, "tilted %.0f deg" % _tilt(barrier))

	# 울타리의 부재: 널빤지 8장(0~7), 기둥 2개(8, 9), 가로대 2개(10, 11). 부서져 사라지면 번호가 밀리므로 미리 잡아 둔다
	var parts := fence.get_children()
	var posts: Array[Node] = [parts[8], parts[9]]
	var rails: Array[Node] = [parts[10], parts[11]]

	# 3) 울타리: 한 발 → 맞은 자리 둘레의 칸만 작은 조각으로 떨어지고 널빤지는 그대로 서 있다
	p.global_position = Vector3(-10.15, 0.05, -5.5)
	await _frames(90)
	_mouse(cam.unproject_position(fence.global_position + Vector3(-0.15, 0.7, 0)))
	await _frames(40)
	var shots := w.shots_fired
	Input.action_press("fire")
	await _frames(2)
	Input.action_release("fire")
	await _frames(30)
	var gone: int = cells - fence.cells_left()
	var chips := get_nodes_in_group("debris_wood_chip").size()
	var hit_plank := w.last_hit_collider as Node3D
	_check("one shot chips the fence", w.shots_fired - shots == 1 and hit_plank != null and hit_plank.get_parent() == fence and gone >= 3 and gone <= 16 and chips == gone
		and fence.planks_standing() == 8 and get_nodes_in_group("debris_wood").size() == 0,
		"%d shot, %d of %d cells gone, %d chips, %d planks standing" % [w.shots_fired - shots, gone, cells, chips, fence.planks_standing()])

	# 3-2) 구멍으로는 지나가고, 멀쩡한 곳은 막힌다
	var space := fence.get_world_3d().direct_space_state
	var hole := w.last_hit_position
	var through := space.intersect_ray(PhysicsRayQueryParameters3D.create(hole + Vector3(0, 0, 0.5), hole + Vector3(0, 0, -0.5), 1))
	var solid := space.intersect_ray(PhysicsRayQueryParameters3D.create(hole + Vector3(0, -0.2, 0.5), hole + Vector3(0, -0.2, -0.5), 1))
	_check("the hole lets things through", through.is_empty() and solid.get("collider") == hit_plank,
		"ray through the hole hit %s, ray 0.2m lower hit %s" % ["nothing" if through.is_empty() else through.collider.name, "the plank" if solid.get("collider") == hit_plank else "something else"])

	# 3-3) 위 가로대(0.95m) 위쪽을 가로로 자르면, 붙잡을 데가 없어진 윗부분이 덩어리째 떨어진다
	var tall: Node3D = parts[6]
	var tall_before: int = tall.cells_left()
	for dx in [-0.09, 0.0, 0.09]:
		tall.take_bullet(tall.global_position + Vector3(dx, 1.06 - tall.size.y * 0.5, 0.0), Vector3.FORWARD)
	await _frames(20)
	var above := 0
	for row in range(19, tall.rows):
		for column in tall.columns:
			above += int(tall.has_cell(column, row))
	var chunks := get_nodes_in_group("debris_wood").size()
	_check("a cut-off top falls as a chunk", above == 0 and chunks >= 1 and tall.cells_left() > tall_before / 2 and fence.planks_standing() == 8,
		"%d cells left above the cut, %d chunk, plank keeps %d of %d cells" % [above, chunks, tall.cells_left(), tall_before])

	# 3-4) 폭발은 닿는 범위(반경의 55%)만 부순다
	var far_plank: Node3D = parts[0]
	var near_plank: Node3D = parts[7]
	var blast := near_plank.global_position + Vector3(0.6, 0.0, 1.6)
	var far_before: int = far_plank.cells_left()
	var near_before: int = near_plank.cells_left()
	for plank in [far_plank, near_plank]:
		plank.take_blast_within(blast, 4.0)
	var far_away := far_plank.global_position.distance_to(blast)
	var near_away := near_plank.global_position.distance_to(blast)
	await _frames(10)
	var near_left: int = near_plank.cells_left() if is_instance_valid(near_plank) else 0   # 칸이 다 없어진 널빤지는 사라진다
	_check("a blast breaks only what it reaches", far_plank.cells_left() == far_before and near_left < near_before * 0.6,
		"plank %.1fm away keeps %d of %d cells, plank %.1fm away keeps %d of %d" % [far_away, far_plank.cells_left(), far_before, near_away, near_left, near_before])

	# 3-5) 뼈대도 부서진다. 널빤지 뒤의 가로대 두 줄을 양옆에서 끊으면 그 널빤지가 통째로 쓰러진다
	var hung: Node3D = parts[3]
	var standing_before: int = fence.planks_standing()
	var frame_before: int = fence.frame_cells_left()
	for rail: Node3D in rails:
		for side in [-0.15, 0.15]:
			for row in [-0.0175, 0.0175]:      # 가로대는 세로로 두 칸이라 위아래를 한 발씩 맞아야 끊긴다
				rail.take_bullet(Vector3(hung.global_position.x + side, rail.global_position.y + row, rail.global_position.z), Vector3.FORWARD)
	await _frames(20)
	var hung_left: int = hung.cells_left() if is_instance_valid(hung) else 0
	_check("a plank falls when its rails are cut", hung_left == 0 and fence.planks_standing() == standing_before - 1 and fence.frame_cells_left() < frame_before - 8,
		"plank keeps %d cells, %d of %d planks still standing, frame %d -> %d cells" % [hung_left, fence.planks_standing(), standing_before, frame_before, fence.frame_cells_left()])

	# 3-6) 기둥 밑동을 끊으면 기둥이 쓰러진다. 한쪽만 끊기면 반대쪽 기둥이 버티고, 둘 다 끊기면 가로대와 널빤지가 모두 무너진다
	var after_one := -1
	for post: Node3D in posts:
		for side in [-0.025, 0.025]:
			post.take_bullet(Vector3(post.global_position.x + side, 0.15, post.global_position.z + 0.05), Vector3.FORWARD)
		await _frames(10)
		if after_one < 0:
			after_one = fence.planks_standing()
	await _frames(20)
	_check("the fence comes down with its posts", after_one >= 1 and fence.planks_standing() == 0 and fence.cells_left() == 0 and fence.frame_cells_left() <= 12,
		"%d planks hanging on after one post, %d after both, frame keeps %d of %d cells (the stumps)" % [after_one, fence.planks_standing(), fence.frame_cells_left(), frame_cells])

	# 4) F9: 소품이 처음 자리로 돌아오고 조각이 치워진다
	main.get_node("HUD").reset_all()
	await _frames(30)
	_check("reset restores props", start.distance_to(drum.global_position) < 0.03 and _tilt(drum) < 2.0 and _tilt(barrier) < 2.0
		and fence.planks_standing() == 8 and fence.cells_left() == cells and fence.frame_cells_left() == frame_cells and get_nodes_in_group("debris").size() == 0,
		"drum %.2fm from its place, barrier tilt %.0f deg, %d planks with %d of %d cells, frame %d of %d, %d debris" % [start.distance_to(drum.global_position), _tilt(barrier), fence.planks_standing(), fence.cells_left(), cells, fence.frame_cells_left(), frame_cells, get_nodes_in_group("debris").size()])

	# 5) 발소리: 걷는 동안 걸음 주기에 맞춰 나고, 서 있으면 안 난다
	var feet: Node = p.get_node("Footsteps")
	_mouse(cam.unproject_position(p.global_position + Vector3(0, 0, -4)))
	await _frames(30)
	var before: int = feet.steps
	Input.action_press("move_back")
	await _frames(150)
	var cadence: float = p.get_node("Character").cadence
	Input.action_release("move_back")
	var walked: int = feet.steps - before
	await _frames(60)
	var idle: int = feet.steps - before - walked
	_check("footsteps follow the stride", absf(walked - cadence * 2.0 * 2.5) < 2.5 and walked >= 6 and idle <= 1,
		"%d steps in 2.5s at %.2f cycles/s, %d while standing" % [walked, cadence, idle])
	# 장비 소리는 달릴 때만 난다
	var quiet: int = feet.rattles
	Input.action_press("run")
	Input.action_press("move_forward")
	await _frames(120)
	Input.action_release("move_forward")
	Input.action_release("run")
	await _frames(30)
	_check("gear rattles only when running", quiet == 0 and feet.rattles >= 4, "%d while walking, %d in 2s of running" % [quiet, feet.rattles])

	# 6) 몸으로 밀기: 드럼통 쪽으로 걸어가면 밀려난다
	p.global_position = Vector3(10, 0.05, -4.2)
	await _frames(60)
	Input.action_press("move_forward")
	await _frames(120)
	Input.action_release("move_forward")
	await _frames(30)
	_check("player pushes the drum", start.z - drum.global_position.z > 0.3 and p.global_position.z < -5.0,
		"drum pushed %.2fm, player at z %.2f" % [start.z - drum.global_position.z, p.global_position.z])

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
