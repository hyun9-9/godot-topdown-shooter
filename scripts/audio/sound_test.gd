extends Control
## 사운드 테스트 화면. 게임의 모든 소리를 하나씩 눌러 들어 보고, BGM·환경음 전환과 버스 음량을 확인한다.
## run_sound_test.bat으로 열거나 에디터에서 scenes/sound_test.tscn을 실행한다. (글자는 영어: 기본 글꼴에 한글이 없다)
##
## Play = 변형 중 하나를 골라 낸다 (게임과 같은 방식), x5 = 0.11초 간격으로 다섯 번, 숫자 = 그 변형만.

const Sfx := preload("res://scripts/sfx.gd")
const OTHER_DIR := "res://assets/audio/"
## 소리가 나는 자리 (듣는 쪽은 원점에서 -Z를 본다)
const SPOTS := [
	["Game distance (16 m)", Vector3(0, 0, -16)],
	["Close (3 m)", Vector3(0, 0, -3)],
	["Left (16 m)", Vector3(-14, 0, -8)],
	["Right (16 m)", Vector3(14, 0, -8)],
	["Far (45 m)", Vector3(0, 0, -45)],
]

## 이름 → 버튼 (테스트가 눌러 본다). "combat/shot:play", "combat/shot:x5", "combat/shot:2", "file:explosion.wav", "bgm:combat", "ambience:wind", "bgm:stop"
var buttons := {}
var sliders := {}
var spot := Vector3(0, 0, -16)

var _mixer: Node
var _status: Label
var _now: Label


func _ready() -> void:
	_mixer = Sfx.manager(self)
	var listener := Camera3D.new()
	add_child(listener)
	listener.current = true
	var back := ColorRect.new()
	back.color = Color(0.11, 0.12, 0.14)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 24)
	margin.add_child(columns)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_title(list, "SOUND TEST", 22)
	var category := ""
	for event: StringName in _mixer.EVENTS:
		var head := String(event).get_slice("/", 0)
		if head != category:
			category = head
			_title(list, category.to_upper().replace("_", " "), 15)
		_event_row(list, event)
	for material: StringName in _mixer.SURFACE_MATERIALS:
		_title(list, "SURFACE: %s" % String(material).to_upper(), 15)
		for action: StringName in _mixer.SURFACE_ACTIONS:
			_event_row(list, _mixer.surface_event(material, action))
	_title(list, "OTHER FILES", 15)
	for file in _other_files():
		var row := _row(list, file)
		_button(row, "Play", "file:" + file, func() -> void:
			_mixer.play_file(OTHER_DIR + file, spot)
			_show_last())

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(400, 0)
	side.add_theme_constant_override("separation", 8)
	columns.add_child(side)
	_title(side, "BGM", 15)
	_track_row(side, "bgm", _mixer.BGM_TRACKS)
	_title(side, "AMBIENCE", 15)
	_track_row(side, "ambience", _mixer.AMBIENCE_TRACKS)
	_now = Label.new()
	side.add_child(_now)
	_title(side, "VOLUME (saved)", 15)
	for bus: StringName in [&"Master", &"BGM", &"SFX", &"Ambience"]:
		_volume_row(side, bus)
	_title(side, "LISTEN FROM", 15)
	var where := OptionButton.new()
	for entry in SPOTS:
		where.add_item(entry[0])
	where.item_selected.connect(func(index: int) -> void: spot = SPOTS[index][1])
	side.add_child(where)
	var vary := CheckBox.new()
	vary.text = "Pitch variation"
	vary.button_pressed = _mixer.pitch_variation
	vary.toggled.connect(func(on: bool) -> void: _mixer.pitch_variation = on)
	side.add_child(vary)
	_title(side, "LAST PLAYED", 15)
	_status = Label.new()
	_status.text = "-"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(_status)
	var hint := Label.new()
	hint.text = "Play: random variation (as in game)   x5: rapid fire   1-4: that variation\nUI sounds have no position.   Esc: quit"
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = Color(1, 1, 1, 0.6)
	side.add_child(hint)
	_button(side, "Back to character select", "back", func() -> void:
		get_tree().change_scene_to_file("res://scenes/character_select.tscn"))


func _process(_delta: float) -> void:
	_now.text = "BGM: %s     Ambience: %s" % [_mixer.current_bgm if _mixer.current_bgm != "" else "-", _mixer.current_ambience if _mixer.current_ambience != "" else "-"]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quit"):
		get_tree().quit()


func _title(parent: Control, text: String, size: int) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color("#87e5ce"))
	parent.add_child(label)


func _row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size = Vector2(230, 0)
	row.add_child(label)
	parent.add_child(row)
	return row


func _button(parent: Control, text: String, key: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(action)
	parent.add_child(button)
	buttons[key] = button
	return button


## UI 소리는 위치 없이, 나머지는 고른 자리에서 낸다
func _at(event: StringName) -> Variant:
	return null if String(event).begins_with("ui/") else spot


func _event_row(parent: Control, event: StringName) -> void:
	var row := _row(parent, String(event))
	_button(row, "Play", "%s:play" % event, func() -> void:
		_mixer.play(event, _at(event))
		_show_last())
	_button(row, "x5", "%s:x5" % event, func() -> void:
		for i in 5:
			_mixer.play(event, _at(event))
			_show_last()
			await get_tree().create_timer(0.11).timeout)
	for number in range(1, int(_mixer.event_spec(event)[0]) + 1):
		_button(row, str(number), "%s:%d" % [event, number], func() -> void:
			_mixer.play(event, _at(event), 0.0, number)
			_show_last())


func _track_row(parent: Control, kind: String, tracks: Array[String]) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	for track in tracks:
		_button(row, track.capitalize(), "%s:%s" % [kind, track], func() -> void:
			if kind == "bgm":
				_mixer.play_bgm(track)
			else:
				_mixer.play_ambience(track))
	_button(row, "Stop", "%s:stop" % kind, func() -> void:
		if kind == "bgm":
			_mixer.stop_bgm()
		else:
			_mixer.stop_ambience())


func _volume_row(parent: Control, bus: StringName) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = String(bus)
	label.custom_minimum_size = Vector2(90, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = _mixer.get_volume(bus)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var percent := Label.new()
	percent.text = "%3d %%" % roundi(slider.value * 100.0)
	percent.custom_minimum_size = Vector2(56, 0)
	row.add_child(percent)
	slider.value_changed.connect(func(value: float) -> void:
		_mixer.set_volume(bus, value)
		percent.text = "%3d %%" % roundi(value * 100.0))
	sliders[bus] = slider


func _show_last() -> void:
	_status.text = _mixer.last_played


## assets/audio 바로 아래의 낱개 파일 (팩에 들어 있지 않은 소리)
func _other_files() -> Array[String]:
	var found: Array[String] = []
	for file in DirAccess.get_files_at(OTHER_DIR):
		var wav := file.trim_suffix(".import")
		if wav.ends_with(".wav") and wav not in found:
			found.append(wav)
	found.sort()
	return found
