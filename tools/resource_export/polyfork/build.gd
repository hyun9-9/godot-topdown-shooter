extends SceneTree
## 저장소 루트에서 godot --headless --path lab --script "$PWD/tools/resource_export/polyfork/build.gd"
const BASE := "../tools/resource_export/polyfork"
const VEHICLES := ["car","sedan","ambulance"]


func _initialize() -> void:
	var source := (ProjectSettings.globalize_path("res://")+BASE).simplify_path()+"/"
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(source+"catalog.json"))
	var verify := "--check" in OS.get_cmdline_user_args()
	var dest := ProjectSettings.globalize_path("res://assets/polyfork/")
	var target := (ProjectSettings.globalize_path("res://")+"../game/assets/polyfork").simplify_path()+"/"
	if dest.simplify_path().trim_suffix("/")==target.trim_suffix("/") or catalog.is_empty():
		printerr("실험실 프로젝트에서 실행하고 목록을 확인하세요.")
		quit(1)
		return
	if not verify:
		for dir in [dest,target]:
			if DirAccess.make_dir_recursive_absolute(dir)!=OK:
				printerr("저장 폴더 생성 실패 ",dir)
				quit(1)
				return
	var credits := "Polyfork   ·   https://creativecommons.org/licenses/by/4.0/\n"
	credits += "정점색과 재질 보정, 형상 결합, 차륜 분리, 원점 및 크기 조정. 정류장 안내판과 노선도는 한국어로 교체.\n"
	for id: String in catalog:
		var path := source+"source/"+id+".glb"
		if FileAccess.get_sha256(path) != catalog[id].sha256:
			printerr("원본 불일치 ",path)
			quit(1)
			return
		var file := id+".res"
		credits += catalog[id].credit+"\n"
		if not verify:
			var resource := bake(path,id)
			if not resource:
				quit(1)
				return
			resource.set_meta("source_hash",catalog[id].sha256)
			resource.set_meta("credit",catalog[id].credit)
			if ResourceSaver.save(resource,dest+file,ResourceSaver.FLAG_COMPRESS)!=OK or DirAccess.copy_absolute(dest+file,target+file)!=OK:
				quit(1)
				return
		if not FileAccess.file_exists(dest+file) or FileAccess.get_sha256(dest+file)!=FileAccess.get_sha256(target+file) or load("res://assets/polyfork/"+file).get_meta("source_hash")!=catalog[id].sha256:
			printerr("사본 불일치 ",file)
			quit(1)
			return
	for dir in [dest,target]:
		if not verify:
			var notice := FileAccess.open(dir+"NOTICE.txt",FileAccess.WRITE)
			if not notice:
				printerr("출처 문서 작성 실패 ",dir)
				quit(1)
				return
			notice.store_string(credits)
			notice.close()
		if FileAccess.get_file_as_string(dir+"NOTICE.txt")!=credits:
			quit(1)
			return
	print("PASS Polyfork ",catalog.size())
	quit()


func bake(path: String, id: String) -> ArrayMesh:
	var gltf := GLTFDocument.new()
	var state := GLTFState.new()
	if gltf.append_from_file(path,state)!=OK:return null
	var scene := gltf.generate_scene(state)
	if not scene:return null
	var groups := {}
	var wheels := []
	var bounds := AABB()
	var first := true
	for part: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		var frame := part.transform
		var node := part.get_parent()
		var moving := false
		while node!=scene:
			moving = moving or (id in VEHICLES and str(node.name).begins_with("wheel"))
			frame=node.transform*frame
			node=node.get_parent()
		var extent: AABB = frame*part.get_aabb()
		bounds=extent if first else bounds.merge(extent)
		first=false
		var output := {} if moving else groups
		for i in part.mesh.get_surface_count():
			var paint: StandardMaterial3D=part.get_active_material(i).duplicate()
			var arrays := part.mesh.surface_get_arrays(i)
			if arrays[Mesh.ARRAY_COLOR]!=null:
				paint.vertex_color_use_as_albedo=true
			elif not paint.albedo_texture:
				push_error("색상 없음 "+id)
				scene.free()
				return null
			# 이 목록의 무늬 없는 면만 같은 재질끼리 묶는다. 정류장 글자 텍스처는 유지한다.
			var key := [paint.albedo_color,paint.metallic,paint.roughness,paint.albedo_texture,paint.vertex_color_use_as_albedo]
			if not output.has(key):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				st.set_material(paint)
				output[key]=st
			var t := frame
			if moving:t.origin-=extent.get_center()
			output[key].append_from(part.mesh,i,t)
		if moving:wheels.append([extent.get_center(),combine(output)])
	scene.free()
	if groups.is_empty() or (id in VEHICLES and wheels.size()!=4):
		push_error("조립 실패 "+id+" "+str(wheels.size()))
		return null
	var mesh := combine(groups)
	mesh.set_meta("wheels",wheels)
	mesh.set_meta("bounds",bounds)
	print(id," ",bounds,"  ",mesh.get_surface_count()," / ",wheels.size())
	return mesh


func combine(groups: Dictionary) -> ArrayMesh:
	var result := ArrayMesh.new()
	for st: SurfaceTool in groups.values():
		st.commit(result)
	return result
