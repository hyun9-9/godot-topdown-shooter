extends Node3D
## 아파트·상가 출입구용 좌우 자동 유리문. 원점은 개구부 바닥 중앙, +Z가 실외다.

const HEIGHT := 2.45  # 상부 유리까지 포함한 문짝·충돌체 높이
const CUT_Y := 0.44  # 컷어웨이에서 남기는 높이
const SLIDE_TIME := 0.2  # 60fps 프레임 오차를 더해도 0.22초 이내
const JAMB := 0.045  # 문설주 폭
const DEPTH := 0.16  # 문설주 깊이. 문짝 부품은 모두 이보다 얇다
const PAINT := {  # 부품별 색
	"metal": "1b3c44",
	"band": "2d5c66",
	"glass": "4a6373",
	"gleam": "6a8493",
	"handle": "e3e7e2",
	"brass": "b98f45",
	"glow": "ffe0a0"
}

var opened := false
var _cutaway := false
var _leaf_width := 0.0
var _slide := 0.0  # 그림 진행도: 0 닫힘, 1 열림
var _mats: Dictionary[String, StandardMaterial3D] = {}
var _leaves: Dictionary[float, StaticBody3D] = {}  # 방향(-1 왼쪽, 1 오른쪽)별 충돌체
var _visuals: Dictionary[float, Node3D] = {}  # 방향별 그림 묶음
var _upper: Array[MeshInstance3D] = []  # 컷어웨이에서 숨길 부품


## width는 개구부 폭(1.5~2.15m), accent는 6자리 16진 색. 다시 부르면 자식을 비우고 새로 만든다.
func build(width: float, accent: String) -> void:
	for child in get_children():
		child.free()
	_upper.clear()
	_leaf_width = width * 0.5
	var paint := PAINT.merged({"accent": accent})
	for key: String in paint:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.html(paint[key])
		mat.roughness = 0.12 if key in ["glass", "gleam"] else 0.45
		mat.emission_enabled = key == "glow"
		mat.emission = mat.albedo_color
		_mats[key] = mat
	# 고정 문틀: 바닥 레일, 상부 헤더와 센서, 좁은 문설주와 발치 표시등
	_box(self, "band", 0.0, 0.0, 0.012, width, DEPTH - 0.01)
	_box(self, "metal", 0.0, 2.36, HEIGHT, width, DEPTH - 0.01)
	_box(self, "band", 0.0, 2.385, 2.425, 0.24, DEPTH + 0.02)
	for side: float in [-1.0, 1.0]:
		var x := side * (width - JAMB) * 0.5
		_box(self, "metal", x, 0.0, CUT_Y, JAMB, DEPTH)
		_box(self, "metal", x, CUT_Y, HEIGHT, JAMB, DEPTH)
		_box(self, "glow", x, 0.02, 0.07, 0.02, DEPTH + 0.01)
		_build_leaf(side)
	set_open(opened)
	set_cutaway(_cutaway)


## 충돌체는 즉시 옮기고, 그림은 _process가 뒤따라 미끄러뜨린다.
func set_open(value: bool) -> void:
	opened = value
	for side: float in _leaves:
		_leaves[side].position.x = side * _leaf_width * (1.5 if opened else 0.5)
		if is_inside_tree():
			_leaves[side].force_update_transform()  # 같은 프레임의 물리 검사에도 반영
	_process(0.0)


## 기준 높이 위의 그림만 숨긴다. 충돌체는 그대로 둔다.
func set_cutaway(value: bool) -> void:
	_cutaway = value
	for part in _upper:
		part.visible = not value


# 충돌체는 이미 목표 위치에 있으므로, 남은 거리만큼 그림을 뒤로 물려 놓는다.
func _process(delta: float) -> void:
	_slide = move_toward(_slide, float(opened), delta / SLIDE_TIME)
	var lag := (smoothstep(0.0, 1.0, _slide) - float(opened)) * _leaf_width
	for side: float in _visuals:
		_visuals[side].position.x = side * lag
	set_process(_slide != float(opened))


# 문짝 하나가 StaticBody3D 하나다. 부품은 모두 visual에 달려 함께 움직인다.
func _build_leaf(side: float) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(_leaf_width, HEIGHT, 0.12)
	shape.position.y = HEIGHT * 0.5
	var visual := Node3D.new()
	var body := StaticBody3D.new()
	body.add_child(shape)
	body.add_child(visual)
	add_child(body)
	_leaves[side] = body
	_visuals[side] = visual
	var inner := -side * _leaf_width * 0.5  # 두 문짝이 만나는 모서리
	var w := _leaf_width - 0.008  # 맞닿는 선이 보이도록 그림만 8mm 좁힌다
	# 아래: 짙은 금속판, 황동 띠, 닫히면 한 장으로 이어지는 강조 판
	_box(visual, "metal", 0.0, 0.0, CUT_Y, w, 0.06)
	_box(visual, "brass", 0.0, 0.013, 0.058, w - 0.004, 0.07)
	_box(visual, "accent", inner + side * 0.066, 0.225, 0.315, 0.12, 0.072)
	# 위: 불투명 색유리, 비스듬한 반사광, 세로 틀, 가로 띠, 양면 손잡이
	_box(visual, "glass", 0.0, CUT_Y + 0.01, HEIGHT - 0.01, w - 0.04, 0.028)
	_box(visual, "gleam", -0.03, 0.48, 2.41, 0.1, 0.034, 0.0, 0.25)
	_box(visual, "gleam", 0.08, 0.48, 2.41, 0.03, 0.034, 0.0, 0.25)
	_box(visual, "metal", inner + side * 0.0265, CUT_Y, HEIGHT, 0.045, 0.06)
	_box(visual, "metal", -inner - side * 0.04, CUT_Y, HEIGHT, 0.08, 0.06)
	for y: float in [CUT_Y, 1.97, 2.31]:
		_box(visual, "band", 0.0, y, y + 0.06, w - 0.004, 0.068)
	for face: float in [-1.0, 1.0]:
		_box(visual, "handle", inner + side * 0.12, 0.75, 1.55, 0.028, 0.02, face * 0.048)
		_box(visual, "handle", inner + side * 0.12, 1.14 + face * 0.3, 1.16 + face * 0.3, 0.018, 0.09)


# x 중심, y 구간(y0~y1), 폭, 깊이로 상자를 단다. lean은 반사광의 기울기다.
func _box(
	parent: Node3D, paint: String, x: float, y0: float, y1: float, w: float, d: float, z := 0.0, lean := 0.0
) -> void:
	var part := MeshInstance3D.new()
	part.mesh = BoxMesh.new()
	part.mesh.size = Vector3(w, y1 - y0, d)
	part.material_override = _mats[paint]
	part.position = Vector3(x, (y0 + y1) * 0.5, z)
	part.basis.y.x = lean
	parent.add_child(part)
	if y0 >= CUT_Y:
		_upper.append(part)
