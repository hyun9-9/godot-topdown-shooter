extends Node3D
## 총알이 사물에 맞은 자리의 파편, 분진, 불티와 총구에 남는 잔연. 보이기만 하고 판정, 소리, 탄흔은 다루지 않는다.
##
## 번쩍임은 shot_fx.gd가 맡는다. 여기서는 그 뒤에 떨어지는 조각과 옅게 남는 먼지로 재질을 구분한다.
## 움직임은 셰이더가 계산하므로 스크립트는 맞은 순간에만 값을 적는다. 자리 수가 정해져 있어
## 네 사람이 함께 연사해도 노드와 그리기 횟수가 늘지 않는다. 좌표는 모두 월드 좌표다.

const DebrisLook: Shader = preload("res://src/baegun/impact_debris.gdshader")
const SparkLook: Shader = preload("res://src/baegun/impact_spark.gdshader")
const DustLook: Shader = preload("res://src/baegun/impact_dust.gdshader")

const WORLD_LAYER: int = 1
## 카메라에서 이보다 멀면 그리지 않는다. FINE보다 멀면 점으로도 안 보이는 파편과 불티를 빼고 먼지만 낸다 (m)
const SIGHT: float = 110.0
const FINE: float = 55.0
## 동시에 남는 최대 수. 넘치면 가장 오래된 것부터 새것으로 바꾼다
const MAX_DEBRIS: int = 448
const MAX_SPARKS: int = 96
const MAX_DUST: int = 160
const MAX_HAZE: int = 72
## 이 시간(초) 안에 난 것을 겹쳤다고 보고, 이 거리(m) 안이면 같은 자리로 센다
const RECENT: float = 0.5
const SAME_SPOT: float = 1.2
const MEMORY: int = 24
## 맞은 면에서 띄우는 거리와 조각이 날아가는 범위 (m)
const LIFT: float = 0.03
const REACH: float = 5.0
## 법선 둘레를 나눈 갈래 수. 갈래마다 바닥을 따로 찾아 차 지붕이나 턱 밖으로 나간 조각이 공중에 멈추지 않게 한다
const SECTORS: int = 3
const PROBE_OUT: float = 0.7
const PROBE_DOWN: float = 4.5
## 바닥을 찾지 못했을 때의 깊이. 사라질 때까지 계속 떨어진다
const ABYSS: float = 60.0
## 프레임이 끊겨도 효과가 통째로 지나가지 않게 막는 한 번의 진행 시간 (초)
const MAX_STEP: float = 0.05
const NOTHING: Transform3D = Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)


## 셰이더 하나로 한 번에 그리는 조각들
class Pool:
	var shape: MultiMeshInstance3D = MultiMeshInstance3D.new()
	var group: MultiMesh = MultiMesh.new()
	var poses: Array[Transform3D] = []
	var ends: PackedFloat32Array = PackedFloat32Array()
	var next: int = 0
	## 마지막 조각이 사라지는 시각
	var until: float = 0.0

	func _init(mesh: Mesh, paint: ShaderMaterial, count: int) -> void:
		# 형식은 instance_count보다 먼저 정해야 한다.
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.use_colors = true
		group.use_custom_data = true
		group.mesh = mesh
		group.instance_count = count
		shape.multimesh = group
		shape.material_override = paint
		shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shape.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		# 인스턴스 행렬에는 속도와 시각이 들어 있다. 물리 보간이 앞뒤 값을 섞으면 안 된다.
		shape.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		shape.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
		poses.resize(count)
		ends.resize(count)
		clear()

	func add(pose: Transform3D, tint: Color, extra: Color, end: float) -> void:
		group.set_instance_transform(next, pose)
		group.set_instance_color(next, tint)
		group.set_instance_custom_data(next, extra)
		# 정점은 셰이더가 옮긴다. 남은 조각이 있는 범위만 넓혀 가고, 모두 사라진 뒤에는 새로 잡는다.
		var box: AABB = AABB(pose.origin, Vector3.ZERO).grow(REACH)
		if until <= pose.basis.y.x:
			shape.custom_aabb = box
		elif not shape.custom_aabb.encloses(box):
			shape.custom_aabb = shape.custom_aabb.merge(box)
		shape.show()
		poses[next] = pose
		ends[next] = end
		until = maxf(until, end)
		next = (next + 1) % ends.size()

	func shift(offset: Vector3) -> void:
		for i: int in poses.size():
			var pose: Transform3D = poses[i]
			pose.origin -= offset
			poses[i] = pose
			group.set_instance_transform(i, pose)
		var box: AABB = shape.custom_aabb
		box.position -= offset
		shape.custom_aabb = box

	func clear() -> void:
		for i: int in poses.size():
			group.set_instance_transform(i, NOTHING)
		poses.fill(NOTHING)
		ends.fill(0.0)
		until = 0.0
		next = 0


