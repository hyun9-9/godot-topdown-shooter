extends RefCounted
## 닿은 곳에서만 먼지가 퍼진다. 금속일 때는 마찰 불티가 섞인다.
static func burst(parent: Node3D, at: Vector3, metal: bool, heavy: bool) -> void:
	var cloud := CPUParticles3D.new()
	cloud.one_shot = true
	cloud.explosiveness = 1.0
	cloud.amount = 12 if heavy else 7
	cloud.lifetime = 0.24 if heavy else 0.17
	cloud.direction = Vector3.UP
	cloud.spread = 109
	cloud.initial_velocity_min = 0.65
	cloud.initial_velocity_max = 2.8 if heavy else 2.1
	cloud.gravity = Vector3.DOWN * 6.3
	cloud.scale_amount_min = 0.45
	var chip := BoxMesh.new()
	chip.size = Vector3(0.017, 0.041, 0.016)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("ffc36e") if metal else Color("c6af94")
	chip.material = mat
	cloud.mesh = chip
	parent.add_child(cloud)
	cloud.global_position = at
	cloud.finished.connect(cloud.queue_free)
	cloud.create_tween().tween_callback(cloud.queue_free).set_delay(0.6)
	cloud.restart()
	if metal:
		var light := OmniLight3D.new()
		light.light_color = Color("ffbc60")
		light.omni_range = 0.72
		light.light_energy = 1.0
		cloud.add_child(light)
		cloud.create_tween().tween_property(light,"light_energy",0.0,0.065)
