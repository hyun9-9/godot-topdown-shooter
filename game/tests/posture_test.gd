extends SceneTree
## 기본 대기 자세의 관절, 지지발, 실제 인체·셔츠 단면을 검사한다. 이동 주기는 gait_test에서 검사한다.
## godot --headless --path game --fixed-fps 60 --script res://tests/posture_test.gd
const MODEL := preload("res://src/character/civilian_model.tscn")
const DT := 1.0 / 60.0
var model: Node3D
var failures := 0
var samples := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		printerr("posture_test: ", description)
		failures += 1


func _joint(bone: String) -> Vector3:
	# 스킨과 같은 좌표계. +Z가 얼굴 방향이다.
	return model.skeleton.get_bone_global_pose(model._ids[bone]).origin


func _stance(label: String) -> void:
	var feet := [_joint("LeftFoot"), _joint("RightFoot")]
	var drift := 0.0
	var knee_range := Vector2(INF, -INF)
	var hip_range := Vector2(INF, -INF)
	var breath_range := Vector2(INF, -INF)
	var behind := 0.0
	var chin := 0.0
	var pelvis := 0.0
	for tick in 420:
		model.animate(Vector3.ZERO, false, 0.0, DT)
		if tick % 4 != 0:
			continue
		model._apply(1.0)
		var shoulder := (_joint("LeftArm") + _joint("RightArm")) * 0.5
		var hips := _joint("Hips")
		behind = maxf(behind, absf(hips.z - shoulder.z))
		pelvis = maxf(pelvis, hips.z - (_joint("LeftFoot").z + _joint("RightFoot").z) * 0.5)
		chin = maxf(chin, absf(_joint("Head").z - shoulder.z))
		hip_range = Vector2(minf(hip_range.x, hips.x), maxf(hip_range.y, hips.x))
		var height := shoulder.y - hips.y
		breath_range = Vector2(minf(breath_range.x, height), maxf(breath_range.y, height))
		for i in 2:
			var side := "Left" if i == 0 else "Right"
			var ankle := _joint(side + "Foot")
			var knee := _joint(side + "Leg")
			var angle := rad_to_deg((knee - _joint(side + "UpLeg")).angle_to(ankle - knee))
			knee_range = Vector2(minf(knee_range.x, angle), maxf(knee_range.y, angle))
			drift = maxf(drift, ankle.distance_to(feet[i]))
	_check(behind < 0.015 and chin < 0.015, label + " 어깨와 머리 정렬")
	_check(pelvis < 0.04, label + " 정지 시 발목보다 골반이 너무 앞으로 밀림")
	_check(knee_range.x > 5.0 and knee_range.y < 19.0, label + " 무릎 " + str(knee_range))
	_check(drift < 0.002, label + " 발 미끄러짐 " + str(drift))
	_check(hip_range.y - hip_range.x > 0.013, label + " 무게 이동")
	_check(breath_range.y - breath_range.x > 0.001, label + " 어깨 호흡")
	_check(absf(_joint("LeftHand").z - _joint("RightHand").z) > 0.01, label + " 손 비대칭")


# 방어 시 팔을 올려도 어깨가 뒤로 빠지지 않고, 뒷걸음에도 등이 뒤로 젖지 않아야 한다.
func _guard_stance(label: String) -> void:
	var rear := 0.0
	for frame in 100:
		model.guarding = frame < 75
		var speed := 2.2 if frame >= 25 and frame < 75 else 0.0
		model.animate(Vector3.BACK * speed, false, 0.0, DT)
		model._apply(1.0)
		var shoulders := (_joint("LeftArm") + _joint("RightArm")) * 0.5
		rear = maxf(rear, _joint("Hips").z - shoulders.z)
	_check(rear < 0.015, "%s 방어·후진 중 어깨가 %.1fcm 뒤로 젖음" % [label, rear * 100.0])


func _curl(bone: String) -> float:
	var idx: int = model._ids[bone]
	var rest: Quaternion = model.skeleton.get_bone_rest(idx).basis.get_rotation_quaternion()
	return rest.angle_to(model.skeleton.get_bone_pose_rotation(idx))


