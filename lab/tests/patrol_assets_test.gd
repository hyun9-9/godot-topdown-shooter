extends SceneTree
## 주차장용 군인 원본, 두 손과 총의 접점, 독립적인 걷기와 조준 전환을 확인한다.

const Trooper := preload("res://assets/patrol/trooper.tscn")
const Body := preload("res://assets/character/claude_trooper/body.res")
const GRIPS := {"LeftHand": Vector3(-0.05, -0.03, -0.08), "RightHand": Vector3(0, -0.03, 0.25)}

var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("patrol_assets_test: ", message)


func _run() -> void:
	var one := Trooper.instantiate()
	var two := Trooper.instantiate()
	root.add_child(one)
	root.add_child(two)
	var sk: Skeleton3D = one.get_node("Rig/Skeleton3D")
	var body: MeshInstance3D = sk.get_node("Body")
	var rifle: MeshInstance3D = one.get_node("Rig/Rifle")
	_check(sk.get_bone_count() == 65 and body.skin.get_bind_count() == 17, "rig")
	_check(body.mesh == Body and Body.surface_find_by_name("backpack") >= 0, "existing body and pack")
	_check(rifle.mesh != null and rifle.mesh.get_aabb().size.z > 0.8, "rifle")
	_check(one.find_children("*", "CollisionObject3D").is_empty(), "art has gameplay nodes")
	var motion: AnimationPlayer = one.get_node("Rig/AnimationPlayer")
	motion.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_check(motion.get_animation_list().size() == 4, "clip count")
	var largest := 0.0
	var samples := 0
	for clip in motion.get_animation_list():
		motion.stop()
		one.set_motion(1.35 if clip.begins_with("walk") else 0.0, clip.ends_with("_aim"))
		_check(motion.current_animation == clip, "wrong motion " + clip)
		_check(two.get_node("Rig/AnimationPlayer").current_animation == "idle", "shared pose")
		var foot := sk.find_bone("mixamorig_LeftFoot")
		var foot_z := Vector2(10, -10)
		for i in roundi(motion.current_animation_length * 60.0):
			motion.seek(float(i) / 60.0, true)
			var into_rifle := rifle.global_transform.affine_inverse() * sk.global_transform
			for joint: String in GRIPS:
				var hand := sk.get_bone_global_pose(sk.find_bone("mixamorig_" + joint))
				var error := (into_rifle * hand.origin).distance_to(GRIPS[joint])
				largest = maxf(largest, error)
			var z := sk.get_bone_global_pose(foot).origin.z
			foot_z = Vector2(minf(z, foot_z.x), maxf(z, foot_z.y))
			samples += 1
		_check(clip.begins_with("walk") == (foot_z.y - foot_z.x > 0.3), "stride " + clip)
	_check(largest < 0.01, "hand alignment %.4f" % largest)
	print("patrol_assets_test: %s, %d samples, max offset %.2f mm in rifle space" % ["FAIL" if failures else "PASS", samples, 1000.0 * largest])
	one.free()
	two.free()
	quit(1 if failures else 0)
