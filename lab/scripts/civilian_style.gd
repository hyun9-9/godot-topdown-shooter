extends RefCounted
## 게임과 실험실에서 공통으로 사용하는 민간인 착장, 색, 머리 모양.
const CIVILIAN := {"top": "basic_shirt", "bottom": "basic_pants", "shoes": "basic_boots"}
const TINT := {"basic_shirt": "#c38b39", "basic_pants": "#30313e", "basic_boots": "#ded6c8"}

const ARMORED := {"vest": "carrier_vest", "pouches": "pouches", "head": "helmet"}
const HAIR_COLOR := Color("251f22")
static var _caps := {}


static func outfit(id: String) -> Dictionary:
	if id not in ["civilian", "armored"]:
		return {}
	var result := CIVILIAN.duplicate()
	if id == "armored":
		result.merge(ARMORED)
	return result


static func shirt_ease(belt: bool) -> float:
	return 0.0 if belt else 0.006


## 두피의 표면을 따라 짧은 머리카락을 얹는다. 헬멧 착용 시에는 숨긴다.
static func hair(original: ArrayMesh, sex: String) -> ArrayMesh:
	if not _caps.has(sex):
		_caps[sex] = _hair(original, sex)
	return _caps[sex]


static func _hair(original: ArrayMesh, sex: String) -> ArrayMesh:
	var arrays := original.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var kept := PackedInt32Array()
	var cap := PackedByteArray()
	cap.resize(vertices.size())
	for i in vertices.size():
		var p := vertices[i]
		if p.y < 1.27:
			continue
		var rear := smoothstep(0.11, -0.07, p.z)
		var line := 1.456 - 0.136 * rear + sin(78.0 * p.x) * 0.008
		if p.y < line:
			vertices[i] -= normals[i] * 0.007
			continue
		cap[i] = 1
		vertices[i] += normals[i] * 0.018
		if sex == "female":
			vertices[i] += Vector3(p.x * 0.13, -0.043, -0.022) * rear * smoothstep(1.46, 1.32, p.y)
	for i in range(0, indices.size(), 3):
		if cap[indices[i]] + cap[indices[i + 1]] + cap[indices[i + 2]] > 0:
			kept.append_array(indices.slice(i, i + 3))
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = kept
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.set_meta("bones", original.get_meta("bones"))
	return mesh
