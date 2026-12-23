extends SceneTree
## Claude Trooper의 메시를 날씬하게 변형해 Claude Trooper Light를 만든다. 원본 파일은 읽기만 한다.
## 실행: godot --headless --path . --script res://tools/charkit/build_light.gd
##
## 등판 테두리의 위치와 뼈 가중치를 먼저 맞추고 관절 축을 중심으로 줄인다.
## 각 표면 안에서 같은 위치의 꼭짓점은 UV가 달라도 똑같이 움직인다. 뼈대 비율은 원본과 같다.

const SOURCE := "res://assets/character/claude_trooper/body.res"
const TARGET := "res://assets/character/claude_trooper_light/body.res"

# 줄이는 비율
const HEAD := 0.10
const TORSO := 0.16
const SHOULDER := 0.18
const ARM := 0.15
const THIGH := 0.18
const SHIN := 0.15

# 중심축 (m). tools/charkit/out/claude_trooper/mesh.json의 design_joints에서 가져왔다
const HEAD_Z := 0.005
const TORSO_Z := -0.02
const ARM_Y := 1.093
const ARM_Z := 0.004
const LEG_X := 0.135
const KNEE_Y := 0.3684
const KNEE_Z := -0.0136
const ANKLE_Y := 0.0605
const ANKLE_Z := -0.0346

## 야코비안을 구할 때의 간격 (m)
const STEP := 0.001


func _initialize() -> void:
	var source := load(SOURCE) as ArrayMesh
	if source == null:
		push_error("원본 메시를 읽지 못했습니다: " + SOURCE)
		quit(1)
		return

	var mesh := ArrayMesh.new()
	mesh.resource_name = source.resource_name
	var folded := 0
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var is_body := source.surface_get_name(surface) == "body"
		if is_body:
			_seal_back(arrays)
		folded += _deform(arrays, is_body)
		var flags := source.surface_get_format(surface) & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
		mesh.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, flags)
		mesh.surface_set_name(surface, source.surface_get_name(surface))
		mesh.surface_set_material(surface, source.surface_get_material(surface))
	for key in source.get_meta_list():
		var value: Variant = source.get_meta(key)
		mesh.set_meta(key, value.duplicate(true) if value is Dictionary or value is Array else value)
	if folded > 0:
		push_error("변형이 뒤집힌 꼭짓점이 %d개 있어 저장하지 않습니다" % folded)
		quit(1)
		return

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TARGET.get_base_dir()))
	var err := ResourceSaver.save(mesh, TARGET, ResourceSaver.FLAG_COMPRESS)
	print("원본 AABB %s\n변형 AABB %s" % [source.get_aabb(), mesh.get_aabb()])
	print("saved %s  표면 %d  err=%d" % [TARGET, mesh.get_surface_count(), err])
	quit(0 if err == OK else 1)


## 원본 split_parts는 등판을 평평하게 만들면서 테두리와 깊이가 달라졌다.
## 등판과 몸 쪽 테두리는 XY가 같다. 같은 곳에 있는 점은 움직일 때도 벌어지지 않도록 맞춘다.
func _seal_back(arrays: Array) -> void:
	const CAP_Z := -0.18613406
	# 헬멧에도 Z가 약 0.000004m 차이 나는 점이 있어 등판 평면만 좁게 고른다.
	const CAP_EPSILON := 0.0000001
	# 원본 등판의 단색 영역 중심(2048 텍스처에서 1585, 1609). 가느다란 면에 흰 갑옷 색이 번지지 않게 한다.
	const CAP_UV := Vector2(1585, 1609) / 2048.0
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var influences := weights.size() / points.size()
	var rim := {}
	for i in arrays[Mesh.ARRAY_INDEX]:
		var p := points[i]
		if p.z < -0.13 and absf(p.z - CAP_Z) > CAP_EPSILON:
			rim[Vector2(p.x, p.y)] = i
	for i in points.size():
		var p := points[i]
		if absf(p.z - CAP_Z) > CAP_EPSILON:
			continue
		uvs[i] = CAP_UV + Vector2(p.x, 1.03 - p.y) * 0.1
		normals[i] = Vector3.FORWARD
		var j: int = rim.get(Vector2(p.x, p.y), -1)
		if j < 0: # 등판 중앙
			continue
		points[i] = points[j]
		for k in influences:
			bones[i * influences + k] = bones[j * influences + k]
			weights[i * influences + k] = weights[j * influences + k]
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_NORMAL] = normals


