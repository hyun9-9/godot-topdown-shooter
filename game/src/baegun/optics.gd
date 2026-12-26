extends Node
## 백운시 한 세션의 하늘과 수면. 반사용 뷰는 지표·인물·실내·HUD를 제외하고
## 본 카메라와 같은 월드에서 도로, 건물 외피, 난간, 수관, 간판만 그린다.
const Atlas := preload("res://src/korea/atlas.gd")
const REFLECT := 1 << 18
const FLIP := Basis(Vector3.RIGHT,Vector3.DOWN,Vector3.BACK)
var enhanced := true
var forward := false
var reflecting := false
var level := 0.0
var view: SubViewport
var mirror: Camera3D
var _sky := Environment.new()
var _air: Environment
var _sun: DirectionalLight3D
var _walk
var depth:=CameraAttributesPractical.new()
var _camera: Camera3D
var _next := 0.0
var _shelter := 0.0
var _last := Vector2.INF
var _weight := 0.0
var _visible_water := false


func setup(walk, air: Environment, sun: DirectionalLight3D) -> void:
	_walk = walk
	_camera = walk.camera
	_air = air
	_sun = sun
	forward = RenderingServer.get_current_rendering_method() == "forward_plus"
	if forward:
		_camera.attributes=depth
		depth.dof_blur_amount=.038
		depth.dof_blur_far_transition=23.
	_air.tonemap_mode = Environment.TONE_MAPPER_ACES
	_air.tonemap_white = 5.5
	_air.ssao_radius = .82
	_air.ssao_intensity = 1.65
	_air.ssao_power = 1.35
	_air.ssao_detail = .64
	_air.ssao_light_affect = .22
	_air.ssao_ao_channel_affect = .25
	_air.volumetric_fog_anisotropy = .53
	_air.volumetric_fog_ambient_inject = .24
	_air.volumetric_fog_sky_affect = .28
	_air.volumetric_fog_temporal_reprojection_enabled = false
	_air.fog_sun_scatter = .27
	_air.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_air.glow_intensity = .36
	_air.glow_hdr_threshold = 1.05
	_air.glow_hdr_scale = 1.4
	_sun.light_volumetric_fog_energy = 1.65
	_sun.directional_shadow_blend_splits = true

	view = SubViewport.new()
	mirror = Camera3D.new()
	view.name = "RiverView"
	view.gui_disable_input = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.positional_shadow_atlas_size = 0
	add_child(view)
	_sky.background_mode = Environment.BG_COLOR
	_sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	mirror.cull_mask = REFLECT
	mirror.environment = _sky
	mirror.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mirror.near = .3
	mirror.far = 360.
	view.add_child(mirror)
	mirror.current = true
	set_enabled(enhanced)


func set_enabled(value: bool) -> void:
	enhanced = value
	depth.dof_blur_far_enabled=forward and enhanced
	_air.ssao_enabled = enhanced and forward
	_air.volumetric_fog_enabled = enhanced and forward
	_air.fog_enabled = enhanced and not forward
	_air.glow_enabled = enhanced
	_sun.light_angular_distance = .63 if enhanced else 0.
	_sun.shadow_blur = 1.1 if enhanced else 1.
	_next = 0.
	if not enhanced:
		_stop()


func light(shelter: float, dark: float, hour: float) -> void:
	_shelter = shelter
	_air.tonemap_exposure = lerpf(1.02,1.26,dark)
	# 호환 렌더러의 저휘도 색은 ACES 암부 구간에서 뭉치기 쉽다.
	if not forward:
		_air.ambient_light_energy *= 1.+.55*dark
		_air.tonemap_exposure = lerpf(.98,1.45,dark)
	if not enhanced:
		return
	var range_m: float = _walk.camera.distance
	if forward:depth.dof_blur_far_distance=range_m+maxf(9.,range_m*.68)
	var twilight := 1.-smoothstep(.3,3.,minf(absf(hour-6.5),absf(hour-18.5)))
	var density := (.0014+.0038*twilight+.001*dark)*(1.-.94*shelter)*minf(1.,24./range_m)
	_air.volumetric_fog_density = density
	_air.volumetric_fog_length = range_m+38.
	_air.volumetric_fog_albedo = Color("dae4eb").lerp(Color("b3c5e2"),dark)
	_air.fog_light_color = _air.background_color
	_air.fog_density = density*.34
	_sky.ambient_light_color = _air.ambient_light_color
	_sky.ambient_light_energy = _air.ambient_light_energy
	_sky.background_color = _air.background_color


