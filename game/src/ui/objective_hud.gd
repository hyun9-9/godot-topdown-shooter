extends CanvasLayer
## 상단에는 방향과 경계도를 나타낸다. 목적지 이름과 거리는 도움말(F1)에서만 표시한다.

const Controls := preload("res://src/ui/controls.gd")
const PlainLabel := preload("res://src/ui/plain_label.gd")
const RouteStrip := preload("res://src/ui/route_strip.gd")
const MARGIN := 12.0

@export var controls_path: NodePath

## 화면에서 목적지가 있는 쪽 (오른쪽 +X, 아래 +Y)
var direction := Vector2.UP

var _strip := RouteStrip.new()
var _row := HBoxContainer.new()
var _title := PlainLabel.new()
var _distance := PlainLabel.new()
var _arrow := Control.new()

@onready var _controls: Controls = get_node(controls_path)


func _ready() -> void:
	add_child(_strip)
	_row.name = "Objective"
	_row.visible = false
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 6)
	add_child(_row)
	_title.name = "Title"
	_distance.name = "Distance"
	# 숫자 자릿수가 바뀌어도 화살표가 흔들리지 않게 한다
	_distance.custom_minimum_size.x = 32
	_distance.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_arrow.name = "Arrow"
	_arrow.custom_minimum_size = Vector2(18, 18)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	for part: Control in [_title, _distance, _arrow]:
		_row.add_child(part)
	_controls.help_toggled.connect(_row.set_visible)
	reset()


## 착장 창을 열면 가려지지 않는 선에서 중앙을 지킨다.
func _process(_delta: float) -> void:
	var screen := get_viewport().get_visible_rect().size
	var left := MARGIN + _controls.side_width()
	var room := maxf(1.0, screen.x - left - MARGIN)
	var top := MARGIN
	for part: Control in [_strip, _row]:
		if not part.visible:
			continue
		var unit := minf(1.0, room / maxf(1.0, part.size.x))
		part.scale = Vector2.ONE * unit
		part.position = Vector2(maxf(left, (screen.x - part.size.x * unit) * 0.5), top).round()
		top += part.size.y * unit + 2.0


func show_route(approach: float, exposure: float, active: bool) -> void:
	_strip.visible = active
	_strip.set_reading(approach, direction, exposure)


## 도착 전 모습으로 되돌린다
func reset() -> void:
	_set_arrived(false)


func show_objective(distance: float, toward: Vector2, arrived: bool) -> void:
	_distance.text = "%d m" % roundi(distance)
	if not toward.is_zero_approx():
		direction = toward.normalized()
	_arrow.queue_redraw()
	if arrived == _arrow.visible:
		_set_arrived(arrived)


func _set_arrived(value: bool) -> void:
	_title.text = "103동 도착" if value else "103동 입구"
	_distance.visible = not value
	_arrow.visible = not value
	_row.reset_size()


## 가는 꺾쇠 하나로 방향만 알린다
func _draw_arrow() -> void:
	var points := PackedVector2Array()
	for point: Vector2 in [Vector2(-3, -5), Vector2(4, 0), Vector2(-3, 5)]:
		points.append(_arrow.size * 0.5 + point.rotated(direction.angle()))
	_arrow.draw_polyline(points, Color(0.05, 0.05, 0.05, 0.6), 4.0, true)
	_arrow.draw_polyline(points, PlainLabel.INK, 1.5, true)
