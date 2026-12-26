extends Node3D
## 주차장과 실험실 공용. 위치는 모두 월드 좌표다. 발사와 충돌은 외부 판정이 결정한다.
const Muzzle := preload("res://assets/combat/muzzle.scn")
const Impact := preload("res://assets/combat/impact.scn")
const Casing := preload("res://assets/combat/casing.scn")
const Magazine := preload("res://assets/combat/magazine.scn")
const Tracer := preload("res://assets/combat/tracer.gdshader")
const PACK := "res://assets/audio/pack/"
const GUNSHOT := "combat/shot"
const BANK := {GUNSHOT: 4, "combat/pass": 2, "combat/brass": 3, "combat/raise": 2,
	"weapon/mag_in": 3, "weapon/mag_out": 3, "weapon/charge": 3,
	"character_hit/body": 4, "surface/metal/impact": 5, "surface/concrete/impact": 5}
## 이 거리(m)까지는 제 음량으로 들리고, 그 밖에서는 거리에 반비례해 작아진다
const NEAR := 6.0
## 같은 소리가 한꺼번에 겹치는 수. 넘으면 가장 오래된 것부터 끊는다
const VOICES := 4
const REPORT_VOICES := 8
const DECAY := 0.038
const FLARE := "shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 rim : source_color = vec3(1.0, 0.45, 0.1);
uniform vec3 hot : source_color = vec3(1.0, 0.85, 0.5);
uniform float gain = 1.0;
uniform float edge = 1.0;
void fragment() {
	float intensity = clamp(dot(VIEW, NORMAL), 0.0, 1.0);
	ALBEDO = mix(rim, hot, pow(intensity, 4.0)) * gain;
	ALPHA = smoothstep(0.0, edge, intensity);
}"
## 총구 화염은 이 둘을 더한 0.064초 만에 사라진다. 30fps에서도 온전한 한 프레임이 남는다
const FLASH_HOLD := 0.034
const FLASH_FADE := 0.03
const SMOKE_LIFE := 0.3
const DUST_LIFE := 0.34
## 백운시의 일괄 탄피 처리가 켜져 있으면 강체와 그 착지음을 중복 생성하지 않는다.
var rigid_casings := true
var _random := RandomNumberGenerator.new()
var _sounds := {}
var _last := {}
var _ribbon: QuadMesh = QuadMesh.new()
var _trail: ShaderMaterial = ShaderMaterial.new()
var _flame: ShaderMaterial = ShaderMaterial.new()
var _white_hot: ShaderMaterial = ShaderMaterial.new()
# 광원과 먼지는 한 변 1m 사각형과 원형 그라디언트 하나를 함께 쓴다. 크기는 노드나 입자가 정한다.
var _puff := QuadMesh.new()
var _halo: StandardMaterial3D
var _glint: StandardMaterial3D
var _cloud: StandardMaterial3D
var _ember: StandardMaterial3D
var _cloud_fade: Gradient = Gradient.new()
var _ember_fade: Gradient = Gradient.new()
var _grow: Curve = Curve.new()
var _shrink: Curve = Curve.new()


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_trail.shader = Tracer
	_prepare_looks()
	# 같은 맵에서 여러 군인이 사용해도 실제 오디오 리소스는 캐시된다.
	for event: String in BANK:
		var clips: Array[AudioStream] = []
		for i in range(1, BANK[event] + 1):
			clips.append(load(PACK + event + "/%02d.wav" % i))
		_sounds[event] = clips


func _prepare_looks() -> void:
	var flare := Shader.new()
	flare.code = FLARE
	_flame.shader = flare
	_flame.set_shader_parameter("rim", Color(1.0, 0.36, 0.06))
	_flame.set_shader_parameter("hot", Color(1.0, 0.72, 0.3))
	_white_hot.shader = flare
	_white_hot.set_shader_parameter("rim", Color(1.0, 0.76, 0.4))
	_white_hot.set_shader_parameter("hot", Color(1.0, 0.98, 0.92))
	_white_hot.set_shader_parameter("gain", 1.6)
	_white_hot.set_shader_parameter("edge", 0.55)

	var falloff := Gradient.new()
	falloff.offsets = PackedFloat32Array([0.0, 0.35, 0.7, 1.0])
	falloff.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.5), Color(1, 1, 1, 0.12), Color(1, 1, 1, 0)])
	var disc := GradientTexture2D.new()
	disc.gradient = falloff
	disc.width = 64
	disc.height = 64
	disc.fill = GradientTexture2D.FILL_RADIAL
	disc.fill_from = Vector2(0.5, 0.5)
	disc.fill_to = Vector2(1.0, 0.5)
	_puff.size = Vector2.ONE
	_halo = _soft(disc, Color(1.0, 0.48, 0.13, 0.64), true)
	_glint = _soft(disc, Color(1.0, 0.93, 0.76, 1.0), true)
	_cloud = _soft(disc, Color.WHITE, false)
	_cloud.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_cloud.vertex_color_use_as_albedo = true
	_cloud.vertex_color_is_srgb = true
	_ember = _bright(Color.WHITE)
	_ember.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ember.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ember.vertex_color_use_as_albedo = true
	_ember.vertex_color_is_srgb = true

	_cloud_fade.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	_cloud_fade.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0)])
	_ember_fade.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	_ember_fade.colors = PackedColorArray([Color(1.0, 0.95, 0.76, 1), Color(1.0, 0.68, 0.24, 1), Color(0.9, 0.24, 0.04, 0)])
	_grow.add_point(Vector2(0.0, 0.4))
	_grow.add_point(Vector2(1.0, 1.0))
	_shrink.add_point(Vector2(0.0, 1.0))
	_shrink.add_point(Vector2(0.5, 0.85))
	_shrink.add_point(Vector2(1.0, 0.0))


