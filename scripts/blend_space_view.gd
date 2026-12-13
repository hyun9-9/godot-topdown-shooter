extends Control
## 블렌드 스페이스 하나를 격자로 그리고, 지금 들어가고 있는 입력 위치를 점으로 표시한다.
## 가로 = 이동 방향(-180°~+180°), 세로 = 속도(m/s). 작은 점 하나가 모션 하나다.

const BG := Color(0.05, 0.06, 0.07, 0.75)
const GRID := Color(1, 1, 1, 0.12)
const CLIP := Color(0.75, 0.8, 0.85, 0.9)
const CURSOR := Color(1.0, 0.55, 0.15)
const PAD := Vector2(34, 22)

var title := ""
var space: AnimationNodeBlendSpace2D
## 현재 입력 (방향, 속도)
var input := Vector2.ZERO
## 이 스페이스가 최종 포즈에 섞이는 비율 (0~1). 낮으면 흐리게 그린다
var weight := 1.0


func setup(p_title: String, p_space: AnimationNodeBlendSpace2D, min_size: Vector2) -> void:
	title = p_title
	space = p_space
	custom_minimum_size = min_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_state(p_input: Vector2, p_weight: float) -> void:
	input = p_input
	weight = p_weight
	queue_redraw()


## 블렌드 스페이스 좌표 → 이 컨트롤 안의 픽셀 좌표
func to_view(pos: Vector2) -> Vector2:
	var lo := space.min_space
	var hi := space.max_space
	var inner := size - PAD * 2.0
	var x := PAD.x + (pos.x - lo.x) / (hi.x - lo.x) * inner.x
	var y := size.y - PAD.y - (pos.y - lo.y) / (hi.y - lo.y) * inner.y
	return Vector2(x, y)


func _draw() -> void:
	if space == null:
		return
	var font := ThemeDB.fallback_font
	var alpha := lerpf(0.35, 1.0, weight)
	draw_rect(Rect2(Vector2.ZERO, size), BG)
	draw_string(font, Vector2(8, 15), "%s  %d clips" % [title, space.get_blend_point_count()], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, alpha))

	# 격자: 세로선은 45°마다, 가로선은 모션이 놓인 속도마다
	var rows := {}
	for i in space.get_blend_point_count():
		rows[space.get_blend_point_position(i).y] = true
	for angle in range(-180, 181, 45):
		var top := to_view(Vector2(angle, space.max_space.y))
		var bottom := to_view(Vector2(angle, space.min_space.y))
		draw_line(top, bottom, GRID)
		if angle % 90 == 0:
			draw_string(font, bottom + Vector2(-14, 15), "%d" % angle, HORIZONTAL_ALIGNMENT_CENTER, 28, 10, Color(1, 1, 1, 0.5 * alpha))
	for speed in rows:
		var left := to_view(Vector2(space.min_space.x, speed))
		var right := to_view(Vector2(space.max_space.x, speed))
		draw_line(left, right, GRID)
		draw_string(font, left + Vector2(-30, 4), "%.1f" % speed, HORIZONTAL_ALIGNMENT_RIGHT, 26, 10, Color(1, 1, 1, 0.5 * alpha))

	for i in space.get_blend_point_count():
		draw_circle(to_view(space.get_blend_point_position(i)), 2.5, Color(CLIP, CLIP.a * alpha))

	var clamped := input.clamp(space.min_space, space.max_space)
	var cursor := to_view(clamped)
	draw_circle(cursor, 6.0, Color(CURSOR, alpha))
	draw_arc(cursor, 9.0, 0.0, TAU, 24, Color(CURSOR, 0.6 * alpha), 1.5)
