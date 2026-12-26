extends Node3D
## 백운시의 낮과 밤, 정전, 포격 장면. 피해와 감지는 판정하지 않고 화면과 소리만 맡는다.
##
## 방장과 손님이 같은 alert()와 impact()를 각자 재생한다. 스스로 진행하지 않으므로 물리 틱마다 update_scene()을 부른다.
## 좌표는 모두 walk 원점 로컬이다. walk.shifted가 알려 준 offset을 그대로 shift_origin()에 넘긴다.

const Atlas := preload("res://src/korea/atlas.gd")
const Relief := preload("res://src/baegun/relief.gd")
const Street := preload("res://src/baegun/streets.gd")
const Cue := preload("res://src/audio/cue.gd")
const Blast := preload("res://src/combat/blast.gd")
## 해 뜨는 시각과 하루의 색은 동부와 같은 표를 쓴다
const Weather := preload("res://src/world/weather.gd")
const Torch := preload("res://assets/patrol/search_light.tscn")

## alert()에서 impact()까지의 시간과, impact()가 오지 않은 예고를 거두는 시간 (초)
const WARNING := 5.0
const EXPIRE := 8.0
const MAX_THREATS := 12
const MAX_CRATERS := 10
## 탄착을 그리는 최대 거리 (m). 이보다 멀면 하늘빛과 소리만 낸다
const SEEN := 260.0
## 불이 꺼진 뒤 연기와 흙덩이를 거두는 시간, 그을음이 남는 시간 (초)
const SETTLE := 6.0
const SCAR := 300.0

## 한낮의 실외와 실내에서 해의 세기, 한낮 해에 견준 달빛의 비율, 밤 주변광의 세기
const SUN_OUT := 1.48
const SUN_IN := 0.65
const MOON := 0.17
const NIGHT_AIR := 0.36
const STREET_GLOW := Color(0.86, 0.62, 0.42)
const ROOM_GLOW := Color(1.0, 0.86, 0.68)
const FLASH_GLOW := Color(1.0, 0.88, 0.70)
const EMBER_GLOW := Color(1.0, 0.42, 0.14)

## 지형을 따라 눕는 원판의 칸 수
const SPOKES := 28
const RINGS := 7
## 예고 고리에서 위험 반경의 자리. MARK_CODE의 EDGE와 같다
const EDGE := 0.95
const BURST := 13
const WISPS := 9
const SOILS := 26
const CLODS := 46
const FLAMES := 7
const WIND := Vector2(0.55, 0.32)

## 포탄이 떨어지는 빠르기 (m/s)와 불빛이 보이는 시간, 날아오는 소리가 들리는 시간 (초)
const SHELL_SPEED := 95.0
const SHELL_TIME := 0.6
const SHELL_LENGTH := 9.0
const HOWL := 2.3
## 마지막 예고 뒤에도 경보가 이어지는 시간 (초)
const WAIL_HOLD := 5.0
## 합성음은 0.5초짜리 고리다. 모든 성분이 2Hz의 배수라 이음매가 없다. x 주파수, y 세기
const RATE := 16000
const SAMPLES := 8000
const SIREN: Array[Vector2] = [
	Vector2(460, 1.0), Vector2(462, 0.3), Vector2(920, 0.55), Vector2(1380, 0.36), Vector2(1840, 0.18),
	Vector2(552, 0.8), Vector2(1104, 0.42), Vector2(1656, 0.26), Vector2(2208, 0.12),
]
const WHISTLE: Array[Vector2] = [
	Vector2(640, 0.35), Vector2(742, 0.6), Vector2(806, 0.9), Vector2(848, 1.0), Vector2(866, 0.9),
	Vector2(904, 1.0), Vector2(958, 0.7), Vector2(1042, 0.5), Vector2(1710, 0.18),
]
const COMPASS: Array[String] = ["동", "남동", "남", "남서", "서", "북서", "북", "북동"]

const ORDER := {
	&"scorch": -2, &"clod": 0, &"ring": 0, &"mark": 1, &"smoke": 1, &"soil": 2, &"fire": 3, &"flash": 4,
}
const BOARD := "depth_draw_never, cull_disabled, skip_vertex_transform"

## 위험 반경의 끊긴 테두리와, 탄착 순간 가운데로 모이는 고리. 색을 구별하지 못해도 빗금과 움직임으로 읽힌다
const MARK_CODE := """
uniform float left = 1.0;
uniform float late = 0.0;
uniform float pulse = 0.0;
uniform float turn = 0.0;
uniform float fade = 1.0;
varying vec2 v_p;
const float EDGE = 0.95;

float band(float d, float w, float aa) {
	return 1.0 - smoothstep(w - aa, w + aa, abs(d));
}

void vertex() {
	v_p = VERTEX.xz;
}

void fragment() {
	float r = length(v_p);
	float aa = max(fwidth(r), 0.0006);
	float arc = abs(fract((atan(v_p.y, v_p.x + 0.00001) / TAU + turn) * 18.0) - 0.5);
	float rim = band(r - EDGE, 0.008, aa) * (1.0 - smoothstep(0.33, 0.36, arc));
	float rim_ink = band(r - EDGE, 0.016, aa) * (1.0 - smoothstep(0.37, 0.40, arc));
	float lid = band(r - EDGE * left, 0.006, aa);
	float lid_ink = band(r - EDGE * left, 0.013, aa);
	float hatch = smoothstep(0.30, 0.36, abs(fract((v_p.x + v_p.y) * 5.0) - 0.5));
	float inner = 1.0 - smoothstep(EDGE - 0.015, EDGE, r);
	float fill = inner * (0.05 + 0.05 * hatch + late * pulse * (0.08 + 0.12 * hatch));
	float stroke = max(rim, lid);
	float ink = max(rim_ink, lid_ink);
	vec3 tint = mix(vec3(1.0, 0.50, 0.08), vec3(1.0, 0.09, 0.03), late);
	ALBEDO = mix(tint, vec3(0.020, 0.008, 0.004), clamp(ink - stroke, 0.0, 1.0));
	ALPHA = clamp(max(max(stroke * 0.95, ink * 0.55), fill), 0.0, 1.0) * fade;
}
"""

## 방사형으로 번진 그을음과 뒤집힌 흙 둔덕, 식어 가는 잔불
const SCORCH_CODE := """
uniform float u_seed = 0.0;
uniform float heat = 1.0;
uniform float fade = 1.0;
varying vec2 v_p;

void vertex() {
	v_p = VERTEX.xz;
}

void fragment() {
	float r = length(v_p);
	vec2 dir = v_p / max(r, 0.001);
	float n = fbm(v_p * 5.0 + u_seed);
	float grit = vnoise(v_p * 24.0 + u_seed * 3.0);
	float ray = vnoise(dir * 5.5 + u_seed) * 0.6 + vnoise(dir * 14.0 + u_seed + r * 1.5) * 0.4;
	float edge = r + (n - 0.5) * 0.34 - (ray - 0.5) * 0.42;
	float soot = 1.0 - smoothstep(0.34, 0.86, edge);
	float pit = 1.0 - smoothstep(0.10, 0.24, r + (n - 0.5) * 0.10);
	float berm = smoothstep(0.13, 0.24, r) * (1.0 - smoothstep(0.30, 0.47, edge));
	vec3 ash = mix(vec3(0.012, 0.011, 0.010), vec3(0.055, 0.050, 0.046), grit);
	vec3 earth = mix(vec3(0.075, 0.053, 0.036), vec3(0.235, 0.172, 0.113), clamp(n * 0.7 + grit * 0.4, 0.0, 1.0));
	float crack = smoothstep(0.52, 0.70, n) * smoothstep(0.35, 0.80, grit);
	ALBEDO = mix(ash, earth, berm * 0.85) * (1.0 - pit * 0.65);
	EMISSION = vec3(1.0, 0.20, 0.03) * crack * heat * (1.0 - smoothstep(0.30, 0.64, r)) * 3.0;
	ROUGHNESS = 1.0;
	SPECULAR = 0.05;
	ALPHA = clamp(max(soot * 0.9, max(berm, pit)), 0.0, 1.0) * (1.0 - smoothstep(0.86, 0.99, r)) * fade;
}
"""