# 같은 2m 토지 분류를 화면 전역에서 읽는다. 산 위 카메라의 먼 광선은
# 스트리밍된 셀까지만 허용한다. 급경사 둑에서 수면 높이로 한 번 더 투영한다.
func _water_height() -> float:
	var screen := _camera.get_viewport().get_visible_rect().size
	var eye := _camera.global_position
	var total := 0.
	var samples := 0
	for y in 7:
		for x in 11:
			var ray := _camera.project_ray_normal(screen*Vector2((x+.5)/11.,(y+.5)/7.))
			if ray.y >= -.04:
				continue
			var height: float = _walk.hero.position.y
			for attempt in 2:
				var point := eye+ray*((height-eye.y)/ray.y)
				var p: Vector2 = _walk.origin+Vector2(point.x,point.z)
				if not _walk.relief.contains(p) or not _walk.blocks.has(Atlas.key_of(p)):
					break
				var bed: float = _walk.relief.altitude(p)
				if attempt == 0 and absf(bed-height)>1.:
					height = bed
					continue
				if bed < eye.y and _walk.land_at(p) in [0,8]:
					total += bed
					samples += 1
	return total/samples if samples else INF


func _process(delta: float) -> void:
	if not enhanced:
		return
	if not _walk.active or not _walk.inside_surface.is_empty() or _shelter>.5:
		_stop()
		return
	_next -= delta
	var moved: bool = _last.distance_squared_to(_walk.at()) > 64.
	if _next <= 0. or moved:
		_next = .12
		_last = _walk.at()
		var water := _water_height()
		_visible_water = is_finite(water)
		if _visible_water:
			level = water if moved or not reflecting else lerpf(level,water,.24)
			if not reflecting:
				view.render_target_update_mode = SubViewport.UPDATE_WHEN_PARENT_VISIBLE
				reflecting = true
		elif moved:
			_stop()
	if not reflecting:
		return
	# 가장자리의 한두 표본만 물일 때 카메라를 돌려도 한 프레임에 끊기지 않는다.
	_weight = move_toward(_weight,1. if _visible_water else 0.,delta*6.)
	if _weight == 0.:
		_stop()
		return
	var size := _camera.get_viewport().get_visible_rect().size
	var target := Vector2i((size*minf(.5,512./maxf(size.x,1.))).round()).maxi(2)
	if view.size != target:
		view.size = target
	mirror.fov = _camera.fov
	mirror.keep_aspect = _camera.keep_aspect
	var pose := _camera.get_global_transform_interpolated()
	# 두 번째 반전으로 오른손 좌표계를 유지한다. 화면의 Y는 물 셰이더에서 되돌린다.
	mirror.global_transform = Transform3D(FLIP*pose.basis*FLIP,FLIP*pose.origin+Vector3.UP*2.*level)
	_bind()


func _bind() -> void:
	var image := view.get_texture() if reflecting else null
	for block in _walk.blocks.values():
		var soil: ShaderMaterial = block.soil
		if not soil:
			continue
		if soil.get_shader_parameter("river_image") != image:
			soil.set_shader_parameter("river_image",image)
		if soil.get_shader_parameter("reflection") != _weight:
			soil.set_shader_parameter("reflection",_weight)


func _stop() -> void:
	_visible_water = false
	if reflecting:
		reflecting = false
		_weight = 0.
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_bind()
