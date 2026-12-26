extends CanvasLayer
## 화면 오른쪽에 붙는 현장 패널. 가방, 세력 회의, 근거리 접속 세 화면을 번갈아 보여 준다.
## 누른 항목의 id만 알리고 게임 상태는 바꾸지 않는다. 바뀐 내용은 open_*을 다시 불러 그린다.

signal selected(id: String)

const Household := preload("res://src/baegun/household.gd")
const INK := Color("d9e0e8")
const DIM := Color("8795a6")
const AMBER := Color("e8a948")
const ALERT := Color("d9705f")
const Icons := preload("res://assets/items/icons.gd")
const CLOSE_KEYS := [KEY_ESCAPE, KEY_I, KEY_F5, KEY_F6, KEY_F11, KEY_M]
const NEEDS := {"thirst": "갈증", "hunger": "허기", "fatigue": "피로", "bleeding": "출혈"}
const SUPPLIES := {"food": "식량", "water": "물", "bandage": "붕대", "medicine": "약", "parts":"부품"}
const COUNCIL := {
	"found": "세력 창설", "recruit": "모집", "raid": "습격", "truce": "휴전",
	"merge": "통합", "rebuild": "재건", "cycle": "대상 전환", "next_origin": "다음 출신",
}
const FACTIONS := ["시민", "군인", "정치"]

## 접속 화면에서 고른 값. "host"나 "join"을 받은 쪽이 읽는다
var keep_survivor := true
var pvp := true
var family_damage := true
var address: String = "127.0.0.1"
var port: int = 29103
var faction: int = 0

var _view := ""
var _linked := false
var _shade := Control.new()
var _panel := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _rows := 0
var _body := VBoxContainer.new()
var _foot := VBoxContainer.new()
var _title: Label
var _note: Label
var _status: Label
var _port_box: SpinBox


## 같은 그림을 가방, 장비, 수납장과 마우스 설명에 사용한다.
class Row extends Button:
	var picture: AtlasTexture
	var lit := false

	func _draw() -> void:
		if lit:
			draw_rect(Rect2(0.0, 5.0, 2.0, size.y - 10.0), AMBER)
		var opacity := 0.45 if disabled and not lit else 1.0
		draw_texture_rect(picture, Rect2(6.0, (size.y - 34.0) * 0.5, 34.0, 34.0), false, Color(Color.WHITE, opacity))

	func _make_custom_tooltip(for_text: String) -> Object:
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 9)
		var preview := TextureRect.new()
		preview.texture = picture
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.custom_minimum_size = Vector2(68, 68)
		box.add_child(preview)
		var info := Label.new()
		info.text = for_text
		info.add_theme_font_size_override("font_size", 12)
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size.x = 195.0
		info.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		box.add_child(info)
		return box


func _init() -> void:
	layer = 40
	visible = false
	add_child(_shade)
	_shade.theme = _make_theme()
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 패널 안에서 남은 휠도 여기서 멈춰 게임 카메라까지 내려가지 않는다
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_shade.mouse_force_pass_scroll_events = false
	_shade.add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	_panel.add_child(column)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	column.add_child(head)
	_title = _text(head, "", 15, INK)
	_note = _text(head, "", 11, DIM)
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_button(head, "닫기  Esc", close)
	_line(column)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(_scroll)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	_line(column)
	column.add_child(_foot)


func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_layout()


func active() -> bool:
	return visible


func close() -> void:
	_drop_focus()
	visible = false


func open_shelf(kit, title:String, stock:Dictionary, spare:Dictionary, storing:bool) -> void:
	var scenery: String="" if storing else str(stock.get("note",""))
	_rows=spare.size() if storing else stock.bag.size()+stock.get("supplies",{}).size()
	if not scenery.is_empty():_rows+=1
	_begin("shelf", "보관할 물건 선택" if storing else title.trim_suffix(" 조사"))
	if not scenery.is_empty():_wrap(_text(_body,scenery,11,DIM))
	_show_load(kit)
	var grid:=_grid(1 if storing else 2)
	if storing:
		if spare.is_empty(): _text(_body,"보관할 여분이 없다.",13,DIM)
		for item:String in spare:
			_item(kit,item,"",spare[item],false,true)
		_button(grid,"보관함 보기",_pick.bind("switch"))
	else:
		for group:Dictionary in [stock.get("supplies",{}),stock.bag]:
			for item:String in group:
				_item(kit,item,"",group[item],false,true)
		_button(grid,"보관하기",_pick.bind("switch"))
		_button(grid,"모두 챙기기",_pick.bind("all"))