## 빠르게 솟았다가 무겁게 내려앉는 흙기둥.
## INSTANCE_CUSTOM = 시작, 수명, 시드, 크기 / COLOR = 방향, 수평속도/20, 수직속도/20, 어두운 정도
const SOIL_CODE := """
varying vec2 v_p;
varying vec4 v_info;

void vertex() {
	float t = max(age - INSTANCE_CUSTOM.x, 0.0);
	float prog = clamp(t / max(INSTANCE_CUSTOM.y, 0.01), 0.0, 1.0);
	float ang = COLOR.r * TAU;
	vec3 vel = vec3(cos(ang) * COLOR.g, COLOR.b, sin(ang) * COLOR.g) * 20.0;
	float held = exp(-2.4 * t);
	vec3 pos = vel * (1.0 - held) / 2.4;
	float radius = INSTANCE_CUSTOM.w * (0.4 + 1.7 * (1.0 - held));
	pos.y = max(pos.y - 1.9 * t * t, radius * 0.1);
	if (t <= 0.0 || prog >= 1.0) {
		radius = 0.0;
	}
	vec3 center = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + pos, 1.0)).xyz;
	// 처음 솟은 방향을 끝까지 쓴다. 떨어질 때 무늬가 뒤집히지 않는다
	vec2 way = (VIEW_MATRIX * vec4(vel, 0.0)).xy;
	way = length(way) > 0.01 ? normalize(way) : vec2(0.0, 1.0);
	v_p = VERTEX.xy;
	vec2 spread = way * v_p.y * radius * (1.0 + 1.3 * held) + vec2(-way.y, way.x) * v_p.x * radius;
	VERTEX = center + normalize(-center) * radius * 0.4 + vec3(spread, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_info = vec4(prog, INSTANCE_CUSTOM.z, t, COLOR.a);
}

void fragment() {
	float r = length(v_p);
	if (r >= 1.0) {
		discard;
	}
	vec2 q = v_p * 1.6 + vec2(v_info.y * 41.0, v_info.y * 17.0 - v_info.z * 0.3);
	float n = fbm(q);
	float nx = fbm(q + vec2(0.16, 0.0));
	float ny = fbm(q + vec2(0.0, 0.16));
	float grit = vnoise(q * 8.0);
	float body = 1.0 - smoothstep(0.12, 1.0, r + (n - 0.5) * 1.15);
	float erode = 0.08 + v_info.x * 0.5;
	float density = smoothstep(erode, erode + 0.24, body * (0.3 + n * 0.85 + grit * 0.3));
	density *= (1.0 - smoothstep(0.7, 1.0, r)) * (1.0 - smoothstep(0.5, 1.0, v_info.x)) * smoothstep(0.0, 0.03, v_info.z);
	NORMAL = normalize(vec3(v_p * 0.8 - vec2(nx - n, ny - n) * 3.2, sqrt(max(1.0 - r * r, 0.0)) + 0.35));
	vec3 earth = mix(vec3(0.060, 0.042, 0.029), vec3(0.255, 0.188, 0.125), clamp(n * 0.75 + grit * 0.35, 0.0, 1.0));
	ALBEDO = earth * mix(1.0, 0.62, v_info.w);
	EMISSION = vec3(1.0, 0.30, 0.06) * exp(-v_info.z * 9.0) * (1.0 - r) * n * 2.2;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = clamp(density * 0.94, 0.0, 1.0);
}
"""

## 포물선으로 튀어 땅에 박히는 흙덩이. 궤적을 셰이더가 계산하므로 개수가 많아도 스크립트는 쉬고 있다.
## INSTANCE_CUSTOM = 시작, 시드, 크기, 회전 / COLOR = 방향, 수평속도/20, 수직속도/20, 달궈진 정도
const CLOD_CODE := """
uniform float age = 0.0;
uniform float sink = 0.0;
uniform vec2 slope = vec2(0.0);
varying vec3 v_tint;
varying float v_heat;
const float FALL = 15.0;

vec3 tumble(vec3 v, vec3 axis, float a) {
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

void vertex() {
	float t = max(age - INSTANCE_CUSTOM.x, 0.0);
	float ang = COLOR.r * TAU;
	vec3 vel = vec3(cos(ang) * COLOR.g, COLOR.b, sin(ang) * COLOR.g) * 20.0;
	float land = max(2.0 * vel.y / FALL, 0.05);
	float air = min(t, land);
	float roll = 1.0 - exp(-4.5 * max(t - land, 0.0));
	vec3 pos = vel * air - vec3(0.0, 0.5 * FALL * air * air, 0.0);
	pos.xz += vel.xz * 0.11 * roll;
	pos.y += dot(slope, pos.xz) * air / land;
	float size = t > 0.0 ? INSTANCE_CUSTOM.z * (1.0 - sink) : 0.0;
	vec3 axis = normalize(vec3(sin(INSTANCE_CUSTOM.y * 40.0), 0.5, cos(INSTANCE_CUSTOM.y * 71.0)));
	float a = INSTANCE_CUSTOM.w * (air + roll * 0.18);
	VERTEX = tumble(VERTEX * vec3(1.0, 0.6, 0.8) * size, axis, a) + pos + vec3(0.0, size * 0.22 + 0.06, 0.0);
	NORMAL = tumble(NORMAL, axis, a);
	v_tint = mix(vec3(0.050, 0.036, 0.026), vec3(0.215, 0.160, 0.108), fract(INSTANCE_CUSTOM.y * 7.0));
	v_heat = COLOR.a * exp(-t * 2.2);
}

void fragment() {
	ALBEDO = v_tint;
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	EMISSION = vec3(1.0, 0.25, 0.04) * v_heat * 2.4;
}
"""

## 분화구 둘레의 잔불. INSTANCE_CUSTOM = 꺼지는 순서, 안 씀, 시드, 키
const FIRE_CODE := """
uniform float heat = 0.0;
varying vec2 v_p;
varying float v_seed;

void vertex() {
	float beat = sin(age * (6.0 + INSTANCE_CUSTOM.z * 5.0) + INSTANCE_CUSTOM.z * 40.0);
	float size = INSTANCE_CUSTOM.w * clamp(heat * 1.5 - INSTANCE_CUSTOM.x, 0.0, 1.0) * (0.86 + 0.14 * beat);
	vec3 center = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	v_p = VERTEX.xy;
	v_seed = INSTANCE_CUSTOM.z;
	VERTEX = center + vec3(v_p.x * size * 0.45, (v_p.y * 0.5 + 0.4) * size, size * 0.3);
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float y = v_p.y * 0.5 + 0.5;
	float sway = (vnoise(vec2(v_seed * 31.0, y * 2.0 - age * 2.4)) - 0.5) * y * 0.9;
	float n = fbm(vec2(v_p.x * 1.6 + v_seed * 19.0, y * 2.2 - age * 2.9));
	float width = mix(0.62, 0.08, pow(y, 0.8));
	float shape = 1.0 - smoothstep(width * 0.35, width, abs(v_p.x + sway) + (n - 0.5) * 0.55);
	shape *= smoothstep(0.0, 0.12, y) * (1.0 - smoothstep(0.55, 1.0, y + (0.5 - n) * 0.6));
	shape *= 1.0 - smoothstep(0.8, 1.0, abs(v_p.x));
	vec3 tint = mix(vec3(1.0, 0.17, 0.02), vec3(1.0, 0.74, 0.30), clamp(shape * (1.0 - y * 0.6), 0.0, 1.0));
	ALBEDO = tint * (0.7 + 1.9 * shape);
	ALPHA = clamp(shape * 1.4, 0.0, 1.0);
}
"""


## 아직 떨어지지 않은 포탄 하나
class Threat:
	var at := Vector3.ZERO
	## 포탄이 날아오는 쪽 (단위 벡터)
	var from := Vector3.UP
	var age := 0.0
	var beat := 0.0
	var turn := 0.0
	var fired := false
	var ring: MeshInstance3D
	var shell: MeshInstance3D
	var paint: ShaderMaterial


