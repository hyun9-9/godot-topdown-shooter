extends Node3D
## 총알이 남긴 자국. bullets.struck을 받아 콘크리트의 패임, 금속의 구멍, 맞은 인물 발밑의 핏자국을 그린다.
##
## 보이기만 하고 충돌과 그림자, 소리는 없다. reset()할 때까지 남으며, LIMIT개를 넘으면 오래된 것부터 지운다.
## 모양은 시작할 때 종류마다 몇 개만 만들어 함께 쓰고, 자국마다 방향과 크기만 바꾼다.

const Character := preload("res://src/character/character.gd")

const LIMIT := 64
const WORLD_LAYER := 1
## 총의 퍼짐이나 총격 효과와 섞이지 않는 자국만의 난수
const SEED := 25103
const VARIANTS := 4
## 자국의 지름 (m)
const DIAMETERS := {
	"concrete": Vector2(0.11, 0.17),
	"metal": Vector2(0.105, 0.135),
	"flesh": Vector2(0.38, 0.47),
}
## 겹쳐 깜박이지 않게 벽과 바닥에서 띄우는 거리 (m)
const WALL_LIFT := 0.006
const GROUND_LIFT := 0.012
## 서쪽 보도는 평평한 충돌 바닥보다 이만큼 높게 그려져 있고, 경계석은 이 X에서 시작한다 (worker.gd와 같은 값)
const PAVEMENT_HEIGHT := 0.018
const PAVEMENT_X := -12.32
## 핏자국을 떨어뜨릴 바닥을 찾는 높이와 거리, 발밑에서 흩어지는 폭 (m)
const WAIST := 0.9
const DROP := 2.5
const SCATTER := 0.1
## 바닥으로 볼 수 있는 면의 최소 기울기
const FLOOR_SLOPE := 0.7
## 윤곽의 꼭짓점 수
const POINTS := 11

var _random := RandomNumberGenerator.new()
## 종류별 모양 (Array[ArrayMesh])
var _shapes := {}
## 상자와 차체의 차이는 자국에만 보정한다. 첫 탄착 때 만든 표면을 같은 맵에서 재사용한다.
var _surfaces: Dictionary[Mesh, TriangleMesh] = {}
var _count := 0


func _ready() -> void:
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_random.seed = SEED
	_prepare("concrete", _paint(0.95, 0.0), _draw_chip)
	_prepare("metal", _paint(0.5, 0.15), _draw_puncture)
	_prepare("flesh", _paint(0.6, 0.0), _draw_spatter)
	reset()


## 자국을 모두 지우고 처음 순서의 난수로 되돌린다
func reset() -> void:
	for mark in get_children():
		remove_child(mark)
		mark.queue_free()
	_count = 0
	_random.seed = SEED


## bullets.struck에 잇는다. 피해를 주기 전에 불리므로 쓰러뜨린 한 발의 핏자국도 남는다
func add_mark(point: Vector3, normal: Vector3, kind: String, victim: Node3D) -> void:
	if kind == "flesh":
		_bleed(victim as Character)
		return
	# 차창이나 범퍼는 충돌 상자보다 안쪽에 있고 담장 덮개는 바깥쪽에 있다.
	# 가까운 면이 없으면 공중에 자국을 남기지 않는다. 충돌과 즉시 이펙트는 원래 지점 그대로다.
	if victim != null and victim.has_meta("mark_surface"):
		var art := victim.get_meta("mark_surface") as MeshInstance3D
		if not is_instance_valid(art) or art.mesh == null:
			return
		if not _surfaces.has(art.mesh):
			_surfaces[art.mesh] = art.mesh.generate_triangle_mesh()
		var surface := _surfaces[art.mesh]
		var hit := surface.intersect_segment(art.to_local(point + normal * 0.16), art.to_local(point - normal * 0.6))
		if hit.is_empty():
			return
		point = art.to_global(hit.position)
		normal = (art.global_basis.inverse().transposed() * hit.normal).normalized()
	var mark := _place("metal" if kind == "metal" else "concrete", point, normal)
	if victim != null and victim.has_meta("mark_anchor"):
		mark.set_meta("anchor",victim.get_instance_id())
		mark.set_meta("relative",victim.global_transform.affine_inverse()*mark.global_transform)


## 문짝이 움직이면 기존 자국도 새 위치와 회전에 맞춘다.
func move_with(anchor: Node3D) -> void:
	for mark: Node3D in get_children():
		if mark.get_meta("anchor",0)==anchor.get_instance_id():
			mark.global_transform=anchor.global_transform*mark.get_meta("relative")


