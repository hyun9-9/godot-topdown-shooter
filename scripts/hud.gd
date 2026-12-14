extends CanvasLayer
## 디버그 화면.
##   왼쪽 위: LIVE INPUT (상태, 속도, 방향, 걸음 주기, 자세, 질주, 탄약, 명중 수)
##   오른쪽 아래: 블렌드 스페이스 격자와 현재 입력 점
##   아래 가운데: 스태미나 바와 조작키 안내
##   F1 튜닝 패널, F9 전체 리셋, Tab 카메라 전환과 휠 확대(camera_rig.gd)

## class_name 대신 preload를 쓴다. 에디터로 한 번도 열지 않은 프로젝트에서도 실행되게 하기 위해서다.
const PlayerScript := preload("res://scripts/player.gd")
const WeaponScript := preload("res://scripts/weapon.gd")
const CharacterScript := preload("res://scripts/character_anim.gd")
const BlendSpaceView := preload("res://scripts/blend_space_view.gd")
const Sfx := preload("res://scripts/sfx.gd")
const TuningPanel := preload("res://scripts/tuning_panel.gd")

const PANEL_BG := Color(0.05, 0.06, 0.07, 0.75)
const ACCENT := Color(1.0, 0.55, 0.15)

@export var player_path: NodePath
@export var camera_rig_path: NodePath
@export var targets_path: NodePath

var live_label: Label
var standing_view: BlendSpaceView
var crouch_view: BlendSpaceView
var stamina_bar: ProgressBar
var tuning: TuningPanel

var _start_position := Vector3.ZERO

@onready var player: PlayerScript = get_node(player_path)
@onready var weapon: WeaponScript = player.get_node("Weapon")
@onready var thrower: Node = player.get_node_or_null("GrenadeThrower")
@onready var character: CharacterScript = player.get_node("Character")
@onready var camera_rig: Node3D = get_node(camera_rig_path)
@onready var targets: Node = get_node(targets_path)


func _ready() -> void:
	_start_position = player.global_position
	_build_live_panel()
	_build_blend_panel()
	_build_bottom_bar()
	_build_tuning_panel()


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("debug_tuning"):
		tuning.visible = not tuning.visible
		Sfx.play(self, &"ui/click")
	if Input.is_action_just_pressed("debug_reset"):
		reset_all()
		Sfx.play(self, &"ui/confirm")


func _process(_delta: float) -> void:
	var ammo := "%d / %d" % [weapon.ammo, weapon.reserve_ammo]
	if weapon.is_reloading:
		ammo += "  RELOADING"
	elif weapon.ammo == 0:
		ammo += "  EMPTY"
	live_label.text = "\n".join([
		"LIVE INPUT   %s" % player.get_state_name(),
		"Speed      %5.2f m/s" % player.get_horizontal_speed(),
		"Direction  %+5.0f deg" % character.blend_direction,
		"Cadence    %5.2f cycles/s  (x%.2f)" % [character.cadence, character.time_scale],
		"Posture    %5.0f %%" % (player.posture * 100.0),
		"Sprint     %5.0f %%" % (player.sprint_blend * 100.0),
		"Aim        %s  twist %+.0f deg" % ["ON" if player.is_aiming else "off", rad_to_deg(player.aim_twist)],
		"Ammo       %s" % ammo,
		"Grenade    %s" % (str(thrower.left) if thrower else "-"),
		"Range      %d / %d" % [weapon.shots_hit, weapon.shots_fired],
		"Camera     %s" % camera_rig.get_preset_name(),
	])
	var blend_input := Vector2(character.blend_direction, character.blend_speed)
	standing_view.set_state(blend_input, 1.0 - player.posture)
	crouch_view.set_state(blend_input, player.posture)
	stamina_bar.value = player.stamina


## F9: 튜닝 값, 플레이어 위치, 탄약, 명중 기록, 과녁을 처음 상태로 되돌린다
func reset_all() -> void:
	tuning.reset()
	camera_rig.set_preset(0)
	camera_rig.reset_zoom()
	player.reset_to(_start_position)
	weapon.reset()
	for target in targets.get_children():
		target.reset()
	var squad := get_node_or_null("../Salvage")
	if squad:
		squad.reset()


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.set_content_margin_all(10)
	return style