func _first_step(label: String) -> void:
	var hip := _joint("Hips")
	var hand := _joint("LeftHand")
	model.animate(Vector3.FORWARD * 2.2, false, 0.0, DT)
	model._apply(1.0)
	_check(_joint("Hips").distance_to(hip) < 0.012, label + " 첫발에 골반이 튐")
	_check(_joint("LeftHand").distance_to(hand) < 0.04, label + " 첫발에 팔이 튐")


# 각 정점에 현재 뼈 변환을 적용한다. w는 팔에 속한 가중치 합이다.
func _skin(part: MeshInstance3D, arrays: Array, ease: float) -> PackedVector4Array:
	var poses: Array[Transform3D] = []
	var arms: Array[bool] = []
	for i in part.skin.get_bind_count():
		var bone := part.skin.get_bind_name(i)
		var index: int = model.skeleton.find_bone(bone)
		poses.append(model.skeleton.get_bone_global_pose(index) * part.skin.get_bind_pose(i))
		arms.append("Arm" in bone or "Hand" in bone)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := bones.size() / points.size()
	var result := PackedVector4Array()
	for i in points.size():
		var p := Vector3.ZERO
		var n := Vector3.ZERO
		var arm := 0.0
		for j in stride:
			var index := i * stride + j
			var weight := weights[index]
			if weight == 0.0:
				continue
			var bind := bones[index]
			p += poses[bind] * points[i] * weight
			n += poses[bind].basis * normals[i] * weight
			if arms[bind]:
				arm += weight
		if ease != 0.0:
			p += n.normalized() * ease * arrays[Mesh.ARRAY_COLOR][i].r
		result.append(Vector4(p.x, p.y, p.z, arm))
	return result


# 수평 단면을 깊이 2mm마다 훑는다. 봉제선에서 이어지는 혼합 영역을 제외하고
# 같은 깊이의 몸통 최외곽과 소매 최내곽을 비교한다.
func _section(points: PackedVector4Array, indices: PackedInt32Array, side: float, y: float) -> float:
	var rows := {}
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i + 1]]
		var c := points[indices[i + 2]]
		if minf(a.y, minf(b.y, c.y)) >= y or maxf(a.y, maxf(b.y, c.y)) < y:
			continue
		# a만 절단면 반대편에 위치하도록 정렬한다.
		if (a.y < y) == (b.y < y):
			var tmp := a
			a = c
			c = tmp
		elif (a.y < y) == (c.y < y):
			var tmp := a
			a = b
			b = tmp
		var u := a.lerp(b, (y - a.y) / (b.y - a.y))
		var v := a.lerp(c, (y - a.y) / (c.y - a.y))
		if side * (u.x + v.x) <= 0.0:
			continue
		var arm := minf(u.w, v.w) > 0.7
		if not arm and maxf(u.w, v.w) >= 0.3:
			continue
		for z in range(ceili(minf(u.z, v.z) * 500), ceili(maxf(u.z, v.z) * 500)):
			var x := side * lerpf(u.x, v.x, (z * 0.002 - u.z) / (v.z - u.z))
			var row: Vector3 = rows.get(z, Vector3(-INF, INF, 0))
			if arm:
				row.y = minf(x, row.y)
				row.z += 1
			else:
				row.x = maxf(x, row.x)
			rows[z] = row
	var gap := INF
	for row: Vector3 in rows.values():
		if row.z >= 2:
			gap = minf(gap, row.y - row.x)
	return gap


func _clearance(part: MeshInstance3D, label: String, swinging := false) -> void:
	var ease := 0.0
	if part == model.wardrobe.parts.top and model.wardrobe.worn.top == "basic_shirt":
		ease = part.material_override.get_shader_parameter("ease")
	var arrays := part.mesh.surface_get_arrays(0)
	var points := _skin(part, arrays, ease)
	var indices: PackedInt32Array
	if arrays[Mesh.ARRAY_INDEX] == null:
		indices = PackedInt32Array(range(points.size()))
	else:
		indices = arrays[Mesh.ARRAY_INDEX]
	for side in [1.0, -1.0]:
		var bone := "LeftArm" if side > 0.0 else "RightArm"
		var covered := 0
		for cm in [10, 12, 14, 16, 18, 20, 22]:
			var gap := _section(points, indices, side, _joint(bone).y - cm * 0.01)
			# 팔을 앞뒤로 크게 휘두르거나 방어할 때는 일부 높이에는 두 부위가 공유하는 깊이가 없다.
			if swinging and gap == INF:
				continue
			covered += 1
			_check(is_finite(gap) and gap > 0.001, "%s %s -%dcm 간격 %.2fmm" % [label, bone, cm, gap * 1000])
		_check(covered > 0, label + " " + bone + " 단면 측정 누락")


