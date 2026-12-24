extends RefCounted
## 실험실 설계 자세의 공간을 한 번에 변형한다. 같은 위치는 피부, 옷, 장비 모두 같은 만큼 움직인다.
## 보통은 원본 리소스를 그대로 쓴다. 다른 체형도 뼈와 UV, 면 구성, 가중치는 건드리지 않는다.

# 어깨, 허리, 배, 골반, 팔, 다리의 두께 변화량
const BUILDS := {
	"slim": [-0.13, -0.16, -0.18, -0.10, -0.17, -0.14],
	"normal": [0., 0., 0., 0., 0., 0.],
	"muscular": [0.18, 0.01, 0.03, 0.04, 0.27, 0.14],
	"chubby": [0.06, 0.20, 0.32, 0.14, 0.11, 0.13],
	"heavy": [0.13, 0.38, 0.65, 0.25, 0.23, 0.23],
}
const SHAPES := "res://assets/character/fits.res"
static var _cache := {}
static var _shapes := {}


static func prepare() -> void:
	if _shapes.is_empty() and ResourceLoader.exists(SHAPES):
		_shapes = load(SHAPES).get_meta("shapes")


static func fixed(slot: String) -> bool:
	return slot in ["head", "gloves", "shoes"]


static func fit(original: ArrayMesh, build: String, slot: String, long_hem := false) -> ArrayMesh:
	# 손목, 발목, 목 위는 변형 범위 밖이다.
	if (build == "normal" and not long_hem) or fixed(slot):
		return original
	var base := original.resource_path + ":" + build
	var key := base + (":hem" if long_hem else "")
	if _cache.has(key):
		return _cache[key]
	prepare()
	var shape := []
	if build != "normal":
		shape = _shapes[base] if _shapes.has(base) else sculpt(original, build)
	var result := ArrayMesh.new()
	result.set_meta("bones", original.get_meta("bones"))
	for s in original.get_surface_count():
		var arrays := original.surface_get_arrays(s)
		if not shape.is_empty():
			arrays[Mesh.ARRAY_VERTEX] = shape[s][0]
			arrays[Mesh.ARRAY_NORMAL] = shape[s][1]
		if long_hem:
			# 카고 바지의 낮은 허리선까지 셔츠 밑단만 내린다. 원본과 캐시에는 쓰지 않는다.
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for i in vertices.size():
				vertices[i].y -= 0.028 * (1.0 - smoothstep(0.78, 0.87, vertices[i].y))
			arrays[Mesh.ARRAY_VERTEX] = vertices
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_cache[key] = result
	return result


## 내보낼 때 위치와 법선만 계산한다. 원본이 추가된 직후에도 같은 함수로 옷을 입힐 수 있다.
static func sculpt(original: ArrayMesh, build: String) -> Array:
	var shape := []
	var profile: Array = BUILDS[build]
	var fullness: float = profile[2] / BUILDS.heavy[2] if build in ["chubby", "heavy"] else 0.0
	for s in original.get_surface_count():
		var arrays := original.surface_get_arrays(s)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in points.size():
			var p := points[i]
			var n := normals[i]
			# 국소 접평면을 따라 두 점을 같이 옮겨 새 법선을 얻는다.
			var u := n.cross(Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT).normalized()
			var v := n.cross(u)
			points[i] = _warp(p, profile, fullness)
			var a := _warp(p + u * 0.001, profile, fullness) - points[i]
			var b := _warp(p + v * 0.001, profile, fullness) - points[i]
			normals[i] = a.cross(b).normalized()
		shape.append([points, normals])
	return shape


## 통통·비만은 옷과 몸 표면을 같은 거리만큼 이동시켜 허리선에 여유를 남긴다.
## 앞은 아랫배부터 흉곽까지, 뒤는 허벅지와 허리 사이에 부피를 나눠 넣는다.
static func _profile_depth(p: Vector3) -> float:
	var y := p.y
	var front := 0.012 + 0.056 * smoothstep(0.56, 0.79, y) - 0.052 * smoothstep(0.86, 1.13, y)
	var back := 0.014 + 0.024 * (1.0 - smoothstep(0.58, 0.68, y))
	back += 0.044 * smoothstep(0.675, 0.87, y) - 0.042 * smoothstep(0.87, 1.055, y)
	return lerpf(-back, front, smoothstep(-0.04, 0.125, p.z))


static func _warp(p: Vector3, f: Array, fullness: float) -> Vector3:
	var x := absf(p.x)
	var y := p.y
	# 위팔과 손목, 넓적다리와 발목 사이를 부드럽게 잇는다.
	var shoulder := smoothstep(0.88, 1.10, y)
	var hip := 1.0 - smoothstep(0.72, 0.88, y)
	var width := lerpf(lerpf(f[1], f[0], shoulder), f[3], hip)
	var belly := lerpf(lerpf(f[2], f[0], shoulder), f[3], hip)
	var depth := lerpf(width * 0.72, belly, smoothstep(-0.09, 0.10, p.z))
	var torso := Vector3(clampf(p.x, -0.225, 0.225) * width, 0.0,
			clampf(p.z, -0.17, 0.17) * depth) * (1.0 - smoothstep(1.12, 1.28, y))
	var upper := smoothstep(0.19, 0.32, x) * smoothstep(0.91, 1.04, y) * (1.0 - smoothstep(1.28, 1.35, y))
	var arm: Vector3 = Vector3(0.0, y - 1.148, p.z + 0.0555) * f[4] * (1.0 - smoothstep(0.39, 0.55, x))
	var axis := signf(p.x) * (0.0821 + (0.683 - y) * 0.364)
	var leg: Vector3 = Vector3(p.x - axis, 0.0, p.z) * f[5] * smoothstep(0.26, 0.49, y)
	# 양쪽 허벅지가 맞닿는 중앙에서 면이 접히지 않게 폭을 유지한다.
	leg.x *= smoothstep(0.023, 0.088, x)
	var trunk := leg.lerp(torso, smoothstep(0.52, 0.76, y))
	if fullness > 0.0 and y > 0.46 and y < 1.18:
		var blend := smoothstep(0.46, 0.58, y) * (1.0 - smoothstep(1.07, 1.18, y))
		trunk.z = lerpf(trunk.z, fullness * _profile_depth(p), blend)
	return p + trunk.lerp(arm, upper)