func _build_live_panel() -> void:
	var panel := PanelContainer.new()
	panel.name = "LivePanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _panel_style())
	panel.position = Vector2(14, 12)
	add_child(panel)
	live_label = Label.new()
	live_label.add_theme_font_size_override("font_size", 15)
	panel.add_child(live_label)


func _build_blend_panel() -> void:
	var box := VBoxContainer.new()
	box.name = "BlendPanel"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_right = -14
	box.offset_bottom = -12
	add_child(box)

	var root_node: AnimationNodeBlendTree = character.tree.tree_root
	standing_view = BlendSpaceView.new()
	standing_view.setup("STANDING", root_node.get_node("Standing"), Vector2(380, 190))
	box.add_child(standing_view)
	crouch_view = BlendSpaceView.new()
	crouch_view.setup("CROUCH", root_node.get_node("Crouch"), Vector2(380, 100))
	box.add_child(crouch_view)


func _build_bottom_bar() -> void:
	var box := VBoxContainer.new()
	box.name = "BottomBar"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_END
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_bottom = -12
	add_child(box)

	stamina_bar = ProgressBar.new()
	stamina_bar.name = "Stamina"
	stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamina_bar.min_value = 0.0
	stamina_bar.max_value = 1.0
	stamina_bar.step = 0.001
	stamina_bar.show_percentage = false
	stamina_bar.custom_minimum_size = Vector2(320, 10)
	stamina_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var back := StyleBoxFlat.new()
	back.bg_color = PANEL_BG
	var fill := StyleBoxFlat.new()
	fill.bg_color = ACCENT
	stamina_bar.add_theme_stylebox_override("background", back)
	stamina_bar.add_theme_stylebox_override("fill", fill)
	box.add_child(stamina_bar)

	var hints := Label.new()
	hints.text = "WASD move   W x2 run   +Shift sprint   C slide   Ctrl crouch on/off   Space vault   LMB fire   RMB aim   R reload   G grenade\nWheel zoom   Tab camera   F1 tuning   F3 enemies on/off   F9 reset   Esc quit"
	hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hints.add_theme_font_size_override("font_size", 13)
	hints.add_theme_color_override("font_outline_color", Color.BLACK)
	hints.add_theme_constant_override("outline_size", 5)
	box.add_child(hints)


func _build_tuning_panel() -> void:
	var recoil: Node = character.recoil
	tuning = TuningPanel.new()
	tuning.name = "TuningPanel"
	tuning.setup([
		["Walk speed", player, "walk_speed", 1.0, 6.0, 0.1],
		["Run speed", player, "run_speed", 3.0, 9.0, 0.1],
		["Sprint speed", player, "sprint_speed", 5.0, 12.0, 0.1],
		["Crouch speed", player, "crouch_speed", 0.5, 4.0, 0.1],
		["Acceleration", player, "acceleration", 5.0, 60.0, 1.0],
		["Deceleration", player, "deceleration", 5.0, 60.0, 1.0],
		["Turn sharpness", player, "turn_sharpness", 2.0, 40.0, 1.0],
		["Fire interval", weapon, "fire_interval", 0.03, 0.5, 0.01],
		["Reload time", weapon, "reload_time", 0.5, 4.0, 0.1],
		["Recoil degrees", recoil, "kick_degrees", 0.0, 15.0, 0.5],
		["Rifle kick dist", character, "rifle_kick_distance", 0.0, 0.2, 0.01],
		["Upper body blend", character, "upper_body_blend", 0.0, 1.0, 0.05],
		["Camera distance", camera_rig, "distance", 6.0, 30.0, 0.5],
		["Camera pitch", camera_rig, "pitch_deg", 30.0, 89.0, 1.0],
		["Camera follow", camera_rig, "follow_sharpness", 1.0, 30.0, 0.5],
		["Aim zoom", camera_rig, "aim_zoom", 0.2, 1.0, 0.05],
		["Aim look-ahead", camera_rig, "aim_lookahead", 0.0, 0.9, 0.05],
		["Aim twist max", player, "max_aim_twist_deg", 0.0, 120.0, 5.0],
	])
	tuning.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	tuning.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tuning.offset_right = -14
	tuning.offset_top = 12
	tuning.visible = false
	add_child(tuning)
