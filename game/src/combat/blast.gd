extends Node3D
## 지면 수류탄 폭발 이펙트(시각 전용). 폭심의 지면 높이에 스폰하면 3초 뒤 스스로 해제된다.
## 텍스처, 깊이 버퍼 미사용. Compatibility / Forward+ 공용.

@export_range(0.0, 40.0, 0.1) var light_peak: float = 14.0
@export_range(1.0, 25.0, 0.1) var light_range: float = 10.0
## 켜면 섬광이 그림자를 드리운다(비용 증가).
@export var light_shadows: bool = false
## 0이면 매번 다른 모양, 그 외에는 고정 시드.
@export var random_seed: int = 0

const DURATION: float = 3.0
const FLASH_TIME: float = 0.24
const LIGHT_TIME: float = 1.1
const MAX_STEP: float = 0.05
const GRAVITY: float = 9.8
const DUST_COUNT: int = 18
const ASH_COUNT: int = 20
const EMBER_COUNT: int = 64
const FRAGMENT_COUNT: int = 18
const BOUNDS: AABB = AABB(Vector3(-10.0, -1.0, -10.0), Vector3(20.0, 11.0, 20.0))

# 공용 절차적 노이즈
const NOISE_CODE: String = """
uniform float age = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x);
	float b = mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x);
	return mix(a, b, f.y);
}

float fbm(vec2 p) {
	float n = vnoise(p) * 0.55;
	p = vec2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6) + 3.7;
	n += vnoise(p) * 0.29;
	p = vec2(p.x * 1.6 - p.y * 1.2, p.x * 1.2 + p.y * 1.6) + 7.1;
	return n + vnoise(p) * 0.16;
}
"""

# 근접 광원에 과다 노출되지 않는 부드러운 산란광
const SCATTER_CODE: String = """
void light() {
	float wrap = clamp((dot(NORMAL, LIGHT) + 0.55) / 1.55, 0.0, 1.0);
	vec3 l = LIGHT_COLOR * ATTENUATION / PI;
	l /= 1.0 + 0.45 * max(l.r, max(l.g, l.b));
	DIFFUSE_LIGHT += l * wrap;
}
"""

