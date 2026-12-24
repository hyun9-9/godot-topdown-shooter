extends CanvasLayer
## 다쳤을 때 나타나는 표시: 맞은 방향, 맞는 순간의 옅은 붉은 가장자리, 아래 가운데의 작은 체력선.
## 총알이 곁을 스치면 그쪽에 흐린 흰 물결만 아주 잠깐 인다. 체력을 읽어 그리기만 하고 판정하지 않는다.

const AlertHud := preload("res://src/ui/alert_hud.gd")
const Character := preload("res://src/character/character.gd")
const PlainLabel := preload("res://src/ui/plain_label.gd")
const RED := Color("ff655b")
const TEAL := Color("65e9e2")
const MARGIN := 16.0
const HIT_TIME := 0.9
const NOTICE_TIME := 1.6
## 맞은 방향 표시의 반지름 (px, 화면 높이 900 기준). 위험 표시보다 바깥이다
const ARC_RADIUS := 100.0
## 스친 총알의 물결: 색, 머무는 시간 (초), 처음 반지름과 퍼지는 폭 (px, 화면 높이 900 기준)
const PASS_COLOR := Color("dfe3e6")
const PASS_TIME := 0.18
const PASS_RADIUS := 54.0
const PASS_GROWTH := 12.0
const BAR_LENGTH := 120.0
## 체력선 왼쪽(십자 자리)과 오른쪽 여백, 배경 높이
const BAR_LEFT := 20.0
const BAR_RIGHT := 6.0
const HEALTH_HEIGHT := 14.0
## 잃은 구간이 머무는 시간과, 그 뒤 초당 줄어드는 비율
const TRAIL_HOLD := 0.22
const TRAIL_SPEED := 1.8
const EDGE_SHADER := "shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 from_middle = (UV - 0.5) * 2.0;
	float edge = smoothstep(0.75, 1.75, dot(from_middle, from_middle));
	COLOR = vec4(0.62, 0.05, 0.03, edge * amount);
}"

@export var character_path: NodePath
@export var camera_path: NodePath

## 남은 체력의 비율 (0~1)
var health_part := 1.0

var _edge := ColorRect.new()
var _edge_material := ShaderMaterial.new()
var _marks := Control.new()
var _health := Control.new()
var _stamina := Control.new()
var _notice := PlainLabel.new()
var _notice_left := 0.0
## 맞은 방향들. toward는 화면에서 쏜 쪽, left는 남은 시간
var _hits: Array[Dictionary] = []
## 스친 총알들. toward는 화면에서 스친 쪽, strength는 진하기 (0~1), left는 남은 시간
var _passes: Array[Dictionary] = []
var _flash := 0.0
## 방금 잃은 구간의 오른쪽 끝 (0~1). 언제나 health_part 이상이다
var _trail := 1.0
var _trail_hold := 0.0

@onready var _character: Character = get_node(character_path)
@onready var _camera: Camera3D = get_node(camera_path)


func _ready() -> void:
	var shader := Shader.new()
	shader.code = EDGE_SHADER
	_edge_material.shader = shader
	_edge.name = "Edge"
	_edge.material = _edge_material
	_marks.name = "Marks"
	for full: Control in [_edge, _marks]:
		full.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(full)
	# 맞은 방향이 언제나 물결 위에 보이도록 나중에 그린다
	_marks.draw.connect(_draw_passes)
	_marks.draw.connect(_draw_hits)
	_health.name = "Health"
	_health.size = Vector2(BAR_LEFT + BAR_LENGTH + BAR_RIGHT, HEALTH_HEIGHT)
	_health.draw.connect(_draw_health)
	add_child(_health)
	_stamina.name = "Stamina"
	_stamina.draw.connect(_draw_stamina)
	add_child(_stamina)
	_notice.name = "Notice"
	add_child(_notice)
	for part: Control in [_edge, _marks, _health, _stamina, _notice]:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	reset()


func reset() -> void:
	_hits.clear()
	clear_passes()
	_flash = 0.0
	_notice_left = 0.0
	# 0에서 다시 읽으면 이전 시도의 체력과 비교해 잔상이 생기지 않는다.
	health_part = 0.0
	_trail = 0.0
	_trail_hold = 0.0
	_update()


## toward는 화면에서 쏜 쪽 (오른쪽 +X, 아래 +Y)
func show_hit(toward: Vector2) -> void:
	_flash = 1.0
	_hits.append({"toward": toward.normalized() if not toward.is_zero_approx() else Vector2.UP, "left": HIT_TIME})
	if _hits.size() > 4:
		_hits.pop_front()
	# 물리 틱에 피해가 확정되는 즉시 가장자리와 잔량도 갱신한다.
	_update()