var _debris: Pool
var _sparks: Pool
var _dust: Pool
var _haze: Pool
var _pools: Array[Pool] = []
var _paints: Array[ShaderMaterial] = []
## 총의 퍼짐과 섞이지 않는 이 효과만의 난수
var _random: RandomNumberGenerator = RandomNumberGenerator.new()
## 남은 조각이 있는 동안에만 흐르는 시계
var _clock: float = 0.0
## 셰이더를 미리 준비하려고 빈 채로 그려 두는 남은 프레임 수
var _warm: int = 3
## 최근 탄착과 발사. xyz 자리, w 시각
var _hits: Array[Vector4] = []
var _shots: Array[Vector4] = []

# 아래는 지금 그리는 탄착 하나의 조건이다. strike()가 정하고 재질별 반응이 함께 읽는다.
var _at: Vector3 = Vector3.ZERO
var _up: Vector3 = Vector3.UP
var _side: Vector3 = Vector3.RIGHT
var _near: bool = true
## 낼 조각 수의 비율과, 같은 자리에 겹친 먼지를 옅게 하는 비율 (0~1)
var _share: float = 1.0
var _veil: float = 1.0
## 갈래별 바닥까지의 깊이 (m)
var _drops: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_random.randomize()
	_drops.resize(SECTORS)
	var wedge: PrismMesh = PrismMesh.new()
	wedge.left_to_right = 0.32
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var soft: ShaderMaterial = _paint(DustLook, 1)
	_debris = _pool(wedge, _paint(DebrisLook, 0), MAX_DEBRIS)
	_dust = _pool(quad, soft, MAX_DUST)
	_haze = _pool(quad, soft, MAX_HAZE)
	_sparks = _pool(quad, _paint(SparkLook, 2), MAX_SPARKS)


func _process(delta: float) -> void:
	_set_clock(_clock + minf(delta, MAX_STEP))
	_warm = maxi(_warm - 1, 0)
	var busy: bool = _warm > 0
	for pool: Pool in _pools:
		pool.shape.visible = _warm > 0 or pool.until > _clock
		busy = busy or pool.shape.visible
	if not busy:
		set_process(false)


