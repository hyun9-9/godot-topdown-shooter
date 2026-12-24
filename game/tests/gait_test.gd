extends SceneTree
## 본편 민간인의 실제 골격을 한 주기 이상 측정한다. 뼈의 기준 자세는 남녀·체형마다 다를 수 있다.
## godot --headless --path game --fixed-fps 60 --script res://tests/gait_test.gd
const MODEL := preload("res://src/character/civilian_model.tscn")
const DT := 1.0 / 60.0
var model: Node3D
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		printerr("gait_test: ", description)
		failures += 1


func _joint(bone: String) -> Vector3:
	var rig: Skeleton3D = model.skeleton
	return rig.transform * rig.get_bone_global_pose(model._ids[bone]).origin


func _measure(speed: float, fast: bool) -> Dictionary:
	model.sprinting = fast
	var lean := 0.0
	var knee := 0.0
	var heel := 0.0
	var stride := 0.0
	var contact := 0
	var airborne := 0
	var swing := 0.0
	var min_foot := INF
	for i in 100:
		model.animate(Vector3.FORWARD * speed, speed > 3.0, 0.0, DT)
		if i < 40:
			continue
		model._apply(1.0)
		var axis := _joint("Neck") - _joint("Hips")
		lean += rad_to_deg(atan2(-axis.z, axis.y))
		var left := _joint("LeftFoot")
		var right := _joint("RightFoot")
		knee = maxf(knee, _joint("LeftLeg").y)
		heel = maxf(heel, left.y)
		stride = maxf(stride, absf(left.z - right.z))
		min_foot = minf(min_foot, minf(left.y, right.y))
		# 같은 쪽의 손과 무릎은 서로 반대 방향으로 움직인다.
		var knees := _joint("LeftLeg").z - _joint("RightLeg").z
		var hands := _joint("LeftHand").z - _joint("RightHand").z
		swing += knees * hands
		var ground: float = model.wardrobe.ankle_height(0.0) + 0.035
		if left.y <= ground:
			contact += 1
		if minf(left.y, right.y) > ground + 0.015:
			airborne += 1
	return {
		"lean": lean / 60.0, "knee": knee, "heel": heel, "stride": stride,
		"contact": contact, "airborne": airborne, "swing": swing / 60.0, "lowest": min_foot,
	}


func _run() -> void:
	model = MODEL.instantiate()
	root.add_child(model)
	for sex in ["male", "female"]:
		for shape in ["normal", "slim", "muscular", "chubby", "heavy"]:
			model.set_appearance(sex, shape)
			var walk := _measure(2.2, false)
			var run := _measure(4.8, false)
			var dash := _measure(6.5, true)
			var id := "%s/%s" % [sex, shape]
			if shape == "normal":
				print(id, " walk ", walk, "\n  run ", run, "\n  sprint ", dash)
			_check(run.lean > 10.0 and run.lean > walk.lean + 6.0, id + " running leans forward")
			_check(dash.lean > 18.0 and dash.lean > run.lean + 4.0, id + " distinct sprint lean")
			_check(dash.knee > run.knee and dash.heel > run.heel, id + " higher knee and recovery")
			for gait in [run, dash]:
				_check(gait.contact > 0 and gait.airborne > 0, id + " both contact and flight")
				_check(gait.swing < 0, id + " arms oppose knees")
				_check(gait.lowest > 0.0, id + " ankle clear of floor")
			model.sprinting = false
			for frame in 50:
				model.animate(Vector3.ZERO, false, 0.0, DT)
			model._apply(1.0)
			var axis := _joint("Neck") - _joint("Hips")
			_check(absf(rad_to_deg(atan2(-axis.z, axis.y))) < 10.0, id + " returns to rest")
	print("gait_test: ", "PASS" if failures == 0 else "FAIL", " 10 builds")
	quit(0 if failures == 0 else 1)
