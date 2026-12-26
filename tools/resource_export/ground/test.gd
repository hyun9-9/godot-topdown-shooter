extends SceneTree
## --path lab, --path game 양쪽에서 같은 파일을 실행한다.
const Models: MeshLibrary = preload("res://assets/items/ground.res")
const Icons := preload("res://assets/items/icons.gd")


func _initialize() -> void:
	var seen := {}
	var triangles := 0
	var failed := false
	for row in Icons.ROWS:
		for id: String in row:
			if id == "fist":
				continue
			var index := Models.find_item_by_name(id)
			if index == -1:
				printerr("미등록 ", id)
				failed = true
				continue
			var mesh := Models.get_item_mesh(index)
			var box := mesh.get_aabb()
			var arrays := mesh.surface_get_arrays(0)
			var signature := hash([arrays[Mesh.ARRAY_VERTEX],arrays[Mesh.ARRAY_COLOR]])
			var ok := absf(box.position.y) < .0001 and box.size.y > .002
			ok = ok and box.get_longest_axis_size() >= .15 and box.get_longest_axis_size() < .9
			ok = ok and mesh.get_surface_count() == 1 and mesh.resource_name == id
			ok = ok and mesh.surface_get_material(0).vertex_color_use_as_albedo
			ok = ok and not seen.has(signature) and not str(mesh.get_meta("label","")).is_empty()
			if not ok:
				printerr("모델 검사 실패 ", id, " ", box, " 중복 ", seen.get(signature,"-"))
				failed = true
			seen[signature] = id
			triangles += arrays[Mesh.ARRAY_INDEX].size()/3
	failed = failed or seen.size() != Models.get_item_list().size() or seen.size() != 71
	print("바닥 물품 ", seen.size(), "종, 삼각형 ", triangles, "개 ", "FAIL" if failed else "PASS")
	quit(int(failed))
