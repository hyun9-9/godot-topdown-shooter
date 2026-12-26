extends RefCounted
## 기본 셔츠 소매 끝에 손목을 한 바퀴 감싸는 시보리를 만든다.
## 손목이 굽어도 양쪽 끝이 벌어지지 않게 팔뚝에서 손으로 가중치를 이어 준다.
const SIDES := 20
# X 위치, 높이 방향 반지름, 깊이 방향 반지름, 단면 중심 Z (mm)
const RINGS := {
	"female": [
		Vector4(531, 33, 32, -56), Vector4(541, 40, 43, -55), Vector4(547, 43, 46, -55),
		Vector4(556, 44, 47, -55), Vector4(613, 43, 49, -53), Vector4(635, 42, 49, -51),
		Vector4(641, 39, 46, -51), Vector4(642, 17, 22, -48), Vector4(633, 16, 19, -48)],
	"male": [
		Vector4(527, 36, 41, -82), Vector4(539, 48, 56, -83), Vector4(545, 50, 58, -82),
		Vector4(557, 49, 62, -76), Vector4(581, 48, 68, -70), Vector4(598, 47, 67, -70),
		Vector4(610, 42, 55, -64), Vector4(614, 38, 49, -63), Vector4(614, 24, 28, -62), Vector4(606, 22, 25, -62)],
}
# 여성용 기본 장갑의 분리된 엄지와 손바닥을 잇는 안감. 바깥 시보리보다 작게 둔다.
const GLOVE_LINING := [
	Vector4(606, 15, 19, -48), Vector4(625, 21, 27, -48), Vector4(641, 22, 29, -48),
	Vector4(650, 20, 28, -49), Vector4(657, 14, 21, -50),
]


static func append_to(arrays: Array, sex: String, names: Array, lining := false) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var colors := PackedColorArray()
	var ends := PackedInt32Array()
	for i in points.size():
		var x := absf(points[i].x)
		# 셔츠의 볼륨을 주는 여유분은 팔과 옆구리가 닿는 안쪽에서만 줄인다.
		var ease := 1.0 - smoothstep(0.43, 0.53, x)
		var inner := smoothstep(0.074, 0.133, x) * (1.0 - smoothstep(0.32, 0.42, x))
		inner *= smoothstep(0.865, 0.971, points[i].y) * (1.0 - smoothstep(1.095, 1.16, points[i].y))
		colors.append(Color(ease * (1.0 - inner), 1, 1))
		if x > 0.52:
			ends.append(i)
	var rings: Array = GLOVE_LINING if lining else RINGS[sex]
	for side in [1, -1]:
		var arm := "Left" if side == 1 else "Right"
		var forearm := names.find(arm + "ForeArm")
		var hand := names.find(arm + "Hand")
		var start := points.size()
		for j in rings.size():
			var r: Vector4 = rings[j] * 0.001
			var slope: Vector4 = rings[mini(j + 1, rings.size() - 1)] - rings[maxi(j - 1, 0)]
			var wrist := smoothstep(0.58, 0.655, r.x) if lining else 0.48 * smoothstep(0.565, 0.621, r.x)
			for k in SIDES:
				var a := TAU * k / SIDES
				var y := 1.148 - (0.010 if sex == "female" else 0.0) * smoothstep(0.555, 0.635, r.x)
				if lining:
					y = 1.135
				var p := Vector3(side * r.x, y + cos(a) * r.y, r.w + sin(a) * r.z)
				var along := Vector3(side * slope.x, cos(a) * slope.y, slope.w + sin(a) * slope.z)
				var around := Vector3(0, -sin(a) * r.y, cos(a) * r.z)
				var nearest := ends[0]
				for index in ends:
					if p.distance_squared_to(points[index]) < p.distance_squared_to(points[nearest]):
						nearest = index
				points.append(p)
				normals.append(around.cross(along).normalized() * side)
				uv.append(Vector2(0.25, 0.5))
				uv2.append(uv2[nearest])
				colors.append(Color(0, 1, 1))
				bones.append_array(PackedInt32Array([forearm, hand, 0, 0]))
				weights.append_array(PackedFloat32Array([1.0 - wrist, wrist, 0.0, 0.0]))
				if j > 0:
					var u := start + (j - 1) * SIDES + k
					var v := start + (j - 1) * SIDES + (k + 1) % SIDES
					if side < 0:
						var swap := u
						u = v
						v = swap
					indices.append_array(PackedInt32Array([u, u + SIDES, v, v, u + SIDES, v + SIDES]))
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = colors
