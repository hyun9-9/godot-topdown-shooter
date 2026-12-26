extends RefCounted
## 원본 설계 자세에서 팔다리 단면을 다듬는다. 몸과 기본 셔츠·바지는 같은 중심선과 기울기를 쓴다.
## 위치와 법선만 바꾼다. 원본 .bin에서 매번 시작하므로 다시 빌드해도 보정이 누적되지 않는다.

const HIP := Vector2(0.08208, 0.68266)
const DOWN := Vector2(0.34202014, -0.93969262)
const OUT := Vector2(0.93969262, 0.34202014)
# 단위 mm. 순서대로 어깨에서 손목까지의 X 또는 골반에서 내려간 거리, 중심 Z, 좌우 반지름, 앞뒤 반지름.
const ARMS := {
	"male": [Vector4(180,-96,78,84), Vector4(255,-90,67,73), Vector4(315,-87,60,65),
		Vector4(366,-85,54,58), Vector4(410,-84,54,56), Vector4(460,-83,50,51),
		Vector4(520,-81,40,43), Vector4(565,-78,34,40)],
	"female": [Vector4(180,-65,55,65), Vector4(250,-64,46,55), Vector4(310,-63,42,46),
		Vector4(365,-62,37,39), Vector4(420,-61,37,38), Vector4(465,-60,36,37),
		Vector4(520,-57,31,32), Vector4(565,-55,26,28)],
}
const LEGS := {
	"male": [Vector4(70,12,102,114), Vector4(140,8,93,103), Vector4(210,3,83,93),
		Vector4(265,0,73,83), Vector4(310,-5,67,75), Vector4(350,-14,66,73),
		Vector4(405,-26,68,74), Vector4(450,-32,64,70), Vector4(520,-36,52,61), Vector4(570,-35,46,55)],
	"female": [Vector4(70,31,110,116), Vector4(140,29,94,104), Vector4(210,23,79,92),
		Vector4(265,18,67,79), Vector4(310,10,60,69), Vector4(350,1,59,67),
		Vector4(405,-9,61,69), Vector4(450,-12,59,67), Vector4(520,-13,49,57), Vector4(570,-13,44,53)],
}


static func _section(keys: Array, distance: float) -> Vector4:
	var mm := distance * 1000.0
	for i in range(1, keys.size()):
		var a: Vector4 = keys[i - 1]
		var b: Vector4 = keys[i]
		if mm <= b.x:
			var t := clampf((mm - a.x) / (b.x - a.x), 0.0, 1.0)
			var prev: Vector4 = keys[maxi(0, i - 2)]
			var next: Vector4 = keys[mini(i + 1, keys.size() - 1)]
			return a.cubic_interpolate(b, prev, next, t) * 0.001
	return keys.back() * 0.001


static func _round(p: Vector2, profile: Vector4, extra: float) -> Vector2:
	var center := Vector2(0.0, profile.y)
	var radius := Vector2(profile.z, profile.w) + Vector2.ONE * extra
	return center + ((p - center) / radius).normalized() * radius


static func _refine(p: Vector3, sex: String, item: String) -> Vector3:
	var x := absf(p.x)
	var extra := 0.0 if item == "body" else 0.009
	if x > 0.184 and p.y > 1.005 and p.y < 1.302 and x < 0.563:
		var strength := smoothstep(0.184, 0.279, x) * (1.0 - smoothstep(0.49, 0.563, x))
		var axis := 1.154 if sex == "male" else 1.146
		var point := Vector2(p.y - axis, p.z)
		var target := _round(point, _section(ARMS[sex], x), extra)
		var delta := (target - point) * (strength * 0.78)
		return p + Vector3(0, delta.x, delta.y)
	if p.y < 0.68:
		var from_hip := Vector2(x, p.y) - HIP
		var distance := from_hip.dot(DOWN)
		var strength := smoothstep(0.084, 0.195, distance) * (1.0 - smoothstep(0.446, 0.54, distance))
		# 허벅지 중심부만 약 10% 줄이고 골반과 무릎에서 원래 단면으로 이어 준다.
		var taper := smoothstep(0.02, 0.15, distance) * (1.0 - smoothstep(0.17, 0.31, distance))
		if strength > 0.0 or taper > 0.0:
			var side := smoothstep(0.15, 0.395, distance) * 0.007
			var point := Vector2(from_hip.dot(OUT) - side, p.z)
			var profile := _section(LEGS[sex], distance)
			var fitted := point.lerp(_round(point, profile, extra), strength * 0.80)
			# 양쪽 다리가 만나는 안쪽 봉제선은 고정한다.
			var offset := Vector2(fitted.x * smoothstep(0.0, 0.045, x), fitted.y - profile.y)
			var delta := fitted - point - offset * (0.10 * taper)
			return p + Vector3(signf(p.x) * OUT.x * delta.x, OUT.y * delta.x, delta.y)
	return p


