extends Label
## 판 없이 장면 위에 바로 놓는 글자. 밝은 바닥에서도 읽히게 옅은 외곽선만 두른다.

const INK := Color("e4e3dd")
const BODY_SIZE := 12


func _init(caption := "", letter_size := BODY_SIZE, color := INK) -> void:
	text = caption
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override("font_size", letter_size)
	add_theme_color_override("font_color", color)
	add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.04, 0.9))
	add_theme_constant_override("outline_size", 2)
