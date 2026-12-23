extends SceneTree
## Blender의 표시용 GLB를 캐릭터가 공유할 단일 표면으로 변환한다.
## godot --headless --path . --script res://tools/bodykit/build_slate.gd

const SOURCE := "res://tools/blender_refs/ZZZ_parts/ZZZ_Slate.glb"
const TARGET := "res://assets/character/slate.res"


func _initialize() -> void:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	var err := document.append_from_file(SOURCE, state)
	if err != OK:
		push_error("Slate import failed: " + error_string(err))
		quit(1)
		return
	var scene := document.generate_scene(state)
	if not scene:
		push_error("No scene in prop GLB.")
		quit(1)
		return
	var instances := scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		instances.append(scene)
	if instances.size() != 1:
		push_error("Expected one static prop mesh.")
		scene.free()
		quit(1)
		return
	var result := _flatten(instances[0].mesh)
	scene.free()
	if not result:
		quit(1)
		return
	err = ResourceSaver.save(result, TARGET, ResourceSaver.FLAG_COMPRESS)
	print(TARGET, "  ", error_string(err), "  ", result.get_faces().size() / 3, " triangles")
	quit(0 if err == OK else 1)


func _flatten(source: Mesh) -> ArrayMesh:
	if not source or source.get_surface_count() == 0:
		push_error("Missing prop mesh.")
		return null
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for surface in source.get_surface_count():
		var material := source.surface_get_material(surface) as StandardMaterial3D
		if not material or source.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			push_error("Expected triangle surfaces with solid colors.")
			return null
		var arrays := source.surface_get_arrays(surface)
		var positions: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty() or normals.size() != positions.size():
			push_error("Export the mesh with indices and normals.")
			return null
		builder.set_color(material.albedo_color)
		for i in indices:
			builder.set_normal(normals[i])
			builder.add_vertex(positions[i])
	builder.index()
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = 0.56
	finish.metallic = 0.14
	builder.set_material(finish)
	var mesh := builder.commit()
	mesh.resource_name = "ZZZ Slate"
	return mesh
