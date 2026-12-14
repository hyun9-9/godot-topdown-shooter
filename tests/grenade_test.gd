extends "res://tests/move_test.gd"
## 수류탄과 폭발 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 던지기, 폭발이 소품을 밀고 부수는지, 빨간 드럼통과 연쇄 폭발, 개수와 F9 리셋을 확인한다.

const Explosion := preload("res://scripts/explosion.gd")

var main: Node


func _tap(action: String) -> void:
	Input.action_press(action)
	await _steps(2)
	Input.action_release(action)
	await _steps(2)


func _boom(at: Vector3) -> Node3D:
	return Explosion.spawn(main, at)


func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	ch = p.get_node("Character")
	w = p.get_node("Weapon")
	cam = main.get_node("CameraRig/Camera3D")
	sk = ch.get_node("Model/Skeleton3D")
	var thrower = p.get_node("GrenadeThrower")
	var props := main.get_node("Props")
	await _steps(30)
	_check("grenade input and stock", InputMap.has_action("grenade") and thrower.left == 4, "%d grenades" % thrower.left)

	# 1) 커서 쪽으로 던지면 그 근처에 떨어져 터진다. 던지는 동안에는 쏘지 못한다
	await _reset()
	var aim := Vector3(0, 0, -8)
	await _steps(30, aim)
	var booms: int = Explosion.count
	Input.action_press("grenade")
	await _steps(2, aim)
	Input.action_release("grenade")
	var throwing: bool = thrower.is_throwing
	var motion: bool = ch.is_action_playing("Reload")
	var shots := w.shots_fired
	Input.action_press("fire")
	await _steps(10, aim)
	Input.action_release("fire")
	var shots_during := w.shots_fired - shots
	var in_left_hand: float = ch.left_held
	var wanted := p.aim_point
	var frames := 12
	while Explosion.count == booms and frames < 300:
		await _step(aim)
		frames += 1
	var marks := root.get_tree().get_nodes_in_group("scorch")
	var last: Vector3 = marks.back().global_position if not marks.is_empty() else Vector3.ZERO
	var miss := Vector2(last.x - wanted.x, last.z - wanted.z).length()
	_check("throw motion keeps the rifle in the left hand", motion and in_left_hand > 0.99 and ch.left_held < 0.01 and not ch.is_action_playing("Reload"),
		"motion playing %s, rifle in the left hand %.0f%% during the throw, %.0f%% after" % [motion, in_left_hand * 100.0, ch.left_held * 100.0])
	_check("grenade lands by the cursor and explodes", throwing and thrower.thrown == 1 and thrower.left == 3 and Explosion.count == booms + 1 and miss < 2.0 and shots_during == 0,
		"thrown %d, left %d, exploded %.1fm from the cursor point (%.1fm away) after %.2fs, shots while throwing %d" % [thrower.thrown, thrower.left, miss, Vector2(wanted.x - p.global_position.x, wanted.z - p.global_position.z).length(), frames * DT, shots_during])

	# 2) 폭발이 드럼통을 밀어낸다
	var drum: RigidBody3D = props.get_node("Drum1")
	var drum_start := drum.global_position
	_boom(drum_start + Vector3(-1.3, -0.3, 0.2))
	await _steps(120)
	var pushed := Vector2(drum.global_position.x - drum_start.x, drum.global_position.z - drum_start.z).length()
	_check("blast pushes the drum", pushed > 0.8, "moved %.2fm" % pushed)

	# 3) 폭발이 울타리를 부수고, 근처의 빨간 드럼통이 따라 터진다 (연쇄 폭발)
	var fence: Node3D = props.get_node("Fence1")
	var red: RigidBody3D = props.get_node("DrumRed2")
	booms = Explosion.count
	_boom(fence.global_position + Vector3(0.0, 0.2, 1.0))
	await _steps(60)
	_check("blast breaks the fence and sets off the red drum", fence.planks_standing() <= 2 and fence.cells_left() < fence.cells_total() * 0.1 and fence.frame_cells_left() < 30 and red.exploded and not red.visible and Explosion.count == booms + 2,
		"planks left %d/8 (%d of %d cells), frame cells left %d, red drum exploded %s, explosions %d" % [fence.planks_standing(), fence.cells_left(), fence.cells_total(), fence.frame_cells_left(), red.exploded, Explosion.count - booms])

	# 4) 빨간 드럼통은 총에 3발 맞으면 터진다. 파란 드럼통은 터지지 않는다
	var red1: RigidBody3D = props.get_node("DrumRed1")
	var blue: RigidBody3D = props.get_node("Drum2")
	booms = Explosion.count
	for i in 3:
		red1.take_bullet(red1.global_position, Vector3.RIGHT)
		blue.take_bullet(blue.global_position, Vector3.RIGHT)
		await _steps(3)
	await _steps(20)
	_check("red drum explodes after 3 hits", red1.exploded and not blue.exploded and Explosion.count >= booms + 1, "red %s, blue %s" % [red1.exploded, blue.exploded])

	# 5) 다 쓰면 던지지 못하고, F9로 모두 되돌아온다
	thrower.left = 0
	var thrown_before: int = thrower.thrown
	await _tap("grenade")
	var refused: bool = not thrower.is_throwing and thrower.thrown == thrown_before
	await _tap("debug_reset")
	await _steps(20)
	var scorches := root.get_tree().get_nodes_in_group("scorch").filter(func(node: Node) -> bool: return not node.is_queued_for_deletion()).size()
	_check("empty stock and F9 reset", refused and thrower.left == 4 and red.visible and not red.exploded and not red1.exploded and fence.planks_standing() == 8 and fence.cells_left() == fence.cells_total() and drum.global_position.distance_to(drum_start) < 0.05 and scorches == 0,
		"refused when empty %s, grenades %d, red drums back %s, planks %d, drum %.2fm from its place, scorch marks %d" % [refused, thrower.left, red.visible and red1.visible, fence.planks_standing(), drum.global_position.distance_to(drum_start), scorches])

	# 6) 조금 떨어진 폭발은 울타리의 닿는 부분만 부순다 (빨간 드럼통에는 닿지 않는 자리). 왼쪽 기둥이 날아가도 오른쪽 기둥이 나머지를 붙잡는다
	var frame_whole: int = fence.frame_cells_left()
	booms = Explosion.count
	_boom(fence.global_position + Vector3(-1.0, 0.2, 1.9))
	await _steps(60)
	var bitten: int = fence.cells_total() - fence.cells_left()
	var frame_kept: int = fence.frame_cells_left()
	_check("a blast further away bites off a part", bitten > fence.cells_total() * 0.15 and bitten < fence.cells_total() * 0.75 and fence.planks_standing() >= 4
		and frame_kept > frame_whole * 0.25 and frame_kept < frame_whole * 0.8 and not red.exploded and Explosion.count == booms + 1,
		"%d of %d plank cells gone, %d planks still have cells, frame keeps %d of %d cells, red drum exploded %s" % [bitten, fence.cells_total(), fence.planks_standing(), frame_kept, frame_whole, red.exploded])

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
