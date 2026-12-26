extends "res://tests/baegun_community_test.gd"
## 백운시의 실제 월드에 진입한다. 화면 화질은 별도 그래픽 검사로 비교한다.
const BRIDGE := Vector2(8950.3,10558.5)


func run() -> void:
	await start()
	var raid = s.citylife.raid
	var optics = raid.optics
	var env: Environment = w.get_node("Sky").environment
	var sun: DirectionalLight3D = w.get_node("Sun")
	check(env.tonemap_mode == Environment.TONE_MAPPER_ACES and env.glow_enabled,"ACES와 발광")
	check(env.ssao_enabled == optics.forward and env.volumetric_fog_enabled == optics.forward,"렌더러별 지원")
	check(sun.light_angular_distance>0 and sun.shadow_enabled,"방향광 그림자")
	check(not optics.reflecting and optics.view.render_target_update_mode==SubViewport.UPDATE_DISABLED,"103동에서 반사 정지")
	check(not w.relief._boards.is_empty(),"간판 생성")
	var stone: ImageTexture = w.relief.groves.undergrowth.get_shader_parameter("stone")
	check(stone.get_width()==256 and stone.get_image().get_mipmap_count()==8,"법선·거칠기·차폐 맵")
	var noon: Basis
	raid.update_scene(1.,12.,false,false)
	noon = sun.basis
	var density := env.volumetric_fog_density
	check(is_zero_approx(w.relief._power),"낮에는 간판 꺼짐")
	raid.update_scene(1.,6.5,false,false)
	check(env.volumetric_fog_density>density and not noon.is_equal_approx(sun.basis),"아침 안개와 그림자 방향")
	raid.update_scene(1.,21.,false,false)
	check(w.relief._power>.9,"야간 간판 점등")
	check(raid._porches[0].visible and raid._porches[0].light_energy>0.,"현관등과 간판 연결")
	raid.update_scene(.25,21.,true,false)
	for board: ShaderMaterial in w.relief._boards.values():
		check(is_zero_approx(board.get_shader_parameter("power")),"정전 시 간판 소등")
	check(is_zero_approx(w.facade.get_shader_parameter("pane_power")),"정전 시 창문 소등")
	check(not raid._porches[0].visible and w.relief._dim>.5,"정전 때 동 번호와 현관등")
	raid.update_scene(.2,21.,false,false)
	check(w.relief._power>0. and w.relief._power<1.,"복전 중 밝기 보간")
	raid.update_scene(1.,21.,false,false)
	check(w.relief._power>.9,"복전 완료")

	Input.action_press("move_forward")
	await wait_ticks(145)
	Input.action_release("move_forward")
	await press(KEY_E)
	Input.action_press("move_forward")
	await wait_ticks(95)
	Input.action_release("move_forward")
	await wait_ticks(24)
	check(not w.inside_surface.is_empty() and not optics.reflecting,"실내 진입")
	check(w.jump(Relief.START+BRIDGE,true),"교량 이동")
	w.camera.set_view(22.,-45.,74.)
	w._goal_distance = 74.
	await wait_ticks(36)
	check(w.inside_surface.is_empty() and not s._focus,"이전 실내 조명·소재 해제")
	check(optics.reflecting and optics.view.render_target_update_mode!=SubViewport.UPDATE_DISABLED,"강 수면 반사 시작")
	check(optics.view.size.x<=512 and optics.view.world_3d==null,"반사 크기와 월드 공유")
	check(optics.mirror.cull_mask==1<<18 and w.get_viewport().get_camera_3d()==w.camera,"반사 대상 제한과 본 카메라 보존")
	check(absf(optics.mirror.global_position.y+w.camera.global_position.y-2.*optics.level)<.1,"수평면 대칭")
	check(optics.mirror.global_basis.determinant()>.99,"좌우 보존")
	var soil: ShaderMaterial = w.blocks[Atlas.key_of(w.at())].soil
	check(soil.get_shader_parameter("river_image")==optics.view.get_texture(),"반사 텍스처 연결")
	check(soil.get_shader_parameter("stone")==stone,"암반과 바위의 맵 공유")
	optics.set_enabled(false)
	check(not optics.reflecting and not env.glow_enabled and not env.volumetric_fog_enabled and not env.ssao_enabled,"저사양 모드")
	check(is_zero_approx(soil.get_shader_parameter("reflection")),"정지 화면 잔상 방지")
	optics.set_enabled(true)
	await wait_ticks(22)
	check(optics.reflecting and soil.get_shader_parameter("reflection")>.99,"반사 복귀")
	# 강둑에서 시야만 돌려 표본이 사라진 뒤 꺼지기 직전에 되돌린다.
	w.jump(Relief.START+Vector2(10944,704),true)
	w.camera.set_view(180.,-32.,65.)
	w._goal_distance = 65.
	await wait_ticks(26)
	check(optics.reflecting,"강둑 반사")
	w.camera.set_view(0.,-45.,14.)
	w._goal_distance = 14.
	for i in 24:
		await process_frame
		if optics._weight<.55:
			break
	check(optics.reflecting and optics._weight>0. and optics._weight<.55,"반사 서서히 소멸")
	w.camera.set_view(180.,-32.,65.)
	w._goal_distance = 65.
	await wait_ticks(26)
	check(optics.reflecting and optics._weight==1.,"꺼지기 직전 복귀")
	w.camera.set_view(0.,-45.,14.)
	w._goal_distance = 14.
	await wait_ticks(26)
	check(not optics.reflecting,"육지만 보일 때 추가 렌더 중단")
	w.jump(Relief.START+SITE,true)
	w.camera.set_view(-174.5,-47,24.)
	w._goal_distance = 24.
	await wait_ticks(24)
	check(not optics.reflecting,"강을 벗어나면 그리기 중단")
	if not failed:
		print("PASS baegun optics")
	quit(int(failed))
