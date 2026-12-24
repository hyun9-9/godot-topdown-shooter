extends MeshInstance3D
## 검수용 시야 부채꼴(F7). 자기 광선으로 그리기만 하고 발각 판정에는 쓰이지 않는다.
## 진한 부분은 웅크린 높이, 옅은 부분은 선 사람의 머리 높이에서 시야가 닿는 곳이다.

const Sight := preload("res://src/patrol/sight.gd")
const SEGMENTS := 56
const LAYERS := [
	{"height": 1.62, "lift": 0.05, "color": Color(1.0, 0.8, 0.35, 0.13)},
	{"height": 1.1, "lift": 0.06, "color": Color(1.0, 0.55, 0.25, 0.2)},
]


func _ready() -> void:
	mesh = ImmediateMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.vertex_color_use_as_albedo = true
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 순찰병이 움직인 다음에 그린다
	process_physics_priority = 6
	set_shown(false)


func set_shown(value: bool) -> void:
	visible = value
	set_physics_process(value)
	if not value:
		mesh.clear_surfaces()


func _physics_process(_delta: float) -> void:
	mesh.clear_surfaces()
	for layer: Dictionary in LAYERS:
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		var before := _reach(-Sight.HALF_ANGLE, layer)
		for i in SEGMENTS:
			var after := _reach(lerpf(-Sight.HALF_ANGLE, Sight.HALF_ANGLE, float(i + 1) / SEGMENTS), layer)
			for point: Vector3 in [Vector3.UP * layer.lift, before, after]:
				mesh.surface_set_color(layer.color)
				mesh.surface_add_vertex(point)
			before = after
		mesh.surface_end()


## 한 방향으로 시야가 끝나는 바닥 위의 점 (이 노드 기준 좌표)
func _reach(angle: float, layer: Dictionary) -> Vector3:
	var way := Vector3.FORWARD.rotated(Vector3.UP, angle)
	var height: float = layer.height
	var from := global_position + Vector3.UP * height
	var query := PhysicsRayQueryParameters3D.create(from, from + global_basis * way * Sight.RANGE, Sight.WORLD_LAYER)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var distance: float = Sight.RANGE if hit.is_empty() else from.distance_to(hit.position)
	return way * distance + Vector3.UP * layer.lift
