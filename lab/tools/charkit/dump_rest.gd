extends SceneTree
## X Bot 뼈대의 기본 자세(T-포즈) 관절 위치를 JSON으로 내보낸다. charkit.py가 읽는다.
## 뼈대(FBX)를 바꿨을 때만 다시 돌리면 된다.
## 실행: godot --headless --path . --script res://tools/charkit/dump_rest.gd

func _initialize() -> void:
	var model: Node = (load("res://assets/mixamo/x_bot.fbx") as PackedScene).instantiate()
	var skeleton: Skeleton3D = model.get_node("Skeleton3D")
	var bones := []
	for i in skeleton.get_bone_count():
		var origin := skeleton.get_bone_global_rest(i).origin
		var parent := skeleton.get_bone_parent(i)
		bones.append({
			"name": skeleton.get_bone_name(i).trim_prefix("mixamorig_"),
			"parent": "" if parent < 0 else skeleton.get_bone_name(parent).trim_prefix("mixamorig_"),
			"rest": [snappedf(origin.x, 0.0001), snappedf(origin.y, 0.0001), snappedf(origin.z, 0.0001)],
		})
	var file := FileAccess.open("res://tools/charkit/xbot_rest.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"bones": bones}, "  "))
	file.close()
	print("bones: ", bones.size())
	model.free()
	quit()
