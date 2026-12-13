extends Control
## Image-space coordinates survive window resizes and aspect-ratio letterboxing.
var source: Image
var texture: ImageTexture
var selection := Rect2()
var start := Vector2.ZERO
var dragging := false


func display(image: Image) -> void:
	source = image
	texture = ImageTexture.create_from_image(source)
	selection = Rect2()
	dragging = false
	queue_redraw()


func image_rect() -> Rect2:
	var pixels := Vector2(source.get_size())
	var fit := minf(size.x / pixels.x, size.y / pixels.y)
	return Rect2((size - pixels * fit) * 0.5, pixels * fit)


func selected_region() -> Rect2i:
	if selection.size.x < 2 or selection.size.y < 2:
		return Rect2i(Vector2i.ZERO, source.get_size())
	var rect := Rect2i(Vector2i(selection.position.floor()), Vector2i(selection.end.ceil()) - Vector2i(selection.position.floor()))
	return rect.intersection(Rect2i(Vector2i.ZERO, source.get_size()))


func _draw() -> void:
	if not texture:
		return
	var rect := image_rect()
	draw_texture_rect(texture, rect, false)
	if selection.has_area():
		var scale_factor := rect.size.x / source.get_width()
		var box := Rect2(rect.position + selection.position * scale_factor, selection.size * scale_factor)
		draw_rect(box, Color(0.10, 0.75, 1.0, 0.13))
		draw_rect(box, Color("37d7ff"), false, 2)


func _gui_input(event: InputEvent) -> void:
	if not source or not event is InputEventMouse:
		return
	var rect := image_rect()
	if rect.size.x <= 0:
		return
	var pixel: Vector2 = ((event.position - rect.position) * source.get_width() / rect.size.x).clamp(Vector2.ZERO, Vector2(source.get_size()))
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if not rect.has_point(event.position):
				return
			start = pixel
			dragging = true
			selection = Rect2()
		elif dragging:
			selection = Rect2(start, pixel - start).abs()
			dragging = false
	elif event is InputEventMouseMotion and dragging:
		selection = Rect2(start, pixel - start).abs()
	else:
		return
	accept_event()
	queue_redraw()
