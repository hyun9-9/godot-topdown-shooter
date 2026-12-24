extends SceneTree
## 총구 마커와 실제 총열의 끝, 양손, 반동 복귀를 서로 다른 방향과 보폭으로 비교한다.

const Trooper := preload("res://assets/patrol/trooper.tscn")
const GRIP := {"LeftHand": Vector3(-0.05, -0.03, -0.08), "RightHand": Vector3(0, -0.03, 0.25)}
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("rifle_aim_test: ", detail)


func _run() -> void:
	var unit := Trooper.instantiate()
	root.add_child(unit)
	unit.position = Vector3(2.3, 0, 4.6)
	var rifle: MeshInstance3D = unit.rifle
	var sk: Skeleton3D = unit.get_node("Rig/Skeleton3D")
	var barrel: PackedVector3Array = rifle.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var center := Vector3.ZERO
	var count := 0
	for p in barrel:
		if p.z < rifle.mesh.get_aabb().position.z + 0.0001:
			center += p
			count += 1
	center /= count
	_check(count > 2 and center.distance_to(rifle.to_local(unit.muzzle_position())) < 0.0001, "tip of barrel")
	var grip_error := 0.0
	var miss := 0.0
	for frame in 180:
		var moving := (frame / 45) % 2 == 1
		unit.rotation.y = frame * 0.027
		unit.set_motion(2.5 if moving else 0.0, true)
		await physics_frame
		var goal: Vector3 = unit.global_transform * Vector3(0.4 * sin(frame * 0.15), 0.68 + 0.85 * absf(cos(frame * 0.11)), -1.45 - float(frame % 15) * 0.7)
		unit.aim_at_point(goal + Vector3(0.1, 0, 0))
		unit.aim_at_point(goal)
		var ray: Vector3 = goal - unit.muzzle_position()
		miss = maxf(miss, ray.distance_to(unit.muzzle_direction() * ray.length()))
		for hand: String in GRIP:
			var id := sk.find_bone("mixamorig_" + hand)
			var at := rifle.to_local(sk.to_global(sk.get_bone_global_pose(id).origin))
			grip_error = maxf(grip_error, at.distance_to(GRIP[hand]))
	_check(miss < 0.001, "barrel alignment")
	_check(grip_error < 0.01, "grip")
	_check(rifle.basis.get_scale().distance_to(Vector3.ONE) < 0.000001, "rifle scale after repeated aiming")
	unit.set_motion(0.0, true)
	for i in 20: await physics_frame
	var goal: Vector3 = unit.global_transform * Vector3(0, 1.1, -7)
	unit.aim_at_point(goal)
	unit.kick()
	var rise := 0.0
	for i in 12:
		await physics_frame
		var to_target: Vector3 = unit.muzzle_position().direction_to(goal)
		rise = maxf(rise, unit.muzzle_direction().y - to_target.y)
	_check(rise > 0.04 and rise < 0.14, "recoil")
	_check(unit.muzzle_position().direction_to(goal).angle_to(unit.muzzle_direction()) < 0.0001, "recovery")
	unit.reset_weapon()
	_check(unit.muzzle_direction().y < -0.2, "reset")
	print("rifle_aim_test: %s, 180 samples, aim %.3f mm, grip %.2f mm, recoil %.2f deg" % [
		"FAIL" if failures else "PASS", 1000 * miss, 1000 * grip_error, rad_to_deg(asin(rise))])
	unit.free()
	quit(1 if failures else 0)