# INSTANCE_CUSTOM = 시작, 수명, 시드, 반경 / COLOR = 방향, 도달거리/8, 상승/8, 먼지 여부
const SMOKE_CODE: String = """
varying vec2 v_p;
varying vec4 v_info;
varying float v_alpha;
varying float v_height;

void vertex() {
	float t = max(age - INSTANCE_CUSTOM.x, 0.0);
	float prog = clamp(t / max(INSTANCE_CUSTOM.y, 0.01), 0.0, 1.0);
	float dust = COLOR.a;
	float ang = COLOR.r * TAU + t * (INSTANCE_CUSTOM.z - 0.5) * 0.35;
	float push = 1.0 - exp(-t * mix(3.4, 2.3, dust));
	float radius = INSTANCE_CUSTOM.w * mix(0.4, 1.0, 1.0 - exp(-t * 5.0)) * (1.0 + prog * 0.5);
	if (t <= 0.0 || prog >= 1.0) {
		radius = 0.0;
	}

	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 pos = origin;
	pos.xz += vec2(cos(ang), sin(ang)) * COLOR.g * 8.0 * push;
	pos.y += INSTANCE_CUSTOM.w * 0.35 + COLOR.b * 8.0 * (1.0 - exp(-t * 1.2));

	// 카메라 쪽으로 당겨 지면과의 절단선을 줄인다
	vec3 center = (VIEW_MATRIX * vec4(pos, 1.0)).xyz;
	vec3 to_cam = PROJECTION_MATRIX[3][3] > 0.5 ? vec3(0.0, 0.0, 1.0) : normalize(-center);
	v_p = VERTEX.xy;
	VERTEX = center + to_cam * radius * 0.5 + vec3(v_p * radius, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);

	v_height = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y - origin.y;
	v_info = vec4(prog, INSTANCE_CUSTOM.z, t, dust);
	v_alpha = smoothstep(0.0, 0.07, t) * (1.0 - smoothstep(0.35, 1.0, prog)) * mix(0.86, 0.46, dust);
}

void fragment() {
	float r = length(v_p);
	if (r >= 1.0) {
		discard;
	}
	float t = v_info.z;
	float flow = t * 0.4;
	vec2 q = v_p * 1.45 * (1.0 - v_info.x * 0.2) + vec2(v_info.y * 37.3, v_info.y * 19.1);
	vec2 warp = vec2(vnoise(q * 1.4 + flow), vnoise(q * 1.4 + vec2(5.2, 1.3) - flow)) - 0.5;
	q += warp * 1.2;
	float n = fbm(q);
	float nx = fbm(q + vec2(0.15, 0.0));
	float ny = fbm(q + vec2(0.0, 0.15));

	// 노이즈로 침식되는 밀도와 완전히 투명해지는 외곽
	float body = 1.0 - smoothstep(0.1, 1.0, r + (n - 0.5) * 0.95);
	float feather = 1.0 - smoothstep(0.5, 1.0, r);
	float erode = v_info.x * 0.42;
	float density = smoothstep(erode, erode + 0.5, body * (0.5 + n)) * feather;

	NORMAL = normalize(vec3(v_p * 0.7 - vec2(nx - n, ny - n) * 3.2, sqrt(max(1.0 - r * r, 0.0)) + 0.35));
	vec3 ash = mix(vec3(0.030, 0.029, 0.029), vec3(0.150, 0.143, 0.136), smoothstep(0.25, 0.75, n));
	vec3 dirt = mix(vec3(0.17, 0.155, 0.135), vec3(0.37, 0.345, 0.305), n);
	ALBEDO = mix(ash, dirt, v_info.w);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;

	// 초기에만 연기 틈새로 비치는 화염
	float heat = exp(-t * 6.5) * (1.0 - v_info.w) * smoothstep(0.42, 0.72, n) * (1.0 - r);
	EMISSION = mix(vec3(0.9, 0.13, 0.015), vec3(1.0, 0.56, 0.16), heat) * heat * 4.5;
	ALPHA = clamp(density * v_alpha * smoothstep(-0.02, 0.32, v_height), 0.0, 1.0);
}
"""

const RING_CODE: String = """
uniform float u_seed = 0.0;
varying vec2 v_p;

void vertex() {
	v_p = VERTEX.xz;
}

float ring(float r, float front, float width) {
	return smoothstep(front - width, front, r) * (1.0 - smoothstep(front, front + 0.4, r));
}

void fragment() {
	float r = length(v_p);
	if (r >= 4.95) {
		discard;
	}
	vec2 dir = v_p / max(r, 0.001);
	float lobe = vnoise(dir * 2.3 + u_seed) - 0.5;
	float n = fbm(v_p * 1.8 - dir * age * 1.1 + u_seed);
	float streak = vnoise(dir * 10.0 + u_seed + r * 0.6);
	float rr = r + (n - 0.5) * 0.6;
	float reach = 4.0 * (1.0 + lobe * 0.26);
	float width = 0.35 + age * 0.75;
	float late = max(age - 0.09, 0.0);

	float dust = ring(rr, reach * (1.0 - exp(-age * 2.5)), width) * 0.62;
	dust += ring(rr, reach * 0.66 * (1.0 - exp(-late * 2.1)), width * 0.8) * 0.4;
	dust *= smoothstep(0.22, 0.7, n * 0.7 + streak * 0.4);
	dust *= smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(0.8, 2.6, age));
	dust *= 1.0 - smoothstep(4.2, 4.9, r);

	// 폭심의 일시적인 그을음
	float soot = 1.0 - smoothstep(0.25, 1.55, r + (n - 0.5) * 1.5 + lobe * 0.5);
	soot *= 0.6 * smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(1.7, 2.9, age));

	float a = 1.0 - (1.0 - dust) * (1.0 - soot);
	ALBEDO = mix(vec3(0.025, 0.023, 0.022), vec3(0.36, 0.335, 0.295), dust / max(dust + soot, 0.001));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

const FLASH_CODE: String = """
uniform float u_seed = 0.0;
varying vec2 v_p;
varying float v_height;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float radius = mix(1.35, 2.2, 1.0 - exp(-age * 28.0));
	vec3 center = (VIEW_MATRIX * vec4(origin, 1.0)).xyz;
	vec3 to_cam = PROJECTION_MATRIX[3][3] > 0.5 ? vec3(0.0, 0.0, 1.0) : normalize(-center);
	v_p = VERTEX.xy;
	VERTEX = center + to_cam * radius * 0.55 + vec3(v_p * radius, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_height = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y - origin.y;
}

