extends SceneTree
## 사격 테스트 (창 크기가 필요하므로 --headless 없이 실행).
## 커서를 과녁에 올리고 쏘면 그 과녁에 맞는지, 탄약과 재장전이 맞게 도는지 확인한다.

const PlayerScript := preload("res://scripts/player.gd")
const WeaponScript := preload("res://scripts/weapon.gd")

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _mouse(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	root.warp_mouse(pos)
	Input.parse_input_event(ev)


func _check(name: String, ok: bool, detail: String = "") -> void:
	if not ok:
		fails += 1
	print("%s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.get_node("Salvage").set_practice(true)
	var p: PlayerScript = main.get_node("Player")
	var w: WeaponScript = p.get_node("Weapon")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	await _frames(30)
	_check("input actions", InputMap.has_action("fire") and InputMap.has_action("reload"))
	_check("start ammo", w.ammo == 20 and w.reserve_ammo == 120, "%d/%d" % [w.ammo, w.reserve_ammo])

	# 1) 과녁마다: 커서를 과녁 위에 두고 3발 → 3발 모두 그 과녁에 맞아야 한다
	for t in main.get_node("Targets").get_children():
		var before_hits: int = t.hits
		var before_shots := w.shots_fired
		# 화면 밖에 있는 과녁은 커서를 올려 둘 수 없다 (화면 크기가 창과 같은 환경에서는 커서가 화면 끝에 걸려 바닥을 겨눈다).
		# 그런 과녁은 보이는 곳까지 걸어간 것처럼 플레이어를 옮겨서 쏘고, 끝나면 제자리로 돌린다.
		var home := p.global_position
		var view := root.get_visible_rect().size
		var spot := cam.unproject_position(t.global_position + Vector3(0, p.aim_height, 0))
		var moved := spot.x < 20.0 or spot.y < 20.0 or spot.x > view.x - 20.0 or spot.y > view.y - 20.0
		if moved:
			p.global_position = Vector3(home.x, home.y, t.global_position.z - 3.0)
			await _frames(90)
		_mouse(cam.unproject_position(t.global_position + Vector3(0, p.aim_height, 0)))
		await _frames(40)
		Input.action_press("fire")
		await _frames(13)
		Input.action_release("fire")
		await _frames(5)
		var shots := w.shots_fired - before_shots
		var err := Vector2(w.last_hit_position.x - p.aim_point.x, w.last_hit_position.z - p.aim_point.z).length()
		_check("hit " + t.name, shots == 3 and t.hits - before_hits == 3 and w.last_hit_collider == t,
			"shots=%d hits=%d err_from_cursor=%.2fm label=%s" % [shots, t.hits - before_hits, err, t.get_node("Label3D").text])
		if moved:
			p.global_position = home
			await _frames(90)

	_check("ammo after 12 shots", w.ammo == 8 and w.shots_hit == 12, "ammo=%d range=%d/%d" % [w.ammo, w.shots_hit, w.shots_fired])

	# 2) 빈 바닥을 쏘면 발사 수만 늘고 명중 수는 그대로
	_mouse(cam.unproject_position(p.global_position + Vector3(-3, p.aim_height, 5)))
	await _frames(40)
	Input.action_press("fire")
	await _frames(7)
	Input.action_release("fire")
	await _frames(5)
	_check("miss on empty floor", w.shots_fired == 14 and w.shots_hit == 12, "range=%d/%d" % [w.shots_hit, w.shots_fired])

	# 3) 탄창을 비우면 멈추고 자동으로 재장전에 들어간다
	Input.action_press("fire")
	await _frames(60)
	_check("stops at empty", w.shots_fired == 20 and w.ammo == 0, "shots=%d ammo=%d reloading=%s" % [w.shots_fired, w.ammo, w.is_reloading])
	Input.action_release("fire")
	await _frames(100)
	_check("reload refills", w.ammo == 20 and w.reserve_ammo == 100 and not w.is_reloading, "%d/%d" % [w.ammo, w.reserve_ammo])

	# 4) R: 일부만 쓴 탄창 재장전, 재장전 중에는 발사 불가
	Input.action_press("fire")
	await _frames(13)
	Input.action_release("fire")
	Input.action_press("reload")
	await _frames(2)
	Input.action_release("reload")
	var shots_before := w.shots_fired
	Input.action_press("fire")
	await _frames(30)
	_check("no fire while reloading", w.is_reloading and w.shots_fired == shots_before)
	Input.action_release("fire")
	await _frames(90)
	_check("R reload", w.ammo == 20 and w.reserve_ammo == 97, "%d/%d" % [w.ammo, w.reserve_ammo])

	# 커서를 첫 과녁 앞면의 위/아래에 대고 각각 실제 3D 탄착 좌표를 검사한다.
	var target: Node3D = main.get_node("Targets/Target1")
	for height in [1.55, 0.25]:
		var expected := target.to_global(Vector3(0, height, 0.15))
		_mouse(cam.unproject_position(expected))
		await _frames(45)
		Input.action_press("fire")
		await _frames(2)
		Input.action_release("fire")
		await _frames(8)
		_check("cursor height %.2f" % height, w.last_hit_collider == target and w.last_hit_position.distance_to(expected) < 0.06,
			"expected %s hit %s" % [expected, w.last_hit_position])
	# 5) 벽에 붙어서 쏘면 벽 너머가 아니라 벽에 맞아야 한다 (Wall1: z=-6, 두께 0.5)
	p.global_position = Vector3(-5, 0.05, -5.35)
	p.velocity = Vector3.ZERO
	await _frames(5)
	_mouse(cam.unproject_position(Vector3(-5, p.aim_height, -9)))
	await _frames(60)
	Input.action_press("fire")
	await _frames(2)
	Input.action_release("fire")
	await _frames(3)
	var col_name: String = w.last_hit_collider.name if w.last_hit_collider else "none"
	_check("wall blocks muzzle", col_name == "Wall1", "hit=%s at %s" % [col_name, w.last_hit_position.snappedf(0.01)])

	# 6) 잠깐 보이는 효과(파편, 탄 궤적)는 사라지고, 탄피와 탄창은 바닥에 남는다 (8단계부터 쌓인다)
	await _frames(200)
	var leftovers := 0
	var kept := 0
	for c in main.get_children():
		if c.is_in_group("debris"):
			kept += 1
		elif c is RigidBody3D or c is CPUParticles3D or (c is MeshInstance3D and c.name.begins_with("@")):
			leftovers += 1
	_check("effects cleaned up", leftovers == 0 and kept > 0, "leftovers=%d, casings and magazines kept=%d" % [leftovers, kept])

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)

