extends RefCounted
## 주차장 공용 메시 위의 얇은 마감. 그림과 음향 판정을 같은 치수에서 만든다.
const Surface := preload("res://src/audio/surface.gd")


static func build(lot: Node3D) -> void:
	# 공용 주차장 원본 street.py의 양쪽 빗물받이.
	for x in [-9.76, 9.59]:
		for z in [-7.0, -1.0, 5.0, 8.25]:
			Surface.finish(lot, Vector3(x, 0.014, z), Vector2(0.45, 0.88), &"metal")
	# 남동 화단 가장자리에 잔디와 흙, 자갈이 드러난 길.
	var rng := RandomNumberGenerator.new()
	rng.seed = 103
	_patch(lot, rng, 4.84, 8.22, &"gravel", Color("77736c"), Color("a59b88"), 140)
	_patch(lot, rng, 8.22, 11.31, &"sand", Color("a58962"), Color("c8af80"), 110)
	_patch(lot, rng, 11.31, 16.66, &"grass", Color("56663d"), Color("82944d"), 330)


static func _patch(
	lot: Node3D,
	rng: RandomNumberGenerator,
	left: float,
	right: float,
	kind: StringName,
	base: Color,
	tint: Color,
	count: int
) -> void:
	var width := right - left
	var center := Vector3((left + right) * 0.5, 0.013, 13.88)
	Surface.finish(lot, center, Vector2(width, 1.78), kind)
	var bed := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, 0.018, 1.78)
	var mat := StandardMaterial3D.new()
	mat.roughness = 1.0
	mat.albedo_color = base
	box.material = mat
	bed.mesh = box
	bed.position = center
	lot.add_child(bed)
	var specks := MultiMeshInstance3D.new()
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	var pebble := BoxMesh.new()
	var paint := StandardMaterial3D.new()
	paint.roughness = 1.0
	paint.vertex_color_use_as_albedo = true
	pebble.material = paint
	batch.mesh = pebble
	batch.instance_count = count
	for i in count:
		var r := rng.randf_range(0.038, 0.105)
		var scale := Vector3(r, r * 0.42, r * 0.94)
		if kind == &"grass":
			scale = Vector3(0.027, r * 2.05, 0.029)
		elif kind == &"sand":
			scale = Vector3(r * 0.42, 0.014, r * 0.33)
		var at := Vector3(rng.randf_range(-width / 2, width / 2), 0.011, rng.randf_range(-0.94, 0.87))
		var rot := Basis.from_euler(
			Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0, TAU), rng.randf_range(-0.6, 0.6))
		)
		batch.set_instance_transform(i, Transform3D(rot.scaled_local(scale), at))
		batch.set_instance_color(i, base.darkened(0.38).lerp(tint, rng.randf()))
	specks.multimesh = batch
	bed.add_child(specks)