## 탄착 하나와 그 자리에 남는 자국
class Crater:
	var at := Vector3.ZERO
	var age := 0.0
	var burn := 28.0
	var phase := 0.0
	var root: Node3D
	var light: OmniLight3D
	var scorch: ShaderMaterial
	var clods: ShaderMaterial
	var fire: ShaderMaterial
	var smoke: MultiMesh
	## 잔연을 띄울 때까지 남은 시간과 다음에 쓸 칸
	var wait := 0.0
	var slot := 0
	## 몇 초 만에 끝나는 섬광·먼지·흙기둥과, 불이 꺼질 때까지 남는 연기·불꽃·흙덩이
	var brief: Array[GeometryInstance3D] = []
	var lasting: Array[GeometryInstance3D] = []


## 바닥에 표시하는 위험 반경 (m). frontline.gd의 피해가 닿는 거리와 같아야 한다. 탄착의 크기도 따라간다
var reach := 12.0

var s
var walk: Node3D
var hero: CharacterBody3D
var _camera: Camera3D

var _sun: DirectionalLight3D
var _sun_tint := Color.WHITE
var _moon := Basis.IDENTITY
var _sunny := true
var _aim_wait := 0.0
var _env: Environment
var optics := preload("res://src/baegun/optics.gd").new()
var _air_energy := 0.72
var _back_color := Color.BLACK
## 창문 불빛을 넣은 건물 재질. 셰이더가 바뀌어 넣지 못했으면 null이다
var _panes: ShaderMaterial
var _street: Array[SpotLight3D] = []
var _porches: Array[SpotLight3D] = []
var _next_street := 0.0
var _bulb: OmniLight3D
var _torch: SpotLight3D

var _fresh := true
var _clock := 0.0
var _blackout := false
var _torch_on := false
## 전기가 들어온 정도, 실내에 들어온 정도, 탄착에 전등이 흔들리는 정도 (0~1)
var _lit := 1.0
var _deep := 0.0
var _shelter := 0.0
var _sag := 0.0
## 탄착이 하늘을 밝히는 정도 (0~1)
var _flash := 0.0

var _threats: Array[Threat] = []
var _craters: Array[Crater] = []
## guns 아래에 만들어진 기존 폭발 효과의 인스턴스 번호. 원점 이동과 장면 전환 때 함께 옮기고 지운다
var _blasts := PackedInt64Array()
## 조금 뒤에 낼 소리 {wait, event, at, gain}
var _cues: Array[Dictionary] = []
var _quad := QuadMesh.new()
var _tracer := CylinderMesh.new()
var _random := RandomNumberGenerator.new()
## 셰이더를 미리 준비하는 동안 땅 밑에 두는 한 벌
var _warm := 0
var _dry: Array[Node3D] = []

var _pointer: Node2D
var _note_wait := 0.0
var _note_gap := 0.0

var _siren: AudioStreamPlayer
var _howl: AudioStreamPlayer3D
var _booms: Array[AudioStreamPlayer3D] = []
var _next_boom := 0
var _siren_far := 0.0
var _hold := 0.0
## 경보기 회전수 (0~1)와 파상음의 시간
var _spin := 0.0
var _wail := 0.0
var _duck := 0.0
## 지도를 펴서 update_scene()이 끊기면 반복음도 멈춘다
var _watch: Timer
var _hushed := false
var _air_track := ""

# 셰이더와 합성음은 한 번만 만든다
static var _shaders: Dictionary[StringName, Shader] = {}
static var _clips: Dictionary[StringName, AudioStreamWAV] = {}


## walk 아래에 넣은 뒤 한 번 부른다
func setup(survival) -> void:
	s = survival
	walk = s.walk
	hero = walk.hero
	_camera = walk.camera
	_random.randomize()
	# 효과는 물리 틱마다 직접 옮긴다. 인물에 붙인 손전등만 보간을 따른다.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_quad.size = Vector2(2, 2)
	_keep_sky()
	_panes = walk.facade
	_build_lights()
	add_child(optics)
	optics.setup(walk,_env,_sun)
	_build_sound()
	_build_tracer()
	var hud := CanvasLayer.new()
	add_child(hud)
	_pointer = Node2D.new()
	_pointer.draw.connect(_draw_pointers)
	hud.add_child(_pointer)
	_warm = 0 if DisplayServer.get_name() == "headless" else 30


## 물리 틱마다 부른다. hour는 0~24, blackout은 정전, flashlight는 이 화면의 인물이 손전등을 켰는지다
func update_scene(delta: float, hour: float, blackout: bool, flashlight: bool) -> void:
	if s == null or not is_inside_tree():
		return
	var inside: bool = not walk.inside_surface.is_empty()
	var first_light := _fresh
	if first_light:
		_fresh = false
		_aim_wait = 0.
		_blackout = blackout
		_torch_on = flashlight
		_lit = 0.0 if blackout else 1.0
		_shelter = 1.0 if inside else 0.0
	if blackout != _blackout:
		_blackout = blackout
		Cue.play(self, &"field/latch", hero.position, -2.0)
	if _hushed:
		_hush(false)
	_watch.start()
	_clock += delta
	_note_wait = maxf(_note_wait - delta, 0.0)
	_flash = move_toward(_flash * exp(-7.0 * delta), 0.0, 0.002)
	_sag = move_toward(_sag, 0.0, delta * 1.3)
	_lit = move_toward(_lit, 0.0 if blackout else 1.0, delta * (6.0 if blackout else 1.6))
	var below:bool=is_instance_valid(s.current) and s.current.active==-1
	_deep=move_toward(_deep,1. if below else 0.,delta*3.9)
	_shelter = move_toward(_shelter, 1.0 if inside else 0.0, delta * 2.4)
	if _warm > 0:
		_rehearse()
	_step_threats(delta)
	_step_craters(delta)
	_step_cues(delta)
	_relight(delta, hour)
	if first_light:
		_sun.reset_physics_interpolation()
	_carry_torch(flashlight)
	_step_siren(delta)
	_step_howl()
	_breathe(hour)


## 지역 경보를 울리고 at에 다가오는 포탄을 표시한다. left초 뒤에 같은 자리로 impact()를 부른다.
## 경보 도중에 다가온 사람에게는 남은 시간을 넘긴다. 같은 자리를 다시 알리면 시간만 맞춘다
func alert(at: Vector3, left := WARNING) -> void:
	if s == null:
		return
	at = _settle(at)
	var age := clampf(WARNING - left, 0.0, WARNING)
	for threat in _threats:
		if threat.at.distance_squared_to(at) < 9.0:
			threat.age = age
			return
	while _threats.size() >= MAX_THREATS:
		_drop_threat(0)
	var far := hero.position.distance_to(at)
	_siren_far = minf(_siren_far, far) if _hold > 0.0 else far
	_hold = WAIL_HOLD
	var incoming := _warn(at, _raised(at))
	incoming.age = age
	incoming.fired = age > 1.1
	_threats.append(incoming)
	_announce(at)


## 포탄이 at에 떨어졌다. 섬광과 흙기둥, 폭음, 화면 흔들림을 내고 그을음과 잔불을 남긴다
func impact(at: Vector3) -> void:
	if s == null:
		return
	at = _settle(at)
	for i in range(_threats.size() - 1, -1, -1):
		if _threats[i].at.distance_squared_to(at) < 9.0:
			_drop_threat(i)
			break
	var far := hero.position.distance_to(at)
	_flash = maxf(_flash, 0.75 * (1.0 - smoothstep(40.0, 420.0, far)))
	if far < 120.0:
		_sag = 1.0
		_duck = 1.0
	# 가까우면 기존 폭음 위에 낮은 울림을 겹치고, 멀면 소리가 닿는 시간만큼 늦게 울림만 낸다.
	_later(far / 340.0, &"boom", at, 1.0)
	if far >= SEEN:
		return
	while _craters.size() >= MAX_CRATERS:
		_remove_crater(0)
	_craters.append(_burst(at, _raised(at)))
	var guns: Node3D = s.field.guns
	guns.show_blast(at,true)
	_blasts.append(guns.get_child(-1).get_instance_id())
	if _blasts.size() > MAX_CRATERS:
		_blasts.remove_at(0)
	_rumble(at, 1.0)
	_later(far / 340.0 + 0.16, &"weather/thunder", at, 3.0)
	if far < 70.0:
		# 솟았던 흙이 뒤늦게 후드득 떨어진다.
		for k in 5:
			var way := Vector2.from_angle(_random.randf() * TAU) * reach * _random.randf_range(0.15, 0.6)
			var event := &"surface/gravel/impact" if k % 2 == 0 else &"surface/sand/impact"
			_later(0.75 + 0.24 * k + _random.randf_range(0.0, 0.12), event, at + Vector3(way.x, 0, way.y), -5.0 - 2.0 * k)


