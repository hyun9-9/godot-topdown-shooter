extends Control
## 상자를 뒤지는 동안만 잠깐 뜨는 작은 진행 고리

const RADIUS := 15.0
const LINE := 2.0
const OUTLINE := LINE + 3.0  # 양옆 1.5px씩 어두운 테두리
const SEGMENTS := 6
const GAP := 0.46  # 마디 사이 간격(라디안)
const INK := Color("14130f")  # 겹쳐도 얼룩지지 않게 불투명
const TRACK := Color("4a463c")
const BONE := Color("ece4d0")
const AMBER := Color("f2ae48")
const MINT := Color("a8ebca")

var _fraction := 0.0
var _parts := false
var _unit := 1.0  # 해상도 배율(720p 1.0 ~ 1440p 1.4)


func _ready() -> void:
	top_level = true  # 부모의 위치와 배율을 따르지 않음
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()


## at은 화면 픽셀 기준 중심점. 숨기기는 호출하는 쪽이 맡음
func show_work(at: Vector2, fraction: float, parts: bool) -> void:
	var view := get_viewport_rect().size
	_unit = clampf(remap(minf(view.x, view.y), 720.0, 1440.0, 1.0, 1.4), 1.0, 1.4)
	var margin := Vector2.ONE * 20.0 * _unit
	position = at.clamp(margin, view - margin).round()
	_fraction = clampf(fraction, 0.0, 1.0)
	_parts = parts
	show()
	queue_redraw()


func _draw() -> void:
	var accent := AMBER if _parts else MINT
	var slot := TAU / SEGMENTS
	for i in SEGMENTS:
		var from := slot * i + GAP * 0.5 - PI * 0.5  # 12시에서 시계 방향
		var track := _arc(from, slot - GAP)
		_stroke(track, OUTLINE, INK)
		_stroke(track, LINE, TRACK)
		var done := _fraction * SEGMENTS - i
		if done > 0.02:  # 채우는 마디는 강조색, 지나온 마디는 서서히 뼈색
			var tone := accent.lerp(BONE, clampf(done - 1.0, 0.0, 1.0))
			_stroke(_arc(from, (slot - GAP) * minf(done, 1.0)), LINE, tone)
	_glyph(OUTLINE, INK)  # 테두리를 먼저 깔아야 이음매가 이어짐
	_glyph(LINE, accent)


func _glyph(width: float, color: Color) -> void:
	if _parts:  # 렌치: 오른쪽 위로 벌어진 턱과 조금 굵은 자루
		_stroke(
			_path([Vector2(3, -8), Vector2(0, -6), Vector2(0, -3), Vector2(3, 0), Vector2(6, 0), Vector2(8, -3)]),
			width,
			color
		)
		_stroke(_path([Vector2(1, -1), Vector2(-6, 6)]), width + 1.0, color)
	else:  # 열린 상자: 양옆으로 젖힌 날개와 몸통, 앞면 윗선
		_stroke(
			_path(
				[Vector2(-8, -5), Vector2(-5, -2), Vector2(-5, 5), Vector2(5, 5), Vector2(5, -2), Vector2(8, -5)]
			),
			width,
			color
		)
		_stroke(_path([Vector2(-5, -2), Vector2(5, -2)]), width, color)


func _arc(from: float, sweep: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 13:
		points.append(Vector2.from_angle(from + sweep * i / 12.0) * RADIUS * _unit)
	return points


# 곧은 선은 정수 픽셀에 맞춰 또렷하게
func _path(points: Array[Vector2]) -> PackedVector2Array:
	return PackedVector2Array(points.map(func(p: Vector2) -> Vector2: return (p * _unit).round()))


# 끝이 둥근 AA 선. 엔진 깃털(약 1.25px)만큼 심을 줄여 보이는 굵기를 맞춤
func _stroke(points: PackedVector2Array, width: float, color: Color) -> void:
	var shown := width * _unit
	var core := shown - 1.25 if shown > 2.25 else shown / 2.25
	draw_polyline(points, color, core, true)
	for tip: Vector2 in [points[0], points[-1]]:
		draw_circle(tip, core * 0.5, color, true, -1.0, true)