## 맞은 순간의 화면 반응이 아직 남아 있는지
func is_hurting() -> bool:
	return _flash > 0.0


## 총알이 곁을 스쳤다. toward는 화면에서 스친 쪽 (오른쪽 +X, 아래 +Y), closeness는 스친 거리에 따른 강도 (0~1)
func show_near_miss(toward: Vector2, closeness: float) -> void:
	if not _character.health.is_alive():
		return
	_passes.append({
		"toward": toward.normalized() if not toward.is_zero_approx() else Vector2.UP,
		"strength": lerpf(0.35, 1.0, clampf(closeness, 0.0, 1.0)),
		"left": PASS_TIME,
	})
	if _passes.size() > 3:
		_passes.pop_front()


func clear_passes() -> void:
	_passes.clear()
	_marks.queue_redraw()


## 설정을 바꿨을 때 아래쪽에 잠깐 띄우는 한 줄
func announce(text: String) -> void:
	_notice.text = text
	_notice_left = NOTICE_TIME


func _process(delta: float) -> void:
	_flash = move_toward(_flash, 0.0, delta * 2.6)
	_notice_left = maxf(_notice_left - delta, 0.0)
	_trail_hold = maxf(_trail_hold - delta, 0.0)
	if _trail_hold <= 0.0:
		_trail = move_toward(_trail, health_part, delta * TRAIL_SPEED)
	for hit in _hits:
		hit.left -= delta
	_hits = _hits.filter(func(hit: Dictionary) -> bool: return hit.left > 0.0)
	for near in _passes:
		near.left -= delta
	_passes = _passes.filter(func(near: Dictionary) -> bool: return near.left > 0.0)
	_update()


func _update() -> void:
	var health := _character.health
	var screen := get_viewport().get_visible_rect().size
	var before := health_part
	health_part = health.current / health.maximum
	if health_part >= 1.0 or not health.is_alive():
		_trail = health_part
		_trail_hold = 0.0
	else:
		# 연달아 맞으면 끝점은 두고 머무는 시간만 늘려 한 구간으로 잇는다.
		if health_part < before:
			_trail_hold = TRAIL_HOLD
		_trail = maxf(_trail, health_part)
	_edge_material.set_shader_parameter("amount", _flash * 0.35)
	_edge.visible = _flash > 0.0
	if not health.is_alive():
		_passes.clear()
	_marks.queue_redraw()

	_health.visible = health_part < 1.0 and health.is_alive()
	# 아래 여백에 붙여 안내 문구(_notice)보다 늘 아래에 둔다. 좁은 화면에서는 선을 줄인다.
	_health.size = Vector2(minf(BAR_LEFT + BAR_LENGTH + BAR_RIGHT, screen.x - MARGIN * 2.0), HEALTH_HEIGHT)
	_health.position = Vector2((screen.x - _health.size.x) * 0.5, screen.y - MARGIN - 5.0 - _health.size.y).round()
	_health.queue_redraw()

	# 체력선 아래 여백만 쓴다. 기운을 다 회복하면 조용히 사라진다.
	_stamina.visible = health.is_alive() and (_character.stamina < 0.995 or _character.exhausted)
	if _stamina.visible:
		_stamina.position = _health.position + Vector2(0, HEALTH_HEIGHT + 1.0)
		_stamina.size = Vector2(_health.size.x, 12.0)
		_stamina.modulate.a = 1.0 if _character.exhausted else smoothstep(0.005, 0.085, 1.0 - _character.stamina)
		_stamina.queue_redraw()

	_notice.visible = _notice_left > 0.0
	_notice.modulate.a = clampf(_notice_left / 0.4, 0.0, 1.0)
	_notice.reset_size()
	_notice.position = Vector2((screen.x - _notice.size.x) * 0.5, screen.y - 88.0)


