extends SkeletonModifier3D
## Keep a planted toe from drifting horizontally while preserving animated foot pitch.
var player: CharacterBody3D
var legs: Array[PackedInt32Array] = []
var anchors := [Vector3.ZERO, Vector3.ZERO]
var planted := [false, false]


func _ready() -> void:
	var rig := get_skeleton()
	player = rig.get_parent().get_parent().get_parent()
	for side in ["Left", "Right"]:
		var chain := PackedInt32Array()
		for joint in ["UpLeg", "Leg", "Foot", "ToeBase"]:
			chain.append(rig.find_bone("mixamorig_" + side + joint))
		legs.append(chain)


func _process_modification() -> void:
	if not player.is_on_floor() or player.is_vaulting or player.is_sliding or player.get_horizontal_speed() < 0.35:
		planted.fill(false)
		return
	var rig := get_skeleton()
	for side in 2:
		var leg := legs[side]
		var toe := rig.to_global(rig.get_bone_global_pose(leg[3]).origin)
		var height := toe.y - player.global_position.y
		var release_height := lerpf(0.065, 0.032, player.posture)
		var capture_height := lerpf(0.030, 0.014, player.posture)
		if height > release_height:
			planted[side] = false
		if not planted[side]:
			if height > capture_height:
				continue
			anchors[side] = toe
			planted[side] = true
		var offset: Vector3 = anchors[side] - toe
		offset.y = 0.0
		if offset.length() > 0.22:
			planted[side] = false
			continue
		offset = offset.limit_length(0.10) * (1.0 - smoothstep(capture_height, release_height, height))
		_place_ankle(rig, leg, rig.global_basis.inverse() * offset)


func _place_ankle(rig: Skeleton3D, leg: PackedInt32Array, offset: Vector3) -> void:
	var hip := rig.get_bone_global_pose(leg[0])
	var knee := rig.get_bone_global_pose(leg[1])
	var ankle := rig.get_bone_global_pose(leg[2])
	var upper := knee.origin - hip.origin
	var lower := ankle.origin - knee.origin
	var axis := hip.origin.direction_to(ankle.origin + offset)
	var pole := upper - axis * upper.dot(axis)
	if pole.length_squared() < 0.000001:
		return
	var reach := clampf(hip.origin.distance_to(ankle.origin + offset),
		absf(upper.length() - lower.length()) + 0.0001, upper.length() + lower.length() - 0.0001)
	var along := (reach * reach + upper.length_squared() - lower.length_squared()) / (2 * reach)
	var bent := axis * along + pole.normalized() * sqrt(maxf(0, upper.length_squared() - along * along))
	hip.basis = Basis(Quaternion(upper.normalized(), bent.normalized())) * hip.basis
	rig.set_bone_global_pose(leg[0], hip)
	knee = rig.get_bone_global_pose(leg[1])
	var calf := rig.get_bone_global_pose(leg[2]).origin - knee.origin
	knee.basis = Basis(Quaternion(calf.normalized(), (axis * reach - bent).normalized())) * knee.basis
	rig.set_bone_global_pose(leg[1], knee)
	var foot := rig.get_bone_global_pose(leg[2])
	foot.basis = ankle.basis
	rig.set_bone_global_pose(leg[2], foot)
