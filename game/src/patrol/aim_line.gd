extends MeshInstance3D
## 총구에서 조준점까지의 가는 선. 겨눌수록 진해져서 곧 쏜다는 것을 알린다. 판정에는 쓰이지 않는다.

const WIDTH := 0.022
const COLOR := Color(1.0, 0.25, 0.16)

var _material := StandardMaterial3D.new()


func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mesh = box
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.albedo_color = COLOR
	material_override = _material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## amount가 0이면 숨긴다
func point(from: Vector3, to: Vector3, amount: float) -> void:
	var length := from.distance_to(to)
	if amount <= 0.0 or length < 0.1:
		hide()
		return
	var appeared := not visible
	_material.albedo_color.a = lerpf(0.12, 0.6, amount * amount)
	global_transform = Transform3D(Basis.looking_at(to - from), (from + to) * 0.5)
	scale = Vector3(WIDTH, WIDTH, length)
	show()
	if appeared:
		reset_physics_interpolation()
