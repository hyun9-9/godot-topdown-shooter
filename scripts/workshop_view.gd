extends Control
## Reusable dark "character workshop" panel.
##
## The host owns all state and file dialogs. This control only displays what it
## is given (set_inputs, set_gear, set_status) and emits requests.
## Add models to `preview_pivot` to have them rotate with mouse drag.

signal file_requested(kind: String) # "front", "side", "body", or "clear_side"
signal generate_requested
signal hunyuan_requested
signal rig_requested
signal export_requested
signal view_requested(index: int) # 0 = front, 1 = threequarter, 2 = top
signal gear_requested(helmet: int, pack: int) # 0 = Standard, 1 = Field kit, 2 = None
signal save_requested(display_name: String)
signal back_requested

const GEAR_OPTIONS := ["Standard", "Field kit", "None"]
const VIEW_LABELS := ["Front", "Three-quarter", "Top"]
const DEFAULT_VIEW := 1 # threequarter
const VIEW_POSITIONS := [Vector3(0, 1.0, -3.5), Vector3(2, 1.6, -3.2), Vector3(0, 4.0, -1.55)]
const VIEW_UPS := [Vector3.UP, Vector3.UP, Vector3.UP]
const VIEW_TARGET := Vector3(0, 0.9, 0)
const ROTATE_SPEED := 0.01
const SIDEBAR_WIDTH := 390

const COL_BG := Color("101216")
const COL_PANEL := Color("1b1f27")
const COL_BORDER := Color("3a4150")
const COL_BTN := Color("2c3240")
const COL_BTN_HOVER := Color("3b4354")
const COL_BTN_DISABLED := Color("22262f")
const COL_PRIMARY := Color("2f6fb5")
const COL_PRIMARY_HOVER := Color("3f82cd")
const COL_PRIMARY_DOWN := Color("25598f")
const COL_TEXT := Color("e8ebf1")
const COL_MUTED := Color("aab2c2")
const COL_DISABLED := Color("7b8394")
const COL_HEADING := Color("8ec5ff")

# Public fields
var preview_frame: SubViewportContainer
var name_field: LineEdit
var save_button: Button
var hunyuan_button: Button
var rig_button: Button
var export_button: Button
var preview_pivot: Node3D

var _viewport: SubViewport
var _camera: Camera3D
var _front_label: Label
var _side_label: Label
var _status_label: Label
var _helmet_option: OptionButton
var _pack_option: OptionButton
var _view_buttons: Array[Button] = []

var _front_name := ""
var _side_name := ""
var _helmet := 0
var _pack := 0
var _status := "Scout template ready."


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	custom_minimum_size = Vector2(960, 540)
	theme = _build_theme()
	_build_ui()
	_refresh_inputs()
	_refresh_gear()
	_status_label.text = _status
	_view_buttons[DEFAULT_VIEW].set_pressed_no_signal(true)
	_set_camera(DEFAULT_VIEW)


# --- Public API -------------------------------------------------------------

func set_status(message: String) -> void:
	_status = message
	if is_node_ready():
		_status_label.text = message


func set_inputs(front_name: String, side_name: String) -> void:
	_front_name = front_name
	_side_name = side_name
	if is_node_ready():
		_refresh_inputs()


func set_gear(helmet: int, pack: int) -> void:
	_helmet = clampi(helmet, 0, GEAR_OPTIONS.size() - 1)
	_pack = clampi(pack, 0, GEAR_OPTIONS.size() - 1)
	if is_node_ready():
		_refresh_gear()


# --- Refresh helpers --------------------------------------------------------

func _refresh_inputs() -> void:
	_front_label.text = _front_name if not _front_name.is_empty() else "No file selected"
	_front_label.tooltip_text = _front_name
	_side_label.text = _side_name if not _side_name.is_empty() else "None (optional)"
	_side_label.tooltip_text = _side_name


func _refresh_gear() -> void:
	_helmet_option.select(_helmet)
	_pack_option.select(_pack)


func _set_camera(index: int) -> void:
	var i := clampi(index, 0, VIEW_POSITIONS.size() - 1)
	_camera.transform = Transform3D(Basis.IDENTITY, VIEW_POSITIONS[i]).looking_at(VIEW_TARGET, VIEW_UPS[i])


# --- UI construction --------------------------------------------------------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = COL_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 14)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	root.add_child(_build_top_bar())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	root.add_child(body)
	body.add_child(_build_preview_panel())
	body.add_child(_build_sidebar())

	root.add_child(_build_status_bar())


