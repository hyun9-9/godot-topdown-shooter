extends CanvasLayer
## 인물 둘레의 위험 표시와, 쓰러진 뒤의 짧은 결과. 받은 값을 그리기만 한다.
## 평소에는 비어 있다. 무엇을 알려도 되는지는 patrol.gd의 threats()가 정한다.
##
## 지켜보는 중: 차오를수록 조금 길어지는 짧은 호. 발각: 벌어진 두 토막과 화살촉. 조준: 그 두 토막이 양쪽에서 좁혀 온다.

const Character := preload("res://src/character/character.gd")
const Checkpoint := preload("res://src/patrol/checkpoint.gd")
const Marksman := preload("res://src/patrol/marksman.gd")
const Patrol := preload("res://src/patrol/patrol.gd")
const PlainLabel := preload("res://src/ui/plain_label.gd")
const WHITE := Color("e5fbfc")
const AMBER := Color("ffb75a")
const DARK := Color("0c1922")
## 발각 때 두 토막이 벌어진 각도. 조준은 여기서부터 좁혀 온다 (rad)
const APART := 0.44
## 인물 중심에서 표시까지 (px, 화면 높이 900 기준)
const RADIUS := 74.0

@export var character_path: NodePath
@export var camera_path: NodePath

## 지금 그리는 위험들. toward는 화면에서 그 순찰병이 있는 쪽, 나머지는 Patrol.threats()와 같다
var threats: Array[Dictionary] = []

## 방향 정보가 없는 본인의 검문 표시. 통과 표시는 한 번만 짧게 남긴다.
var _phase := Checkpoint.Phase.IDLE
var _progress := 0.0
var _pass_left := 0.0
var _marks := Control.new()
var _result := VBoxContainer.new()
var _title := PlainLabel.new("", 16)
var _hint := PlainLabel.new("R  다시 시도", 11, Color("d1d1ca"))

@onready var _character: Character = get_node(character_path)
@onready var _camera: Camera3D = get_node(camera_path)


func _ready() -> void:
	_marks.name = "Marks"
	_marks.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_threats)
	add_child(_marks)
	_result.name = "Result"
	_result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_result)
	_title.name = "Title"
	_hint.name = "Hint"
	for label: Label in [_title, _hint]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_result.add_child(label)
	reset()


func reset() -> void:
	show_threats([])


func show_threats(now: Array[Dictionary], phase := Checkpoint.Phase.IDLE, progress := 0.0) -> void:
	if phase != _phase:
		_pass_left = 0.95 if phase == Checkpoint.Phase.CLEARED else 0.0
	_phase = phase
	_progress = progress
	_show(now, "")


func show_down(persistent := false,guest:=false) -> void:
	_hint.text = "새 주민    R  1층     2  2층     5  5층" if persistent else "R  다시 시도"
	if guest:_hint.text="R  원래 출신 · 주차장      1  시민 · 해솔      2  군인 · 백운      3  정치 · 남천"
	_show([], "쓰러짐")


func _show(now: Array[Dictionary], title: String) -> void:
	threats = now
	if not title.is_empty():
		_phase = Checkpoint.Phase.IDLE
		_pass_left = 0.0
	_marks.visible = not threats.is_empty() or _has_order()
	_title.text = title
	_result.visible = not title.is_empty()


func _has_order() -> bool:
	return _phase in [Checkpoint.Phase.DISARM, Checkpoint.Phase.STOP, Checkpoint.Phase.INSPECT] or _pass_left > 0.0


func _process(delta: float) -> void:
	_pass_left = maxf(0.0, _pass_left - delta)
	_marks.queue_redraw()
	if _result.visible:
		var screen := get_viewport().get_visible_rect().size
		_result.reset_size()
		_result.position = (screen - _result.size) * Vector2(0.5, 0.2)


## 인물 둘레에 그리는 표시의 중심과 배율. 맞은 방향(combat_hud.gd)도 같은 중심을 쓴다
static func ring_center(camera: Camera3D, character: Node3D) -> Vector2:
	return camera.unproject_position(character.get_global_transform_interpolated().origin + Vector3.UP * 0.9)


static func ring_scale(screen: Vector2) -> float:
	return minf(screen.y / 900.0, screen.x / 480.0)


func _draw_threats() -> void:
	var middle := ring_center(_camera, _character)
	var unit := ring_scale(get_viewport().get_visible_rect().size)
	if _has_order():
		_draw_order(middle, unit)
	for threat in threats:
		var angle: float = threat.toward.angle()
		var amount: float = threat.amount
		match threat.kind:
			Patrol.Threat.WATCHED:
				_arc(middle, unit, angle, lerpf(0.08, 0.18, amount), WHITE.lerp(AMBER, amount), 2.0)
			Patrol.Threat.ALERT:
				if threat.get("action") == Marksman.Phase.REST:
					# 점사 사이에는 방향을 남기되 화살촉을 접는다.
					for sign_x: float in [-1.0, 1.0]:
						_arc(middle, unit, angle + sign_x * APART, 0.064, Color(AMBER, 0.72), 2.0)
				else:
					_pincer(middle, unit, angle, 0.0)
			Patrol.Threat.AIMING:
				_pincer(middle, unit, angle, amount)


