extends Control
## 말 없이 읽는 주차장 안내. 왼쪽은 현관까지 좁힌 거리, 가운데는 현관 방향, 오른쪽은 보이는 적의 경계도다.

const INK := Color("0c1922e8")
const TEAL := Color("65e9e2")
const AMBER := Color("ffb75a")
const DIM := Color("84979e")
const SPAN := Vector2(218, 32)

var approach := 0.0
var exposure := 0.0
var bearing := Vector2.UP


func _init() -> void:
	name = "RouteStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = SPAN


func set_reading(close: float, toward: Vector2, risk: float) -> void:
	if approach == close and exposure == risk and bearing == toward:
		return
	approach = close
	exposure = risk
	bearing = toward
	queue_redraw()


func _draw() -> void:
	# 가느다란 두 띠 가운데 실제 진행 방향과 무관한 현관 방위를 놓는다.
	draw_set_transform(SPAN * 0.5)
	_wing(-1, TEAL, approach)
	_wing(1, AMBER, exposure)
	_home(Vector2(-94, 0))
	_eye(Vector2(94, 0))
	var diamond := PackedVector2Array([Vector2(0, -16), Vector2(16, 0), Vector2(0, 16), Vector2(-16, 0)])
	draw_colored_polygon(diamond, INK)
	diamond.append(diamond[0])
	draw_polyline(diamond, TEAL, 1.3, true)
	var arrow := PackedVector2Array()
	for p in [Vector2(8, 0), Vector2(-5, 5), Vector2(-2, 0), Vector2(-5, -5)]:
		arrow.append(p.rotated(bearing.angle()))
	draw_colored_polygon(arrow, Color("e5fbfc"))
	arrow.append(arrow[0])
	draw_polyline(arrow, Color("e5fbfc"), 0.7, true)


func _wing(side: int, tint: Color, part: float) -> void:
	draw_colored_polygon(PackedVector2Array([
		Vector2(side * 12, -10), Vector2(side * 109, -10), Vector2(side * 109, 10),
		Vector2(side * 12, 10), Vector2(side * 22, 0)]), INK)
	# 실제 비율대로 채워지는 가는 눈금. 마지막 한 칸도 연속적으로 갱신한다.
	for i in 8:
		var start := Vector2(side * (80 - 7 * i), 0)
		var span := Vector2(-side * 5.5, 0)
		draw_line(start, start + span, Color(tint, 0.23), 3.0)
		var fill := clampf(part * 8.0 - i, 0.0, 1.0)
		if fill > 0.0:
			draw_line(start, start + span * fill, tint, 3.0)


func _home(at: Vector2) -> void:
	draw_polyline(PackedVector2Array([at + Vector2(-7, 0), at + Vector2(0, -6),
		at + Vector2(7, 0)]), TEAL, 1.5, true)
	draw_polyline(PackedVector2Array([at + Vector2(-5, 0), at + Vector2(-5, 5),
		at + Vector2(5, 5), at + Vector2(5, 0)]), TEAL, 1.5, true)
	draw_line(at + Vector2(0, 1), at + Vector2(0, 5), TEAL, 2.0)


func _eye(at: Vector2) -> void:
	var color := AMBER if exposure > 0 else DIM
	for sign_y in [-1, 1]:
		var points := PackedVector2Array()
		for i in 13:
			var f := i / 12.0
			points.append(at + Vector2(14.0 * f - 7.0, sign_y * 4.6 * sin(f * PI)))
		draw_polyline(points, color, 1.4, true)
	draw_circle(at, 2.2, color, true, -1.0, true)