func _build_top_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)

	var back := _make_button("Back")
	back.custom_minimum_size = Vector2(90, 38)
	back.pressed.connect(func() -> void: back_requested.emit())
	bar.add_child(back)

	var title := _make_label("Character Workshop", COL_TEXT, 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(title)
	return bar


func _build_preview_panel() -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(480, 360)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	preview_frame = SubViewportContainer.new()
	preview_frame.stretch = true
	preview_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_frame.custom_minimum_size = Vector2(440, 300)
	preview_frame.mouse_default_cursor_shape = Control.CURSOR_DRAG
	preview_frame.gui_input.connect(_on_preview_input)
	box.add_child(preview_frame)
	_build_preview_world()

	box.add_child(_build_camera_bar())
	return panel


func _build_preview_world() -> void:
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	preview_frame.add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0b0d11")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dae2ed")
	env.ambient_light_energy = 0.85
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_viewport.add_child(world_env)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-42, 147, 0)
	light.light_energy = 1.5
	_viewport.add_child(light)

	# Simple turntable disc so the rotation is visible even with no model.
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.9
	cyl.bottom_radius = 0.9
	cyl.height = 0.03
	disc.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("2a303c")
	disc.material_override = mat
	disc.position = Vector3(0, -0.015, 0)
	_viewport.add_child(disc)

	preview_pivot = Node3D.new()
	preview_pivot.name = "Pivot"
	_viewport.add_child(preview_pivot)

	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 2.05
	_viewport.add_child(_camera)


func _build_camera_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)

	var hint := _make_label("Drag the preview to rotate", COL_MUTED, 14)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bar.add_child(hint)

	bar.add_child(_make_label("Camera", COL_HEADING, 15))

	var group := ButtonGroup.new()
	for i in VIEW_LABELS.size():
		var b := _make_button(VIEW_LABELS[i])
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(110, 36)
		b.pressed.connect(_on_view_pressed.bind(i))
		bar.add_child(b)
		_view_buttons.append(b)
	return bar


func _build_sidebar() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(SIDEBAR_WIDTH, 0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	panel.add_child(outer)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(scroll)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_right", 8)
	scroll.add_child(pad)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 5)
	pad.add_child(col)

	# Instructions
	col.add_child(_make_heading("Drawing"))
	var info := _make_label(
		"Use one front view or a sheet ordered front, left, back, right.",
		COL_TEXT, 14)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(info)
	var front_row := HBoxContainer.new()
	col.add_child(front_row)
	var front_btn := _make_button("Front image…")
	front_btn.pressed.connect(func() -> void: file_requested.emit("front"))
	front_row.add_child(front_btn)
	_front_label = _make_file_label()
	_front_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	front_row.add_child(_front_label)
	var side_row := HBoxContainer.new()
	side_row.add_theme_constant_override("separation", 8)
	col.add_child(side_row)
	var side_btn := _make_button("Side image…")
	side_btn.pressed.connect(func() -> void: file_requested.emit("side"))
	side_row.add_child(side_btn)
	_side_label = _make_file_label()
	_side_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side_row.add_child(_side_label)
	var clear_btn := _make_button("Clear")
	clear_btn.pressed.connect(func() -> void: file_requested.emit("clear_side"))
	side_row.add_child(clear_btn)

	# Generate
	var gen_btn := _make_button("Fit drawing to Scout")
	_style_primary(gen_btn)
	gen_btn.pressed.connect(func() -> void: generate_requested.emit())
	col.add_child(gen_btn)
	hunyuan_button = _make_button("Generate with Hunyuan3D")
	hunyuan_button.tooltip_text = "Generate a new mesh from the front drawing on this PC."
	hunyuan_button.pressed.connect(func() -> void: hunyuan_requested.emit())
	col.add_child(hunyuan_button)
	rig_button = _make_button("Rig tactical T-pose")
	rig_button.tooltip_text = "Fit an upright, front-facing tactical figure with outstretched arms. Helmet and back regions become separate parts."
	rig_button.pressed.connect(func() -> void: rig_requested.emit())
	rig_button.visible = false
	col.add_child(rig_button)
	var files := HBoxContainer.new()
	col.add_child(files)
	var body_btn := _make_button("Open GLB…")
	body_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_btn.pressed.connect(func() -> void: file_requested.emit("body"))
	files.add_child(body_btn)
	export_button = _make_button("Export GLB…")
	export_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	export_button.visible = false
	export_button.pressed.connect(func() -> void: export_requested.emit())
	files.add_child(export_button)
	col.add_child(HSeparator.new())

	# Gear
	col.add_child(_make_heading("Gear"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	col.add_child(grid)
	_helmet_option = _make_gear_option(grid, "Helmet")
	_pack_option = _make_gear_option(grid, "Backpack")

	# Pinned footer: name and save stay visible while the rest scrolls.
	outer.add_child(HSeparator.new())
	outer.add_child(_make_heading("Character name"))
	name_field = LineEdit.new()
	name_field.placeholder_text = "Enter a display name"
	name_field.custom_minimum_size = Vector2(0, 38)
	name_field.max_length = 48
	outer.add_child(name_field)

	save_button = _make_button("Save character")
	_style_primary(save_button)
	save_button.pressed.connect(_on_save_pressed)
	outer.add_child(save_button)
	return panel


func _build_status_bar() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 40)
	_status_label = _make_label("", COL_TEXT, 14)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(_status_label)
	return panel


func _make_gear_option(grid: GridContainer, caption: String) -> OptionButton:
	var label := _make_label(caption, COL_TEXT, 14)
	label.custom_minimum_size = Vector2(80, 0)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grid.add_child(label)

	var option := OptionButton.new()
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	option.custom_minimum_size = Vector2(0, 36)
	for item in GEAR_OPTIONS:
		option.add_item(item)
	option.select(0)
	option.item_selected.connect(_on_gear_selected)
	grid.add_child(option)
	return option


# --- Widget factories -------------------------------------------------------

func _make_label(text: String, color: Color, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", font_size)
	return l


func _make_heading(text: String) -> Label:
	return _make_label(text, COL_HEADING, 16)


func _make_file_label() -> Label:
	var l := _make_label("", COL_TEXT, 14)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.mouse_filter = Control.MOUSE_FILTER_PASS # allows tooltip
	return l


func _make_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 36)
	b.focus_mode = Control.FOCUS_ALL
	return b


func _style_primary(button: Button) -> void:
	button.custom_minimum_size = Vector2(0, 42)
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", _box(COL_PRIMARY, Color.TRANSPARENT, 0, 6, Vector2(14, 10)))
	button.add_theme_stylebox_override("hover", _box(COL_PRIMARY_HOVER, Color.TRANSPARENT, 0, 6, Vector2(14, 10)))
	button.add_theme_stylebox_override("pressed", _box(COL_PRIMARY_DOWN, Color.TRANSPARENT, 0, 6, Vector2(14, 10)))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, Color.WHITE)


