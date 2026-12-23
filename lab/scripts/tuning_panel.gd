extends PanelContainer
## F1 튜닝 패널: 게임을 켠 채로 수치를 슬라이더로 바꿔 본다. 바꾼 값은 저장되지 않는다.
## 마음에 드는 값이 나오면 해당 스크립트의 @export 기본값에 옮겨 적으면 된다.

## [표시 이름, 대상 노드, 속성 이름, 최소, 최대, 간격]
var _items: Array = []
var _defaults: Array = []
var _sliders: Array[HSlider] = []
var _value_labels: Array[Label] = []


func setup(items: Array) -> void:
	_items = items
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.07, 0.88)
	style.set_content_margin_all(12)
	add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	add_child(box)
	var header := Label.new()
	header.text = "TUNING   F1 close   F9 reset all"
	header.add_theme_font_size_override("font_size", 13)
	box.add_child(header)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	box.add_child(grid)
	for item in _items:
		var target: Object = item[1]
		var value: float = target.get(item[2])
		_defaults.append(value)

		var name_label := Label.new()
		name_label.text = item[0]
		name_label.add_theme_font_size_override("font_size", 12)
		grid.add_child(name_label)

		var slider := HSlider.new()
		slider.min_value = item[3]
		slider.max_value = item[4]
		slider.step = item[5]
		slider.value = value
		slider.custom_minimum_size = Vector2(170, 18)
		# 키보드 포커스를 받지 않게 한다 (Tab이나 방향키가 슬라이더로 가지 않도록)
		slider.focus_mode = Control.FOCUS_NONE
		slider.value_changed.connect(_on_changed.bind(_sliders.size()))
		grid.add_child(slider)
		_sliders.append(slider)

		var value_label := Label.new()
		value_label.custom_minimum_size = Vector2(44, 0)
		value_label.add_theme_font_size_override("font_size", 12)
		grid.add_child(value_label)
		_value_labels.append(value_label)
	_refresh()


func _process(_delta: float) -> void:
	if visible:
		_refresh()


## 다른 곳(카메라 전환 등)에서 값이 바뀌었을 수 있으니 슬라이더를 실제 값에 맞춘다
func _refresh() -> void:
	for i in _items.size():
		var value: float = _items[i][1].get(_items[i][2])
		_sliders[i].set_value_no_signal(value)
		_value_labels[i].text = "%.2f" % value


func _on_changed(value: float, index: int) -> void:
	_items[index][1].set(_items[index][2], value)


## 슬라이더로 값을 바꾼다 (테스트와 외부 호출용)
func set_value(property: String, value: float) -> void:
	for i in _items.size():
		if _items[i][2] == property:
			_sliders[i].value = value


func reset() -> void:
	for i in _items.size():
		_items[i][1].set(_items[i][2], _defaults[i])
	_refresh()