## 가방. 손에 들거나 입은 것은 호박색으로 표시한다
var food_action:Button
var recipe:={}
func refresh_food(options:Dictionary)->void:
	if options==recipe:return
	recipe=options
	food_action.visible=not recipe.is_empty()
	if food_action.visible:
		food_action.text=recipe.values()[0]
		food_action.disabled=recipe.has("wait")

func _meal()->void:
	if not recipe.is_empty() and not recipe.has("wait"):_pick(recipe.keys()[0])

func open_bag(kit, life: Dictionary, actor = null,options:Dictionary={}) -> void:
	_begin("bag", "현장 가방")
	_show_load(kit)
	if kit.protection() > 0.0:
		_note.text = "방호 %d%%   " % roundi(100.0 * kit.protection()) + _note.text
	var weapon := str(kit.weapon)
	var worn := {}
	for slot in kit.worn:
		if kit.worn[slot]:
			worn[str(kit.worn[slot])] = str(slot)
	# 장비를 한 번만 나열하고 장착 중인 항목은 위로 모은다.
	if actor != null:
		var health := preload("res://src/neighborhood/medicine.gd").report(actor,life)
		if health != "": _text(_body, health,12,ALERT)
	food_action=_button(_body,"",_meal)
	food_action.hide()
	recipe={}
	refresh_food(options)
	_text(_body, "장비", 11, DIM)
	_item(kit, weapon, "사용", kit.bag.get(weapon,0), true, weapon != "fist")
	for id: String in worn:
		_item(kit, id, "착용", kit.bag.get(id,0), true, true)
	_text(_body, "소지품", 11, DIM)
	var shown := 0
	for id in kit.bag:
		var count := int(kit.bag[id])
		if count > 0 and id != weapon and not worn.has(id):
			_item(kit, id, "", count, false, true)
			shown += 1
	for key in life:
		var id := str(key)
		if NEEDS.has(id) or int(kit.bag.get(id, 0)) > 0 or not (life[key] is int or life[key] is float):
			continue
		if SUPPLIES.has(id) or kit.LABELS.has(id):
			_item(kit, id, "", int(life[key]), false, int(life[key]) > 0)
			shown += 1
	if shown == 0:
		_text(_body, "가방이 비어 있다", 12, DIM)
	var actions := PackedStringArray()
	if kit.bag.has("grenade"):
		actions.append("H   수류탄 투척")
	if kit.weapon in kit.GUNS:
		actions.append("R   장전")
	if not actions.is_empty():
		_text(_body, "      ".join(actions), 11, DIM)
	if not kit.bag.is_empty():
		_text(_body, "우클릭   내려놓기     E   다시 줍기", 11, DIM)
	var grid := _grid(2)
	for id: String in NEEDS:
		_gauge(grid, NEEDS[id], clampf(float(life.get(id, 0.0)), 0.0, 1.0), id == "bleeding")


## 세력 회의. 보고는 스크롤하고 버튼은 아래에 고정한다
var atlas
var situation: Label
var orders:GridContainer
var offered:Dictionary={}
var waypoint := Vector2.INF

func _finder()->void:
	var row:=HBoxContainer.new()
	_body.add_child(row)
	var kinds:=OptionButton.new()
	kinds.add_item("건물 찾기")
	for category:String in atlas.Region.KINDS:kinds.add_item(category)
	kinds.custom_minimum_size.x=104
	kinds.add_theme_font_size_override("font_size",12)
	kinds.get_popup().add_theme_font_size_override("font_size",13)
	row.add_child(kinds)
	var upper:=CheckBox.new()
	upper.text="2층"
	upper.add_theme_font_size_override("font_size",12)
	row.add_child(upper)
	var label:=Label.new()
	label.add_theme_font_size_override("font_size",12)
	label.clip_text=true
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var locate:=func(again:bool)->void:
		if kinds.selected==0:
			atlas._selected_kind=-1
			label.text=""
			return
		label.text=atlas.locate(kinds.selected-1,upper.button_pressed,again)
	var next:=_button(row,"다음",locate.bind(true))
	next.disabled=true
	next.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	kinds.item_selected.connect(func(index:int):
		next.disabled=index==0
		locate.call(false))
	upper.toggled.connect(func(_on):locate.call(false))