## 작은 십자와 4등분한 가는 선. 남은 체력 뒤로 방금 잃은 구간이 잠깐 이어진다
func _draw_health() -> void:
	var color := RED if health_part < 0.35 else TEAL
	var length := _health.size.x - BAR_LEFT - BAR_RIGHT
	_health.draw_rect(Rect2(Vector2.ZERO, _health.size), Color(AlertHud.DARK, 0.78))
	if _character.bleeding:
		# 피가 나는 동안에는 십자 자리에 핏방울을 그린다. 붕대를 감으면 십자로 돌아온다.
		var drop := PackedVector2Array([Vector2(10, 2), Vector2(11.4, 4.6),
			Vector2(12.7, 6.7), Vector2(13.2, 8.4), Vector2(12.7, 10.1),
			Vector2(11.5, 11.2), Vector2(10, 11.6), Vector2(8.5, 11.2),
			Vector2(7.3, 10.1), Vector2(6.8, 8.4), Vector2(7.3, 6.7), Vector2(8.6, 4.6)])
		_health.draw_colored_polygon(drop, RED)
		# 왼쪽 아래의 짧은 반사광
		_health.draw_line(Vector2(8.4, 8.0), Vector2(9.1, 9.7), Color(AlertHud.WHITE, 0.8), 1.0, true)
	else:
		_health.draw_rect(Rect2(6, 6, 8, 2), AlertHud.WHITE)
		_health.draw_rect(Rect2(9, 3, 2, 8), AlertHud.WHITE)
	_health.draw_rect(Rect2(BAR_LEFT, 5, length, 4), Color(AlertHud.WHITE, 0.2))
	_health.draw_rect(Rect2(BAR_LEFT, 5, length * _trail, 4), AlertHud.AMBER)
	_health.draw_rect(Rect2(BAR_LEFT, 5, length * health_part, 4), color)
	for quarter: int in [1, 2, 3]:
		_health.draw_rect(Rect2(roundf(BAR_LEFT + length * quarter * 0.25), 5, 1, 4), AlertHud.DARK)


## 숨이 차면 작은 폐와 잔량을 보인다. 탈진 중에만 다시 달릴 수 있는 지점에 눈금을 긋는다.
func _draw_stamina() -> void:
	var length := _stamina.size.x - BAR_LEFT - BAR_RIGHT
	var color := AlertHud.AMBER if _character.exhausted else AlertHud.WHITE
	_stamina.draw_rect(Rect2(Vector2.ZERO, _stamina.size), Color(AlertHud.DARK, 0.78))
	_stamina.draw_rect(Rect2(BAR_LEFT, 5, length, 2), Color(AlertHud.WHITE, 0.20))
	_stamina.draw_rect(Rect2(BAR_LEFT, 5, length * _character.stamina, 2), color)
	if _character.exhausted:
		var threshold := BAR_LEFT + length * Character.RESUME_STAMINA
		_stamina.draw_line(Vector2(threshold, 2), Vector2(threshold, 10), color, 1.5)
	_stamina.draw_line(Vector2(10, 1), Vector2(10, 5), color, 1.4)
	var phase := _character.breath_phase
	var fill := smoothstep(0.0, 0.42, phase) - smoothstep(0.42, 1.0, phase)
	var width := 4.5 + 1.4 * fill * _character.breath_load
	for side in [-1.0, 1.0]:
		var half := PackedVector2Array([Vector2(10, 4), Vector2(10 + side * 2, 3),
			Vector2(10 + side * width, 7), Vector2(10 + side * width, 10),
			Vector2(10 + side, 9), Vector2(10 + side, 5)])
		_stamina.draw_colored_polygon(half, color)


## 스친 쪽에 가는 물결 두 줄이 조금 퍼지며 사라진다. 좌우가 같은 모양이라 총알이 온 쪽을 드러내지 않는다
func _draw_passes() -> void:
	if _passes.is_empty():
		return
	var middle := AlertHud.ring_center(_camera, _character)
	var unit := AlertHud.ring_scale(get_viewport().get_visible_rect().size)
	for near in _passes:
		var fade := clampf(near.left / PASS_TIME, 0.0, 1.0)
		var strength: float = near.strength
		var angle: float = near.toward.angle()
		var half := lerpf(0.14, 0.26, strength)
		var radius := (PASS_RADIUS + PASS_GROWTH * (1.0 - fade)) * unit
		var alpha := strength * fade * 0.7
		_marks.draw_arc(middle, radius, angle - half, angle + half, 12, Color(PASS_COLOR, alpha), 2.0, true)
		_marks.draw_arc(middle, radius + 6.0 * unit, angle - half * 0.6, angle + half * 0.6, 12, Color(PASS_COLOR, alpha * 0.5), 1.0, true)


## 인물 둘레에서 쏜 쪽만 짧고 굵은 호로 밝힌다. 끝날 때만 짧게 사라진다
func _draw_hits() -> void:
	if _hits.is_empty():
		return
	var middle := AlertHud.ring_center(_camera, _character)
	var unit := AlertHud.ring_scale(get_viewport().get_visible_rect().size)
	for hit in _hits:
		var fade := clampf(hit.left / 0.2, 0.0, 1.0)
		var angle: float = hit.toward.angle()
		AlertHud.draw_outlined_arc(_marks, middle, ARC_RADIUS * unit, angle, 0.18, Color(RED, fade), 5.0)