## 사물에 맞은 한 발. material은 concrete, asphalt, gravel, metal, vehicle, glass, wood, soil, grass, sand를 구분하고
## 모르는 이름은 콘크리트로 그린다. 인물에게 맞은 탄에는 부르지 않는다
func strike(at: Vector3, normal: Vector3, material: StringName) -> void:
	if material == &"flesh" or not is_inside_tree():
		return
	var far: float = _distance(at)
	if far > SIGHT:
		return
	var crowd: Vector2i = _crowd(_hits, at)
	_up = Vector3.UP if normal.is_zero_approx() else normal.normalized()
	_side = _up.cross(Vector3.RIGHT if absf(_up.x) < 0.9 else Vector3.FORWARD).normalized()
	_at = at + _up * LIFT
	_near = far < FINE
	_share = lerpf(1.0, 0.5, smoothstep(30.0, SIGHT, far)) / (1.0 + 0.07 * crowd.y)
	_veil = 1.0 / (1.0 + 0.4 * crowd.x)
	_find_floor()
	match material:
		&"metal", &"steel":
			# 작은 광점이 식고 불티 몇 개가 짧게 튄다. 먼지는 거의 없다.
			_glint(0.106, 0.14, 1.1)
			_embers(7, Vector2(3.2, 7.2), 1.25, Vector2(0.28, 0.62))
			_bits(2, Color("a4a9ad"), Color("4b4f52"), Vector3(0.012, 0.003, 0.018), Vector2(1.4, 3.4), 1.0, Vector2(0.8, 1.3), 0.34, 0.6)
			_puffs(1, Color("8e9295", 0.13), Vector2(0.03, 0.19), Vector2(0.5, 1.1), 0.5, 4.0, 0.12, Vector2(0.4, 0.65))
		&"vehicle", &"car":
			# 철판보다 불티가 적고, 벗겨진 도막이 얇게 날린다.
			_glint(0.06, 0.10, 0.6)
			_embers(3, Vector2(1.8, 4.6), 1.2, Vector2(0.24, 0.5))
			_bits(6, Color("d6d8d6"), Color("3a3e42"), Vector3(0.022, 0.002, 0.028), Vector2(0.9, 2.9), 1.1, Vector2(1.2, 1.9), 0.12, 0.45)
			_bits(2, Color("9da2a6"), Color("55595c"), Vector3(0.012, 0.004, 0.016), Vector2(1.4, 3.2), 1.0, Vector2(0.8, 1.3), 0.32, 0.6)
			_puffs(2, Color("b0b2b2", 0.15), Vector2(0.04, 0.23), Vector2(0.9, 2.0), 0.6, 5.0, 0.0, Vector2(0.4, 0.7))
		&"glass", &"window":
			# 납작한 조각과 잔 알갱이가 가까이 쏟아진다. 하얀 가루는 금방 가라앉는다.
			_bits(9, Color("bcd6d2"), Color("7d9f9e"), Vector3(0.032, 0.003, 0.040), Vector2(0.7, 2.6), 1.05, Vector2(1.4, 2.2), 0.2, 1.0)
			_bits(8, Color("e3eeec"), Color("a8c3c0"), Vector3(0.011, 0.007, 0.011), Vector2(1.6, 4.4), 0.8, Vector2(0.7, 1.1), 0.34, 1.0)
			_puffs(2, Color("e2e9e8", 0.16), Vector2(0.04, 0.24), Vector2(1.0, 2.4), 0.6, 5.0, -0.12, Vector2(0.4, 0.65), 0.3)
		&"wood":
			# 결을 따라 뜯긴 긴 가시와 톱밥.
			_bits(7, Color("cda470"), Color("7a5733"), Vector3(0.009, 0.006, 0.078), Vector2(1.3, 3.8), 0.9, Vector2(1.4, 2.1), 0.16)
			_bits(5, Color("dcb988"), Color("a67c4c"), Vector3(0.013, 0.005, 0.020), Vector2(2.2, 4.8), 0.7, Vector2(0.6, 1.0), 0.12)
			_puffs(2, Color("c2a67f", 0.24), Vector2(0.04, 0.26), Vector2(1.8, 3.4), 0.5, 7.0, -0.06, Vector2(0.5, 0.8), 0.6)
		&"soil", &"dirt", &"mud", &"grass":
			# 젖은 덩이가 좁게 솟았다가 튀지 않고 떨어진다.
			_bits(10, Color("6d533a"), Color("3a2b1e"), Vector3(0.034, 0.024, 0.036), Vector2(1.8, 4.8), 0.62, Vector2(1.2, 1.9), 0.03)
			_bits(5, Color("80644a"), Color("493626"), Vector3(0.015, 0.011, 0.015), Vector2(2.8, 6.0), 0.5, Vector2(0.7, 1.1), 0.02)
			_puffs(3, Color("7d654b", 0.4), Vector2(0.06, 0.28), Vector2(3.4, 6.2), 0.34, 6.5, -0.35, Vector2(0.5, 0.8), 1.1)
			_puffs(1, Color("968067", 0.15), Vector2(0.12, 0.46), Vector2(0.6, 1.3), 0.9, 3.0, -0.05, Vector2(0.9, 1.3))
			if material == &"grass":
				_bits(4, Color("728c48"), Color("435a2c"), Vector3(0.007, 0.002, 0.048), Vector2(1.4, 3.2), 0.8, Vector2(1.1, 1.7), 0.02, 0.1)
		&"sand":
			_bits(8, Color("cbb285"), Color("987f51"), Vector3(0.011, 0.009, 0.011), Vector2(2.2, 5.0), 0.5, Vector2(0.5, 0.9), 0.02)
			_puffs(4, Color("ccb891", 0.34), Vector2(0.06, 0.32), Vector2(2.8, 5.4), 0.38, 6.0, -0.3, Vector2(0.5, 0.9), 0.9)
			_puffs(1, Color("d2c4a4", 0.14), Vector2(0.12, 0.5), Vector2(0.6, 1.3), 0.9, 3.0, -0.06, Vector2(1.0, 1.4))
		&"gravel":
			_bits(9, Color("aaa498"), Color("6a665e"), Vector3(0.036, 0.026, 0.038), Vector2(1.8, 4.6), 0.75, Vector2(1.4, 2.1), 0.32)
			_puffs(2, Color("b9b0a0", 0.28), Vector2(0.05, 0.28), Vector2(2.4, 4.4), 0.5, 7.0, -0.1, Vector2(0.45, 0.75), 0.6)
		&"asphalt":
			_bits(8, Color("55534f"), Color("2c2b2a"), Vector3(0.028, 0.019, 0.030), Vector2(1.6, 4.4), 0.8, Vector2(1.4, 2.1), 0.26)
			_puffs(3, Color("96938d", 0.28), Vector2(0.05, 0.26), Vector2(2.8, 5.0), 0.45, 8.0, -0.05, Vector2(0.45, 0.7), 0.8)
		_:
			# 콘크리트. 곧게 뿜는 가루 뒤로 엷은 먼지가 남고, 굵은 조각은 바닥에서 한 번 튄다.
			_bits(7, Color("c9c2b5"), Color("8b857a"), Vector3(0.034, 0.020, 0.038), Vector2(1.4, 4.2), 0.95, Vector2(1.5, 2.3), 0.3)
			_bits(6, Color("d6d0c4"), Color("a39c90"), Vector3(0.013, 0.010, 0.014), Vector2(3.0, 6.5), 0.7, Vector2(0.45, 0.75), 0.2)
			_puffs(3, Color("cdc7bc", 0.36), Vector2(0.05, 0.26), Vector2(3.2, 6.0), 0.42, 8.0, -0.05, Vector2(0.45, 0.7), 0.9)
			_puffs(2, Color("d3cec4", 0.14), Vector2(0.10, 0.46), Vector2(0.8, 1.6), 0.9, 3.2, -0.07, Vector2(1.0, 1.5))
	set_process(true)


