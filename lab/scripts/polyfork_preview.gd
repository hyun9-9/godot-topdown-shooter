extends Node3D
## 본편과 같은 변환본을 원래 크기로 보여 준다. 축척은 고정하고 카메라만 조절한다.
const ITEMS := {
	"shelter":"청솔아파트 정류장", "bench":"공원 벤치", "lamp":"가로등", "hydrant":"소화전", "cone":"안전 고깔",
	"car":"해치백", "sedan":"세단", "ambulance":"구급차", "fridge":"냉장고", "basket":"과일 바구니",
	"water":"생수 상자", "laundry":"빨래 바구니", "bed":"병상", "medic":"구급 가방", "ammo":"탄약 상자",
	"crate":"나무 상자", "pine":"소나무", "tall":"키 큰 소나무", "oak":"참나무"
}
var _index := 0
var _camera := Camera3D.new()
var _model := MeshInstance3D.new()
var _title := Label.new()
var _rotating := false


func _ready() -> void:
	add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("253339")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("f1f7ff")
	env.ambient_light_energy = .42
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_camera.environment = env
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-44, -30, 0)
	sun.light_energy = .56
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 34.
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(100,100)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("39484d")
	plane.material = mat
	ground.mesh = plane
	add_child(ground)
	add_child(_model)
	add_child(_title)
	_title.position = Vector2(26,24)
	_title.add_theme_font_size_override("font_size",20)
	_title.add_theme_constant_override("outline_size",4)
	_show_model(0)


func _show_model(index:int) -> void:
	_index = posmod(index,ITEMS.size())
	var key:String = ITEMS.keys()[_index]
	for child in _model.get_children(): child.free()
	var mesh := load("res://assets/polyfork/"+key+".res") as ArrayMesh
	_model.mesh = mesh
	_model.rotation.y = -.38
	for pair:Array in mesh.get_meta("wheels"):
		var wheel := MeshInstance3D.new()
		wheel.mesh = pair[1]
		wheel.position = pair[0]
		_model.add_child(wheel)
	var bounds:AABB = mesh.get_meta("bounds")
	_model.position.y = -bounds.position.y
	var focus := Vector3.UP * bounds.size.y * .5
	_camera.size = bounds.size.length() * 1.12
	_camera.position = focus + Vector3(0,5,15)
	_camera.look_at(focus)
	_title.text = "%02d / %02d    %s\n←  →   모델 변경      스페이스   회전      Esc   닫기" % [_index+1,ITEMS.size(),ITEMS[key]]


func _process(delta:float) -> void:
	if _rotating: _model.rotate_y(delta*.62)


func _unhandled_key_input(event:InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT: _show_model(_index-1)
			KEY_RIGHT: _show_model(_index+1)
			KEY_SPACE: _rotating = not _rotating
			KEY_ESCAPE: get_tree().quit()