void fragment() {
	float r = length(v_p);
	if (r >= 1.0) {
		discard;
	}
	vec2 dir = v_p / max(r, 0.001);
	float n = fbm(v_p * 3.4 - dir * age * 7.0 + u_seed);
	float lobe = vnoise(dir * 2.7 + u_seed);
	float spike = pow(vnoise(dir * 8.0 + u_seed * 1.7), 3.0);
	float edge = 0.22 + lobe * 0.5 + spike * 0.4;

	// 불규칙한 화염 혀와 짧은 백열 중심
	float tongue = 1.0 - smoothstep(edge * 0.2, edge, r + (n - 0.5) * 0.5);
	float core = exp(-r * r * 16.0) * (0.55 + n);
	float decay = exp(-age * 11.0) * (1.0 - smoothstep(0.12, 0.23, age));
	float power = (tongue * (0.35 + n) + core * 1.5) * decay;
	power *= (1.0 - smoothstep(0.55, 1.0, r)) * smoothstep(-0.45, 0.1, v_height);

	vec3 tint = mix(vec3(1.0, 0.26, 0.05), vec3(1.0, 0.62, 0.24), smoothstep(0.05, 0.45, power));
	tint = mix(tint, vec3(1.0, 0.93, 0.78), smoothstep(0.45, 1.1, power));
	ALBEDO = tint * (1.0 + power * 2.5);
	ALPHA = clamp(power, 0.0, 1.0);
}
"""

# INSTANCE_CUSTOM = 시작, 수명, 시드, 크기 / COLOR = 방향, 수평속도/16, 수직속도/16
const EMBER_CODE: String = """
varying vec2 v_p;
varying float v_heat;
varying float v_on;

void vertex() {
	float t = max(age - INSTANCE_CUSTOM.x, 0.0);
	float prog = clamp(t / max(INSTANCE_CUSTOM.y, 0.01), 0.0, 1.0);
	float damp = exp(-1.9 * t);
	float travel = (1.0 - damp) / 1.9;
	float ang = COLOR.r * TAU;
	vec3 vel = vec3(cos(ang) * COLOR.g, COLOR.b, sin(ang) * COLOR.g) * 16.0;
	vec3 pos = vel * travel;
	pos.xz += vec2(sin(t * 7.0 + ang * 9.0), cos(t * 6.0 + ang * 5.0)) * 0.07 * prog;
	pos.y += 0.12 - 2.6 * t * t;
	vel = vel * damp - vec3(0.0, 5.2 * t, 0.0);
	if (pos.y < 0.03) {
		pos.y = 0.03;
		vel.y = 0.0;
	}

	// 화면상 속도 방향으로 늘어나는 불티
	vec3 center = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + pos, 1.0)).xyz;
	vec2 sv = (VIEW_MATRIX * vec4(vel, 0.0)).xy;
	float speed = length(sv);
	vec2 along = speed > 0.01 ? sv / speed : vec2(0.0, 1.0);
	float size = INSTANCE_CUSTOM.w * (1.0 - prog * 0.6);
	if (t <= 0.0 || prog >= 1.0) {
		size = 0.0;
		speed = 0.0;
	}
	v_p = VERTEX.xy;
	vec2 offset = along * v_p.y * (size + min(speed * 0.02, 0.24)) + vec2(-along.y, along.x) * v_p.x * size;
	VERTEX = center + vec3(offset, 0.06);
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_heat = 1.0 - prog;
	v_on = (1.0 - prog * prog) * (0.72 + 0.28 * sin(t * 31.0 + INSTANCE_CUSTOM.z * 60.0));
}

