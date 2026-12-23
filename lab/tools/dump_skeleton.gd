extends SceneTree
## 설계 자세(tools/soldier_pose.gd)의 관절 위치를 JSON으로 내보낸다. tools/make_soldier_mesh.py가 읽는다.
## 실행: godot --headless --path . --script res://tools/dump_skeleton.gd

const SoldierPose := preload("res://tools/soldier_pose.gd")


func _initialize() -> void:
	var model: Node = (load("res://assets/mixamo/x_bot.fbx") as PackedScene).instantiate()
	var skeleton: Skeleton3D = model.get_node("Skeleton3D")
	var poses := SoldierPose.global_transforms(skeleton)
	var bones := []
	for i in skeleton.get_bone_count():
		var rest := skeleton.get_bone_global_rest(i).origin
		var design := poses[i].origin
		bones.append({
			"name": skeleton.get_bone_name(i).trim_prefix(SoldierPose.PREFIX),
			"rest": [rest.x, rest.y, rest.z],
			"design": [design.x, design.y, design.z],
		})
	var file := FileAccess.open("res://tools/soldier_mesh/skeleton.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"bones": bones,
		"leg_spread_deg": SoldierPose.LEG_SPREAD_DEG,
		"bone_scale": SoldierPose.BONE_SCALE,
	}, "  "))
	file.close()
	print("bones: ", bones.size())
	model.free()
	quit()
