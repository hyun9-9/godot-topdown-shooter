extends PanelContainer
## 연습장 착장 선택기. 한 줄을 누를 때마다 그 부위만 바꾼다.

const Icons := preload("res://assets/items/icons.gd")
const Cue := preload("res://src/audio/cue.gd")
const Wardrobe := preload("res://src/character/wardrobe.gd")
const SETS := {"civilian": "기본복", "armored": "경계복", "trooper": "전술복"}
const SLOTS := {
	"top": "상의", "bottom": "하의", "shoes": "신발", "gloves": "장갑",
	"head": "머리", "vest": "방탄복", "pouches": "파우치", "belt": "허리", "back": "등",
}
const LABELS := {
	"basic_shirt": "긴팔 셔츠", "uniform_jacket": "전투 재킷",
	"basic_pants": "기본 바지", "cargo_trousers": "카고 바지",
	"basic_boots": "기본 부츠", "boots": "전술 부츠",
	"basic_gloves": "기본 장갑", "gloves": "전술 장갑",
	"helmet": "헬멧", "carrier_vest": "방탄 조끼", "pouches": "조끼 파우치",
	"belt": "전술 벨트", "pack": "배낭",
}

var _outfit: Wardrobe
var _rows := {}
var _set_buttons := {}
var _active := "civilian"


func setup(outfit: Wardrobe) -> void:
	_outfit = outfit
	name = "WardrobePanel"
	visible = false
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("24252399")
	bg.set_corner_radius_all(2)
	bg.set_content_margin_all(12)
	add_theme_stylebox_override("panel", bg)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 4)
	add_child(stack)
	var title := HBoxContainer.new()
	stack.add_child(title)
	var heading := _label("착장 선택", "eef0ec", 14)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(heading)
	title.add_child(_button("Tab  닫기", hide))
	var presets := HBoxContainer.new()
	stack.add_child(presets)
	for id in SETS:
		var button := _button(SETS[id], _select.bind(id))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		presets.add_child(button)
		_set_buttons[id] = button
	for slot in SLOTS:
		var row := HBoxContainer.new()
		stack.add_child(row)
		var label := _label(SLOTS[slot], "eef0ec", 12)
		label.custom_minimum_size.x = 48
		row.add_child(label)
		var button := _button("", cycle.bind(slot))
		button.name = slot
		button.custom_minimum_size = Vector2(148, 32)
		button.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_constant_override("icon_max_width", 24)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
		_rows[slot] = button
	_outfit.changed.connect(_update)
	_update()
	position = Vector2(14, 14)
	get_viewport().size_changed.connect(_fit)
	visibility_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var viewport := get_viewport().get_visible_rect().size
	scale = Vector2.ONE * clampf(minf((viewport.y - 96) / get_combined_minimum_size().y,
			(viewport.x * 0.46 - 14) / get_combined_minimum_size().x), 0.15, 1.0)


func _label(caption: String, color: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(color))
	return label


func _button(caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.add_theme_font_size_override("font_size", 13)
	button.focus_mode = Control.FOCUS_NONE
	button.text = caption
	button.pressed.connect(action)
	return button


func _update() -> void:
	for slot in _rows:
		var button: Button = _rows[slot]
		button.disabled = not _outfit.available(slot)
		var id: String = _outfit.worn.get(slot, "")
		button.text = "조끼 필요" if button.disabled else LABELS.get(id, "미착용")
		button.icon = null if id.is_empty() else Icons.picture(id)
	for id in _set_buttons:
		_set_buttons[id].modulate = Color("ffce72") if id == _active else Color.WHITE


func _select(id: String) -> void:
	_active = id
	_outfit.wear_set(id)
	Cue.play(self,&"movement/gear",null,0.0)


func next_set() -> void:
	_select(SETS.keys()[(SETS.keys().find(_active) + 1) % SETS.size()])


func cycle(slot: String) -> void:
	if not _outfit.available(slot):
		return
	var options := _outfit.choices(slot)
	if slot not in ["top", "bottom", "shoes"]:
		options.push_front("")
	var index := options.find(_outfit.worn.get(slot, ""))
	var id := options[(index + 1) % options.size()]
	_active = ""
	Cue.play(self,&"movement/gear",null,-3.0)
	if id.is_empty():
		_outfit.take_off(slot)
	else:
		_outfit.wear(id)