void fragment() {
	float shape = clamp(1.0 - length(v_p), 0.0, 1.0);
	vec3 tint = mix(vec3(1.0, 0.14, 0.02), vec3(1.0, 0.68, 0.30), v_heat * shape);
	ALBEDO = tint * (1.0 + 2.2 * v_heat);
	ALPHA = clamp(shape * shape * 1.8 * v_on, 0.0, 1.0);
}
"""

# COLOR.a = 초기 열기
const FRAGMENT_CODE: String = """
uniform float age = 0.0;
varying vec4 v_tint;

void vertex() {
	v_tint = COLOR;
}

void fragment() {
	ALBEDO = v_tint.rgb;
	ROUGHNESS = 0.8;
	METALLIC = 0.15;
	EMISSION = vec3(1.0, 0.24, 0.04) * v_tint.a * 2.5 * exp(-age * 3.2);
}
"""

# 셰이더는 폭발 간에 공유해 재컴파일을 막는다
static var _shader_cache: Dictionary[StringName, Shader] = {}

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _age: float = 0.0
var _materials: Array[ShaderMaterial] = []
var _light: OmniLight3D
var _flash: MeshInstance3D
var _fragments: MultiMesh
var _frag_pos: PackedVector3Array = PackedVector3Array()
var _frag_vel: PackedVector3Array = PackedVector3Array()
var _frag_axis: PackedVector3Array = PackedVector3Array()
var _frag_scale: PackedVector3Array = PackedVector3Array()
var _frag_angle: PackedFloat32Array = PackedFloat32Array()
var _frag_spin: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	if random_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = random_seed
	_build_light()
	_build_ring()
	_build_smoke()
	_build_flash()
	_build_embers()
	_build_fragments()
	_update_light()


func _process(delta: float) -> void:
	# 첫 프레임이 끊겨도 섬광이 생략되지 않도록 제한
	var step: float = minf(delta, MAX_STEP)
	_age += step
	if _age >= DURATION:
		set_process(false)
		queue_free()
		return
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter(&"age", _age)
	_flash.visible = _age < FLASH_TIME
	_update_light()
	_step_fragments(step)


func _build_light() -> void:
	_light = OmniLight3D.new()
	_light.position = Vector3(0.0, 0.9, 0.0)
	_light.omni_range = light_range
	_light.omni_attenuation = 1.2
	_light.light_specular = 0.35
	_light.shadow_enabled = light_shadows
	add_child(_light)


func _update_light() -> void:
	_light.visible = _age < LIGHT_TIME
	if not _light.visible:
		return
	# 순간 섬광 + 흔들리며 식는 잔광
	var flicker: float = 0.82 + 0.12 * sin(_age * 47.0) + 0.06 * sin(_age * 91.0 + 1.3)
	var energy: float = exp(-_age * 12.0) + 0.16 * exp(-_age * 3.6) * flicker
	var tail: float = 1.0 - smoothstep(LIGHT_TIME * 0.6, LIGHT_TIME, _age)
	_light.light_energy = light_peak * energy * tail
	_light.light_color = Color(1.0, 0.84, 0.6).lerp(Color(1.0, 0.4, 0.13), smoothstep(0.03, 0.35, _age))


func _build_ring() -> void:
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(10.0, 10.0)
	var material: ShaderMaterial = _make_material(
		&"ring", "blend_mix, depth_draw_never, cull_disabled", NOISE_CODE + RING_CODE + SCATTER_CODE, 0)
	material.set_shader_parameter(&"u_seed", _rng.randf_range(0.0, 50.0))
	var ring: MeshInstance3D = MeshInstance3D.new()
	ring.mesh = plane
	ring.position.y = 0.04
	_attach(ring, material)


func _build_smoke() -> void:
	var smoke: MultiMesh = _make_multimesh(_make_quad(), DUST_COUNT + ASH_COUNT, true)
	# 지면을 따라 퍼지는 먼지
	for i: int in DUST_COUNT:
		var turn: float = (float(i) + _rng.randf_range(-0.4, 0.4)) / float(DUST_COUNT)
		var birth: float = _rng.randf_range(0.0, 0.12)
		_set_puff(smoke, i, birth, _rng.randf_range(1.8, 2.7), _rng.randf_range(0.45, 0.75),
			turn, _rng.randf_range(2.1, 3.3), _rng.randf_range(0.05, 0.4), 1.0)
	# 시차를 두고 피어오르는 잿빛 연기
	for i: int in ASH_COUNT:
		var order: float = float(i) / float(ASH_COUNT - 1)
		var birth: float = order * 0.42 + _rng.randf_range(0.0, 0.06)
		var life: float = minf(_rng.randf_range(1.7, 2.5), DURATION - 0.05 - birth)
		_set_puff(smoke, DUST_COUNT + i, birth, life, _rng.randf_range(0.5, 0.9),
			_rng.randf(), _rng.randf_range(0.15, 1.15) * (1.0 - order * 0.45),
			_rng.randf_range(0.3, 1.0) + order * 1.1, 0.0)
	var material: ShaderMaterial = _make_material(
		&"smoke", "blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform",
		NOISE_CODE + SMOKE_CODE + SCATTER_CODE, 1)
	_attach_multimesh(smoke, material)


func _set_puff(target: MultiMesh, index: int, birth: float, life: float, radius: float,
		turn: float, reach: float, rise: float, dust: float) -> void:
	target.set_instance_transform(index, Transform3D.IDENTITY)
	target.set_instance_custom_data(index, Color(birth, life, _rng.randf(), radius))
	target.set_instance_color(index, Color(fposmod(turn, 1.0), reach / 8.0, rise / 8.0, dust))


func _build_flash() -> void:
	var material: ShaderMaterial = _make_material(
		&"flash", "unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform",
		NOISE_CODE + FLASH_CODE, 2)
	material.set_shader_parameter(&"u_seed", _rng.randf_range(0.0, 50.0))
	_flash = MeshInstance3D.new()
	_flash.mesh = _make_quad()
	_flash.position.y = 0.35
	_attach(_flash, material)


func _build_embers() -> void:
	var embers: MultiMesh = _make_multimesh(_make_quad(), EMBER_COUNT, true)
	for i: int in EMBER_COUNT:
		embers.set_instance_transform(i, Transform3D.IDENTITY)
		embers.set_instance_custom_data(i, Color(_rng.randf_range(0.0, 0.07),
			_rng.randf_range(0.45, 1.7), _rng.randf(), _rng.randf_range(0.018, 0.042)))
		embers.set_instance_color(i, Color(_rng.randf(), _rng.randf_range(1.0, 7.5) / 16.0,
			_rng.randf_range(1.5, 7.0) / 16.0, 1.0))
	var material: ShaderMaterial = _make_material(
		&"ember", "unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform",
		"uniform float age = 0.0;\n" + EMBER_CODE, 3)
	_attach_multimesh(embers, material)


func _build_fragments() -> void:
	_fragments = _make_multimesh(BoxMesh.new(), FRAGMENT_COUNT, false)
	for i: int in FRAGMENT_COUNT:
		var angle: float = _rng.randf() * TAU
		var speed: float = _rng.randf_range(1.6, 4.6)
		var size: float = _rng.randf_range(0.045, 0.12)
		_frag_pos.append(Vector3(cos(angle) * 0.15, 0.15, sin(angle) * 0.15))
		_frag_vel.append(Vector3(cos(angle) * speed, _rng.randf_range(2.4, 6.4), sin(angle) * speed))
		_frag_axis.append(Vector3(_rng.randf_range(-1.0, 1.0), _rng.randf_range(0.1, 1.0),
			_rng.randf_range(-1.0, 1.0)).normalized())
		_frag_scale.append(Vector3(size, size * _rng.randf_range(0.35, 0.8), size * _rng.randf_range(0.5, 1.3)))
		_frag_angle.append(_rng.randf() * TAU)
		_frag_spin.append(_rng.randf_range(8.0, 24.0) * (1.0 if _rng.randf() < 0.5 else -1.0))
		var shade: float = _rng.randf_range(0.05, 0.2)
		var heat: float = _rng.randf_range(0.4, 1.0) if _rng.randf() < 0.45 else 0.0
		_fragments.set_instance_color(i, Color(shade, shade * 0.96, shade * 0.9, heat))
	_step_fragments(0.0)
	_attach_multimesh(_fragments, _make_material(&"fragment", "cull_back", FRAGMENT_CODE, 0))


## 중력, 반발, 마찰을 적용한다. 바닥은 이 노드의 로컬 y = 0 평면.
func _step_fragments(step: float) -> void:
	var shrink: float = maxf(1.0 - smoothstep(2.3, 2.95, _age), 0.001)
	for i: int in FRAGMENT_COUNT:
		var pos: Vector3 = _frag_pos[i]
		var vel: Vector3 = _frag_vel[i]
		var half_height: float = _frag_scale[i].y * 0.5
		vel.y -= GRAVITY * step
		pos += vel * step
		if pos.y <= half_height and vel.y < 0.0:
			pos.y = half_height
			if vel.y < -0.8:
				vel = Vector3(vel.x * 0.62, -vel.y * 0.38, vel.z * 0.62)
				_frag_spin[i] *= 0.6
			else:
				var friction: float = exp(-8.0 * step)
				vel = Vector3(vel.x * friction, 0.0, vel.z * friction)
				_frag_spin[i] *= exp(-12.0 * step)
		_frag_pos[i] = pos
		_frag_vel[i] = vel
		_frag_angle[i] += _frag_spin[i] * step
		var orientation: Basis = Basis(_frag_axis[i], _frag_angle[i])
		_fragments.set_instance_transform(i,
			Transform3D(orientation * Basis.from_scale(_frag_scale[i] * shrink), pos))


func _make_quad() -> QuadMesh:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	return quad


func _make_multimesh(mesh: Mesh, count: int, custom_data: bool) -> MultiMesh:
	# 형식 설정은 instance_count보다 먼저 해야 한다
	var result: MultiMesh = MultiMesh.new()
	result.transform_format = MultiMesh.TRANSFORM_3D
	result.use_colors = true
	result.use_custom_data = custom_data
	result.mesh = mesh
	result.instance_count = count
	return result


func _make_material(key: StringName, modes: String, code: String, priority: int) -> ShaderMaterial:
	if not _shader_cache.has(key):
		var shader: Shader = Shader.new()
		shader.code = "shader_type spatial;\nrender_mode " + modes + ";\n" + code
		_shader_cache[key] = shader
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = _shader_cache[key]
	material.render_priority = priority
	material.set_shader_parameter(&"age", 0.0)
	_materials.append(material)
	return material


func _attach_multimesh(multimesh: MultiMesh, material: ShaderMaterial) -> void:
	var instance: MultiMeshInstance3D = MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	_attach(instance, material)


func _attach(instance: GeometryInstance3D, material: ShaderMaterial) -> void:
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = BOUNDS
	add_child(instance)
