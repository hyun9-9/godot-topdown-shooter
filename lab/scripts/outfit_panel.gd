extends CanvasLayer
## 착장 창: 부위(슬롯)를 고르고, 그 부위의 파츠 카드 중 하나를 눌러 갈아입는다. F2로 열고 닫는다.
## 왼쪽: 부위 목록 (묶음별, 지금 입은 파츠 이름). 오른쪽: 고른 부위의 파츠 카드 (첫 카드는 None = 벗기).
## 아래: 세트 단추 (한 벌을 한 번에), Strip (모두 벗기), Reset (캐릭터 정의의 처음 착장).
## 게임은 멈추지 않고 누르는 즉시 바뀐다. scripts/character_assembly.gd가 자기 아래에 붙인다.
## 부위는 assets/character/clothing/slots.json, 파츠는 같은 폴더의 <파츠>/item.json에서 읽는다.

const CARD_SIZE := Vector2(108, 128)
const CARD_COLUMNS := 3
const BUILD_LABELS := {"slim": "Slim", "normal": "Normal", "muscular": "Muscular", "chubby": "Chubby", "heavy": "Heavy"}

var assembly: Node
## 지금 카드가 보이는 부위
var selected := ""
var _panel: PanelContainer
var _slot_buttons := {}       # 슬롯 -> Button
var _build_buttons := {}
var _grid: GridContainer
var _cards := {}              # 파츠 이름("" = None) -> Button
var _hint: Label


func _ready() -> void:
	add_to_group("outfit_panel")
	layer = 20
	_panel = PanelContainer.new()
	_panel.visible = false
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.07, 0.08, 0.10, 0.93)
	back.set_corner_radius_all(6)
	_panel.add_theme_stylebox_override("panel", back)
	add_child(_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var builds := HBoxContainer.new()
	column.add_child(builds)
	var title := Label.new()
	title.text = "Outfit  (F2)     "
	title.modulate = Color("ffce72")
	builds.add_child(title)
	for id in BUILD_LABELS:
		var choice := _add_button(builds, BUILD_LABELS[id], assembly.set_build.bind(id))
		choice.name = id
		choice.toggle_mode = true
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_build_buttons[id] = choice

	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation", 12)
	column.add_child(halves)
	var slot_column := VBoxContainer.new()
	slot_column.custom_minimum_size.x = 210
	halves.add_child(slot_column)
	var group := ""
	for slot in assembly.slots():
		if slot["group"] != group:
			group = slot["group"]
			var heading := Label.new()
			heading.text = group
			heading.modulate = Color(1, 1, 1, 0.55)
			heading.add_theme_font_size_override("font_size", 12)
			slot_column.add_child(heading)
		var button := Button.new()
		button.toggle_mode = true
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(select_slot.bind(slot["id"]))
		slot_column.add_child(button)
		_slot_buttons[slot["id"]] = button

	var right := VBoxContainer.new()
	halves.add_child(right)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(CARD_COLUMNS * (CARD_SIZE.x + 6) + 14, 2 * (CARD_SIZE.y + 6) + 4)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = CARD_COLUMNS
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(_grid)
	_hint = Label.new()
	_hint.modulate = Color(1, 1, 1, 0.55)
	_hint.add_theme_font_size_override("font_size", 12)
	right.add_child(_hint)

	var row := HBoxContainer.new()
	column.add_child(row)
	var sets_label := Label.new()
	sets_label.text = "Sets:"
	row.add_child(sets_label)
	for set_name in ["civilian", "armored"]:
		_add_button(row, set_name.capitalize(), assembly.wear_set.bind(set_name))
	for set_name in assembly.available_sets():
		_add_button(row, str(set_name).capitalize(), assembly.wear_set.bind(set_name))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	_add_button(row, "Strip", assembly.strip)
	_add_button(row, "Reset", assembly.reset_outfit)

	assembly.outfit_changed.connect(_sync)
	select_slot(str(assembly.slots()[0]["id"]))
	get_viewport().size_changed.connect(_fit)
	_panel.minimum_size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var viewport := get_viewport().get_visible_rect().size
	var size := _panel.get_combined_minimum_size()
	if size.x <= 0 or size.y <= 0:
		return
	var factor := minf(1.0, minf((viewport.x * 0.46 - 12.0) / size.x, (viewport.y - 24.0) / size.y))
	_panel.scale = Vector2.ONE * maxf(0.1, factor)
	_panel.position = Vector2(viewport.x - size.x * _panel.scale.x - 12, 12)


func _add_button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		_panel.visible = not _panel.visible
		_fit()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _panel.visible


## 부위를 골라 그 부위의 파츠 카드를 보여 준다.
func select_slot(slot: String) -> void:
	selected = slot
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_cards.clear()
	_add_card("", "None", null)
	for entry in assembly.items_for(slot):
		_add_card(entry["item"], entry["label"], assembly.thumbnail(entry["item"]))
	_sync()


func _add_card(item: String, text: String, picture: Texture2D) -> void:
	var card := Button.new()
	card.custom_minimum_size = CARD_SIZE
	card.toggle_mode = true
	card.focus_mode = Control.FOCUS_NONE
	card.text = text
	card.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	card.icon = picture
	card.expand_icon = true
	card.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	card.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card.add_theme_font_size_override("font_size", 12)
	card.pressed.connect(choose.bind(item))
	_grid.add_child(card)
	_cards[item] = card


## 고른 부위에 파츠를 입는다. ""이면 벗는다.
func choose(item: String) -> void:
	if item.is_empty():
		assembly.take_off(selected)
	else:
		assembly.wear(item)
	_sync()        # 입지 못했을 때(먼저 입어야 하는 부위가 비었을 때)도 눌린 표시를 되돌린다


## 고른 부위의 카드에 적힌 파츠 이름들 ("" = None).
func card_items() -> Array:
	return _cards.keys()


func slot_text(slot: String) -> String:
	return (_slot_buttons[slot] as Button).text


func _sync() -> void:
	for id in _build_buttons:
		_build_buttons[id].set_pressed_no_signal(id == assembly.build)
	for slot in assembly.slots():
		var id: String = slot["id"]
		var button: Button = _slot_buttons[id]
		var item: String = assembly.worn[id]["item"] if assembly.worn.has(id) else ""
		var label: String = str(assembly.read_item(item).get("label", item)) if not item.is_empty() else "-"
		button.text = "%s%s:  %s" % ["   " if slot.has("requires") else "", slot["label"], label]
		button.set_pressed_no_signal(id == selected)
	var open: bool = assembly.slot_available(selected)
	var current: String = assembly.worn[selected]["item"] if assembly.worn.has(selected) else ""
	for item in _cards:
		var card: Button = _cards[item]
		card.set_pressed_no_signal(item == current)
		card.disabled = not open and not item.is_empty()
	var info: Dictionary = assembly.slot_info(selected)
	_hint.text = "" if open else "Wear a %s first" % str(assembly.slot_info(str(info.get("requires", ""))).get("label", "")).to_lower()