# 깊이 검사는 켜 둔다. 벽이나 차 뒤의 빛과 먼지는 그대로 가려진다.
func _soft(texture: Texture2D, color: Color, additive: bool) -> StandardMaterial3D:
	var paint := _bright(color)
	paint.albedo_texture = texture
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	paint.billboard_keep_scale = true
	return paint


func _glow(parent: Node3D, offset: Vector3, size: float, paint: StandardMaterial3D) -> MeshInstance3D:
	var disc := MeshInstance3D.new()
	disc.mesh = _puff
	disc.material_override = paint
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.position = offset
	disc.scale = Vector3.ONE * size
	parent.add_child(disc)
	return disc


# 연기와 콘크리트 먼지의 공통 모양. 방향과 속도는 부르는 쪽에서 정한다.
func _haze(cloud: CPUParticles3D, color: Color, lifetime: float, size: float) -> void:
	cloud.mesh = _puff
	cloud.material_override = _cloud
	cloud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloud.one_shot = true
	cloud.explosiveness = 1.0
	cloud.lifetime = lifetime
	cloud.color = color
	cloud.color_ramp = _cloud_fade
	cloud.scale_amount_min = size * 0.7
	cloud.scale_amount_max = size
	cloud.scale_amount_curve = _grow
	cloud.gravity = Vector3.UP * 0.25


func reset() -> void:
	# 타이머와 트윈은 각 효과에 묶어 둔다. R 직후에 이전 장전음이 나지 않게 한다.
	for node in get_children():
		if node is AudioStreamPlayer3D:
			node.stop()
		remove_child(node)
		node.queue_free()
	_last.clear()


func fire(origin: Vector3, direction: Vector3, show_muzzle: bool) -> void:
	_sound(GUNSHOT, origin, -5)
	if not show_muzzle:
		return
	var tip: Node3D = Muzzle.instantiate()
	_spawn(tip, origin)
	tip.global_basis = _facing(direction)
	var smoke: CPUParticles3D = tip.get_node("Smoke")
	_haze(smoke, Color(0.69, 0.66, 0.61, 0.21), SMOKE_LIFE, 0.38)
	# 입자 방향은 노드 기준이므로 월드 방향을 총구 기준으로 되돌린다.
	smoke.direction = (smoke.global_basis.inverse() * (direction.normalized() + Vector3.UP * 0.45)).normalized()
	smoke.spread = 16.0
	smoke.initial_velocity_min = 0.4
	smoke.initial_velocity_max = 1.1
	smoke.emitting = true
	var flash: Node3D = tip.get_node("Flash")
	var light: OmniLight3D = flash.get_node("Light")
	var core: MeshInstance3D = flash.get_node("Mesh")
	# 사격축을 따라 길어지는 불꽃과 주변 조명은 독립적으로 감쇠한다.
	core.position.z = -0.20
	core.scale = Vector3(0.64, 0.64, _random.randf_range(1.9, 2.45) * 1.12)
	core.material_override = _white_hot
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.light_color = Color(1.0, 0.67, 0.36)
	light.light_energy = 2.4
	light.omni_range = 4.5
	_glow(flash, Vector3(0.0, 0.0, -0.17), 0.90, _halo)
	var roll := _random.randf_range(0.0, TAU)
	for i in 6:
		var flare := MeshInstance3D.new()
		flare.mesh = core.mesh
		flare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flare.material_override = _flame
		var tilt := Basis(Vector3.FORWARD, TAU * i / 6.0 + roll) * Basis(Vector3.RIGHT, _random.randf_range(0.24, 0.90) * 0.77)
		var length := _random.randf_range(0.85, 1.95)
		flare.transform = Transform3D(tilt.scaled_local(Vector3(0.29, 0.25, length)), tilt * Vector3.FORWARD * length * 0.092)
		flash.add_child(flare)
	var fade := tip.create_tween()
	fade.tween_interval(FLASH_HOLD)
	fade.tween_property(core, "scale", Vector3.ONE * 0.06, FLASH_FADE)
	fade.parallel().tween_property(light, "light_energy", 0.0, FLASH_FADE)
	fade.parallel().tween_property(flash, "scale", Vector3.ONE * 0.12, FLASH_FADE)
	fade.tween_callback(flash.hide)
	fade.tween_interval(SMOKE_LIFE + 0.1)
	fade.tween_callback(tip.queue_free)
	if not rigid_casings:return
	var right := direction.cross(Vector3.UP).normalized()
	var brass: RigidBody3D = Casing.instantiate()
	_spawn(brass, origin - direction * 0.55 + right * 0.075)
	brass.linear_velocity = right * _random.randf_range(1.65, 2.55) + Vector3.UP * _random.randf_range(1.1, 1.8)
	brass.angular_velocity = Vector3(12, _random.randf_range(-20, 20), 18)
	brass.contact_monitor = true
	brass.max_contacts_reported = 1
	brass.body_entered.connect(_landed.bind(brass), CONNECT_ONE_SHOT)
	_expire(brass, 3.0)


