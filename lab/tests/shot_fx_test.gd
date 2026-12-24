extends SceneTree
## 실험실에서 가공된 기존 총기 효과를 직접 재생한다. 물리 판정은 game/tests에서 검증한다.
const ShotFX := preload("res://assets/combat/shot_fx.gd")
const TIP := Vector3(0.4, 1.4, -1.0)
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var fx := ShotFX.new()
	root.add_child(fx)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	root.add_child(ground)
	await physics_frame
	for event: String in fx.BANK:
		var clips: Array = fx._sounds[event]
		for clip: AudioStream in clips:
			_check(clip != null and clip.get_length() > 0.0, event)
	fx.fire(TIP, Vector3.FORWARD, true)
	_check(fx.get_child_count() == 3, "총성, 화염, 탄피")
	var shot := fx.get_child(0) as AudioStreamPlayer3D
	_check(shot.stream.resource_path.begins_with("res://assets/audio/pack/combat/shot/"), "기존 소총 음원")
	_check(shot.global_position.is_equal_approx(TIP) and is_equal_approx(shot.unit_size, 6.0), "총구 위치와 거리 감쇠")
	_check(is_equal_approx(shot.volume_db, -5.0) and shot.pitch_scale >= 0.966 and shot.pitch_scale <= 1.034, "기존 총성 음량과 음높이 범위")
	_check(fx.get_child(1).global_position.is_equal_approx(TIP), "총구")
	_check(fx.get_child(1).get_node("Flash").is_visible_in_tree(), "섬광")
	_check(fx.get_child(1).get_node("Smoke").emitting, "연기")
	var flash: Node3D = fx.get_child(1).get_node("Flash")
	var pulse: OmniLight3D = flash.get_node("Light")
	_check(pulse.light_energy > 0.0 and pulse.omni_range > TIP.y, "발사 순간 바닥까지 비추는 광원")
	_check(fx.get_child(2).collision_layer == 0 and fx.get_child(2).collision_mask == 1, "탄피 충돌")
	var end := TIP + Vector3(1, -0.4, -1.32)
	fx.streak(TIP, end)
	var tracer: MeshInstance3D = fx.get_child(-1)
	_check((tracer.global_transform * (Vector3.LEFT * 0.5)).is_equal_approx(TIP), "탄의 출발점")
	_check((tracer.global_transform * (Vector3.RIGHT * 0.5)).is_equal_approx(end), "탄의 도착점")
	var bursts: Array[CPUParticles3D] = []
	for kind in ["metal", "concrete", "flesh"]:
		fx.impact(end, Vector3.RIGHT, kind)
		_check(fx.get_child(-1) is CPUParticles3D and fx.get_child(-1).emitting, kind)
		var burst := fx.get_child(-1) as CPUParticles3D
		bursts.append(burst)
		_check(burst.direction.dot(Vector3.RIGHT) > 0.99, "표면 바깥 방향 " + kind)
		_check(burst.global_position.distance_to(end) < 0.06, "충돌 지점 " + kind)
	_check(bursts[0].mesh != bursts[1].mesh and bursts[1].mesh != bursts[2].mesh, "동시 탄착 간에 메시를 덮어쓰지 않음")
	_check(bursts[0].particle_flag_align_y and bursts[0].color_ramp != null, "금속 불꽃의 비행 방향과 색 변화")
	_check(bursts[0].find_children("*", "MeshInstance3D", true, false).size() >= 1, "금속 섬광")
	var dust := bursts[1].find_children("*", "CPUParticles3D", true, false)
	_check(dust.size() == 1 and dust[0].emitting and dust[0].direction.dot(Vector3.RIGHT) > 0.99, "콘크리트 먼지와 파편 방향")
	_check(bursts[2].get_child_count() == 0, "인물에게 금속 섬광과 먼지가 발생하지 않음")
	fx.reload_at(TIP)
	for i in 6:
		await physics_frame
	_check(not is_instance_valid(tracer), "잔상 소멸")
	_check(not is_instance_valid(flash) or not flash.is_visible_in_tree() or is_zero_approx(pulse.light_energy), "다음 발 전에 섬광 종료")
	fx.reset()
	_check(fx.get_child_count() == 0, "초기화")
	for i in 150:
		await physics_frame
	_check(fx.get_child_count() == 0, "장전 취소")
	fx.fire(TIP, Vector3.FORWARD, false)
	_check(fx.get_child_count() == 1 and fx.get_child(0) is AudioStreamPlayer3D, "가려진 총구")
	fx.fire(TIP, Vector3.FORWARD, true)
	_check(fx.get_child(0).stream != fx.get_child(1).stream, "연속으로 서로 다른 총성")
	fx.reload_at(TIP)
	fx.impact(end, Vector3.ZERO, "concrete")
	fx.impact(end, Vector3.UP, "metal")
	for i in 270:
		await physics_frame
	_check(fx.get_child_count() == 0, "재생 완료 및 정리")
	print("shot_fx_test: ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		print("shot_fx_test: ", label)
		failed = true