## 총구에 남는 얇은 회색 연기. 가려진 사수의 위치가 드러나지 않게, 총구 섬광을 보이는 발사에만 부른다
func muzzle(at: Vector3, way: Vector3) -> void:
	if not is_inside_tree() or _distance(at) > FINE:
		return
	var crowd: Vector2i = _crowd(_shots, at)
	var ahead: Vector3 = Vector3.FORWARD if way.is_zero_approx() else way.normalized()
	# 연사 중에는 한 발에 한 가닥만 옅게 더한다. 사수의 몸과 조준선이 연기에 묻히지 않는다.
	var count: int = 3 if crowd.x == 0 and crowd.y < 8 else 1
	var tint: Color = Color("a3a6a8").srgb_to_linear()
	tint.a = 0.13 / (1.0 + 0.3 * crowd.x)
	for i: int in count:
		var life: float = _random.randf_range(0.85, 1.35)
		var stray: Vector3 = Vector3(_random.randf_range(-1.0, 1.0), _random.randf_range(-1.0, 1.0), _random.randf_range(-1.0, 1.0))
		var push: Vector3 = ahead * _random.randf_range(1.4, 3.4) + stray * 0.22
		var form: Vector3 = Vector3(0.028, _random.randf_range(0.11, 0.17), 1.8)
		_haze.add(Transform3D(push, Vector3(_clock, life, ABYSS), form, at + ahead * (0.04 + 0.05 * i)), tint,
			Color(_random.randf(), 4.5, _random.randf_range(0.14, 0.3)), _clock + life)
	set_process(true)