## 표면 하나의 위치, 법선, 접선을 바꾼다. 뒤집힌(야코비안이 0 이하인) 꼭짓점 수를 돌려준다.
func _deform(arrays: Array, is_body: bool) -> int:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var has_tangents: bool = arrays[Mesh.ARRAY_TANGENT] != null
	var tangents := PackedFloat32Array()
	if has_tangents:
		tangents = arrays[Mesh.ARRAY_TANGENT]
	var folded := 0
	for i in vertices.size():
		var p := vertices[i]
		var jacobian := Basis(
			_slope(p, Vector3.RIGHT, is_body),
			_slope(p, Vector3.UP, is_body),
			_slope(p, Vector3.BACK, is_body))
		vertices[i] = _slim(p, is_body)
		if jacobian.determinant() <= 0.0:
			folded += 1
			continue
		# 법선은 역전치 행렬로, 접선은 야코비안으로 옮긴 뒤 다시 직각으로 맞춘다 (w 부호는 그대로)
		var normal := (jacobian.inverse().transposed() * normals[i]).normalized()
		normals[i] = normal
		if has_tangents:
			var tangent := jacobian * Vector3(tangents[i * 4], tangents[i * 4 + 1], tangents[i * 4 + 2])
			tangent = (tangent - normal * normal.dot(tangent)).normalized()
			tangents[i * 4] = tangent.x
			tangents[i * 4 + 1] = tangent.y
			tangents[i * 4 + 2] = tangent.z
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	if has_tangents:
		arrays[Mesh.ARRAY_TANGENT] = tangents
	return folded


func _slope(p: Vector3, axis: Vector3, is_body: bool) -> Vector3:
	return (_slim(p + axis * STEP, is_body) - _slim(p - axis * STEP, is_body)) / (2.0 * STEP)


## T-포즈의 한 점을 날씬한 모양의 자리로 옮긴다. 구역의 가중치가 서서히 바뀌며 이어진다.
func _slim(p: Vector3, is_body: bool) -> Vector3:
	var side := absf(p.x)
	var above_hips := smoothstep(0.62, 0.76, p.y)
	# 몸통 옆면과 팔을 나눈다. 팔 높이에서는 어깨부터, 그 아래(장갑, 팔 보호대)는 몸통 바깥부터 팔이다
	var beyond_torso := smoothstep(0.27, 0.32, side) * smoothstep(0.82, 0.90, p.y)
	# 등판의 얇은 삼각형이 뒤집히지 않도록 테두리까지 가로·세로에 같은 몸통 변형을 적용한다.
	var behind := (1.0 - smoothstep(-0.14, -0.09, p.z)) * (1.0 - beyond_torso)
	var in_head := smoothstep(1.20, 1.27, p.y) * (1.0 - behind * (1.0 - smoothstep(1.23, 1.275, p.y)))
	var arm_level := maxf(smoothstep(0.93, 1.01, p.y), beyond_torso)
	var in_arm := smoothstep(0.145, 0.275, side) * arm_level * (1.0 - behind)

	var head := HEAD * in_head * (1.0 - beyond_torso)
	var torso := TORSO * above_hips * (1.0 - in_head) * (1.0 - in_arm)
	# 손목(x = 0.598) 앞에서 끝내 손은 그대로 둔다
	var arm := lerpf(SHOULDER, ARM, smoothstep(0.27, 0.36, side)) * in_arm * (1.0 - in_head) * (1.0 - smoothstep(0.52, 0.58, side))
	# 군화 발등 아래(발바닥 포함)는 그대로 둔다
	var leg := lerpf(SHIN, THIGH, smoothstep(0.36, 0.48, p.y)) * (1.0 - above_hips) * smoothstep(0.08, 0.18, p.y)
	# 좌우 다리의 축이 달라서, 가운데(x = 0)에서는 옆으로 미는 양을 0으로 이어 준다
	var leg_side := leg * smoothstep(0.0, 0.03, side)
	var leg_z := lerpf(ANKLE_Z, KNEE_Z, clampf(inverse_lerp(ANKLE_Y, KNEE_Y, p.y), 0.0, 1.0))

	# 배낭 분리 후 몸에 남은 덮개를 누른다. 깊이 9~19cm에서 기울기를 서서히 바꿔 허리까지 잇는다.
	var z := p.z
	if is_body and z < -0.09:
		var back := smoothstep(0.76, 0.83, p.y) * (1.0 - smoothstep(1.283, 1.32, p.y))
		var depth := -0.14 - z if z < -0.19 else pow(-0.09 - z, 2) / 0.20
		z += depth * 0.72 * back
	return Vector3(
		p.x - p.x * (head + torso) - (p.x - signf(p.x) * LEG_X) * leg_side,
		p.y - (p.y - ARM_Y) * arm,
		z - (z - HEAD_Z) * head - (z - TORSO_Z) * torso - (p.z - ARM_Z) * arm - (p.z - leg_z) * leg)
