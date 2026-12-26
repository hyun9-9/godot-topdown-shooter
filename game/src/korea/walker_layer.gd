extends CanvasLayer
## 세이브와 연결된 게임을 멈추고 탐방의 물리 공간과 카메라를 분리한다.
signal closed

const Walk := preload("res://src/korea/walk.tscn")

var walk := Walk.instantiate()
var previous_mode: ProcessMode
var previous_disable_3d := false


func mount() -> void:
	layer = 112
	process_mode = PROCESS_MODE_ALWAYS
	previous_mode = get_parent().process_mode
	get_parent().process_mode = PROCESS_MODE_DISABLED
	previous_disable_3d = get_viewport().disable_3d
	get_viewport().disable_3d = true
	var container := SubViewportContainer.new()
	container.name = "WorldView"
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var view := SubViewport.new()
	view.name = "WorldViewport"
	view.own_world_3d = true
	view.audio_listener_enable_3d = true
	view.msaa_3d = Viewport.MSAA_2X
	container.add_child(view)
	view.add_child(walk)


func close() -> void:
	get_viewport().disable_3d = previous_disable_3d
	get_parent().process_mode = previous_mode
	closed.emit()
	queue_free()