## 예고와 자국, 연기, 소리를 모두 지운다. 순간 이동과 불러오기, 재시작 때 부른다
func clear() -> void:
	if s == null:
		return
	while not _threats.is_empty():
		_drop_threat(0)
	while not _craters.is_empty():
		_remove_crater(0)
	for id in _blasts:
		var fx := instance_from_id(id) as Node3D
		if fx != null:
			fx.queue_free()
	_blasts.clear()
	_cues.clear()
	# 다음 장면의 전기와 실내 밝기는 넘어가는 과정 없이 바로 맞춘다.
	_fresh = true
	_flash = 0.0
	_sag = 0.0
	_duck = 0.0
	_hold = 0.0
	_spin = 0.0
	_note_wait = 0.0
	_siren.stop()
	_howl.stop()
	for speaker in _booms:
		speaker.stop()


## 원점이 offset만큼 옮겨졌다. 지도에서 있던 자리에 그대로 남긴다
func shift_origin(offset: Vector3) -> void:
	for child in get_children():
		var part := child as Node3D
		if part != null:
			part.position -= offset
	for threat in _threats:
		threat.at -= offset
	for crater in _craters:
		crater.at -= offset
	for cue in _cues:
		cue.at -= offset
	for id in _blasts:
		var fx := instance_from_id(id) as Node3D
		if fx != null:
			fx.position -= offset
			fx.reset_physics_interpolation()


## 떨어지기를 기다리는 포탄 수와 남아 있는 탄착 자국 수 (검사용)
func pending() -> int:
	return _threats.size()


func scars() -> int:
	return _craters.size()


func _exit_tree() -> void:
	clear()


# ------------------------------------------------------------------ 하늘과 전기

func _keep_sky() -> void:
	_sun = walk.get_node("Sun")
	_sun_tint = _sun.light_color
	_moon = _sun.basis
	# 장면 파일의 환경은 전국 지도와 함께 쓰므로 사본을 고친다.
	var sky: WorldEnvironment = walk.get_node("Sky")
	_env = sky.environment.duplicate() as Environment
	sky.environment = _env
	_air_energy = _env.ambient_light_energy
	_back_color = _env.background_color


func _build_lights() -> void:
	# 구역마다 광원을 만들지 않고 카메라 근처 가로등 네 개만 점등한다.
	for i in 4:
		var lamp:=SpotLight3D.new()
		lamp.spot_range=13.
		lamp.spot_angle=49.
		lamp.spot_attenuation=1.12
		lamp.spot_angle_attenuation=1.65
		lamp.rotation.x=-PI*.5
		lamp.light_color=Color("ffdeb1")
		lamp.light_specular=.22
		lamp.light_volumetric_fog_energy = 2.2
		lamp.visible=false
		add_child(lamp)
		_street.append(lamp)
	# 가까운 점포 두 곳만 차양 밑을 비춘다. 가로등과 별도라 골목에서도 입구를 찾을 수 있다.
	for i in 2:
		var porch := SpotLight3D.new()
		porch.rotation.x = -PI*.5
		porch.spot_range = 5.5
		porch.spot_angle = 50.
		porch.spot_angle_attenuation = 1.8
		porch.light_color = Color("ffdb9f")
		porch.light_specular = .28
		porch.light_volumetric_fog_energy = 1.35
		porch.visible = false
		add_child(porch)
		_porches.append(porch)
	_bulb = OmniLight3D.new()
	_bulb.light_color = Color("ffd39a")
	_bulb.light_specular = 0.2
	_bulb.omni_range = 8.5
	_bulb.omni_attenuation = 0.8
	_bulb.visible = false
	add_child(_bulb)
	_torch = Torch.instantiate()
	_torch.name = "Flashlight"
	_torch.light_energy = 8.5
	_torch.light_volumetric_fog_energy = 2.4
	_torch.spot_range = 17.0
	_torch.spot_angle = 25.0
	_torch.spot_angle_attenuation=3.6
	_torch.shadow_enabled=true
	_torch.shadow_bias=.018
	_torch.rotation.x = -0.2
	_torch.visible = false
	hero.add_child(_torch)


func _relight(delta: float, hour: float) -> void:
	var h := fposmod(hour, 24.0)
	var i := 0
	while i < Weather.HOURS.size() - 2 and h >= Weather.HOURS[i + 1]:
		i += 1
	var f := smoothstep(Weather.HOURS[i], Weather.HOURS[i + 1], h)
	var dark := _mix(Weather.OWN, i, f)
	var dusk := _mix(Weather.LAMP, i, f)
	var sunny := h > Weather.DAWN and h < Weather.DUSK
	var strength := _mix(Weather.SUN, i, f) if sunny else _mix(Weather.MOON, i, f) * MOON
	var tone := Weather.NIGHT_KEY
	if sunny:
		tone = _tone(Weather.SUNLIGHT, i, f).lerp(_sun_tint, smoothstep(0.8, 0.95, strength))
	_sun.light_color = tone
	_sun.light_energy = strength * lerpf(SUN_OUT, SUN_IN, _shelter)
	_aim_wait -= delta
	if _aim_wait <= 0.0 or sunny != _sunny:
		_aim_wait = 0.1
		_aim(h, sunny)

	var power := _lit * (1.0 - _sag * (0.45 + 0.4 * sin(_clock * 43.0)))
	var air := _tone(Weather.AIR, i, f)
	var fill := lerpf(_air_energy * _mix(Weather.DAY_FILL, i, f), NIGHT_AIR * _mix(Weather.NIGHT_FILL, i, f), dark)
	# 전기가 들어온 밤에는 창과 간판의 빛이 거리에 옅게 번진다. 끊기면 달빛만 남는다.
	air = air.lerp(STREET_GLOW, 0.24 * dark * power).lerp(ROOM_GLOW, 0.6 * dark * power * _shelter)
	fill *= lerpf(1.0, lerpf(0.58, 1.0, power), dark)
	fill = lerpf(fill, lerpf(fill * 0.78, maxf(fill, 0.5), power), _shelter)
	_env.ambient_light_color = air.lerp(FLASH_GLOW, _flash * 0.7)
	_env.ambient_light_energy = fill + _flash * 0.8
	_env.background_color = _tone(Weather.SKY, i, f).lerp(_back_color, 0.6 * (1.0 - dark))
	if _panes != null:
		# 자정이 가까워지면 창이 하나씩 꺼지고 새벽에 다시 켜진다.
		var share := 0.2 + 0.18 * smoothstep(4.5, 6.3, h)
		if h > 12.0:
			share = 0.56 - 0.36 * smoothstep(21.5, 24.0, h)
		_panes.set_shader_parameter(&"pane_power", 0.85 * dusk * power)
		_panes.set_shader_parameter(&"pane_share", share)
	_light_room(delta, dusk * power)
	_light_street(delta, dusk * power * (1.-_shelter))
	walk.relief.supply(dusk*power,dark)
	optics.light(_shelter,dark,h)
	if is_instance_valid(s.current) and s.current.active==-1:
		_env.background_mode=Environment.BG_COLOR
		_env.background_color=Color("040911")
		_env.fog_light_color=_env.background_color
		_sun.light_energy=0.
		_env.ambient_light_color=Color("aec8d2")
		_env.ambient_light_energy=lerpf(.58,.35 if _torch_on else .47,_deep)
		_bulb.visible=false