# -- --motion 옵션으로 기본 셔츠의 동작별 간격을 검사한다. 속도별로 한 주기를 8등분한다.
func _motion(label: String) -> void:
	var speeds := {"walk": 2.2, "run": 4.8, "sprint": 6.5}
	for state in ["idle", "pain", "guard", "winded", "walk", "run", "sprint"]:
		var speed: float = speeds.get(state, 0.0)
		model.pain = 1.0 if state == "pain" else 0.0
		model.guarding = state == "guard"
		model.breath_load = 1.0 if state == "winded" else 0.0
		model.breath_phase = 0.42
		model.sprinting = state == "sprint"
		for tick in 65:
			model.animate(Vector3.FORWARD * speed, speed > 3.0, 0.0, DT)
		var count := 8 if speed > 0.0 else 4 if state == "idle" else 1
		for i in count:
			model._phase = i / 8.0
			model._time = i * 1.5
			model.animate(Vector3.FORWARD * speed, speed > 3.0, 0.0, 0.0)
			model._apply(1.0)
			_clearance(model.wardrobe.parts.top, "%s %s %d" % [label, state, i], speed > 0.0 or state == "guard")
			samples += 1


# 골반 기준 뒤쪽 바지 표면. 뼈 위치만으로는 둔부 윤곽이 달라져도 놓친다.
func _seat(label: String, build: String) -> void:
	var pants: MeshInstance3D = model.wardrobe.parts.bottom
	var points := _skin(pants, pants.mesh.surface_get_arrays(0), 0.0)
	var hip := _joint("Hips")
	var depth := 0.0
	for p in points:
		if p.y > hip.y - 0.17 and p.y < hip.y + 0.02:
			depth = maxf(depth, hip.z - p.z)
	var limit: float = {"heavy": 0.165, "chubby": 0.15}.get(build, 0.14)
	_check(depth > 0.10 and depth < limit, "%s 골반 뒤 %.1fcm" % [label, depth * 100])


func _run() -> void:
	for sex in ["male", "female"]:
		for build in ["slim", "normal", "muscular", "chubby", "heavy"]:
			var label: String = sex + "/" + build
			model = MODEL.instantiate()
			model.set_appearance(sex, build)
			root.add_child(model)
			model.set_process(false)
			var shirt: MeshInstance3D = model.wardrobe.parts.top
			_clearance(model.wardrobe.body, label + " 인체")
			_clearance(shirt, label + " 셔츠")
			_seat(label, build)
			_stance(label)
			_check(absf(_curl("LeftHandIndex1") - _curl("RightHandIndex1")) > 0.02, label + " 검지 비대칭")
			_check(_curl("LeftHandPinky1") > _curl("LeftHandIndex1") + 0.08, label + " 손가락 굽힘")
			for outfit in ["armored", "trooper", "jacket"]:
				if outfit == "jacket":
					model.wardrobe.wear_set("civilian")
					_check(model.wardrobe.wear("uniform_jacket"), label + " 군복 상의")
				else:
					_check(model.wardrobe.wear_set(outfit), label + " " + outfit)
				model.animate(Vector3.ZERO, false, 0.0, DT)
				model._apply(1.0)
				_clearance(shirt, label + " " + outfit)
			model.wardrobe.wear_set("civilian")
			model.animate(Vector3.ZERO, false, 0.0, DT)
			model._apply(1.0)
			_first_step(label)
			_guard_stance(label)
			if "--motion" in OS.get_cmdline_user_args():
				_motion(label)
			model.free()
	if samples > 0:
		print("기본 셔츠 동작 표본 ", samples)
	print("posture_test: ", "PASS" if failures == 0 else "FAIL", " 10 builds")
	quit(0 if failures == 0 else 1)
