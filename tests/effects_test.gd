extends "res://tests/shoot_test.gd"
## 8단계 1차 테스트 (창이 필요하므로 --headless 없이, --fixed-fps 60 으로 실행).
## 탄피가 사라지지 않고 쌓이는지, 재장전하면 탄창이 떨어지는지, F9 리셋이 치우는지,
## 조준 표시가 십자인지, 바닥이 어두운 청회색인지, 총소리가 나는지 확인한다.

const CasingScene := preload("res://scenes/casing.tscn")
const Sfx := preload("res://scripts/sfx.gd")


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	await process_frame
	root.add_child(main)
	var p: PlayerScript = main.get_node("Player")
	var w: WeaponScript = p.get_node("Weapon")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	await _frames(30)
	_mouse(cam.unproject_position(p.global_position + Vector3(-3, 0, -3)))      # 빈 바닥 쪽
	await _frames(40)

	# 1) 5발 → 탄피 5개가 바닥에 남는다 (예전에는 2.5초 뒤 사라졌다)
	Input.action_press("fire")
	await _frames(25)
	Input.action_release("fire")
	var shots := w.shots_fired
	var mixer := Sfx.manager(main)
	var shot_sounds: int = mixer.counts.get(&"combat/shot", 0)
	await _frames(300)      # 5초
	var casing_sounds: int = mixer.counts.get(&"combat/casing", 0)
	_check("gunshot sound", shot_sounds == shots and casing_sounds >= 1, "%d shot sounds for %d shots, %d casing sounds" % [shot_sounds, shots, casing_sounds])
	var casings := get_nodes_in_group("debris_casing")
	var resting := 0
	for casing: RigidBody3D in casings:
		if casing.freeze and casing.global_position.y < 0.1:
			resting += 1
	_check("casings stay", shots >= 3 and casings.size() == shots and resting == shots,
		"%d shots, %d casings after 5s, %d resting on the floor" % [shots, casings.size(), resting])

	# 2) 재장전 → 빈 탄창이 떨어져 바닥에 남는다
	var reload_before := [mixer.counts.get(&"weapon/mag_out", 0), mixer.counts.get(&"weapon/mag_in", 0), mixer.counts.get(&"weapon/charge", 0)]
	Input.action_press("reload")
	await _frames(3)
	Input.action_release("reload")
	await _frames(8)
	var early := get_nodes_in_group("debris_magazine").size()
	await _frames(int(w.reload_time * 60.0) + 200)
	var magazines := get_nodes_in_group("debris_magazine")
	var mag_y: float = magazines[0].global_position.y if magazines.size() > 0 else 99.0
	_check("magazine drops", early == 0 and magazines.size() == 1 and mag_y < 0.12 and not w.is_reloading and w.ammo == w.magazine_size,
		"%d right after pressing R, %d later, height %.2fm" % [early, magazines.size(), mag_y])
	var reload_after := [mixer.counts.get(&"weapon/mag_out", 0), mixer.counts.get(&"weapon/mag_in", 0), mixer.counts.get(&"weapon/charge", 0)]
	_check("reload sounds", reload_after[0] - reload_before[0] == 1 and reload_after[1] - reload_before[1] == 1 and reload_after[2] - reload_before[2] == 1,
		"magazine out %d, magazine in %d, charging handle %d" % [reload_after[0] - reload_before[0], reload_after[1] - reload_before[1], reload_after[2] - reload_before[2]])

	# 3) 너무 많아지면 오래된 것부터 치운다
	var before := get_nodes_in_group("debris_casing").size()
	var first: Node = get_nodes_in_group("debris_casing")[0]
	for i in 4:
		var extra: RigidBody3D = CasingScene.instantiate()
		extra.set("max_count", before + 2)
		main.add_child(extra)
		extra.global_position = Vector3(3 + i * 0.2, 0.5, 3)
	await _frames(5)
	_check("old casings make room", get_nodes_in_group("debris_casing").size() == before + 2 and not is_instance_valid(first),
		"%d -> %d with a limit of %d" % [before, get_nodes_in_group("debris_casing").size(), before + 2])

	# 4) F9 리셋이 바닥을 치운다
	main.get_node("HUD").reset_all()
	await _frames(5)
	_check("reset clears the floor", get_nodes_in_group("debris").size() == 0, "%d left" % get_nodes_in_group("debris").size())

	# 5) 조준 표시는 십자, 바닥은 어두운 청회색
	var marker: MeshInstance3D = p.get_node("AimMarker")
	_check("cross aim marker", marker.mesh is PlaneMesh and marker.mesh.material is ShaderMaterial, marker.mesh.get_class())
	var floor_material: ShaderMaterial = main.get_node("Floor/Mesh").mesh.material
	var base: Color = RenderingServer.shader_get_parameter_default(floor_material.shader.get_rid(), "base_color")
	_check("dark blue-grey floor", base.b > base.r and base.get_luminance() < 0.3, "base %s" % base)

	print("RESULT: %s (%d failed)" % ["ALL PASS" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)

