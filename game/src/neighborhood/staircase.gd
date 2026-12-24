extends Node3D
## 층마다 한 개 놓는 U자형 계단. 원점은 아래층 바닥(y=0), 끝은 위층 바닥(y=3.20).
## 동선: 왼쪽 레인(화면 위로 상승) → 참에서 오른쪽 → 오른쪽 레인(화면 아래로 상승)

const X_MIN := -6.82
const X_MID := -3.91  # 중앙 칸막이
const X_MAX := -1.00
const Z_FRONT := -0.10  # 복도와 만나는 선
const Z_TURN := -2.92  # 참 앞선
const Z_BACK := -4.34
const RISE := 1.60  # 반 층 높이
const STEPS := 10  # 반 층 단수
const SLAB := 0.10  # 충돌판 두께
const RAIL_H := 0.80  # 경사면 기준 난간 높이

var _body: StaticBody3D
var rise := Node3D.new()
var descent := Node3D.new()
var turn := Node3D.new()
var _segment: Node3D
var _concrete: StandardMaterial3D
var _brass: StandardMaterial3D
var _metal: StandardMaterial3D
var _paint: StandardMaterial3D


func build() -> void:
	_concrete = _material(Color(0.35, 0.41, 0.49), 0.95, 0.0)
	_brass = _material(Color(0.88, 0.58, 0.15), 0.4, 0.35)
	_metal = _material(Color(0.07, 0.08, 0.10), 0.5, 0.4)
	_paint = _material(Color(0.93, 0.89, 0.78), 0.9, 0.0)
	_body = StaticBody3D.new()
	add_child(_body)

	add_child(rise)
	add_child(descent)
	add_child(turn)
	_segment = rise
	_flight(X_MIN, X_MID, -5.11, Z_FRONT, 0.0, -1.0)
	_segment = turn
	_landing()
	_segment = descent
	_flight(X_MID, X_MAX, -2.71, Z_TURN, RISE, 1.0)

	# 레인 사이를 막는 보이지 않는 칸막이 (y 0~3.20 통짜)
	_add_solid(Vector3(0.10, RISE * 2.0, Z_FRONT - Z_TURN), Vector3(X_MID, RISE, (Z_FRONT + Z_TURN) * 0.5))


# 반 층 계단 하나. dir은 올라가는 z 방향(-1 화면 위, +1 화면 아래).
func _flight(x0: float, x1: float, walk_x: float, z0: float, y0: float, dir: float) -> void:
	var run := Z_FRONT - Z_TURN
	var going := run / STEPS
	var width := x1 - x0
	var cx := (x0 + x1) * 0.5
	var mid := Vector3(cx, y0 + RISE * 0.5, z0 + dir * run * 0.5)
	var length := Vector2(run, RISE).length()
	var tilt := Vector3(-dir * atan2(RISE, run), 0.0, 0.0)

	# 보행용 경사판: 윗면 양 끝이 바닥·참과 딱 맞도록 법선 방향으로 두께 절반만 내린다
	var normal := Vector3.UP.rotated(Vector3.RIGHT, tilt.x)
	_add_solid(Vector3(width, SLAB, length), mid - normal * SLAB * 0.5, tilt)

	# 단: 경사면이 디딤판 가운데를 지나 발 높이 오차는 ±0.08. 얇은 판이라 아래층 머리 공간 약 2.9m
	var tread := _box_mesh(Vector3(width, 0.20, going), _concrete)
	var nosing := _box_mesh(Vector3(width, 0.04, 0.06), _brass)
	for i in STEPS:
		var edge := z0 + dir * going * i
		var top := y0 + RISE / STEPS * (i + 0.5)
		_add_mesh(tread, Vector3(cx, top - 0.10, edge + dir * (going * 0.5 + 0.01)))
		_add_mesh(nosing, Vector3(cx, top - 0.01, edge + dir * 0.03))
		# 디딤판에 나눠 칠한 화살표: 축 3칸 + 좁아지는 촉 3칸
		if i >= 2 and i <= 7:
			var w := 0.18 if i < 5 else 0.84 - 0.28 * (i - 5)
			_add_mesh(_box_mesh(Vector3(w, 0.01, 0.20), _paint), Vector3(walk_x, top + 0.005, edge + dir * 0.17))

	# 난간: 경사를 따라가는 가는 손잡이와 기둥 (기둥 밑동은 단 속에 묻힌다)
	_add_mesh(_box_mesh(Vector3(0.05, 0.05, length - 0.06), _metal), Vector3(X_MID, mid.y + RAIL_H, mid.z), tilt)
	var post := _box_mesh(Vector3(0.04, 0.90, 0.04), _metal)
	for k in 4:
		var t := lerpf(0.02, 0.98, k / 3.0)
		_add_mesh(post, Vector3(X_MID, y0 + RISE * t + RAIL_H - 0.45, z0 + dir * run * t))


# 방향을 트는 참: 통짜 충돌판과 바닥 화살표뿐, 장애물은 두지 않는다.
func _landing() -> void:
	var center := Vector3(X_MID, RISE, (Z_TURN + Z_BACK) * 0.5)
	var width := X_MAX - X_MIN
	var depth := Z_TURN - Z_BACK
	_add_solid(Vector3(width, SLAB, depth), center + Vector3.DOWN * SLAB * 0.5)

	# 단보다 밝은 청회색 판 + 왼쪽 레인이 닿는 모서리의 황동 띠
	# 아래쪽 계단참 너머로 외부 풍경이 비치지 않게 샤프트의 벽을 잇는다.
	_add_mesh(_box_mesh(Vector3(0.09, RISE, depth + 2.82), _concrete), Vector3(X_MIN, RISE * 1.5, -2.22))
	_add_mesh(_box_mesh(Vector3(0.09, RISE, depth + 2.82), _concrete), Vector3(X_MAX, RISE * 1.5, -2.22))
	_add_mesh(_box_mesh(Vector3(width, RISE, 0.09), _concrete), Vector3(X_MID, RISE * 1.5, Z_BACK))
	var pale := _material(Color(0.46, 0.53, 0.61), 0.95, 0.0)
	_add_mesh(_box_mesh(Vector3(width, 0.20, depth), pale), center + Vector3.DOWN * 0.10)
	_add_mesh(
		_box_mesh(Vector3(X_MID - X_MIN, 0.04, 0.06), _brass),
		Vector3((X_MIN + X_MID) * 0.5, RISE - 0.01, Z_TURN - 0.02)
	)

	# 화살표: 왼쪽 보행선(-5.11)에서 오른쪽 보행선(-2.71)으로
	_add_mesh(_box_mesh(Vector3(1.80, 0.01, 0.20), _paint), Vector3(-4.21, RISE + 0.005, center.z))
	var head := PrismMesh.new()
	head.size = Vector3(0.70, 0.60, 0.01)
	head.material = _paint
	_add_mesh(head, Vector3(-3.01, RISE + 0.005, center.z), Vector3(-PI / 2.0, -PI / 2.0, 0.0))


func _material(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	return mat


func _box_mesh(size: Vector3, mat: Material) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	return mesh


# 보이기만 하는 메시 (충돌 없음)
func _add_mesh(mesh: Mesh, pos: Vector3, rot := Vector3.ZERO) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = pos
	node.rotation = rot
	_segment.add_child(node)


# 보이지 않는 충돌 상자
func _add_solid(size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var node := CollisionShape3D.new()
	node.shape = shape
	node.position = pos
	node.rotation = rot
	_body.add_child(node)