## 남은 효과를 모두 지운다. 순간 이동과 불러오기, 재시작 때 부른다
func clear() -> void:
	for pool: Pool in _pools:
		pool.clear()
		pool.shape.visible = _warm > 0
	_hits.clear()
	_shots.clear()
	_set_clock(0.0)
	set_process(_warm > 0)


## 원점이 offset만큼 옮겨졌다. 떠 있던 조각과 연기를 지도에서 있던 자리에 그대로 둔다
func shift(offset: Vector3) -> void:
	for pool: Pool in _pools:
		pool.shift(offset)
	var gap: Vector4 = Vector4(offset.x, offset.y, offset.z, 0.0)
	for i: int in _hits.size():
		_hits[i] -= gap
	for i: int in _shots.size():
		_shots[i] -= gap


## 아직 사라지지 않은 조각과 연기의 수 (검사용). 네 상한을 더한 값을 넘지 않는다
func alive() -> int:
	var count: int = 0
	for pool: Pool in _pools:
		for end: float in pool.ends:
			if end > _clock:
				count += 1
	return count


# ------------------------------------------------------------------ 재질별 반응의 재료

## 파편 count개. size는 폭·두께·길이(m), wide는 법선에서 벌어지는 최대 각(rad), gloss는 매끄러움(0~1)
func _bits(count: int, light: Color, dark: Color, size: Vector3, speed: Vector2, wide: float,
		life: Vector2, bounce: float, gloss: float = 0.0) -> void:
	if not _near:
		return
	for i: int in _few(count):
		var span: float = _random.randf_range(life.x, life.y)
		var way: Vector3 = _throw(i, wide) * _random.randf_range(speed.x, speed.y)
		var form: Vector3 = size * _random.randf_range(0.6, 1.35)
		form.x *= _random.randf_range(0.7, 1.3)
		var tint: Color = dark.lerp(light, _random.randf()).srgb_to_linear()
		tint.a = gloss
		var spin: float = _random.randf_range(9.0, 26.0) * (1.0 if _random.randf() < 0.5 else -1.0)
		_debris.add(Transform3D(way, Vector3(_clock, span, _drops[i % SECTORS]), form, _at), tint,
			Color(_random.randf(), spin, bounce), _clock + span)


## 먼지 count덩이. tint의 알파는 짙기, radius는 처음과 마지막 반지름(m), lift는 뜨거나(+) 가라앉는(-) 빠르기(m/s)
func _puffs(count: int, tint: Color, radius: Vector2, speed: Vector2, wide: float, drag: float,
		lift: float, life: Vector2, stretch: float = 0.0) -> void:
	var shade: Color = tint.srgb_to_linear()
	shade.a = tint.a * _veil
	for i: int in _few(count):
		var span: float = _random.randf_range(life.x, life.y)
		var way: Vector3 = _throw(i, wide) * _random.randf_range(speed.x, speed.y)
		var form: Vector3 = Vector3(radius.x, radius.y * _random.randf_range(0.8, 1.2), stretch)
		_dust.add(Transform3D(way, Vector3(_clock, span, _drops[i % SECTORS]), form, _at), shade,
			Color(_random.randf(), drag, lift), _clock + span)