func open_map(at:Vector3, heading:float, hour:int, routes:Array, supplies:Array[Vector3], actions:Dictionary, report:String, message:String) -> void:
	_begin("map","권역 지도     %02d시" % hour)
	atlas = preload("res://src/ui/district_map.gd").new()
	atlas.focus = at
	atlas.bearing = heading
	atlas.found = supplies
	atlas.waypoint = waypoint
	atlas.routes = routes
	atlas.marked.connect(func(where:Vector2): waypoint=where)
	_body.add_child(atlas)
	atlas.recenter()
	_finder()
	_wrap(_text(_body,"휠 확대   끌어 이동   클릭 목적지   우클릭 해제      주황 시민   파랑 군인   분홍 정치",12,DIM))
	situation = _text(_body,report,13,INK)
	_wrap(situation)
	_note.text = message
	orders=_grid(3)
	offered={}
	refresh_orders(actions)

func refresh_orders(actions:Dictionary)->void:
	if actions==offered:return
	offered=actions
	for child in orders.get_children():
		orders.remove_child(child)
		child.queue_free()
	for id:String in actions:
		var action := _button(orders,actions[id],_pick.bind(id))
		if id.begins_with("make_"):
			action.icon = Icons.picture(id.trim_prefix("make_"))
			action.add_theme_constant_override("icon_max_width", 22)
			action.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func open_council(report: String, read_only := false) -> void:
	_begin("council", "세력 회의")
	_note.text = "M   권역 지도와 세력 활동"
	_wrap(_text(_body, report, 12, INK))
	if read_only:
		_note.text = "방장이 운영 중"
		return
	var grid := _grid(3)
	for id: String in COUNCIL:
		_button(grid, COUNCIL[id], _pick.bind(id))


## 근거리 접속. 상태 문구만 바뀌면 입력 중인 칸을 건드리지 않는다
func open_lan(status: String, connected: bool, local_addresses := "") -> void:
	if visible and _view == "lan" and _linked == connected:
		_status.text = status
		return
	_linked = connected
	_begin("lan", "근거리 접속")
	_note.text = "연결됨" if connected else "연결 안 됨"
	_note.add_theme_color_override("font_color", AMBER if connected else DIM)
	_status = _text(_body, status, 12, INK)
	_wrap(_status)
	if local_addresses.is_empty():
		_text(_body, "주소", 11, DIM)
		var field := LineEdit.new()
		field.text = address
		field.placeholder_text = "192.168.0.10"
		field.editable = not connected
		field.text_changed.connect(func(text: String) -> void: address = text.strip_edges())
		_body.add_child(field)
	else:
		_text(_body, "참가자에게 알려 줄 주소", 11, DIM)
		_wrap(_text(_body, local_addresses, 13, AMBER))
	_text(_body, "포트", 11, DIM)
	_port_box = SpinBox.new()
	_port_box.min_value = 1024
	_port_box.max_value = 65535
	_port_box.value = port
	_port_box.editable = not connected
	_port_box.value_changed.connect(func(value: float) -> void: port = int(value))
	_body.add_child(_port_box)
	_text(_body, "소속", 11, DIM)
	var choices := HBoxContainer.new()
	_body.add_child(choices)
	var group := ButtonGroup.new()
	for i in FACTIONS.size():
		var choice := _button(choices, FACTIONS[i], func() -> void: faction = i)
		choice.toggle_mode = true
		choice.button_group = group
		choice.button_pressed = i == faction
		choice.disabled = connected and i != faction
	var grid := _grid(1 if connected else 2)
	if connected:
		_button(grid, "연결 끊기", _pick.bind("leave"))
	else:
		var options := HBoxContainer.new()
		_body.add_child(options)
		_text(options,"방 개설",11,DIM)
		var duel := CheckBox.new()
		duel.text = "PvP"
		duel.button_pressed = pvp
		duel.toggled.connect(func(active: bool): pvp = active)
		options.add_child(duel)
		var family := CheckBox.new()
		family.text = "가족 공격"
		family.button_pressed = family_damage
		family.toggled.connect(func(active: bool): family_damage = active)
		options.add_child(family)
		var remember := CheckBox.new()
		remember.text = "참가 시 이 기기의 인물 이어하기"
		remember.button_pressed = keep_survivor
		remember.toggled.connect(func(active: bool): keep_survivor = active)
		_body.add_child(remember)
		_button(grid, "방 열기", _pick.bind("host"))
		_button(grid, "참가", _pick.bind("join"))


