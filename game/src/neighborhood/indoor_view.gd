extends RefCounted
## 관찰자 한 명이 보는 범위. 월드 충돌은 수정하지 않는다.
## 눈높이에서 벽까지의 거리를 방향별로 모으고, 바닥과 가구가 같은 가림 경계를 읽는다.
const Mask := preload("res://src/neighborhood/indoor_sight.gdshader")
const Sight := preload("res://src/patrol/sight.gd")
const BEAMS := 448
const REACH := 18.0
const AWARE := 1.25
const EDGE := -0.14
var eye := Vector3.ZERO
var heading := Vector2.UP
var _corner: Vector2
var _extent: Vector2
var _w: int
var _h: int
var _data := PackedByteArray()
var _field: ImageTexture
var _paints := {}
var _angle := PackedVector2Array()
var _range := PackedFloat32Array()
var _last := Vector3.INF
var _look := Vector2.ZERO
var _key := -1
var _settle := false
var _sample_tick := -10
var _space: PhysicsDirectSpaceState3D


func _init(rect: Rect2) -> void:
	_corner = rect.position
	_extent = rect.size
	_w = ceili(rect.size.x * 9.0)
	_h = ceili(rect.size.y * 9.0)
	_data.resize(_w * _h)
	_field = ImageTexture.create_from_image(Image.create_from_data(_w, _h, false, Image.FORMAT_R8, _data))
	for i in BEAMS:
		_angle.append(Vector2.from_angle(i * TAU / BEAMS))
	_range.resize(BEAMS)


## 정적 원색 재질만 바꾼다. 애니메이션 리그와 문짝, 충돌체는 그대로 둔다.
func shade(root: Node3D, floor_surface := false) -> void:
	if root is MeshInstance3D and root.mesh is PrimitiveMesh and root.mesh.get_surface_count() > 0:
		var source := root.get_active_material(0) as StandardMaterial3D
		if source and source.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			var key := Vector2i(source.get_instance_id() & 0x7fffffff, int(floor_surface))
			if not _paints.has(key):
				var paint := ShaderMaterial.new()
				paint.shader = Mask
				paint.set_shader_parameter("paint", source.albedo_color)
				paint.set_shader_parameter(
					"glow", source.emission_energy_multiplier if source.emission_enabled else 0.0
				)
				paint.set_shader_parameter("floor_surface", floor_surface)
				paint.set_shader_parameter("origin", _corner)
				paint.set_shader_parameter("extent", _extent)
				paint.set_shader_parameter("field", _field)
				_paints[key] = paint
			root.material_override = _paints[key]
	for child in root.get_children():
		if child is Node3D:
			shade(child, floor_surface)


func observe(actor: CharacterBody3D, revision: int) -> void:
	_space = actor.get_world_3d().direct_space_state
	eye = actor.global_position + Vector3.UP * actor.height * 0.93
	var way: Vector3 = -actor.global_basis.z
	heading = Vector2(way.x, way.z).normalized()
	var frame := Engine.get_physics_frames()
	if not _settle and revision == _key and eye.distance_squared_to(_last) < 0.20 * 0.20:
		if frame - _sample_tick < 3 or (eye.distance_squared_to(_last) < 0.001 and _look.dot(heading) > 0.9995):
			return
	# 문짝을 물리 틱에 회전하면 다음 틱에 충돌 서버가 새 자세를 반영한다.
	_settle = revision != _key
	_key = revision
	_sample_tick = frame
	_last = eye
	_look = heading
	var query := PhysicsRayQueryParameters3D.create(eye, eye + Vector3.RIGHT, Sight.WORLD_LAYER)
	for i in BEAMS:
		var dir := _angle[i]
		query.to = eye + Vector3(dir.x, 0, dir.y) * REACH
		var hit := _space.intersect_ray(query)
		_range[i] = REACH if hit.is_empty() else eye.distance_to(hit.position)
	_raster()


func _raster() -> void:
	var offset := _corner - Vector2(eye.x, eye.z)
	var pixel := _extent / Vector2(_w, _h)
	for j in _h:
		var y := offset.y + (j + 0.5) * pixel.y
		for i in _w:
			var x := offset.x + (i + 0.5) * pixel.x
			var distance := sqrt(x * x + y * y)
			var index := roundi(atan2(y, x) * (BEAMS / TAU))
			var gap := _range[index] - distance
			# 벽 바로 앞에서만 약간의 여유를 준다. 닫힌 문 너머로 근접 시야를 연장하지 않는다.
			if gap < -0.075:
				_data[j * _w + i] = 0
				continue
			var facing := heading.dot(_angle[index])
			var arc := smoothstep(EDGE - 0.15, EDGE + 0.24, facing)
			var peripheral := 1.0 - smoothstep(AWARE, 2.65, distance)
			var light := lerpf(0.51, 1.0, maxf(arc, peripheral))
			_data[j * _w + i] = roundi(255.0 * light * smoothstep(-0.075, 0.065, gap))
	_field.update(Image.create_from_data(_w, _h, false, Image.FORMAT_R8, _data))


## 움직이는 인물은 희미한 잔상으로도 위치를 알려 주지 않는다. 매 틱 실제 높이의 광선을 쓴다.
func sees(point: Vector3, height := 1.55) -> bool:
	if _space == null:
		return false
	var gap := Vector2(point.x - eye.x, point.z - eye.z)
	if gap.length() > REACH or (gap.length() > AWARE and gap.normalized().dot(heading) < EDGE):
		return false
	return (
		Sight.is_clear(_space, eye, point + Vector3.UP * height)
		or Sight.is_clear(_space, eye, point + Vector3.UP * height * 0.68)
	)


func light_at(point: Vector3) -> float:
	var uv := (Vector2(point.x, point.z) - _corner) / _extent
	var x := clampi(floori(uv.x * _w), 0, _w - 1)
	var y := clampi(floori(uv.y * _h), 0, _h - 1)
	return _data[y * _w + x] / 255.0