## 맞은 인물의 발밑 바닥에 남긴다. 이미 쓰러졌거나 도착해서 다치지 않는 인물은 피를 흘리지 않는다
func _bleed(who: Character) -> void:
	if who == null or not who.health.is_alive() or who.health.safe:
		return
	# 몸통 반지름(0.3m) 안에서만 흩어서 벽 너머에 찍히지 않게 한다
	var scatter := Vector3(_random.randf_range(-SCATTER, SCATTER), WAIST, _random.randf_range(-SCATTER, SCATTER))
	var from := who.global_position + scatter
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * DROP, WORLD_LAYER)
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	if ground.is_empty() or ground.normal.y < FLOOR_SLOPE:
		return
	_place("flesh", ground.position, ground.normal)


func _place(kind: String, point: Vector3, normal: Vector3) -> Node3D:
	while get_child_count() >= LIMIT:
		var oldest := get_child(0)
		remove_child(oldest)
		oldest.queue_free()
	var up := normal.normalized() if not normal.is_zero_approx() else Vector3.UP
	var shapes: Array[ArrayMesh] = _shapes[kind]
	var shape := shapes[_random.randi_range(0, shapes.size() - 1)]
	var span: Vector2 = DIAMETERS[kind]
	var diameter := _random.randf_range(span.x, span.y)
	var mark := MeshInstance3D.new()
	mark.mesh = shape
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mark.set_meta("kind", kind)
	# 깊이를 쓰지 않는 자국끼리는 나중 것이 위에 그려진다
	_count += 1
	mark.sorting_offset = _count * 0.01
	# 모양은 XZ 평면에 그려 두었다. +Y를 맞은 면의 법선에 맞추고 그 둘레로 돌린다
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD).normalized()
	var facing := Basis(up, _random.randf_range(0.0, TAU)) * Basis(side, up, side.cross(up))
	var size := diameter / shape.get_aabb().get_longest_axis_size()
	add_child(mark)
	mark.global_transform = Transform3D(facing.scaled(Vector3.ONE * size), point + up * _lift(point, up, diameter * 0.5))
	return mark


func _lift(point: Vector3, up: Vector3, radius: float) -> float:
	if up.y < FLOOR_SLOPE or point.y > 0.1:
		return WALL_LIFT
	return GROUND_LIFT + (PAVEMENT_HEIGHT if point.x - radius < PAVEMENT_X else 0.0)


## 렌더러를 가리지 않는 보통 재질이다. 깊이를 쓰지 않아 같은 면에 겹친 자국끼리 깜박이지 않는다
func _paint(roughness: float, metallic: float) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	paint.roughness = roughness
	paint.metallic = metallic
	# 입구 표시와 연기보다 먼저 그린다
	paint.render_priority = -1
	return paint


func _prepare(kind: String, paint: StandardMaterial3D, draw: Callable) -> void:
	var shapes: Array[ArrayMesh] = []
	for i in VARIANTS:
		var pen := SurfaceTool.new()
		pen.begin(Mesh.PRIMITIVE_TRIANGLES)
		pen.set_material(paint)
		draw.call(pen)
		shapes.append(pen.commit())
	_shapes[kind] = shapes


# 아래 모양의 단위는 대략 지름 1이다. 실제 크기는 _place에서 맞춘다.

## 어두운 구멍 둘레로 속살이 드러난 거친 패임과 옅은 가루, 떨어져 나온 조각 몇 개
func _draw_chip(pen: SurfaceTool) -> void:
	var hole := _contour(0.12, 0.24)
	var crater := _grow(hole, 1.9, 2.7)
	var dust := _grow(crater, 1.2, 1.5)
	_band(pen, crater, dust, Color("c9c1b2", 0.4), Color("c9c1b2", 0.0), 0.0)
	# 법선을 안쪽으로 기울여 평평한 면이 빛을 받으면 패인 것처럼 보이게 한다
	_band(pen, hole, crater, Color("6f695f"), Color("cfc7b8", 0.95), -0.7)
	_fan(pen, Vector3.ZERO, hole, Color("1b1917"), Color("35312c"), Vector3.UP)
	for i in 6:
		var way := _way(TAU * (i + _random.randf_range(-0.35, 0.35)) / 6.0)
		var at := way * _random.randf_range(0.34, 0.46) + Vector3.UP * 0.015
		var lean := (Vector3.UP + _way(_random.randf_range(0.0, TAU)) * 0.45).normalized()
		var length := _random.randf_range(0.025, 0.05)
		_blob(pen, at, _way(_random.randf_range(0.0, TAU)), length, length * 0.65, 5, Color("d8d1c3", 0.9), Color("b5ad9e", 0.9), lean)


## 작은 구멍과 얇게 말린 밝은 테, 칠이 벗겨진 자리와 긁힌 자국
func _draw_puncture(pen: SurfaceTool) -> void:
	var hole := _contour(0.17, 0.12)
	var lip := _grow(hole, 1.45, 1.72, 0.035)
	var scuff := _grow(lip, 1.4, 1.9)
	_band(pen, lip, scuff, Color("53575a", 0.7), Color("44484b", 0.0), 0.4)
	for i in 5:
		var way := _way(TAU * (i + _random.randf_range(-0.4, 0.4)) / 5.0)
		var length := _random.randf_range(0.07, 0.13)
		_blob(pen, way * (0.24 + length), way, length, 0.012, 4, Color("aeb4b8", 0.8), Color("8b9195", 0.35), Vector3.UP)
	_band(pen, hole, lip, Color("888f98"), Color("e1e3e4"), -0.5)
	_fan(pen, Vector3.ZERO, hole, Color("0b0c0d"), Color("181a1c"), Vector3.UP)