## 패널 밖을 누른 것만 여기서 삼킨다. 안쪽 클릭과 손을 떼는 입력은 GUI가 받아야 끌기가 풀린다
func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton:
		if event.pressed and not _panel.get_global_rect().has_point(event.position):
			_drop_focus()
			get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed:
		return
	var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
	# 주소를 적는 동안 I는 글자다
	if (not code in CLOSE_KEYS and not (code==KEY_F and _view=="shelf")) or (code in [KEY_I, KEY_M] and get_viewport().gui_get_focus_owner() is LineEdit):
		return
	if not event.echo:
		close()
	get_viewport().set_input_as_handled()


func _pick(id: String) -> void:
	# 엔터 없이 적어 둔 포트도 반영한 다음에 알린다
	if is_instance_valid(_port_box):
		_port_box.apply()
	_drop_focus()
	selected.emit(id)


func _drop_focus() -> void:
	if not is_inside_tree():
		return
	var held: Control = get_viewport().gui_get_focus_owner()
	if held != null and _shade.is_ancestor_of(held):
		held.release_focus()


## 오른쪽 여백에 붙인다. 창이 낮으면 여백을 줄이고 높으면 패널 높이를 제한한다
func _layout() -> void:
	if not is_inside_tree():
		return
	var view := get_viewport().get_visible_rect().size
	var gap := 10.0 if view.y < 480.0 else 22.0
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_right = -gap
	_panel.offset_left = -gap - minf(620.0 if _view=="map" else clampf(view.x * 0.3, 320.0, 400.0), view.x - gap * 2.0)
	_panel.offset_top = gap
	var tall := 660.0 if _view in ["bag","map","shelf"] else 354.0
	if _view=="neighbors":tall=534.0
	if _view=="city":tall=545.0
	if _view=="lan": tall = 430.0 if _linked else 410.0
	if _view=="shelf": tall=clampf(122.0+42.0*_rows,178.0,620.0)
	_panel.offset_bottom = minf(-gap, gap + tall - view.y)


## 화면을 비우고 연다. 같은 화면을 다시 그릴 때는 스크롤 위치를 지킨다
func _begin(view: String, title: String) -> void:
	if not visible or _view != view:
		_scroll.scroll_vertical = 0
	_view = view
	_status = null
	_port_box = null
	_title.text = title
	_note.text = ""
	_note.add_theme_color_override("font_color",DIM)
	# 눌린 버튼의 신호 안에서 불릴 수 있어 바로 지우지 않고 숨긴 뒤 지운다
	for holder: Control in [_body, _foot]:
		for child: Control in holder.get_children():
			child.hide()
			child.queue_free()
	visible = true
	_layout()


## 12g짜리 탄 한 발도 한도를 바꾼다. 끝의 0은 생략하고 그램 단위까지 표시한다.
func _show_load(kit) -> void:
	var weight := float(kit.weight())
	var capacity := float(kit.capacity())
	_note.text = "%s / %s kg" % [String.num(weight, 3), String.num(capacity, 3)]
	_note.add_theme_color_override("font_color", ALERT if weight > capacity else DIM)


func _item(kit, id: String, state: String, count: int, lit: bool, usable: bool) -> void:
	var row := Row.new()
	row.picture = Icons.picture(id)
	row.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	row.lit = lit
	row.theme_type_variation = &"GearRowLit" if lit else &"GearRow"
	row.text = str(kit.LABELS.get(id, SUPPLIES.get(id, "맨손" if id == "fist" else id)))
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.custom_minimum_size.y = 36.0
	row.focus_mode = Control.FOCUS_NONE
	row.disabled = not usable
	var detail := Household.describe(id)
	row.tooltip_text = row.text if detail.is_empty() else row.text + "\n" + detail
	row.pressed.connect(_pick.bind(id))
	if _view=="bag" and kit.bag.has(id):
		row.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
				_pick("drop_"+id)
		)
	_body.add_child(row)
	var notes := PackedStringArray()
	if not state.is_empty():
		notes.append(state)
	if _view=="bag" and kit.loaded.has(id):
		notes.append("%d / %d" % [kit.loaded[id],kit.GUNS[id].mag])
	elif kit.ARMOR.has(id):
		notes.append("%d%%" % roundi(kit.ARMOR[id] * 100.0))
	elif kit.CARRY.has(id):
		notes.append("+%d kg" % int(kit.CARRY[id] / 1000))
	if count > 0 or not lit:
		notes.append("×%d" % count)
	var color := AMBER if lit else DIM
	if lit and _view == "bag" and kit.SLOT_OF.has(id):
		var excess: int = kit.removal_excess(id)
		if excess > 0:
			row.tooltip_text += "\n" + "  ".join(notes)
			notes = PackedStringArray(["해제 시 %s 초과" % kit.mass_label(excess)])
			color = ALERT
	var note := _text(row, "  ".join(notes), 11, color)
	note.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	note.offset_right = -10.0
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _gauge(parent: Control, title: String, value: float, urgent: bool) -> void:
	var cell := HBoxContainer.new()
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(cell)
	var bad := value > 0.66 or (urgent and value > 0.0)
	_text(cell, title, 11, ALERT if bad else DIM)
	var bar := ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.001
	bar.value = value
	bar.show_percentage = false
	bar.custom_minimum_size.y = 4.0
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.add_theme_stylebox_override("fill", _box(ALERT if bad else Color("7f9bb8")))
	cell.add_child(bar)