func _light_street(delta:float, power:float) -> void:
	var station=walk.blocks.get(Atlas.key_of(Relief.START+Street.STOP))
	if station and station.streets._roof:
		station.streets._roof.set_shader_parameter("board_power",power)
	if power<.015:
		for lamp in _street:lamp.hide()
		for porch in _porches:porch.hide()
		_next_street=0.
		return
	for lamp in _street:lamp.light_energy=16.*power
	for porch in _porches:porch.light_energy=3.8*power
	_next_street-=delta
	if _next_street>0.:return
	_next_street=.28
	var entries:Array[Vector3]=[]
	var targets:Array[Vector3]=[]
	for patch in walk.blocks.values():
		for source:Vector3 in patch.streets._street_lights:
			var p:Vector3=patch.position+source
			if hero.position.distance_squared_to(p)<1600.:targets.append(p)
		for sign: Node3D in patch._signs.values():
			if not sign.visible:continue
			var at := sign.global_transform*Vector3(0,-.94,1.24)
			if hero.position.distance_squared_to(at)<900.:entries.append(at)
	_place_lamps(_porches,entries)
	_place_lamps(_street,targets)


func _place_lamps(lamps: Array[SpotLight3D],targets: Array[Vector3]) -> void:
	targets.sort_custom(func(a,b):return hero.position.distance_squared_to(a)<hero.position.distance_squared_to(b))
	for i in lamps.size():
		lamps[i].visible=i<targets.size()
		if i<targets.size():
			lamps[i].position=targets[i]
			lamps[i].reset_physics_interpolation()


## 해는 동쪽에서 떠서 남쪽을 지나 서쪽으로 진다. 빛이 꺼진 순간에만 달로 바꿔 그림자가 튀지 않는다
func _aim(h: float, sunny: bool) -> void:
	if sunny:
		var along := (h - Weather.DAWN) / (Weather.DUSK - Weather.DAWN)
		var turn := deg_to_rad(58.0 - 150.0 * along)
		var rise := deg_to_rad(20.0 + 36.0 * pow(maxf(sin(PI * along), 0.0), 1.3))
		_sun.basis = Basis.looking_at(-Vector3(cos(rise) * sin(turn), sin(rise), cos(rise) * cos(turn)))
	else:
		_sun.basis = _moon
	if sunny != _sunny:
		_sunny = sunny
		_sun.reset_physics_interpolation()


func _light_room(delta: float, power: float) -> void:
	var was := _bulb.visible
	_bulb.light_energy = 1.7 * power * _shelter
	_bulb.visible = _bulb.light_energy > 0.02
	if not _bulb.visible:
		return
	var spot := hero.position
	if is_instance_valid(s.current) and s.current.is_inside_tree():
		# 방은 5m 칸으로 나뉜다. 인물이 선 칸의 가운데에 등을 둔다.
		var role:String=s.current.entry.role
		var tint:=Color("ffcd94")
		if role in ["med","rescue","office","police"]:tint=Color("c9e6ff")
		elif role in ["barracks","arms","industrial","parts","tools"]:tint=Color("ddebd0")
		elif role in ["store","food"]:tint=Color("ffedc5")
		_bulb.light_color=_bulb.light_color.lerp(tint,1.-exp(-5.*delta))
		var cell: Vector3 = s.current.to_local(spot)
		cell.x = floorf(cell.x / 5.0) * 5.0 + 2.5
		cell.z = floorf(cell.z / 5.0) * 5.0 + 2.5
		spot = s.current.to_global(cell)
	spot.y = hero.position.y + 2.4
	_bulb.position = _bulb.position.lerp(spot, 1.0 - exp(-7.0 * delta)) if was else spot


## 운전할 때는 차의 전조등만 쓴다
func _carry_torch(on: bool) -> void:
	if on != _torch_on:
		_torch_on = on
		Cue.play(self, &"field/latch", hero.position, -3.0)
	_torch.visible = on and not hero.driving and hero.health.is_alive()
	_torch.position.y = hero.height * 0.84
	_torch.rotation.x=-lerpf(.2,.28,_shelter)
	_torch.spot_range=lerpf(17.,11.5,_deep)
	_torch.light_energy=lerpf(8.5,6.1,_deep)
	# 손과 벽 사이가 좁을 때 광원이 벽 건너편으로 넘어가지 않는다.
	if _torch.visible:
		var origin:Vector3=hero.global_position+Vector3.UP*_torch.position.y
		var delta:Vector3=hero.global_basis*Vector3(-.17,0,-.27)
		var ray:=PhysicsRayQueryParameters3D.create(origin,origin+delta,1,[hero.get_rid()])
		var hit:=hero.get_world_3d().direct_space_state.intersect_ray(ray)
		var factor:=1.0 if hit.is_empty() else clampf((origin.distance_to(hit.position)-.045)/delta.length(),0.,1.)
		_torch.position=Vector3(-.17*factor,_torch.position.y,-.27*factor)
		# 잘라 그리는 벽의 윗부분도 빛을 가린다. 낮은 소품은 그림자 맵에 맡긴다.
		var start:=_torch.global_position
		ray.from=start
		ray.to=start-hero.global_basis.z*_torch.spot_range
		var wall:=hero.get_world_3d().direct_space_state.intersect_ray(ray)
		if not wall.is_empty():_torch.spot_range=minf(_torch.spot_range,start.distance_to(wall.position)+1.15)


static func _mix(track: Array[float], i: int, f: float) -> float:
	return lerpf(track[i], track[i + 1], f)


static func _tone(track: Array[Color], i: int, f: float) -> Color:
	return track[i].lerp(track[i + 1], f)


# ------------------------------------------------------------------ 예고

func _warn(at: Vector3, flat: bool) -> Threat:
	var threat := Threat.new()
	threat.at = at
	# 화면 오른쪽 위에서 떨어지게 해서 어느 쪽을 보고 있어도 불빛이 화면을 가로지른다.
	var view := _camera.global_basis
	var ahead := (-view.z * Vector3(1, 0, 1)).normalized()
	threat.from = (Vector3.UP + view.x * 0.58 + ahead * 0.34).normalized()
	var radius := reach / EDGE
	threat.paint = _paint(&"mark")
	threat.paint.set_shader_parameter(&"fade", 0.0)
	threat.ring = MeshInstance3D.new()
	threat.ring.mesh = _disc(at, radius, 1.0, 0.17, flat)
	threat.ring.material_override = threat.paint
	threat.ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	threat.ring.visibility_range_end = SEEN
	add_child(threat.ring)
	threat.ring.position = at
	threat.ring.scale = Vector3.ONE * radius
	threat.shell = MeshInstance3D.new()
	threat.shell.mesh = _tracer
	threat.shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(threat.shell)
	threat.shell.basis = Basis(Quaternion(Vector3.UP, threat.from))
	threat.shell.position = at
	threat.shell.hide()
	return threat


func _drop_threat(index: int) -> void:
	var threat := _threats[index]
	_threats.remove_at(index)
	threat.ring.queue_free()
	threat.shell.queue_free()
	_pointer.queue_redraw()


func _step_threats(delta: float) -> void:
	for i in range(_threats.size() - 1, -1, -1):
		var threat := _threats[i]
		threat.age += delta
		if threat.age > EXPIRE:
			_drop_threat(i)
			continue
		var left := maxf(WARNING - threat.age, 0.0)
		var late := 1.0 - smoothstep(0.0, 1.8, left)
		threat.beat = fposmod(threat.beat + delta * lerpf(1.2, 5.5, late), 1.0)
		threat.turn += delta * lerpf(0.01, 0.07, late)
		threat.paint.set_shader_parameter(&"left", left / WARNING)
		threat.paint.set_shader_parameter(&"late", late)
		threat.paint.set_shader_parameter(&"pulse", 1.0 - threat.beat)
		threat.paint.set_shader_parameter(&"turn", threat.turn)
		threat.paint.set_shader_parameter(&"fade", smoothstep(0.0, 0.35, threat.age))
		if not threat.fired and threat.age > 1.1:
			# 먼 포성이 먼저 닿고 휘파람 소리가 뒤따른다.
			threat.fired = true
			var gun := Vector3(threat.from.x, 0.0, threat.from.z).normalized() * 300.0
			_boom(threat.at + gun, -7.0, 0.48)
			_flash = maxf(_flash, 0.08)
		threat.shell.visible = left > 0.0 and left < SHELL_TIME
		threat.shell.position = threat.at + threat.from * (left * SHELL_SPEED + SHELL_LENGTH * 0.5)
	if not _threats.is_empty():
		_pointer.queue_redraw()


