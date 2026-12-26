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
	var prev_knee := Vector3.ZERO
	var max_knee_step := 0.0
	var min_angle := 180.0
	for i in 100:
		model.animate(Vector3.FORWARD * speed, speed > 3.0, 0.0, DT)
		if i < 40:
			continue
		model._apply(1.0)
		var axis := _joint("Neck") - _joint("Hips")
		lean += rad_to_deg(atan2(-axis.z, axis.y))
		var left := _joint("LeftFoot")
		var right := _joint("RightFoot")
		var joint := _joint("LeftLeg")
		if i > 40:
			max_knee_step = maxf(max_knee_step, joint.distance_to(prev_knee))
		prev_knee = joint
		min_angle = minf(min_angle, rad_to_deg((_joint("LeftUpLeg") - joint).angle_to(left - joint)))
		knee = maxf(knee, joint.y)
		heel = maxf(heel, left.y)
		stride = maxf(stride, absf(left.z - right.z))
		min_foot = minf(min_foot, minf(left.y, right.y))
		# 같은 쪽의 손과 무릎은 서로 반대 방향으로 움직인다.
		var knees := joint.z - _joint("RightLeg").z
		var hands := _joint("LeftHand").z - _joint("RightHand").z
		swing += knees * hands
		var ground: float = model.wardrobe.ankle_height(0.0) + 0.035
		if left.y <= ground:
			contact += 1
		if minf(left.y, right.y) > ground + 0.015:
			airborne += 1
	return {
		"lean": lean / 60.0, "knee": knee, "heel": heel, "stride": stride,
		"max_knee_step": max_knee_step, "min_angle": min_angle,
		"contact": contact, "airborne": airborne, "swing": swing / 60.0, "lowest": min_foot,
	}


## 숨을 고를 때 발을 딛고 상체가 실제로 오르내리는지 뼈의 월드 방향으로 확인한다.
func _recovery(id: String) -> void:
	model.breath_load = 1.0
	model.breath_phase = 0.0
	for frame in 30:
		model.animate(Vector3.ZERO, false, 0.0, DT)
	model._apply(1.0)
	var low := _joint("Neck")
	var empty := low - _joint("Hips")
	var foot := _joint("LeftFoot")
	var shoulder := _joint("LeftArm")
	model.breath_phase = 0.42
	model.animate(Vector3.ZERO, false, 0.0, DT)
	model._apply(1.0)
	var high := _joint("Neck")
	var full := high - _joint("Hips")
	var stoop := rad_to_deg(atan2(-empty.z, empty.y))
	var lift := rad_to_deg(atan2(-full.z, full.y))
	var rise := _joint("LeftArm").y - shoulder.y
	if id.ends_with("normal"):
		print(id, " winded lean ", snapped(stoop, 0.1), " -> ", snapped(lift, 0.1), " shoulder lift ", snapped(rise, 0.001))
	_check(stoop > 8.0 and stoop > lift + 2.0, id + " chest opens on inhale")
	_check(high.y > low.y and rise > 0.01, id + " shoulders rise with chest")
	_check(foot.distance_to(_joint("LeftFoot")) < 0.005, id + " feet stay planted")
	model.stand_up()
	_check(model.breath_load == 0.0, id + " reset breath")


## 두 방향 모두 아픈 발의 접지 시간이 짧고, 회복 뒤 자세가 남지 않아야 한다.
func _injury(id: String) -> void:
	# 통증으로 굽힌 자세는 피격 직후의 일시적인 반동과 별도로 유지된다.
	model.stand_up()
	for frame in 40:
		model.animate(Vector3.ZERO, false, 0.0, DT)
	model._apply(1.0)
	var head := _joint("Head")
	var hand := _joint("LeftHand")
	model.pain = 1.0
	for frame in 40:
		model.animate(Vector3.ZERO, false, 0.0, DT)
	model._apply(1.0)
	_check(_joint("Head").z < head.z - 0.025, id + " protective hunch")
	_check(_joint("LeftHand").y > hand.y + 0.10, id + " bends elbow")
	for hurt in 2:
		model.stand_up()
		model.pain = 0.7
		model.limp = Vector2(0.82, 0) if hurt == 0 else Vector2(0, 0.82)
		var planted := [0, 0]
		var last_z := [0.0, 0.0]
		var low := 1.0
		for frame in 185:
			model.animate(Vector3.FORWARD * 1.7, false, 0.0, DT)
			if frame < 35:
				continue
			model._apply(1.0)
			for side in 2:
				var foot := _joint("LeftFoot" if side == 0 else "RightFoot")
				low = minf(foot.y, low)
				# 발뒤꿈치가 들리면 발목은 높아져도 앞꿈치는 땅에 닿는다.
				# 전진한 거리만큼 발이 뒤로 밀려 세계 좌표에서 고정된 틱을 센다.
				if absf(foot.z - last_z[side] - 1.7 * DT) < 0.002:
					planted[side] += 1
				last_z[side] = foot.z
		if id.ends_with("normal"):
			print(id, " injured leg ", hurt, " planted ticks ", planted)
		_check(low > 0.0, id + " injured ankle above ground")
		_check(planted[hurt] + 5 < planted[1 - hurt], id + " favors healthy side " + str(planted))
	model.stand_up()
	_check(model.pain == 0.0 and model.limp == Vector2.ZERO, id + " clears injury pose")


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
			_check(dash.min_angle >= 28.0, id + " sprint knee does not fold onto the hip")
			for gait in [run, dash]:
				_check(gait.max_knee_step < 0.15, id + " knee continuity " + str(gait.max_knee_step))
				_check(gait.contact > 0 and gait.airborne > 0, id + " both contact and flight")
				_check(gait.swing < 0, id + " arms oppose knees")
				_check(gait.lowest > 0.0, id + " ankle clear of floor")
			model.sprinting = false
			for frame in 50:
				model.animate(Vector3.ZERO, false, 0.0, DT)
			model._apply(1.0)
			var axis := _joint("Neck") - _joint("Hips")
			_check(absf(rad_to_deg(atan2(-axis.z, axis.y))) < 10.0, id + " returns to rest")
			_recovery(id)
			_injury(id)
	print("gait_test: ", "PASS" if failures == 0 else "FAIL", " 10 builds")
	quit(0 if failures == 0 else 1)