## 손바닥 → 돋보기 → 통과. 머리 위의 방향 표시와 겹치지 않게 원 밖에 둔다.
func _draw_order(middle: Vector2, unit: float) -> void:
	var size := clampf(unit, 0.83, 1.5)
	var center := middle - Vector2.DOWN * (RADIUS * unit + 33.0 * size)
	_marks.draw_set_transform(center, 0.0, Vector2.ONE * size)
	_marks.draw_circle(Vector2.ZERO, 19.0, Color(DARK, 0.86), true, -1.0, true)
	var tint := AMBER
	if _phase == Checkpoint.Phase.CLEARED:
		tint = Color("85f0ca")
		_marks.draw_polyline(PackedVector2Array([Vector2(-8, 0), Vector2(-2, 6), Vector2(9, -6)]), tint, 3.0, true)
	elif _phase == Checkpoint.Phase.DISARM:
		_marks.draw_line(Vector2(0, -10), Vector2(0, 3), tint, 2.5, true)
		_marks.draw_polyline(PackedVector2Array([Vector2(-5, -2), Vector2(0, 3), Vector2(5, -2)]), tint, 2.5, true)
		_marks.draw_polyline(PackedVector2Array([
			Vector2(-8, 3), Vector2(-8, 8), Vector2(8, 8), Vector2(8, 3)
		]), tint, 2.5, true)
	elif _phase == Checkpoint.Phase.INSPECT:
		tint = WHITE
		_marks.draw_circle(Vector2(-2, -2), 6.0, WHITE, false, 2.3, true)
		_marks.draw_line(Vector2(2, 2), Vector2(8, 8), WHITE, 2.8, true)
	else:
		# 손바닥과 네 손가락, 옆으로 벌린 엄지
		_marks.draw_circle(Vector2(1, 3), 6.5, AMBER, true, -1.0, true)
		_marks.draw_line(Vector2(-3, 5), Vector2(-9, -1), AMBER, 3.4, true)
		for i in 4:
			var tip := Vector2(-4.0 + 3.45 * i, [-8.0, -10.0, -8.5, -5.0][i])
			_marks.draw_line(Vector2(tip.x, 3), tip, AMBER, 2.5, true)
			_marks.draw_circle(tip, 1.25, AMBER)
	_marks.draw_circle(Vector2.ZERO, 16.5, Color(tint, 0.3), false, 1.8, true)
	if _progress > 0.0:
		_marks.draw_arc(Vector2.ZERO, 16.5, -PI / 2, TAU * _progress - PI / 2, 50, tint, 2.4, true)
	_marks.draw_set_transform(Vector2.ZERO)


## 발사 직전에 양쪽 호가 두꺼워지며 붙는다. 점사 내내 이 모양을 유지한다.
func _pincer(middle: Vector2, unit: float, angle: float, amount: float) -> void:
	var close := smoothstep(0.58, 1.0, amount)
	var apart := lerpf(APART, 0.105, amount)
	var half := lerpf(0.09, 0.112, close)
	var weight := lerpf(2.5, 4.0, close)
	var tint := AMBER.lerp(Color("fff0b7"), close * 0.88)
	if apart <= half:
		_arc(middle, unit, angle, apart + half, tint, weight)
	else:
		for side: float in [-1.0, 1.0]:
			_arc(middle, unit, angle + apart * side, half, tint, weight)
	_chevron(middle, unit, angle)


func _arc(middle: Vector2, unit: float, angle: float, half: float, color: Color, width: float) -> void:
	draw_outlined_arc(_marks, middle, RADIUS * unit, angle, half, color, width)


## 밝은 바닥과 노란 차선에서도 보이게 1px 남짓한 어두운 테두리를 먼저 깐다. combat_hud.gd도 쓴다
static func draw_outlined_arc(canvas: CanvasItem, middle: Vector2, radius: float, angle: float, half: float, color: Color, width: float) -> void:
	var outer := half + 1.25 / maxf(radius, 1.0)
	canvas.draw_arc(middle, radius, angle - outer, angle + outer, 24, Color(DARK, color.a * 0.9), width + 2.5, true)
	canvas.draw_arc(middle, radius, angle - half, angle + half, 24, color, width, true)


func _chevron(middle: Vector2, unit: float, angle: float) -> void:
	var points := PackedVector2Array()
	# 좁고 뾰족하게. 크기는 화면 해상도에 따라 너무 작아지지 않게 한다.
	var center := middle + Vector2.RIGHT.rotated(angle) * (RADIUS + 8.0) * unit
	for point: Vector2 in [Vector2(-1, 0), Vector2(-4, -6), Vector2(8, 0), Vector2(-4, 6)]:
		points.append(center + point.rotated(angle) * clampf(unit, 0.8, 1.6))
	var outline := points.duplicate()
	outline.append(points[0])
	_marks.draw_polyline(outline, Color(DARK, 0.9), 3.0, true)
	_marks.draw_colored_polygon(points, AMBER)
