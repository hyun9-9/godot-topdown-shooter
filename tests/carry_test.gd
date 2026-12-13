extends "res://tests/move_test.gd"
## 들고 다니는 자세 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 블롭 그림자, 조준도 사격도 하지 않을 때 총 내리기, 쏘거나 조준하면 올리기, 넘는 동안 소총 메기를 확인한다.


## 소총이 향한 방향의 고저각(도). 아래를 보면 음수
func _rifle_pitch() -> float:
	return rad_to_deg(asin(clampf((-ch.rifle.global_basis.z).y, -1.0, 1.0)))


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	p = main.get_node("Player")
	p.crouch_toggle = false
	ch = p.get_node("Character")
	w = p.get_node("Weapon")
	cam = main.get_node("CameraRig/Camera3D")
	sk = ch.get_node("Model/Skeleton3D")
	var blob = p.get_node("BlobShadow")
	await _steps(30)

	# 1) 블롭 그림자: 발밑 바닥에 붙어 있고, 걸으면 따라온다
	await _reset()
	var still: float = Vector2(blob.global_position.x - p.global_position.x, blob.global_position.z - p.global_position.z).length()
	var on_floor: bool = blob.visible and absf(blob.ground_y) < 0.02 and blob.global_position.y > 0.0 and blob.global_position.y < 0.05
	Input.action_press("move_right")
	await _steps(40)
	var moving: float = Vector2(blob.global_position.x - p.global_position.x, blob.global_position.z - p.global_position.z).length()
	Input.action_release("move_right")
	_check("blob shadow under the feet", on_floor and still < 0.01 and moving < 0.06, "height %.3fm, %.3fm off while standing, %.3fm off while walking" % [blob.global_position.y, still, moving])

	# 2) 가만히 있으면 총을 내린다
	await _reset()
	await _steps(150)
	var low: float = ch.lowered
	var low_pitch := _rifle_pitch()
	_check("rifle lowers when idle", low > 0.95 and low_pitch < -25.0, "lowered %.0f%%, rifle pitch %.0f deg" % [low * 100.0, low_pitch])

	# 3) 쏘면 그 순간 올라오고, 첫 발부터 커서 위치의 과녁에 맞는다. 잠시 뒤 다시 내린다
	var t: Node3D = main.get_node("Targets/Target1")
	var to_target := t.global_position - p.global_position
	await _steps(40, to_target)
	var before_fire: float = ch.lowered
	var hits_before: int = t.hits
	Input.action_press("fire")
	await _steps(2, to_target)
	var at_first_shot: float = ch.lowered
	await _steps(11, to_target)
	Input.action_release("fire")
	await _steps(30, to_target)
	var soon_after: float = ch.lowered
	await _steps(150, to_target)
	_check("raises on the first shot", before_fire > 0.95 and at_first_shot < 0.05 and t.hits - hits_before == 3 and soon_after < 0.05 and ch.lowered > 0.95,
		"lowered %.0f%% -> %.0f%% at the first shot, hits %d/3, %.0f%% half a second later, %.0f%% after 3s" % [before_fire * 100.0, at_first_shot * 100.0, t.hits - hits_before, soon_after * 100.0, ch.lowered * 100.0])

	# 4) 우클릭 조준을 하면 올린다
	Input.action_press("aim")
	await _steps(15)
	var aimed: float = ch.lowered
	var aimed_pitch := _rifle_pitch()
	Input.action_release("aim")
	var line_pitch := rad_to_deg(asin(clampf(w.shot_direction().y, -1.0, 1.0)))
	_check("raises when aiming", aimed < 0.05 and absf(aimed_pitch - line_pitch) < 3.0, "lowered %.0f%%, rifle pitch %.0f deg (line of fire %.0f deg)" % [aimed * 100.0, aimed_pitch, line_pitch])

	# 5) 질주 중에는 내리지 않는다 (질주 모션이 총을 따로 들고 뛴다)
	await _reset()
	await _steps(120)
	await _double_tap_run()
	await _steps(70)
	_check("no lowering while sprinting", p.is_sprinting and ch.lowered < 0.05, "lowered %.0f%% at %.1f m/s" % [ch.lowered * 100.0, p.get_horizontal_speed()])

	# 6) 넘는 동안에는 소총을 가슴에 메고, 그림자는 벽 윗면에 올라간다
	await _reset()
	p.global_position = Vector3(-2.5, 0.05, 3.6)
	await _steps(20)
	Input.action_press("move_back")
	await _steps(3)
	Input.action_press("vault")
	await _steps(2)
	Input.action_release("vault")
	var slung_peak := 0.0
	var chest_gap := 99.0
	var shadow_top := 0.0
	var frames := 0
	while p.is_vaulting and frames < 200:
		await _step()
		frames += 1
		slung_peak = maxf(slung_peak, ch.slung)
		if ch.slung > 0.99:
			chest_gap = minf(chest_gap, ch.rifle.global_position.distance_to(_bone_world("Spine2")))
		shadow_top = maxf(shadow_top, blob.ground_y)
	Input.action_release("move_back")
	await _steps(20)
	_check("rifle slung while vaulting", slung_peak > 0.99 and chest_gap < 0.35 and ch.slung < 0.01 and absf(shadow_top - 0.9) < 0.02,
		"slung %.0f%%, rifle %.2fm from the chest, back in hand after (%.0f%%), shadow rode the wall top at %.2fm" % [slung_peak * 100.0, chest_gap, ch.slung * 100.0, shadow_top])

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