# T자 자세의 오목한 겨드랑이만 다듬는다. 팔이 내려가면 소매의 아래쪽이 옆구리를 향한다.
# 피부와 옷에 같은 연속 변형을 써서 봉제선, 바깥 어깨, 팔꿈치와 손목은 유지한다.
static func _underarm(p: Vector3, sex: String) -> Vector3:
	var x := absf(p.x)
	if x < 0.07 or x > 0.405 or p.y < 0.865 or p.y > 1.16:
		return p
	var male := sex == "male"
	var seam := smoothstep(0.157, 0.233, x)
	var flank := smoothstep(0.075, 0.144, x) * (1.0 - seam)
	flank *= smoothstep(0.865, 0.984, p.y) * (1.0 - smoothstep(1.048, 1.15, p.y))
	var sleeve := seam * (1.0 - smoothstep(0.295, 0.405, x))
	sleeve *= smoothstep(1.00, 1.065, p.y) * (1.0 - smoothstep(1.08, 1.155, p.y))
	p.x -= signf(p.x) * flank * (0.012 if male else 0.006)
	p.y += sleeve * (0.014 if male else 0.009)
	return p


# 군복은 몸통과 소매가 분리된 메시다. 어깨의 덮이는 부분은 남기고, 안쪽 주름의 깊이를 줄인다.
static func _jacket(p: Vector3, sleeve: bool) -> Vector3:
	var x := absf(p.x)
	if sleeve:
		var inside := 1.0 - smoothstep(1.07, 1.165, p.y)
		inside *= 1.0 - smoothstep(0.25, 0.51, x)
		p.y += (1.15 - p.y) * inside * 0.68
	else:
		var side := lerpf(0.10, 0.28, smoothstep(0.72, 0.98, p.y))
		side *= 1.0 - smoothstep(1.12, 1.245, p.y)
		p.x *= 1.0 - side * smoothstep(0.065, 0.225, x)
	return p


# 허리와 허벅지는 그대로 두고 골반 뒤의 튀어나온 부분을 완만하게 잇는다.
# 피부와 바지가 같은 변형을 받도록 설계 자세의 높이와 깊이만 사용한다.
static func _seat(p: Vector3, sex: String) -> Vector3:
	var weight := smoothstep(0.51, 0.615, p.y) * (1.0 - smoothstep(0.705, 0.805, p.y))
	var excess := maxf(0.0, -p.z - 0.069)
	p.z += minf(excess, 0.082) * (0.37 if sex == "male" else 0.43) * weight
	# 여성 원본의 뒷허리가 급하게 파여 셔츠 밑단이 들뜨는 부분을 잇는다.
	if sex == "female":
		var lumbar := smoothstep(0.79, 0.866, p.y) * (1.0 - smoothstep(0.885, 0.99, p.y))
		p.z -= 0.016 * lumbar * smoothstep(0.0, 0.055, -p.z) * (1.0 - smoothstep(0.09, 0.17, absf(p.x)))
	return p


static func refine(arrays: Array, sex: String, item: String, names: Array = []) -> void:
	if item not in ["body", "basic_shirt", "basic_pants", "uniform_jacket", "cargo_trousers"]:
		return
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var faces: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var original := points.duplicate()
	var keys: Array[Vector3i] = []
	var sums := {}
	for i in points.size():
		if item == "uniform_jacket":
			var sleeve := false
			for j in 4:
				if arrays[Mesh.ARRAY_WEIGHTS][4 * i + j] > 0.0 and "Arm" in names[arrays[Mesh.ARRAY_BONES][4 * i + j]]:
					sleeve = true
					break
			points[i] = _jacket(points[i], sleeve)
		elif item != "cargo_trousers":
			points[i] = _refine(points[i], sex, item)
			if item != "basic_pants":
				points[i] = _underarm(points[i], sex)
		if item in ["body", "basic_pants", "cargo_trousers", "basic_shirt"]:
			points[i] = _seat(points[i], sex)
		if item == "basic_shirt" and absf(original[i].x) > 0.525:
			# 기존 소매의 들쭉날쭉한 접힘은 시보리 안쪽으로 넣는다.
			var t := smoothstep(0.525, 0.586, absf(original[i].x))
			points[i].y = lerpf(points[i].y, 1.148, t * 0.35)
			points[i].z = lerpf(points[i].z, -0.0555, t * 0.35)
		# UV 경계로 갈라진 정점도 동일한 법선을 사용한다.
		keys.append(Vector3i((original[i] * 100000.0).round()))
	for f in range(0, faces.size(), 3):
		var a := points[faces[f]]
		var b := points[faces[f + 1]]
		var c := points[faces[f + 2]]
		var face := (c - a).cross(b - a)
		for k in 3:
			var key := keys[faces[f + k]]
			sums[key] = sums.get(key, Vector3.ZERO) + face
	for i in points.size():
		var blend := smoothstep(0.0, 0.0025, original[i].distance_to(points[i]))
		if blend > 0.0 and not sums[keys[i]].is_zero_approx():
			normals[i] = normals[i].lerp(sums[keys[i]].normalized(), blend).normalized()
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
