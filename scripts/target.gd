extends StaticBody3D
## 과녁: 맞을 때마다 숫자가 올라가고 잠깐 하얗게 번쩍인다.

@export var base_color := Color(0.85, 0.3, 0.2)

var hits := 0
var _mat: StandardMaterial3D
var _tween: Tween

@onready var mesh: MeshInstance3D = $Mesh
@onready var label: Label3D = $Label3D


func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = base_color
	mesh.material_override = _mat
	label.text = "0"


func take_hit(_hit_position: Vector3) -> void:
	hits += 1
	label.text = str(hits)
	if _tween:
		_tween.kill()
	_mat.albedo_color = Color.WHITE
	_tween = create_tween()
	_tween.tween_property(_mat, "albedo_color", base_color, 0.15)


func reset() -> void:
	hits = 0
	label.text = "0"
