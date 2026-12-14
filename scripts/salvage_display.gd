extends Control
## 월드의 클릭을 가로채지 않고, 같은 크기로 여섯 명의 상태를 그린다.
const INK := Color(0.04, 0.055, 0.075, 0.9)
const LIGHT := Color("#f6f4ec")
const RED := Color("#ff5947")
const ORANGE := Color("#ff914e")
const MINT := Color("#68debe")
var squad: Node


func _ready() -> void:
	name = "Encounter"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	queue_redraw()


func _text(center: Vector2, caption: String, px: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, (center + Vector2(-110, px * 0.36)).round(),
			caption, HORIZONTAL_ALIGNMENT_CENTER, 220, px, color)


func _draw() -> void:
	if not is_instance_valid(squad) or squad.suspended:
		return
	var top := Vector2(size.x - 174.0, 30)
	if squad.practice:
		draw_rect(Rect2(top - Vector2(108, 17), Vector2(216, 34)), INK)
		_text(top, "PRACTICE    /    F3  Encounter", 14, LIGHT)
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for member in squad.members:
		if member.hp <= 0:
			continue
		var head: Vector3 = member.global_position + Vector3.UP * 1.75
		if cam.is_position_behind(head):
			continue
		var at := cam.unproject_position(head).round() - Vector2(0, 26)
		var warning: bool = member.windup > 0
		var tone := RED if member.chasing else ORANGE
		draw_rect(Rect2(at - Vector2(21, 10), Vector2(42, 23)), RED if warning else INK)
		_text(at, "! " + member.badge if warning else member.badge, 13, LIGHT)
		var gap: float = 40.0 / member.max_hp
		for i in member.hp:
			draw_rect(Rect2(at + Vector2(-19 + i * gap, 9), Vector2(gap - 2, 3)),
					LIGHT if member.hurt > 0 or warning else tone)
	var flash := clampf((squad.invulnerable - 0.37) * 2.85, 0.0, 1.0)
	if flash > 0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(RED, 0.12 * flash))
	draw_rect(Rect2(top - Vector2(160, 18), Vector2(320, 36)), INK)
	_text(top - Vector2(118, 0), "HP  %d" % squad.health, 15, LIGHT)
	draw_rect(Rect2(top - Vector2(78, 4), Vector2(94, 8)), Color("#3d454e"))
	draw_rect(Rect2(top - Vector2(78, 4), Vector2(0.94 * squad.health, 8)),
			RED if squad.health <= 30 or flash > 0 else MINT)
	_text(top + Vector2(86, 0), "HOSTILES   %d / %d" % [squad.remaining, squad.members.size()], 15, ORANGE)
	if squad.regroup > 0 or squad.remaining == 0:
		draw_rect(Rect2(top + Vector2(-119, 23), Vector2(238, 33)), INK)
		_text(top + Vector2(0, 39), "DOWN   /   Regrouped" if squad.regroup > 0 else "AREA CLEAR    /    F9  Retry", 16, LIGHT)