func _announce(at: Vector3) -> void:
	var gap := (at - hero.position) * Vector3(1, 0, 1)
	var far := gap.length()
	if _note_wait > 0.0 and far > _note_gap * 0.7:
		return
	_note_wait = 2.6
	_note_gap = far
	var where := "이 자리에서 벗어나기"
	if far > reach:
		var turn := roundi(atan2(gap.z, gap.x) / (PI * 0.25))
		where = "%s %d m" % [COMPASS[posmod(turn, 8)], roundi(far / 5.0) * 5]
	s.note("공습경보   ·   " + where)


## 화면 밖이거나 위층에서 보이지 않는 탄착점을 가리킨다. 가까워질수록 화살표가 늘고 빨리 뛴다
func _draw_pointers() -> void:
	var view := _pointer.get_viewport_rect().size
	for threat in _threats:
		var above := _shelter > 0.5 and hero.position.y > threat.at.y + 2.4
		if not above and not _camera.is_position_behind(threat.at):
			if Rect2(Vector2.ZERO, view).grow(-28.0).has_point(_camera.unproject_position(threat.at)):
				continue
		var gap := (threat.at - hero.position) * Vector3(1, 0, 1)
		var way := Vector2(gap.dot(_camera.global_basis.x), -gap.dot(_camera.global_basis.y)).normalized()
		if way.is_zero_approx():
			way = Vector2.UP
		var late := clampf(threat.age / WARNING, 0.0, 1.0)
		var tint := Color(1.0, 0.74, 0.24).lerp(Color(1.0, 0.22, 0.12), late)
		tint.a = lerpf(1.0, 0.45, smoothstep(60.0, 320.0, gap.length())) * (1.0 - 0.45 * threat.beat)
		# 아래쪽 안내 문구와 겹치지 않는 타원 위에 둔다.
		var edge := view * 0.5 + way * view * Vector2(0.42, 0.31)
		for k in 1 + mini(int(late * 3.0), 2):
			var tip := edge + way * (15.0 * k - 6.0 * threat.beat)
			_pointer.draw_colored_polygon(_chevron(tip - way * 1.5, way, 16.5), Color(0.05, 0.03, 0.02, tint.a * 0.8))
			_pointer.draw_colored_polygon(_chevron(tip, way, 12.5), tint)


static func _chevron(tip: Vector2, way: Vector2, size: float) -> PackedVector2Array:
	var across := way.orthogonal() * size
	var back := tip - way * size * 0.55
	return PackedVector2Array([tip + way * size, back + across, tip, back - across])


# ------------------------------------------------------------------ 탄착

func _burst(at: Vector3, flat: bool) -> Crater:
	var crater := Crater.new()
	crater.at = at
	crater.burn = _random.randf_range(24.0, 34.0)
	crater.phase = _random.randf() * TAU
	crater.root = Node3D.new()
	add_child(crater.root)
	crater.root.position = at
	var size := reach / 12.0
	_add_scorch(crater, flat)
	_add_flash(crater, flat)
	_add_soil(crater, size)
	_add_smoke(crater, size)
	_add_clods(crater, size, flat)
	_add_fire(crater, size, flat)
	crater.light = OmniLight3D.new()
	crater.light.position.y = 1.5
	crater.light.light_specular = 0.3
	crater.light.omni_attenuation = 1.1
	crater.light.omni_range = reach * 1.9
	crater.light.light_energy = 0.0
	crater.root.add_child(crater.light)
	return crater


func _add_scorch(crater: Crater, flat: bool) -> void:
	var radius := reach * 0.47
	var patch := MeshInstance3D.new()
	patch.mesh = _disc(crater.at, radius, 1.0, 0.11, flat, 0.021 * reach)
	patch.scale = Vector3.ONE * radius
	crater.scorch = _part(crater, patch, &"scorch")
	crater.scorch.set_shader_parameter(&"u_seed", _random.randf_range(0.0, 50.0))


## 기존 폭발의 지면 먼지와 섬광을 포탄 크기로 키워 쓴다
func _add_flash(crater: Crater, flat: bool) -> void:
	var radius := reach * 0.86
	var dust := MeshInstance3D.new()
	dust.mesh = _disc(crater.at, radius, 5.0, 0.2, flat)
	dust.scale = Vector3.ONE * radius / 5.0
	_part(crater, dust, &"ring").set_shader_parameter(&"u_seed", _random.randf_range(0.0, 50.0))
	crater.brief.append(dust)
	var flash := MeshInstance3D.new()
	flash.mesh = _quad
	flash.position.y = 0.9
	flash.custom_aabb = AABB(Vector3(-7, -7, -7), Vector3(14, 14, 14))
	_part(crater, flash, &"flash").set_shader_parameter(&"u_seed", _random.randf_range(0.0, 50.0))
	crater.brief.append(flash)


func _add_soil(crater: Crater, size: float) -> void:
	var shape := _swarm(_quad, SOILS)
	for i in SOILS:
		# 앞의 열여덟은 곧게 솟는 기둥, 나머지는 낮게 퍼지는 흙줄기다.
		var up := _random.randf_range(10.0, 20.0)
		var out := _random.randf_range(0.2, 2.8)
		if i >= 18:
			up = _random.randf_range(5.0, 9.0)
			out = _random.randf_range(5.5, 9.5)
		shape.multimesh.set_instance_custom_data(i, Color(_random.randf_range(0.0, 0.09),
			_random.randf_range(1.6, 2.7), _random.randf(), _random.randf_range(0.5, 0.95) * size))
		shape.multimesh.set_instance_color(i, Color(_random.randf(), out * size / 20.0, up * size / 20.0, _random.randf()))
	_part(crater, shape, &"soil")
	crater.brief.append(shape)


func _add_smoke(crater: Crater, size: float) -> void:
	var shape := _swarm(_quad, BURST + WISPS)
	crater.smoke = shape.multimesh
	for i in BURST:
		var order := float(i) / (BURST - 1)
		_puff(crater.smoke, i, 0.04 + order * 0.55, _random.randf_range(3.6, 7.4), _random.randf_range(1.1, 1.9) * size,
			_random.randf_range(0.4, 2.4) * (1.0 - order * 0.5) * size, (2.2 + order * 8.0) * size, _random.randf_range(0.1, 0.5))
	for i in WISPS:
		# 잔연은 불이 붙은 뒤에 _step_craters에서 하나씩 띄운다.
		crater.smoke.set_instance_custom_data(BURST + i, Color(1.0e6, 1.0, 0.0, 0.0))
		crater.smoke.set_instance_color(BURST + i, Color(0, 0, 0, 0))
	_part(crater, shape, &"smoke").set_shader_parameter(&"wind", WIND)
	crater.lasting.append(shape)


## 연기 한 덩이. blast.gd의 SMOKE_CODE가 읽는 순서대로 담는다
func _puff(group: MultiMesh, index: int, birth: float, life: float, radius: float, out: float, rise: float, dust: float) -> void:
	group.set_instance_custom_data(index, Color(birth, life, _random.randf(), radius))
	group.set_instance_color(index, Color(_random.randf(), out / 8.0, rise / 8.0, dust))


func _add_clods(crater: Crater, size: float, flat: bool) -> void:
	var shape := _swarm(BoxMesh.new(), CLODS)
	for i in CLODS:
		var chunk := _random.randf_range(0.07, 0.17) if i % 6 else _random.randf_range(0.22, 0.36)
		shape.multimesh.set_instance_custom_data(i, Color(_random.randf_range(0.0, 0.05), _random.randf(),
			chunk * size, _random.randf_range(-13.0, 13.0)))
		shape.multimesh.set_instance_color(i, Color(_random.randf(), _random.randf_range(1.2, 6.5) * size / 20.0,
			_random.randf_range(6.0, 15.0) * size / 20.0, _random.randf() if i % 3 == 0 else 0.0))
	crater.clods = _part(crater, shape, &"clod")
	crater.clods.set_shader_parameter(&"slope", Vector2.ZERO if flat else _slope(crater.at))
	shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	crater.lasting.append(shape)