func _grid(columns: int, in_body:=false) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 12 if _view == "bag" else 5)
	grid.add_theme_constant_override("v_separation", 5)
	(_body if in_body else _foot).add_child(grid)
	return grid


func _button(parent: Control, title: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = title
	button.custom_minimum_size.y = 30.0
	# 초점을 받지 않아야 스페이스가 방금 누른 버튼을 다시 누르지 않는다
	button.focus_mode = Control.FOCUS_NONE
	if parent != _title.get_parent():
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _text(parent: Control, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _wrap(label: Label) -> void:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _line(parent: Control) -> void:
	var line := ColorRect.new()
	line.color = Color(1.0, 1.0, 1.0, 0.1)
	line.custom_minimum_size.y = 1.0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)


func _box(fill: Color, edge := Color.TRANSPARENT, left := 0.0, right := 0.0, tall := 0.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1 if edge.a > 0.0 else 0)
	box.set_corner_radius_all(3)
	box.content_margin_left = left
	box.content_margin_right = right
	box.content_margin_top = tall
	box.content_margin_bottom = tall
	return box


func _make_theme() -> Theme:
	var look := Theme.new()
	look.default_font_size = 12
	look.set_stylebox("panel", "PanelContainer", _box(Color(0.055, 0.078, 0.11, 0.9), Color(1, 1, 1, 0.12), 14, 14, 11))
	look.set_type_variation("GearRow", "Button")
	look.set_type_variation("GearRowLit", "Button")
	for type: String in ["Button", "GearRow", "GearRowLit"]:
		var left := 10.0 if type == "Button" else 46.0
		var right := 10.0 if type == "Button" else 112.0
		var lit := type == "GearRowLit"
		var base := Color(AMBER, 0.1) if lit else Color(1, 1, 1, 0.04)
		var edge := Color(1, 1, 1, 0.09) if type == "Button" else Color.TRANSPARENT
		look.set_stylebox("normal", type, _box(base, edge, left, right, 4))
		look.set_stylebox("disabled", type, _box(base, edge, left, right, 4))
		look.set_stylebox("hover", type, _box(Color(AMBER, 0.18) if lit else Color(1, 1, 1, 0.1), edge, left, right, 4))
		for state: String in ["pressed", "hover_pressed"]:
			look.set_stylebox(state, type, _box(Color(AMBER, 0.2), Color(AMBER, 0.6), left, right, 4))
		look.set_color("font_color", type, AMBER if lit else INK)
		look.set_color("font_hover_color", type, AMBER if lit else Color.WHITE)
		look.set_color("font_pressed_color", type, AMBER)
		look.set_color("font_hover_pressed_color", type, AMBER)
		look.set_color("font_disabled_color", type, AMBER if lit else Color(DIM, 0.6))
	for state: String in ["normal", "read_only"]:
		look.set_stylebox(state, "LineEdit", _box(Color(0, 0, 0, 0.28), Color(1, 1, 1, 0.1), 9, 9, 5))
	look.set_stylebox("focus", "LineEdit", _box(Color.TRANSPARENT, Color(AMBER, 0.7), 9, 9, 5))
	look.set_color("font_color", "LineEdit", INK)
	look.set_stylebox("background", "ProgressBar", _box(Color(1, 1, 1, 0.1)))
	look.set_stylebox("scroll", "VScrollBar", _box(Color.TRANSPARENT, Color.TRANSPARENT, 2, 2))
	look.set_stylebox("grabber", "VScrollBar", _box(Color(1, 1, 1, 0.2)))
	for state: String in ["grabber_highlight", "grabber_pressed"]:
		look.set_stylebox(state, "VScrollBar", _box(Color(AMBER, 0.6)))
	return look
