extends Node3D
## 폭발 한 번. 반경 안의 물체를 밀어내고, 부서지는 것은 부수고, 번쩍임·불덩이·연기·소리를 낸다.
## 바닥에는 그을음이 남는다 (F9 리셋 때 "debris" 그룹과 함께 치워진다).
## 물체 쪽에 take_blast(center, direction, speed)가 있으면 그것을 부르고, 없으면 물리 물체만 밀어 준다.
## 닿는 부분만 부서지는 물체(울타리 널빤지)는 take_blast_within(center, radius)를 두면 반경을 받는다.

const Sfx := preload("res://scripts/sfx.gd")
const SOUND := "res://assets/audio/explosion.wav"
const SOFT_DISC := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform float strength = 0.6;
void fragment() {
	float d = length(UV - vec2(0.5)) * 2.0;
	ALBEDO = vec3(0.02);
	ALPHA = strength * smoothstep(1.0, 0.3, d);
}
"""
## 그을음은 이 개수까지만 남긴다
const MAX_SCORCHES := 24

## 지금까지 터진 횟수 (테스트용)
static var count := 0

## 영향을 주는 반경 (m)
@export var radius := 4.0
## 중심에서 물체가 받는 충격 (kg·m/s). 가벼운 물체는 max_speed까지만 빨라진다
@export var force := 170.0
## 물체가 폭발로 얻는 속도의 상한 (m/s)
@export var max_speed := 9.0
@export var volume_db := 2.0


## 폭발을 만들어 at 자리에 놓는다. 씬에 들어가는 순간 터지므로 자리를 먼저 정하고 넣는다
static func spawn(parent: Node, at: Vector3, blast_radius := 4.0, blast_force := 170.0) -> Node3D:
	var boom: Node3D = (load("res://scripts/explosion.gd") as GDScript).new()
	boom.set("radius", blast_radius)
	boom.set("force", blast_force)
	boom.top_level = true
	boom.position = at
	parent.add_child(boom)
	return boom


func _ready() -> void:
	count += 1
	add_to_group("debris")
	add_to_group("scorch")
	var marks := get_tree().get_nodes_in_group("scorch").filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())
	for i in marks.size() - MAX_SCORCHES:
		marks[i].queue_free()
	_push_things()
	_show()
	Sfx.play_at(self, SOUND, global_position, volume_db)
	for rig in get_tree().get_nodes_in_group("camera_rig"):
		rig.shake(0.8 * clampf(1.0 - rig.global_position.distance_to(global_position) / 30.0, 0.0, 1.0))


func _push_things() -> void:
	var space := get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, global_position)
	# 월드(소품 포함)와 탄피·파편을 따로 찾는다. 바닥에 파편이 많이 쌓여 있어도 소품이 빠지지 않는다. 플레이어는 밀지 않는다
	var found: Array[Dictionary] = []
	for mask in [1, 4]:
		query.collision_mask = mask
		found.append_array(space.intersect_shape(query, 256))   # 부서진 울타리는 널빤지 하나가 충돌 모양 여러 개다
	var seen := {}
	for hit in found:
		var body := hit.collider as Node3D
		if body == null or seen.has(body):
			continue
		seen[body] = true
		var offset := body.global_position - global_position
		var near := clampf(1.0 - offset.length() / radius, 0.0, 1.0)
		if near <= 0.0 or _blocked(space, body):
			continue
		# 바닥에 놓인 물체도 튀어 오르도록 위쪽 성분을 조금 더한다
		var direction := (offset.normalized() + Vector3.UP * 0.5).normalized() if offset.length() > 0.05 else Vector3.UP
		var mass: float = body.mass if body is RigidBody3D else 1.0
		var speed := minf(force / maxf(mass, 0.01), max_speed) * near
		if body.has_method("take_blast_within"):      # 닿는 부분만 부서지는 것 (울타리 널빤지)
			body.take_blast_within(global_position, radius)
		elif body.has_method("take_blast"):
			body.take_blast(global_position, direction, speed)
		elif body.has_method("take_hit"):
			body.take_hit(body.global_position)
		elif body is RigidBody3D:
			body.freeze = false
			body.linear_velocity += direction * speed
			body.angular_velocity += Vector3(randf_range(-4, 4), randf_range(-4, 4), randf_range(-4, 4)) * near


## 벽이나 상자 같은 고정된 물체 뒤에 있으면 폭발이 닿지 않는다
func _blocked(space: PhysicsDirectSpaceState3D, body: Node3D) -> bool:
	var from := global_position + Vector3.UP * 0.3
	var to := body.global_position
	if body is CollisionObject3D and to.y < 0.2:
		to.y = 0.2
	var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := space.intersect_ray(ray)
	if hit.is_empty() or hit.collider == body:
		return false
	return hit.collider is StaticBody3D and not hit.collider.has_method("take_blast") and not hit.collider.has_method("take_hit")


func _show() -> void:
	var fire := StandardMaterial3D.new()
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire.albedo_color = Color(1.0, 0.72, 0.28, 0.95)
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = 0.5
	ball_mesh.height = 1.0
	ball_mesh.radial_segments = 16
	ball_mesh.rings = 8
	ball_mesh.material = fire
	var ball := MeshInstance3D.new()
	ball.mesh = ball_mesh
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ball.position = Vector3.UP * 0.4
	ball.scale = Vector3.ONE * 0.5
	add_child(ball)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 7.0
	light.omni_range = radius * 2.2
	light.position = Vector3.UP * 0.8
	add_child(light)

	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.vertex_color_use_as_albedo = true
	var puff := SphereMesh.new()
	puff.radius = 0.5
	puff.height = 1.0
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = smoke_mat
	var smoke := CPUParticles3D.new()
	smoke.mesh = puff
	smoke.one_shot = true
	smoke.explosiveness = 0.9
	smoke.amount = 22
	smoke.lifetime = 1.8
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.5
	smoke.direction = Vector3.UP
	smoke.spread = 70.0
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 3.2
	smoke.gravity = Vector3(0.0, 0.6, 0.0)
	smoke.damping_min = 1.5
	smoke.damping_max = 2.5
	smoke.scale_amount_min = 0.5
	smoke.scale_amount_max = 1.1
	var fade := Gradient.new()
	fade.set_color(0, Color(0.16, 0.15, 0.14, 0.75))
	fade.set_color(1, Color(0.3, 0.3, 0.3, 0.0))
	smoke.color_ramp = fade
	smoke.position = Vector3.UP * 0.5
	add_child(smoke)
	smoke.emitting = true

	# 그을음: 바닥에 남는 어두운 얼룩
	var shader := Shader.new()
	shader.code = SOFT_DISC
	var scorch_mat := ShaderMaterial.new()
	scorch_mat.shader = shader
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 0.9
	var scorch := MeshInstance3D.new()
	scorch.name = "Scorch"
	scorch.mesh = plane
	scorch.material_override = scorch_mat
	scorch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(scorch)
	var ground := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 3.0, 1))
	scorch.global_position = Vector3(global_position.x, (ground.position.y if not ground.is_empty() else global_position.y) + 0.012, global_position.z)

	var tween := create_tween().set_parallel(true)
	tween.tween_property(ball, "scale", Vector3.ONE * radius * 0.55, 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(fire, "albedo_color:a", 0.0, 0.32)
	tween.tween_property(light, "light_energy", 0.0, 0.3)
	tween.chain().tween_callback(func() -> void:
		ball.queue_free()
		light.queue_free())
	get_tree().create_timer(smoke.lifetime + 0.5).timeout.connect(smoke.queue_free)
