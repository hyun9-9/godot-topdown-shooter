extends "res://src/korea/walker_layer.gd"
## 기존 동네와 세이브를 그대로 두고 실제 지형을 별도 물리 공간에서 탐색한다.

const Atlas := preload("res://src/korea/atlas.gd")
const Plain := preload("res://src/ui/plain_label.gd")
const MAP := preload("res://data/korea/overview.png")
const NOTICE := "© OpenStreetMap contributors  ·  openstreetmap.org/copyright"

var local := preload("res://src/korea/chart.gd").new()
var help := Plain.new("", 13)
var panel := ColorRect.new()
var chart := TextureRect.new()
var list := ItemList.new()
var search := LineEdit.new()
var status := Plain.new("", 13, Color("f4c58b"))
var label := Plain.new("", 16)
var pin := Panel.new()
var title := ""


func _ready() -> void:
	mount()
	local.atlas = walk.atlas
	local.requested.connect(_local_walk)
	add_child(local)
	local.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(label)
	label.position = Vector2(22, 18)
	_local_chart(false)
	add_child(help)
	help.position = Vector2(22, 45)
	var credit := Plain.new(NOTICE, 11)
	add_child(credit)
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	credit.position -= Vector2(14, 12)
	_build_panel()
	var place := "서울 · 종로"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--city="):
			place = arg.trim_prefix("--city=")
	_select(place)


func _build_panel() -> void:
	panel.color = Color("111e24")
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chart.texture = MAP
	chart.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel.add_child(chart)
	chart.gui_input.connect(_pick)
	chart.mouse_default_cursor_shape = Control.CURSOR_CROSS
	var dot := StyleBoxFlat.new()
	dot.bg_color = Color("ed5a36")
	dot.border_color = Color.WHITE
	dot.set_corner_radius_all(7)
	dot.set_border_width_all(2)
	pin.add_theme_stylebox_override("panel",dot)
	pin.size = Vector2(14,14)
	pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chart.add_child(pin)
	var side := VBoxContainer.new()
	panel.add_child(side)
	side.add_theme_constant_override("separation", 12)
	side.add_child(Plain.new("대한민국", 22))
	side.add_child(Plain.new("지도를 누르거나 출발지를 선택해.", 13))
	search.placeholder_text = "지명 또는 위도, 경도"
	search.add_theme_font_size_override("font_size", 14)
	search.text_submitted.connect(_select)
	search.text_changed.connect(_populate)
	side.add_child(search)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_theme_font_size_override("font_size",14)
	list.add_theme_constant_override("v_separation", 6)
	list.item_selected.connect(func(i:int): _select(list.get_item_text(i)))
	side.add_child(list)
	_populate("")
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(status)
	side.add_child(Plain.new("M  지도 닫기      P  게임 복귀", 13))
	panel.resized.connect(_layout.bind(side))
	_layout(side)


func _layout(side: Control) -> void:
	var extent := panel.size
	var width := clampf(extent.x * 0.23, 205, 300)
	var area := Vector2(extent.x - width - 58, extent.y - 40)
	var ratio := minf(area.x/Atlas.MAP_SIZE.x, area.y/Atlas.MAP_SIZE.y)
	chart.size = Atlas.MAP_SIZE * ratio
	chart.position = (area-chart.size)*0.5 + Vector2(17,20)
	side.position = Vector2(extent.x - width - 22, 24)
	side.size = Vector2(width, extent.y - 48)
	_update_pin()


func _update_pin() -> void:
	pin.visible = walk.active
	pin.position = (walk.at() - Atlas.MAP_START) / Atlas.MAP_SIZE * chart.size - pin.size * 0.5


func _populate(value: String) -> void:
	list.clear()
	for city in walk.atlas.cities:
		if value.strip_edges().is_empty() or city.contains(value.strip_edges()):
			list.add_item(city)


func _pick(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_travel(Atlas.MAP_START + event.position / chart.size * Atlas.MAP_SIZE, "지도에서 선택한 위치")


func _select(text: String) -> void:
	var city := text.strip_edges()
	var p := Vector2.INF
	if city == "서울 · 종로":
		p = Atlas.project(37.57098,126.98505)
	elif walk.atlas.cities.has(city):
		p = walk.atlas.city(city)
	else:
		var ll := city.split(",")
		if ll.size() == 2 and ll[0].strip_edges().is_valid_float() and ll[1].strip_edges().is_valid_float():
			p = Atlas.project(ll[0].to_float(), ll[1].to_float())
	if not p.is_finite():
		status.text = "목록의 지명이나 위도, 경도를 입력해 줘."
		return
	_travel(p, city)


func _local_chart(open: bool) -> void:
	if open:
		local.open(walk.at())
		help.text = "Tab  닫기     클릭  출발지 선택     드래그  이동     휠  확대·축소     M  전국 지도"
	else:
		local.hide()
		help.text = "M  전국 지도     Tab  동네 지도     휠  확대·축소     Q E  회전     Space  높이     P  돌아가기"
	walk.get_node("LocalPlayer").ui_blocked = open or panel.visible


func _local_walk(p: Vector2) -> void:
	if walk.jump(p):
		_local_chart(false)
	else:
		help.text = "근처에 걸을 수 있는 길이 없어.   Tab  닫기"


func _travel(p: Vector2, caption: String) -> void:
	if not walk.jump(p):
		status.text = "근처에 걸을 수 있는 길이 없어. 다른 곳을 골라 줘."
		return
	title = caption
	label.text = title
	_show_panel(false)


func _show_panel(open: bool) -> void:
	panel.visible = open
	_local_chart(false)
	walk.get_node("LocalPlayer").ui_blocked = open
	search.release_focus()
	list.release_focus()
	if open:
		status.text = title
		search.clear()
		_populate("")
		_update_pin()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and not panel.visible and not local.visible:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			walk.zoom(0.8 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.25)
			get_viewport().set_input_as_handled()
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if search.has_focus() and key != KEY_ESCAPE:
		return
	match key:
		KEY_P: close()
		KEY_TAB:
			if not panel.visible:
				_local_chart(not local.visible)
		KEY_ESCAPE:
			if local.visible:
				_local_chart(false)
			elif panel.visible and walk.active:
				_show_panel(false)
			else:
				close()
		KEY_M:
			if walk.active:
				_show_panel(not panel.visible)
		KEY_SPACE:
			if not panel.visible and not local.visible:
				walk.toggle_height()
		_: return
	get_viewport().set_input_as_handled()