func _landed(_body: Node, brass: RigidBody3D) -> void:
	if brass.is_inside_tree():
		_sound("combat/brass", brass.global_position, -20)


## 총알이 듣는 사람 곁을 스쳤다. closeness는 0(겨우 들림)~1(귀 바로 옆)
func pass_by(point: Vector3, closeness: float) -> void:
	_sound("combat/pass", point, lerpf(-15.0, -4.0, clampf(closeness, 0.0, 1.0)))


## 총을 들어 겨누는 장비음
func raise_rifle(point: Vector3) -> void:
	_sound("combat/raise", point, -8)


func _bright(color: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = color
	return paint


func _facing(direction: Vector3) -> Basis:
	return Basis.looking_at(direction, Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT)


# 리본의 두 끝은 해당 틱에 탄이 실제로 지나간 구간과 정확히 일치한다.
func streak(start: Vector3, end: Vector3) -> void:
	var line := end - start
	if line.length_squared() < 0.000001:
		return
	var span := MeshInstance3D.new()
	span.mesh = _ribbon
	span.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := _trail.duplicate() as ShaderMaterial
	span.material_override = paint
	var center := (start + end) * 0.5
	var camera := get_viewport().get_camera_3d()
	var view := camera.global_position - center if camera else Vector3.UP
	var along := line.normalized()
	var width := view.cross(along).normalized()
	if width.is_zero_approx():
		width = _facing(along).x
	_spawn(span, center)
	var thickness := 0.16
	if camera and camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		thickness = clampf(camera.size * .009, .046, .16)
	span.global_basis = Basis(line, width * thickness, along.cross(width))
	var fade := span.create_tween()
	fade.tween_interval(0.011)
	fade.tween_method(func(alpha: float): paint.set_shader_parameter("fade", alpha), 1.0, 0.0, DECAY)
	fade.tween_callback(span.queue_free)


func impact(point: Vector3, normal: Vector3, kind: String, play_default := true) -> void:
	var chips: CPUParticles3D = Impact.instantiate()
	var shard: BoxMesh = chips.mesh.duplicate() as BoxMesh
	chips.mesh = shard
	chips.direction = normal.normalized() if not normal.is_zero_approx() else Vector3.UP
	chips.scale_amount_curve = _shrink
	var dust: CPUParticles3D
	# 섬광과 먼지는 파편의 자식으로 둔다. 마지막 노드와 정리 시점이 그대로 유지된다.
	match kind:
		"flesh":
			_sound("character_hit/body", point, -11)
			chips.amount = 7
			chips.lifetime = 0.18
			chips.initial_velocity_min = 0.7
			chips.initial_velocity_max = 1.8
			shard.material = _bright(Color("8f3524"))
		"metal":
			_sound("surface/metal/impact", point, -8)
			chips.lifetime = 0.21
			chips.amount = 17
			chips.spread = 42.0
			chips.initial_velocity_min = 2.2
			chips.initial_velocity_max = 6.6
			chips.particle_flag_align_y = true
			chips.color = Color.WHITE
			chips.color_ramp = _ember_fade
			shard.size = Vector3(0.019, 0.14, 0.019)
			shard.material = _ember
			var spot := Node3D.new()
			spot.position = chips.direction * 0.05
			chips.add_child(spot)
			_glow(spot, Vector3.ZERO, 0.59, _halo)
			_glow(spot, Vector3.ZERO, 0.22, _glint)
			var fade := spot.create_tween()
			fade.tween_interval(FLASH_HOLD)
			fade.tween_property(spot, "scale", Vector3.ONE * 0.1, FLASH_FADE)
			fade.tween_callback(spot.hide)
		_:
			if play_default:
				_sound("surface/concrete/impact", point, -11)
			chips.spread = 55
			chips.initial_velocity_min = 1.1
			chips.initial_velocity_max = 3.4
			chips.lifetime = 0.28
			shard.size = Vector3(0.052, 0.060, 0.044)
			shard.material = _bright(Color("ddd2bd"))
			dust = CPUParticles3D.new()
			dust.emitting = false
			dust.amount = 7
			_haze(dust, Color(0.77, 0.73, 0.66, 0.48), DUST_LIFE, 0.62)
			dust.direction = chips.direction
			dust.spread = 48.0
			dust.initial_velocity_min = 0.35
			dust.initial_velocity_max = 1.55
			dust.position = chips.direction * 0.08
			chips.add_child(dust)
	_spawn(chips, point + chips.direction * 0.01)
	chips.emitting = true
	if dust:
		dust.emitting = true
	_expire(chips, maxf(chips.lifetime, dust.lifetime if dust else 0.0) + 0.15)


func reload_at(point: Vector3, duration := 2.4) -> void:
	var mag: RigidBody3D = Magazine.instantiate()
	_spawn(mag, point)
	mag.linear_velocity = Vector3.DOWN * 0.6
	mag.angular_velocity = Vector3(-2, 3, 1)
	_sound("weapon/mag_out", point, -12)
	var timer := mag.create_tween()
	timer.tween_interval(duration * 0.58)
	timer.tween_callback(_sound.bind("weapon/mag_in", point, -12))
	timer.tween_interval(duration * 0.25)
	timer.tween_callback(_sound.bind("weapon/charge", point, -10))
	timer.tween_interval(1.6)
	timer.tween_callback(mag.queue_free)


func _spawn(node: Node3D, point: Vector3) -> void:
	add_child(node)
	node.global_position = point
	node.reset_physics_interpolation()


func _expire(node: Node, lifetime: float) -> void:
	var timer := node.create_tween()
	timer.tween_interval(lifetime)
	timer.tween_callback(node.queue_free)


func _sound(event: String, point: Vector3, db: float) -> void:
	prepare_audio_shutdown(get_tree().root)
	var clips: Array[AudioStream] = _sounds[event]
	# 방금 낸 것은 빼고 고른다. 하나뿐이면 그것을 다시 쓴다.
	var skip_last: bool = _last.has(event) and clips.size() > 1
	var index := _random.randi_range(0, clips.size() - (2 if skip_last else 1))
	if skip_last and index >= _last[event]:
		index += 1
	_last[event] = index
	_make_room(event)
	var player := AudioStreamPlayer3D.new()
	player.bus = &"SFX"
	player.set_meta("event", event)
	player.stream = clips[index]
	player.volume_db = db
	player.max_db = db
	player.unit_size = NEAR
	var spread := 0.034 if event == GUNSHOT else 0.02
	player.pitch_scale = _random.randf_range(1.0 - spread, 1.0 + spread)
	_spawn(player, point)
	player.tree_exiting.connect(player.stop)
	player.finished.connect(player.queue_free)
	player.play()
	# 화면 없는 고정 틱 검사처럼 오디오 장치 시간이 따라오지 않는 경우까지 제한한다.
	_expire(player, player.stream.get_length() + 0.3)


## 연사가 겹쳐 소리가 뭉개지지 않게 새 소리의 자리를 비운다
func _make_room(event: String) -> void:
	var playing := get_children().filter(func(node: Node) -> bool: return node.get_meta("event", "") == event)
	if playing.size() < (REPORT_VOICES if event == GUNSHOT else VOICES):
		return
	var oldest: AudioStreamPlayer3D = playing[0]
	remove_child(oldest)
	oldest.queue_free()


## 발소리와 총성 중 먼저 재생한 쪽이 등록한다. 재시작·맵 전환 때는 기다리지 않는다.
static func prepare_audio_shutdown(window: Window) -> void:
	if not window.tree_exiting.is_connected(_drain_audio):
		window.tree_exiting.connect(_drain_audio, CONNECT_ONE_SHOT)


static func _drain_audio() -> void:
	# lab의 AudioManager와 같은 이유로 믹서가 남은 WAV 참조를 놓을 시간을 준다.
	OS.delay_msec(100)
