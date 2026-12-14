extends CanvasLayer
## 착장 창: 파츠를 하나씩 입고 벗는다. F2로 열고 닫는다.
## scripts/character_assembly.gd가 자기 아래에 붙인다. 파츠 목록은 assets/character/clothing/의 item.json에서 읽는다.

const LABELS := {
	"head": "Helmet", "top": "Jacket", "sleeves": "Sleeves", "gloves": "Gloves", "bottom": "Trousers", "shoes": "Boots",
	"vest": "Vest", "pouches": "Pouches", "belt": "Belt", "back": "Pack",
}

var assembly: Node
var _panel: PanelContainer
var _boxes := {}      # 슬롯 -> CheckBox
var _items := {}      # 슬롯 -> 파츠 이름


func _ready() -> void:
	layer = 20
	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 120)
	_panel.visible = false
	add_child(_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	_panel.add_child(margin)
	var column := VBoxContainer.new()
	margin.add_child(column)
	var title := Label.new()
	title.text = "Outfit  (F2)"
	column.add_child(title)
	for entry in assembly.available_items():
		var slot: String = entry["slot"]
		if _boxes.has(slot):
			continue                      # 슬롯마다 첫 파츠만 (같은 슬롯의 다른 파츠 고르기는 워크숍 개편 때)
		var box := CheckBox.new()
		box.text = LABELS.get(slot, slot.capitalize())
		box.focus_mode = Control.FOCUS_NONE
		box.toggled.connect(_toggle.bind(slot))
		column.add_child(box)
		_boxes[slot] = box
		_items[slot] = entry["item"]
	var row := HBoxContainer.new()
	column.add_child(row)
	for label in ["All", "None"]:
		var button := Button.new()
		button.text = label
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_set_all.bind(label == "All"))
		row.add_child(button)
	assembly.outfit_changed.connect(_sync)
	_sync()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F2:
		_panel.visible = not _panel.visible
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return _panel.visible


func _toggle(on: bool, slot: String) -> void:
	if on == assembly.worn.has(slot):
		return
	if on:
		assembly.wear(_items[slot])
	else:
		assembly.take_off(slot)


func _set_all(on: bool) -> void:
	for slot in _boxes:
		_toggle(on, slot)


func _sync() -> void:
	for slot in _boxes:
		(_boxes[slot] as CheckBox).set_pressed_no_signal(assembly.worn.has(slot))
		if assembly.worn.has(slot):
			_items[slot] = assembly.worn[slot]["item"]