# --- Theme ------------------------------------------------------------------

func _box(fill: Color, border: Color = Color.TRANSPARENT, border_width: int = 0, radius: int = 6, pad: Vector2 = Vector2(8, 6)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_right = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_bottom = pad.y
	return sb


func _build_theme() -> Theme:
	var t := Theme.new()
	var btn_pad := Vector2(12, 8)

	for type_name in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type_name, _box(COL_BTN, COL_BORDER, 1, 6, btn_pad))
		t.set_stylebox("hover", type_name, _box(COL_BTN_HOVER, COL_HEADING, 1, 6, btn_pad))
		t.set_stylebox("pressed", type_name, _box(COL_PRIMARY, COL_HEADING, 1, 6, btn_pad))
		t.set_stylebox("hover_pressed", type_name, _box(COL_PRIMARY_HOVER, COL_HEADING, 1, 6, btn_pad))
		t.set_stylebox("disabled", type_name, _box(COL_BTN_DISABLED, COL_BORDER, 1, 6, btn_pad))
		t.set_stylebox("focus", type_name, _box(Color.TRANSPARENT, COL_HEADING, 2, 6, btn_pad))
		t.set_color("font_color", type_name, COL_TEXT)
		t.set_color("font_hover_color", type_name, Color.WHITE)
		t.set_color("font_pressed_color", type_name, Color.WHITE)
		t.set_color("font_hover_pressed_color", type_name, Color.WHITE)
		t.set_color("font_focus_color", type_name, COL_TEXT)
		t.set_color("font_disabled_color", type_name, COL_DISABLED)
		t.set_font_size("font_size", type_name, 15)

	t.set_stylebox("normal", "LineEdit", _box(Color("12151b"), COL_BORDER, 1, 6, Vector2(10, 8)))
	t.set_stylebox("focus", "LineEdit", _box(Color("12151b"), COL_HEADING, 2, 6, Vector2(10, 8)))
	t.set_stylebox("read_only", "LineEdit", _box(COL_BTN_DISABLED, COL_BORDER, 1, 6, Vector2(10, 8)))
	t.set_color("font_color", "LineEdit", COL_TEXT)
	t.set_color("font_placeholder_color", "LineEdit", COL_DISABLED)
	t.set_color("caret_color", "LineEdit", COL_TEXT)
	t.set_color("selection_color", "LineEdit", COL_PRIMARY)
	t.set_font_size("font_size", "LineEdit", 15)

	t.set_stylebox("panel", "PanelContainer", _box(COL_PANEL, COL_BORDER, 1, 8, Vector2(12, 12)))
	t.set_color("font_color", "Label", COL_TEXT)

	t.set_stylebox("panel", "PopupMenu", _box(COL_PANEL, COL_BORDER, 1, 6, Vector2(6, 6)))
	t.set_stylebox("hover", "PopupMenu", _box(COL_PRIMARY, Color.TRANSPARENT, 0, 4, Vector2(6, 4)))
	t.set_color("font_color", "PopupMenu", COL_TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_font_size("font_size", "PopupMenu", 15)
	return t


# --- Signal handlers --------------------------------------------------------

func _on_preview_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null and (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		preview_pivot.rotate_y(motion.relative.x * ROTATE_SPEED)
		preview_frame.accept_event()


func _on_view_pressed(index: int) -> void:
	preview_pivot.rotation.y = 0
	_set_camera(index)
	view_requested.emit(index)


func _on_gear_selected(_index: int) -> void:
	gear_requested.emit(_helmet_option.selected, _pack_option.selected)


func _on_save_pressed() -> void:
	save_requested.emit(name_field.text.strip_edges())