func _add_fire(crater: Crater, size: float, flat: bool) -> void:
	var shape := _swarm(_quad, FLAMES)
	for i in FLAMES:
		var way := Vector2.from_angle(_random.randf() * TAU) * sqrt(_random.randf()) * reach * 0.22
		var spot := Vector3(way.x, 0.0, way.y)
		if not flat:
			spot.y = _ground(crater.at + spot) - crater.at.y
		spot.y += 0.1
		shape.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, spot))
		shape.multimesh.set_instance_custom_data(i, Color(_random.randf_range(0.0, 0.45), 0.0, _random.randf(),
			_random.randf_range(0.8, 1.9) * size))
		shape.multimesh.set_instance_color(i, Color.WHITE)
	crater.fire = _part(crater, shape, &"fire")
	crater.lasting.append(shape)


func _remove_crater(index: int) -> void:
	_craters[index].root.queue_free()
	_craters.remove_at(index)


func _step_craters(delta: float) -> void:
	for i in range(_craters.size() - 1, -1, -1):
		var crater := _craters[i]
		var before := crater.age
		crater.age += delta
		var age := crater.age
		if age > SCAR:
			_remove_crater(i)
			continue
		if age > crater.burn + SETTLE:
			# 식은 자국만 남는다. 여기서부터는 거의 비용이 들지 않는다.
			if not crater.lasting.is_empty():
				for part in crater.lasting:
					part.queue_free()
				crater.lasting.clear()
				crater.light.hide()
				crater.scorch.set_shader_parameter(&"heat", 0.0)
			if age > SCAR - 10.0:
				crater.scorch.set_shader_parameter(&"fade", (SCAR - age) / 10.0)
			continue
		for k in 3:
			var due := 0.12 + 0.15 * k
			if before < due and age >= due:
				_rumble(crater.at, 0.55 / (k + 1))
		_set_age(crater.lasting, age)
		if not crater.brief.is_empty():
			_set_age(crater.brief, age)
			if age > 3.0:
				for part in crater.brief:
					part.queue_free()
				crater.brief.clear()
		var heat := smoothstep(0.3, 1.2, age) * (1.0 - smoothstep(crater.burn * 0.5, crater.burn, age))
		crater.fire.set_shader_parameter(&"heat", heat)
		crater.scorch.set_shader_parameter(&"heat", maxf(heat * 0.8, 1.0 - smoothstep(0.0, 3.0, age)))
		crater.clods.set_shader_parameter(&"sink", smoothstep(crater.burn, crater.burn + SETTLE, age))
		var flicker := 0.78 + 0.14 * sin(age * 11.0 + crater.phase) + 0.08 * sin(age * 23.7 + crater.phase * 2.0)
		crater.light.light_energy = 22.0 * exp(-age * 8.0) + 2.1 * heat * flicker
		crater.light.light_color = FLASH_GLOW.lerp(EMBER_GLOW, smoothstep(0.02, 0.4, age))
		crater.light.omni_range = lerpf(reach * 1.9, 8.0, smoothstep(0.25, 0.8, age))
		crater.light.visible = crater.light.light_energy > 0.02
		crater.wait -= delta
		if crater.wait <= 0.0 and age > 2.2 and age < crater.burn * 0.9:
			crater.wait = 0.58
			_puff(crater.smoke, BURST + crater.slot, age, _random.randf_range(3.8, 5.1), _random.randf_range(0.5, 0.9),
				_random.randf_range(0.1, 0.9), _random.randf_range(5.0, 8.5), _random.randf_range(0.2, 0.5))
			crater.slot = (crater.slot + 1) % WISPS


static func _set_age(parts: Array[GeometryInstance3D], age: float) -> void:
	for part in parts:
		(part.material_override as ShaderMaterial).set_shader_parameter(&"age", age)


## 땅을 타고 오는 흔들림. 카메라의 흔들림 설정을 끄면 함께 꺼진다
func _rumble(at: Vector3, strength: float) -> void:
	var force := clampf(1.2 - hero.position.distance_to(at) / 48.0, 0.0, 1.0) * strength
	if force > 0.02:
		_camera.jolt(Vector3(_random.randf_range(-1.0, 1.0), 1.0, _random.randf_range(-1.0, 1.0)), force)


## 첫 탄착에서 셰이더를 준비하느라 끊기지 않게, 시작할 때 땅 밑에 가려진 채로 한 벌을 그려 본다
func _rehearse() -> void:
	if _dry.is_empty():
		var at := hero.position + (hero.position - _camera.position).normalized() * 20.0
		var crater := _burst(at, true)
		var threat := _warn(at, true)
		threat.shell.show()
		_dry.assign([crater.root, threat.ring, threat.shell])
	_warm -= 1
	if _warm == 0:
		for part in _dry:
			part.queue_free()
		_dry.clear()


# ------------------------------------------------------------------ 모양

func _ground(p: Vector3) -> float:
	if walk.relief == null:
		return 0.0
	return walk.relief.altitude(walk.origin + Vector2(p.x, p.z))


## 높이를 비워 두었거나 땅보다 낮으면 지면에 맞춘다
func _settle(at: Vector3) -> Vector3:
	return Vector3(at.x, maxf(at.y, _ground(at)), at.z)


## 옥상처럼 지형보다 높은 탄착점은 경사를 따르지 않고 평평하게 그린다
func _raised(at: Vector3) -> bool:
	return at.y > _ground(at) + 1.0


func _slope(at: Vector3) -> Vector2:
	var x := Vector3(2, 0, 0)
	var z := Vector3(0, 0, 2)
	return Vector2(_ground(at + x) - _ground(at - x), _ground(at + z) - _ground(at - z)) * 0.25


