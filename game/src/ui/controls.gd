extends CanvasLayer
## 도움말(F1, 처음에는 닫힘)과 외형 미리보기. 맵 전환(F6), 적 시야(F7), 난이도(G), 다시 시작(R), 화면 흔들림(F9)은 표시만 하고 처리는 main.gd가 한다.
## 도움말을 닫아도 모든 키는 동작한다.

signal help_toggled(open: bool)

const Cue := preload("res://src/audio/cue.gd")
const Model := preload("res://src/character/civilian_model.gd")
const PlainLabel := preload("res://src/ui/plain_label.gd")
const WardrobePanel := preload("res://src/ui/wardrobe_panel.gd")
const MARGIN := 16.0
const SEXES := {"male": "남성", "female": "여성"}
const BUILDS := {
	"slim": "마름",
	"normal": "보통",
	"muscular": "근육질",
	"chubby": "통통",
	"heavy": "비만",
}
const HINTS := {
	"W A S D": "이동",
	"우클릭 유지": "마우스 방향 경계",
	"Shift": "달리기",
	"왼쪽 Alt": "전력질주",
	"Ctrl": "웅크리기",
	"좌클릭": "공격 · 사격",
	"I  /  H": "가방  /  투척",
	"M  /  F5  /  F11": "지도  /  세력  /  LAN",
	"O  /  P": "백운시  /  대한민국 탐방",
	"Space": "밀치기 · 밟기",
	"손바닥": "멈춰서 대기",
	"E": "문 · 수색 · 검문 시 무기 넣기",
	"F": "도시 가구 · 선택 수색과 보관",
	"B  /  V": "동료 처치  /  업기·내리기",
	"N  /  Y": "수면  /  참가자 가족에게 식량 주기",
	"3": "붕대 사용 (약국에서 획득)",
	"K  /  L": "저장  /  불러오기",
	"R": "장전 · 재시작",
	"Tab": "장비 선택",
	"F1": "도움말 닫기",
	"F2": "",
	"F3": "",
	"F4": "복장 전환",
	"F6": "맵 전환",
	"F7": "시야·조준선",
	"F8": "계단 추격 연습",
	"G": "사격 난이도",
	"F9": "흔들림",
}

@export var model_path: NodePath

var _help := GridContainer.new()
var _sex_label: Label
var _build_label: Label
var _wardrobe := WardrobePanel.new()

@onready var _model: Model = get_node(model_path)


func _ready() -> void:
	_help.name = "Help"
	_help.columns = 2
	_help.visible = false
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.add_theme_constant_override("h_separation", 10)
	_help.add_theme_constant_override("v_separation", 1)
	add_child(_help)
	for key: String in HINTS:
		_help.add_child(PlainLabel.new(key, PlainLabel.BODY_SIZE, Color("f7ddae")))
		var action := PlainLabel.new(HINTS[key])
		_help.add_child(action)
		if key == "F2":
			_sex_label = action
		elif key == "F3":
			_build_label = action
	_model.appearance_changed.connect(_update_labels)
	get_viewport().size_changed.connect(_fit)
	_help.minimum_size_changed.connect(_fit)
	_update_labels()
	_fit()
	add_child(_wardrobe)
	_wardrobe.setup(_model.wardrobe)


## 오른쪽 아래에 둔다. 왼쪽에 열리는 착장 선택 창과 겹치지 않게 화면 절반을 넘지 않는다
func _fit() -> void:
	var screen := get_viewport().get_visible_rect().size
	_help.reset_size()
	if _help.size.x <= 0.0 or _help.size.y <= 0.0:
		return
	var fit := minf((screen.x * 0.5 - MARGIN) / _help.size.x, (screen.y - 100.0) / _help.size.y)
	_help.scale = Vector2.ONE * clampf(fit, 0.1, 1.0)
	# 화면이 좁으면 안내가 체력선과 겹치지 않게 위로 올린다.
	var bottom := MARGIN if screen.x >= 720 else 94.0
	_help.position = screen - _help.size * _help.scale - Vector2(MARGIN,bottom)


## 열려 있는 착장 선택 창이 화면 왼쪽에서 차지하는 너비. 닫혀 있으면 0
func side_width() -> float:
	return _wardrobe.get_rect().end.x if _wardrobe.is_visible_in_tree() else 0.0


func _update_labels() -> void:
	_sex_label.text = SEXES[_model.current_sex]
	_build_label.text = BUILDS[_model.current_build] + " 체형"


func _unhandled_key_input(event: InputEvent) -> void:
	if get_parent().get("field") != null and get_parent().field.panel.active(): return
	if not event is InputEventKey or not event.pressed or event.echo or event.alt_pressed:
		return
	match event.keycode:
		KEY_F1:
			_help.visible = not _help.visible
			_fit()
			help_toggled.emit(_help.visible)
		KEY_F2:
			var sex := "female" if _model.current_sex == "male" else "male"
			_model.set_appearance(sex, _model.current_build)
		KEY_F3:
			var builds := Model.BUILDS.keys()
			var next := (builds.find(_model.current_build) + 1) % builds.size()
			_model.set_appearance(_model.current_sex, builds[next])
		KEY_F4:
			_wardrobe.next_set()
		KEY_TAB:
			_wardrobe.visible = not _wardrobe.visible
		KEY_ESCAPE:
			_wardrobe.hide()
		_:
			return
	if event.keycode != KEY_F4:
		Cue.play(self, &"ui/click", null, -15)
	get_viewport().set_input_as_handled()
