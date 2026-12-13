extends "res://tests/move_test.gd"
## 군인 외형 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 모듈형 스킨 메시가 뼈대를 따라 움직이는지, 발이 땅에 닿는지, X Bot 메시가 숨겨졌는지 확인한다.

var body: MeshInstance3D
var vertices: PackedVector3Array
var bone_ids: PackedInt32Array
var bone_weights: PackedFloat32Array


## 꼭짓점 하나가 지금 자세에서 있는 곳 (그래픽 카드가 하는 스킨 계산을 그대로 따라 한다)
func _skinned(index: int) -> Vector3:
	var result := Vector3.ZERO
	for k in 4:
		var weight := bone_weights[index * 4 + k]
		if weight > 0.0:
			var bind := bone_ids[index * 4 + k]
			var bone := sk.find_bone(body.skin.get_bind_name(bind))
			result += weight * (sk.get_bone_global_pose(bone) * body.skin.get_bind_pose(bind) * vertices[index])
	return sk.global_transform * result



func _sample_module(label: String, highest: bool) -> int:
	body = sk.get_node(label)
	var arrays := body.mesh.surface_get_arrays(0)
	vertices = arrays[Mesh.ARRAY_VERTEX]
	bone_ids = arrays[Mesh.ARRAY_BONES]
	bone_weights = arrays[Mesh.ARRAY_WEIGHTS]
	var selected := 0
	for i in vertices.size():
		if (_skinned(i).y > _skinned(selected).y) == highest:
			selected = i
	return selected

func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	await process_frame
	root.add_child(main)
	p = main.get_node("Player")
	p.crouch_toggle = false  # 기존 검사는 누르고 있는 동안만 앉는 방식으로 돌린다 (전환식은 move_test에서 따로 검사)
	ch = p.get_node("Character")
	ch.lower_delay = 1e6  # 기존 검사는 총을 겨눈 자세로 돌린다 (내리는 자세는 carry_test에서 따로 검사)
	w = p.get_node("Weapon")
	cam = main.get_node("CameraRig/Camera3D")
	sk = ch.get_node("Model/Skeleton3D")
	await _steps(30)

	for label in ["Head","Torso","Pelvis","LeftSleeve","RightSleeve","LeftTrousers","RightTrousers","LeftBoot","RightBoot","LeftGlove","RightGlove","Vest","Helmet","Backpack"]:
		var part := sk.get_node_or_null(label) as MeshInstance3D
		_check(label, part != null and part.skin != null and part.get_node(part.skeleton) == sk)
	_check("rifle visual", ch.rifle.get_node("Visual").mesh != null)
	_check("base hidden", not sk.get_node("Beta_Surface").visible and not sk.get_node("Beta_Joints").visible)
	await _reset()
	var top_index := _sample_module("Helmet", true)
	var highest := _skinned(top_index).y
	var boot_index := _sample_module("LeftBoot", false)
	var lowest := _skinned(boot_index).y
	var floor_y := p.global_position.y
	_check("stands on the ground", absf(lowest - floor_y) < 0.06 and highest - lowest > 1.4 and highest - lowest < 1.75,
		"lowest point %.3fm above the ground, height %.2fm" % [lowest - floor_y, highest - lowest])

	# 3) 메시가 뼈를 따라간다: 걷는 동안 헬멧 꼭대기는 머리 뼈에, 군화는 발 뼈에 붙어 움직인다
	Input.action_press("move_back")
	await _steps(40)
	var boot_body := body
	var boot_arrays := body.mesh.surface_get_arrays(0)
	var boot_bone := body.skin.get_bind_name(bone_ids[boot_index * 4]).trim_prefix("mixamorig_")
	var helmet_lo := 99.0
	var helmet_hi := -99.0
	var boot_lo := 99.0
	var boot_hi := -99.0
	var boot_drift_lo := 99.0
	var boot_drift_hi := -99.0
	top_index = _sample_module("Helmet", true)
	var helmet_body := body
	var helmet_arrays := body.mesh.surface_get_arrays(0)
	for i in 90:
		body = helmet_body
		vertices = helmet_arrays[Mesh.ARRAY_VERTEX]
		bone_ids = helmet_arrays[Mesh.ARRAY_BONES]
		bone_weights = helmet_arrays[Mesh.ARRAY_WEIGHTS]
		await _step()
		var helmet_gap := _skinned(top_index).distance_to(_bone_world("Head"))
		helmet_lo = minf(helmet_lo, helmet_gap)
		helmet_hi = maxf(helmet_hi, helmet_gap)
		body = boot_body
		vertices = boot_arrays[Mesh.ARRAY_VERTEX]
		bone_ids = boot_arrays[Mesh.ARRAY_BONES]
		bone_weights = boot_arrays[Mesh.ARRAY_WEIGHTS]
		var boot := _skinned(boot_index)
		var boot_gap := boot.distance_to(_bone_world(boot_bone))
		boot_drift_lo = minf(boot_drift_lo, boot_gap)
		boot_drift_hi = maxf(boot_drift_hi, boot_gap)
		var local: Vector3 = p.global_transform.affine_inverse() * boot
		boot_lo = minf(boot_lo, local.z)
		boot_hi = maxf(boot_hi, local.z)
	Input.action_release("move_back")
	_check("mesh follows bones", helmet_hi - helmet_lo < 0.01 and boot_drift_hi - boot_drift_lo < 0.01 and boot_hi - boot_lo > 0.3,
		"helmet drift %.3fm, boot drift %.3fm from the %s bone, boot swings %.2fm with the stride" % [helmet_hi - helmet_lo, boot_drift_hi - boot_drift_lo, boot_bone, boot_hi - boot_lo])

	# 4) 앉으면 외형도 같이 낮아진다
	await _reset()
	top_index = _sample_module("Helmet", true)
	var stand_top := _skinned(top_index).y
	Input.action_press("crouch")
	await _steps(40)
	var crouch_top := _skinned(top_index).y
	_check("crouch lowers the model", stand_top - crouch_top > 0.3, "helmet %.2fm -> %.2fm" % [stand_top, crouch_top])
	Input.action_release("crouch")

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)