## 맞은 자리에서 식는 점. 기존 섬광보다 작고 조금 더 오래 남는다
func _glint(size: float, life: float, gain: float) -> void:
	if not _near:
		return
	_sparks.add(Transform3D(Vector3.ZERO, Vector3(_clock, life, 0.0), Vector3(size, 0.0, 0.0), _at),
		Color(1.0, 1.0, 1.0, gain), Color(_random.randf(), 0.0, 0.0), _clock + life)


func _embers(count: int, speed: Vector2, wide: float, life: Vector2) -> void:
	if not _near:
		return
	for i: int in _few(count):
		var span: float = _random.randf_range(life.x, life.y)
		var way: Vector3 = _throw(i, wide) * _random.randf_range(speed.x, speed.y)
		var form: Vector3 = Vector3(_random.randf_range(0.007, 0.012), 0.014, 0.42)
		_sparks.add(Transform3D(way, Vector3(_clock, span, _drops[i % SECTORS]), form, _at),
			Color(1.0, 1.0, 1.0, _random.randf_range(0.55, 0.9)), Color(_random.randf(), 0.0, 0.0), _clock + span)


## 거리와 연사에 맞춰 줄인 개수. 한 발의 재질을 알아볼 수 있게 하나는 남긴다
func _few(count: int) -> int:
	return maxi(roundi(count * _share), 1)


## i번째 조각이 날아갈 방향. 갈래를 번갈아 골라 한쪽으로 몰리지 않는다
func _throw(i: int, wide: float) -> Vector3:
	return _ray(wide * sqrt(_random.randf()), TAU * (i % SECTORS + _random.randf_range(-0.5, 0.5)) / SECTORS)


## 법선에서 lean만큼 기울이고 법선 둘레로 around만큼 돌린 방향
func _ray(lean: float, around: float) -> Vector3:
	return _up * cos(lean) + _side.rotated(_up, around) * sin(lean)


func _find_floor() -> void:
	_drops.fill(ABYSS)
	if not _near:
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	for i: int in SECTORS:
		var from: Vector3 = _at + _ray(0.7, TAU * i / SECTORS) * PROBE_OUT
		var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			from, from + Vector3.DOWN * PROBE_DOWN, WORLD_LAYER)
		var hit: Dictionary = space.intersect_ray(query)
		if not hit.is_empty():
			var ground: Vector3 = hit.position
			_drops[i] = maxf(_at.y - ground.y, 0.0)


## 최근에 겹친 수를 세고 이번 것을 기억한다. x는 at 둘레, y는 전체
func _crowd(marks: Array[Vector4], at: Vector3) -> Vector2i:
	while not marks.is_empty() and (marks.size() >= MEMORY or _clock - marks[0].w > RECENT):
		marks.pop_front()
	var close: int = 0
	for mark: Vector4 in marks:
		if Vector3(mark.x, mark.y, mark.z).distance_squared_to(at) < SAME_SPOT * SAME_SPOT:
			close += 1
	var total: int = marks.size()
	marks.append(Vector4(at.x, at.y, at.z, _clock))
	return Vector2i(close, total)


func _distance(at: Vector3) -> float:
	var camera: Camera3D = get_viewport().get_camera_3d()
	return 0.0 if camera == null else camera.global_position.distance_to(at)


func _set_clock(value: float) -> void:
	_clock = value
	for paint: ShaderMaterial in _paints:
		paint.set_shader_parameter(&"clock", value)


func _paint(look: Shader, order: int) -> ShaderMaterial:
	var paint: ShaderMaterial = ShaderMaterial.new()
	paint.shader = look
	# 탄흔(-1)보다 나중에 그린다.
	paint.render_priority = order
	_paints.append(paint)
	return paint


func _pool(mesh: Mesh, paint: ShaderMaterial, count: int) -> Pool:
	var pool: Pool = Pool.new(mesh, paint, count)
	add_child(pool.shape)
	_pools.append(pool)
	return pool