## 어두운 자주색 얼룩 하나와 그 둘레의 방울 몇 개
func _draw_spatter(pen: SurfaceTool) -> void:
	var deep := Color("670b12", 0.96)
	var thin := Color("8f1721", 0.94)
	var dry := Color("6a1016", 0.0)
	# 한쪽으로 삐져나온 갈래를 먼저 깔아 둥근 얼룩으로 보이지 않게 한다
	var lean := _random.randf_range(0.0, TAU)
	for i in 3:
		var way := _way(lean + _random.randf_range(-1.1, 1.1))
		_blob(pen, way * _random.randf_range(0.17, 0.24), way, _random.randf_range(0.1, 0.15), _random.randf_range(0.035, 0.06), 7, thin, thin, Vector3.UP)
	var pool := _contour(0.16, 0.36)
	_band(pen, pool, _grow(pool, 1.08, 1.28), thin, dry, 0.0)
	_fan(pen, Vector3.ZERO, pool, deep, thin, Vector3.UP)
	for i in 6:
		var way := _way(lean + _random.randf_range(-2.2, 2.2))
		var width := _random.randf_range(0.012, 0.03)
		_blob(pen, way * _random.randf_range(0.33, 0.47), way, width * _random.randf_range(1.0, 2.1), width, 6, deep, thin, Vector3.UP)


func _way(angle: float) -> Vector3:
	return Vector3(cos(angle), 0.0, sin(angle))


## 들쭉날쭉한 닫힌 윤곽. rough는 반지름이 달라지는 비율이다
func _contour(radius: float, rough: float) -> PackedVector3Array:
	var line := PackedVector3Array()
	for i in POINTS:
		var angle := TAU * (i + _random.randf_range(-0.28, 0.28)) / POINTS
		line.append(_way(angle) * radius * _random.randf_range(1.0 - rough, 1.0 + rough))
	return line


## 같은 방향으로 벌린 바깥 윤곽. 안쪽 윤곽과 엇갈리지 않는다
func _grow(line: PackedVector3Array, least: float, most: float, height := 0.0) -> PackedVector3Array:
	var wider := PackedVector3Array()
	for at in line:
		wider.append(Vector3(at.x, 0.0, at.z) * _random.randf_range(least, most) + Vector3.UP * height)
	return wider


## 두 윤곽 사이를 채운다. tilt가 양수면 법선이 바깥으로, 음수면 안으로 기운다
func _band(pen: SurfaceTool, inside: PackedVector3Array, outside: PackedVector3Array, near: Color, far: Color, tilt: float) -> void:
	for i in inside.size():
		var j := (i + 1) % inside.size()
		var out := ((outside[i] + outside[j]) * Vector3(1, 0, 1)).normalized()
		var normal := (Vector3.UP + out * tilt).normalized()
		_facet(pen, inside[i], outside[i], outside[j], near, far, far, normal)
		_facet(pen, inside[i], outside[j], inside[j], near, far, near, normal)


func _fan(pen: SurfaceTool, center: Vector3, rim: PackedVector3Array, core: Color, edge: Color, normal: Vector3) -> void:
	for i in rim.size():
		_facet(pen, center, rim[i], rim[(i + 1) % rim.size()], core, edge, edge, normal)


## along 쪽으로 길쭉한 조각이나 방울. length와 width는 중심에서 끝까지의 거리다
func _blob(pen: SurfaceTool, at: Vector3, along: Vector3, length: float, width: float, points: int, core: Color, edge: Color, normal: Vector3) -> void:
	var side := Vector3(-along.z, 0.0, along.x)
	var rim := PackedVector3Array()
	for i in points:
		var angle := TAU * i / points
		rim.append(at + (along * cos(angle) * length + side * sin(angle) * width) * _random.randf_range(0.8, 1.1))
	_fan(pen, at, rim, core, edge, normal)


## 위에서 볼 때 시계 방향인 삼각형 하나. 면마다 밝기를 조금씩 달리해 각진 느낌을 낸다
func _facet(pen: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, at_a: Color, at_b: Color, at_c: Color, normal: Vector3) -> void:
	var shade := _random.randf_range(0.0, 0.16)
	pen.set_normal(normal)
	pen.set_color(at_a.darkened(shade))
	pen.add_vertex(a)
	pen.set_color(at_b.darkened(shade))
	pen.add_vertex(b)
	pen.set_color(at_c.darkened(shade))
	pen.add_vertex(c)
