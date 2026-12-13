extends MeshInstance3D
## 발밑의 둥근 그림자(블롭 그림자). 캐릭터가 바닥에 붙어 보이게 한다.
## 몸 아래의 바닥(넘는 중이면 벽 윗면)을 찾아 그 위에 놓고, 몸이 뜰수록 작고 옅어진다.

const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float strength = 0.4;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.0);
	ALPHA = strength * smoothstep(1.0, 0.2, d);
}
"""

## 그림자 반지름 (m)
@export var radius := 0.5
## 가장 진한 곳의 어둡기 (0 = 안 보임, 1 = 검정)
@export_range(0.0, 1.0) var darkness := 0.45
## 몸이 이만큼(m) 뜨면 그림자가 사라진다
@export var fade_height := 1.6

## 지금 그림자가 놓인 바닥 높이 (테스트용)
var ground_y := 0.0

var _material: ShaderMaterial


func _ready() -> void:
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	mesh = plane
	var shader := Shader.new()
	shader.code = SHADER
	_material = ShaderMaterial.new()
	_material.shader = shader
	material_override = _material


func _physics_process(_delta: float) -> void:
	var body := get_parent() as CharacterBody3D
	# 벽을 넘는 중에는 몸이 벽 안쪽 높이에 있으므로, 머리 위쯤에서 아래로 쏜다
	var from := body.global_position + Vector3.UP * 1.3
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0, 1, [body.get_rid()])
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	visible = not hit.is_empty()
	if not visible:
		return
	ground_y = hit.position.y
	var near := clampf(1.0 - maxf(body.global_position.y - ground_y, 0.0) / fade_height, 0.0, 1.0)
	global_transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * radius * lerpf(0.6, 1.0, near)),
		Vector3(body.global_position.x, ground_y + 0.015, body.global_position.z))
	_material.set_shader_parameter("strength", darkness * near)