## 지형을 따라 눕는 원판. 셰이더가 xz로 무늬를 그리도록 반지름을 unit으로 줄여 담으므로 노드를 radius/unit배로 키운다.
## rim은 안쪽 둔덕의 높이다
func _disc(at: Vector3, radius: float, unit: float, lift: float, flat: bool, rim := 0.0) -> ArrayMesh:
	var spots := PackedVector3Array()
	var normals := PackedVector3Array()
	var order := PackedInt32Array()
	for i in RINGS + 1:
		for j in SPOKES:
			var way := Vector2.from_angle(TAU * j / SPOKES) * (radius * i / RINGS)
			var spot := Vector3(way.x, 0.0, way.y)
			if not flat:
				spot.y = _ground(at + spot) - at.y
			spot.y += lift
			if i == 2:
				spot.y += rim * _random.randf_range(0.55, 1.25)
			spots.append(spot * (unit / radius))
	for i in RINGS + 1:
		for j in SPOKES:
			var out := spots[mini(i + 1, RINGS) * SPOKES + j] - spots[maxi(i - 1, 0) * SPOKES + j]
			var around := spots[i * SPOKES + (j + 1) % SPOKES] - spots[i * SPOKES + (j + SPOKES - 1) % SPOKES]
			var normal := around.cross(out)
			normals.append(normal.normalized() if normal.y > 0.00001 else Vector3.UP)
	for i in RINGS:
		for j in SPOKES:
			var a := i * SPOKES + j
			var b := i * SPOKES + (j + 1) % SPOKES
			for corner: int in [a, a + SPOKES, b + SPOKES, a, b + SPOKES, b]:
				order.append(corner)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _swarm(mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var group := MultiMesh.new()
	# 형식은 instance_count보다 먼저 정해야 한다.
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.use_colors = true
	group.use_custom_data = true
	group.mesh = mesh
	group.instance_count = count
	for i in count:
		group.set_instance_transform(i, Transform3D.IDENTITY)
	var shape := MultiMeshInstance3D.new()
	shape.multimesh = group
	# 정점은 셰이더가 옮기므로 원래 자리로 잘라 내지 않게 한다.
	shape.custom_aabb = AABB(Vector3(-20, -6, -20), Vector3(40, 30, 40))
	return shape


func _part(crater: Crater, shape: GeometryInstance3D, key: StringName) -> ShaderMaterial:
	var paint := _paint(key)
	shape.material_override = paint
	shape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shape.visibility_range_end = SEEN
	crater.root.add_child(shape)
	return paint


func _paint(key: StringName) -> ShaderMaterial:
	if not _shaders.has(key):
		var shader := Shader.new()
		shader.code = _source(key)
		_shaders[key] = shader
	var paint := ShaderMaterial.new()
	paint.shader = _shaders[key]
	paint.render_priority = ORDER[key]
	return paint


## 섬광과 연기는 blast.gd의 셰이더에서 크기와 시간, 바람만 바꾼다
static func _source(key: StringName) -> String:
	match key:
		&"mark":
			return _spatial("unshaded, shadows_disabled, depth_draw_never, cull_disabled", MARK_CODE)
		&"scorch":
			return _spatial("depth_draw_never, cull_disabled", Blast.NOISE_CODE + SCORCH_CODE)
		&"ring":
			return _spatial("depth_draw_never, cull_disabled", Blast.NOISE_CODE + Blast.RING_CODE + Blast.SCATTER_CODE)
		&"soil":
			return _spatial(BOARD, Blast.NOISE_CODE + SOIL_CODE + Blast.SCATTER_CODE)
		&"fire":
			return _spatial("unshaded, blend_add, " + BOARD, Blast.NOISE_CODE + FIRE_CODE)
		&"flash":
			var flash := Blast.FLASH_CODE.replace("mix(1.35, 2.2,", "mix(3.4, 5.6,")
			flash = flash.replace("exp(-age * 11.0) * (1.0 - smoothstep(0.12, 0.23, age))",
				"exp(-age * 7.0) * (1.0 - smoothstep(0.22, 0.40, age))")
			return _spatial("unshaded, blend_add, " + BOARD, Blast.NOISE_CODE + flash)
		&"smoke":
			var smoke := Blast.SMOKE_CODE.replace("exp(-t * 1.2));",
				"exp(-t * 0.5));\n\tpos.xz += wind * t * (0.3 + 0.7 * prog);")
			return _spatial(BOARD, "uniform vec2 wind = vec2(0.0);\n" + Blast.NOISE_CODE + smoke + Blast.SCATTER_CODE)
	return _spatial("cull_back", CLOD_CODE)


static func _spatial(modes: String, code: String) -> String:
	return "shader_type spatial;\nrender_mode " + modes + ";\n" + code


## 떨어지는 포탄의 불빛. 위쪽이 가는 꼬리다
func _build_tracer() -> void:
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	paint.albedo_color = Color(1.0, 0.72, 0.36, 0.9)
	_tracer.top_radius = 0.01
	_tracer.bottom_radius = 0.1
	_tracer.height = SHELL_LENGTH
	_tracer.radial_segments = 6
	_tracer.rings = 1
	_tracer.material = paint


# ------------------------------------------------------------------ 소리

func _build_sound() -> void:
	_siren = AudioStreamPlayer.new()
	_siren.stream = _clip(&"siren", SIREN)
	_siren.bus = &"SFX"
	add_child(_siren)
	_howl = AudioStreamPlayer3D.new()
	_howl.stream = _clip(&"whistle", WHISTLE)
	_howl.bus = &"SFX"
	_howl.unit_size = 36.0
	_howl.max_db = -10.0
	add_child(_howl)
	for i in 5:
		var speaker := AudioStreamPlayer3D.new()
		speaker.bus = &"SFX"
		speaker.unit_size = 30.0
		speaker.max_db = -12.0
		add_child(speaker)
		_booms.append(speaker)
	_watch = Timer.new()
	_watch.one_shot = true
	_watch.wait_time = 0.2
	_watch.timeout.connect(_hush.bind(true))
	add_child(_watch)


func _hush(quiet: bool) -> void:
	_hushed = quiet
	_siren.stream_paused = quiet
	_howl.stream_paused = quiet


static func _clip(key: StringName, partials: Array[Vector2]) -> AudioStreamWAV:
	if _clips.has(key):
		return _clips[key]
	var random := RandomNumberGenerator.new()
	random.seed = 1118
	var wave := PackedFloat32Array()
	wave.resize(SAMPLES)
	for partial in partials:
		var phase := random.randf() * TAU
		var pace := TAU * partial.x / RATE
		for n in SAMPLES:
			wave[n] += sin(phase + pace * n) * partial.y
	var peak := 0.001
	for value in wave:
		peak = maxf(peak, absf(value))
	var data := PackedByteArray()
	data.resize(SAMPLES * 2)
	for n in SAMPLES:
		data.encode_s16(n * 2, int(wave[n] / peak * 27000.0))
	var clip := AudioStreamWAV.new()
	clip.format = AudioStreamWAV.FORMAT_16_BITS
	clip.mix_rate = RATE
	clip.data = data
	clip.loop_mode = AudioStreamWAV.LOOP_FORWARD
	clip.loop_end = SAMPLES
	_clips[key] = clip
	return clip


## 공습경보는 5초 오르고 3초 내리는 파상음이다. 첫 오르막이 탄착까지의 5초와 겹친다.
## 실내와 탄착 직후에는 줄여서 가까운 총성과 발소리를 덮지 않는다
func _step_siren(delta: float) -> void:
	_duck = move_toward(_duck, 0.0, delta / 1.6)
	_hold = WAIL_HOLD if not _threats.is_empty() else maxf(_hold - delta, 0.0)
	_spin = move_toward(_spin, 1.0 if _hold > 0.0 else 0.0, delta / (1.4 if _hold > 0.0 else 4.0))
	if _spin <= 0.0:
		_wail = 0.0
		if _siren.playing:
			_siren.stop()
		return
	_wail += delta
	var beat := fposmod(_wail, 8.0)
	var wave := smoothstep(0.0, 5.0, beat) * (1.0 - smoothstep(5.0, 8.0, beat))
	_siren.pitch_scale = lerpf(0.35, 1.0, _spin) * lerpf(0.62, 1.06, wave)
	_siren.volume_db = lerpf(-44.0, -15.0, sqrt(_spin)) - 8.0 * _shelter - 9.0 * _duck \
		- 10.0 * smoothstep(150.0, 700.0, _siren_far)
	if not _siren.playing:
		_siren.play()


## 가장 먼저 떨어질 포탄을 따라가며 점점 낮고 커지는 소리. 탄착과 함께 끊긴다
func _step_howl() -> void:
	var next: Threat = null
	for threat in _threats:
		if threat.age < WARNING + 0.5 and (next == null or threat.age > next.age):
			next = threat
	if next == null or WARNING - next.age > HOWL:
		if _howl.playing:
			_howl.stop()
		return
	var left := maxf(WARNING - next.age, 0.0)
	_howl.position = next.at + next.from * (4.0 + left * 34.0)
	_howl.pitch_scale = lerpf(0.72, 1.55, left / HOWL)
	_howl.volume_db = lerpf(-5.0, -32.0, pow(left / HOWL, 0.7)) - 5.0 * _shelter
	if not _howl.playing:
		_howl.play()


func _breathe(hour: float) -> void:
	var h := fposmod(hour, 24.0)
	var track := "outdoor"
	if _shelter > 0.5:
		track = "indoor"
	elif h < Weather.DAWN or h > 19.0:
		track = "wind"
	if track != _air_track:
		_air_track = track
		s.field.sound.play_ambience(track, 2.5)


func _later(wait: float, event: StringName, at: Vector3, gain: float) -> void:
	_cues.append({"wait": wait, "event": event, "at": at, "gain": gain})


func _step_cues(delta: float) -> void:
	for i in range(_cues.size() - 1, -1, -1):
		var cue := _cues[i]
		cue.wait -= delta
		if cue.wait > 0.0:
			continue
		_cues.remove_at(i)
		if cue.event == &"boom":
			_boom(cue.at, cue.gain, 0.62)
		else:
			Cue.play(self, cue.event, cue.at, cue.gain)


## 기존 폭음을 낮게 늘인 울림. 여러 발이 이어져도 겹침 한도에 걸려 사라지지 않게 따로 낸다
func _boom(at: Vector3, gain: float, pitch: float) -> void:
	var voice: Dictionary = s.field.sound.pick(&"combat/blast", gain)
	if voice.is_empty():
		return
	var speaker := _booms[_next_boom]
	_next_boom = (_next_boom + 1) % _booms.size()
	speaker.stream = voice.stream
	speaker.volume_db = voice.volume_db
	speaker.pitch_scale = voice.pitch * pitch
	speaker.position = at
	speaker.play()
