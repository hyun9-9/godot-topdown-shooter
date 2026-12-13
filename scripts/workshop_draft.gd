extends RefCounted
## Fit a rigged humanoid template, leaving bone hierarchy and vertex weights intact.
const Asset := preload("res://scripts/workshop_asset.gd")
const Silhouette := preload("res://scripts/workshop_silhouette.gd")
const HEIGHT := 1.625


static func _scale_profile(widths: PackedFloat32Array, depth: bool) -> PackedFloat32Array:
	var profile := PackedFloat32Array()
	for i in 64:
		var h := i / 63.0
		var torso := smoothstep(0.39, 0.61, h) * (1.0 - smoothstep(0.74, 0.83, h))
		var target := lerpf(0.20, 0.34, torso)
		if depth:
			target = lerpf(0.15, 0.22, torso)
		var average := 0.0
		for j in range(i - 3, i + 4):
			average += widths[clampi(j, 0, 63)]
		profile.append(clampf(0.48 + 0.52 * average / (7.0 * target), 0.72, 1.34))
	return profile


static func _at(profile: PackedFloat32Array, y: float) -> float:
	var row := clampf(y / HEIGHT * 63.0, 0, 63)
	return lerpf(profile[floori(row)], profile[ceili(row)], row - floorf(row))


static func generate(front: Image, side: Image = null) -> Dictionary:
	var portrait := Silhouette.analyze(front)
	if portrait.is_empty():
		return {"error": "No figure found in the front image. Crop one figure on a plain background."}
	var widths := _scale_profile(portrait.widths, false)
	var depths := PackedFloat32Array()
	if side:
		var lateral := Silhouette.analyze(side)
		if lateral.is_empty():
			return {"error": "No figure found in the side image. Replace it or clear it."}
		depths = _scale_profile(lateral.widths, true)
	else:
		for width in widths:
			depths.append(lerpf(1.0, width, 0.45))
	var template := Asset.unpack_glb(Asset.read_glb(Asset.SCOUT.resource_path))
	if template.is_empty():
		return {"error": "Scout template source could not be opened."}
	var doc: Dictionary = template.doc
	var buffer: PackedByteArray = template.binary
	# Keep limbs centred over their joints even when the drawing has lowered arms.
	for mesh in doc.meshes:
		var label := str(mesh.name)
		var bounds := AABB()
		var first := true
		for primitive in mesh.primitives:
			var pos: Dictionary = doc.accessors[int(primitive.attributes.POSITION)]
			var lo := Vector3(pos.min[0], pos.min[1], pos.min[2])
			var hi := Vector3(pos.max[0], pos.max[1], pos.max[2])
			bounds = AABB(lo, hi - lo) if first else bounds.merge(AABB(lo, hi - lo))
			first = false
		var pivot_x := bounds.get_center().x if "Left" in label or "Right" in label else 0.0
		for primitive in mesh.primitives:
			var pos: Dictionary = doc.accessors[int(primitive.attributes.POSITION)]
			var normal: Dictionary = doc.accessors[int(primitive.attributes.NORMAL)]
			var vp: Dictionary = doc.bufferViews[int(pos.bufferView)]
			var vn: Dictionary = doc.bufferViews[int(normal.bufferView)]
			var p := int(vp.get("byteOffset", 0)) + int(pos.get("byteOffset", 0))
			var n := int(vn.get("byteOffset", 0)) + int(normal.get("byteOffset", 0))
			var lo := Vector3(INF, INF, INF)
			var hi := -lo
			for i in int(pos.count):
				var y := buffer.decode_float(p + 4)
				var sx := _at(widths, y)
				var sz := _at(depths, y)
				var x := pivot_x + (buffer.decode_float(p) - pivot_x) * sx
				var z := buffer.decode_float(p + 8) * sz
				buffer.encode_float(p, x)
				buffer.encode_float(p + 8, z)
				var v := Vector3(x, y, z)
				lo = lo.min(v)
				hi = hi.max(v)
				var norm := Vector3(buffer.decode_float(n) / sx, buffer.decode_float(n + 4), buffer.decode_float(n + 8) / sz).normalized()
				buffer.encode_float(n, norm.x)
				buffer.encode_float(n + 4, norm.y)
				buffer.encode_float(n + 8, norm.z)
				p += int(vp.get("byteStride", 12))
				n += int(vn.get("byteStride", 12))
			pos["min"] = [lo.x, lo.y, lo.z]
			pos["max"] = [hi.x, hi.y, hi.z]
	var palette := {"shell": 57, "cloth": 25, "pouch": 38, "carrier": 40, "tape": 35, "seam": 22}
	for material in doc.materials:
		if not palette.has(material.name):
			continue
		var color: Color = portrait.colors[palette[material.name]]
		color = color.srgb_to_linear()
		var surface: Dictionary = material.pbrMetallicRoughness
		var old: Array = surface.baseColorFactor
		var tint := Color(old[0], old[1], old[2]).lerp(color, 0.8)
		surface.baseColorFactor = [tint.r, tint.g, tint.b, 1.0]
	var json := JSON.stringify(doc).to_utf8_buffer()
	while json.size() % 4:
		json.append(32)
	var output := PackedByteArray()
	output.resize(20)
	output.encode_u32(0, 0x46546c67)
	output.encode_u32(4, 2)
	output.encode_u32(8, 28 + json.size() + buffer.size())
	output.encode_u32(12, json.size())
	output.encode_u32(16, 0x4e4f534a)
	output.append_array(json)
	var chunk := PackedByteArray()
	chunk.resize(8)
	chunk.encode_u32(0, buffer.size())
	chunk.encode_u32(4, 0x004e4942)
	output.append_array(chunk)
	output.append_array(buffer)
	return {"bytes": output}
