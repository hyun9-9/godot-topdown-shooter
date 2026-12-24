extends Node
## 하루의 빛과 날씨. 세계 시계와 시드로만 정하므로 저장본을 불러오거나 시간을 건너뛰어도 같은 하늘이 이어진다.
##
## 처음 30초는 장면에 원래 있던 푸른 저녁을 그대로 둔다. 환경은 사본만 고치고 조명은 원래 값을 기억해 두었다가
## 이 노드가 트리를 떠날 때 모두 되돌린다. 소리는 내지 않는다. 천둥은 thunder를 받은 쪽에서 재생한다.

## 번개가 친 뒤 소리가 닿는 순간. 가까울수록 세고(0.35~1) 빨리 닿는다
signal thunder(strength: float)

## 하루의 길이(초)와 시계가 0일 때의 시각. 1분이 한 시간이다
const DAY := 1440.0
const FIRST_HOUR := 19.2
## 원래 조명을 그대로 두는 시간과, 이어서 하루의 빛으로 넘어가는 시간 (초)
const HOLD := 30.0
const SETTLE := 45.0
## 날씨 하나가 이어지는 시간과 다음 날씨로 바뀌는 시간 (초)
const SPELL := 120.0
const TURN := 36.0
## 이보다 센 비에서만 번개가 친다. 한 구간에 많아야 한 번이라 연달아 번쩍이지 않는다
const STORM := 0.72
const STRIKE_GAP := 12.0
## 해가 뜨고 지는 시각. 이때 주광이 거의 꺼져 있어서 방향을 바꿔도 그림자가 튀지 않는다
const DAWN := 5.4
const DUSK := 18.6

## 아래 표는 모두 HOURS와 같은 순서다
const HOURS: Array[float] = [0.0, 4.2, 5.4, 6.3, 7.6, 10.0, 13.0, 16.0, 17.5, 18.25, 18.6, 19.2, 20.6, 24.0]
## 장면이 원래 가진 색의 몫. 1이면 푸른 저녁의 색을 쓴다
const OWN: Array[float] = [1.0, 1.0, 0.35, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.1, 0.5, 1.0, 1.0, 1.0]
## 밤 주광의 세기. 원래 주광에 곱한다
const MOON: Array[float] = [0.76, 0.72, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.84, 0.76]
## 햇빛의 세기. 한낮이 1이다
const SUN: Array[float] = [0.0, 0.0, 0.0, 0.4, 0.74, 0.95, 1.0, 0.95, 0.88, 0.42, 0.0, 0.0, 0.0, 0.0]
## 주변광의 세기. 밤에는 원래 값에, 낮에는 한낮 값에 곱한다
const NIGHT_FILL: Array[float] = [0.88, 0.88, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.92, 0.88]
const DAY_FILL: Array[float] = [0.8, 0.8, 0.86, 0.9, 0.94, 0.98, 1.0, 0.96, 0.86, 0.82, 0.84, 0.86, 0.8, 0.8]
const LAMP: Array[float] = [1.0, 1.0, 1.0, 0.6, 0.15, 0.0, 0.0, 0.0, 0.3, 0.85, 1.0, 1.0, 1.0, 1.0]
const SUNLIGHT: Array[Color] = [
	Color(1.0, 0.62, 0.50),
	Color(1.0, 0.62, 0.50),
	Color(1.0, 0.62, 0.50),
	Color(1.0, 0.72, 0.56),
	Color(1.0, 0.86, 0.70),
	Color(1.0, 0.945, 0.85),
	Color(1.0, 0.965, 0.90),
	Color(1.0, 0.90, 0.76),
	Color(1.0, 0.73, 0.45),
	Color(1.0, 0.55, 0.38),
	Color(0.95, 0.48, 0.42),
	Color(1.0, 0.62, 0.50),
	Color(1.0, 0.62, 0.50),
	Color(1.0, 0.62, 0.50),
]
const AIR: Array[Color] = [
	Color(0.42, 0.52, 0.78),
	Color(0.42, 0.52, 0.78),
	Color(0.60, 0.64, 0.84),
	Color(0.78, 0.74, 0.82),
	Color(0.80, 0.82, 0.90),
	Color(0.80, 0.87, 0.96),
	Color(0.82, 0.88, 0.96),
	Color(0.83, 0.85, 0.89),
	Color(0.82, 0.74, 0.74),
	Color(0.70, 0.62, 0.74),
	Color(0.56, 0.58, 0.78),
	Color(0.42, 0.52, 0.78),
	Color(0.42, 0.52, 0.78),
	Color(0.42, 0.52, 0.78),
]
const SKY: Array[Color] = [
	Color(0.05, 0.07, 0.13),
	Color(0.05, 0.07, 0.13),
	Color(0.30, 0.33, 0.46),
	Color(0.66, 0.60, 0.64),
	Color(0.68, 0.72, 0.77),
	Color(0.62, 0.74, 0.85),
	Color(0.62, 0.76, 0.88),
	Color(0.68, 0.75, 0.81),
	Color(0.82, 0.66, 0.52),
	Color(0.58, 0.44, 0.48),
	Color(0.26, 0.26, 0.38),
	Color(0.10, 0.14, 0.24),
	Color(0.05, 0.07, 0.13),
	Color(0.05, 0.07, 0.13),
]
const NIGHT_KEY := Color(0.62, 0.74, 1.0)
const NIGHT_AIR := Color(0.38, 0.50, 0.80)
const NIGHT_SKY := Color(0.05, 0.07, 0.13)
const GREY_SUN := Color(0.86, 0.90, 0.96)
const GREY_AIR := Color(0.76, 0.81, 0.87)
const GREY_SKY := Color(0.56, 0.61, 0.66)

const DROPS := 2400
const SPLASHES := 420
## 세 겹이 함께 쓰는 앞부분. 103동과 상가 안쪽에는 비도 물기도 그리지 않는다.
const HEAD := """shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 center;
uniform float ground;
uniform float roof;
uniform float amount;
uniform vec4 tint : source_color;
const vec4 HOUSE = vec4(-13.2, -24.0, 13.2, -14.45);
const vec4 DECK = vec4(-6.8, -23.3, 6.8, -14.7);
const vec4 SHOPS = vec4(-21.4, -11.3, -14.85, 11.3);

float within(vec2 p, vec4 r) {
	vec2 a = step(r.xy, p) * step(p, r.zw);
	return a.x * a.y;
}

// 옥상에서는 옥상 바닥만, 땅에서는 건물 바깥만 젖는다.
float outdoors(vec2 p) {
	return roof > 0.5 ? within(p, DECK) : (1.0 - within(p, HOUSE)) * (1.0 - within(p, SHOPS));
}

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
"""
## 빗줄기. 자리를 세계 좌표로 되감아서 카메라가 움직여도 비가 따라오지 않는다.
const RAIN := """
uniform vec2 slant;
varying float fade;
const vec3 BOX = vec3(34.0, 13.0, 34.0);

void vertex() {
	float fall = fract(VERTEX.y + TIME * mix(0.78, 1.06, UV2.y));
	vec2 spot = center.xz + (fract(VERTEX.xz - center.xz / BOX.xz) - 0.5) * BOX.xz;
	float housed = within(spot, HOUSE);
	float shut = max(housed * (1.0 - roof), within(spot, SHOPS));
	float high = (1.0 - fall) * BOX.y;
	float base = ground - roof * (1.0 - housed) * 8.0;
	vec3 low = vec3(spot.x - slant.x * high, base + high, spot.y - slant.y * high);
	vec3 top = low + vec3(-slant.x, 1.0, -slant.y) * mix(0.40, 0.76, UV2.y);
	vec3 a = (VIEW_MATRIX * vec4(top, 1.0)).xyz;
	vec3 b = (VIEW_MATRIX * vec4(low, 1.0)).xyz;
	float depth = -0.5 * (a.z + b.z);
	fade = smoothstep(UV2.x, UV2.x + 0.08, amount) * (1.0 - shut);
	fade *= smoothstep(3.0, 7.0, depth) * smoothstep(0.0, 0.08, fall);
	// 어느 거리에서나 화면에서 같은 굵기로 보인다.
	vec2 way = b.xy / max(-b.z, 0.1) - a.xy / max(-a.z, 0.1);
	vec2 side = normalize(vec2(-way.y, way.x) + vec2(0.000001, 0.0));
	vec3 at = mix(a, b, UV.y);
	at.xy += side * (UV.x - 0.5) * depth * 0.0011;
	VERTEX = fade > 0.004 ? at : vec3(0.0, 0.0, 10.0);
}

void fragment() {
	ALBEDO = tint.rgb;
	ALPHA = tint.a * fade * UV.y * (1.0 - 0.6 * abs(UV.x * 2.0 - 1.0));
}
"""
## 바닥에 튀는 물방울. 한 번 퍼질 때마다 다른 자리로 옮긴다.
const RINGS := """
varying float fade;
varying float life;
const vec2 AREA = vec2(30.0, 30.0);

void vertex() {
	float beat = TIME * mix(1.7, 2.5, UV2.y) + VERTEX.y * 9.0;
	float turn = mod(floor(beat), 509.0);
	life = fract(beat);
	vec2 cell = VERTEX.xz + vec2(grain(vec2(turn, UV2.y * 91.0)), grain(vec2(UV2.y * 57.0, turn)));
	vec2 spot = center.xz + (fract(cell - center.xz / AREA) - 0.5) * AREA;
	fade = smoothstep(UV2.x, UV2.x + 0.08, amount) * outdoors(spot);
	vec2 reach = (UV * 2.0 - 1.0) * mix(0.04, 0.17, life) * mix(0.7, 1.2, UV2.y);
	vec3 world = vec3(spot.x + reach.x, ground + 0.075, spot.y + reach.y);
	VERTEX = fade > 0.004 ? (VIEW_MATRIX * vec4(world, 1.0)).xyz : vec3(0.0, 0.0, 10.0);
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float ring = smoothstep(0.55, 0.80, r) * (1.0 - smoothstep(0.84, 1.0, r));
	float drop = (1.0 - smoothstep(0.0, 0.4, r)) * max(0.0, 1.0 - life * 4.0);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * fade * (ring * (1.0 - life) + drop);
}
"""
## 젖은 바닥. 전체를 조금 어둡게 하고 얕은 웅덩이에 하늘색을 비춘다.
const FILM := """
varying vec2 spot;

float swell(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float near = mix(grain(i), grain(i + vec2(1.0, 0.0)), f.x);
	float far = mix(grain(i + vec2(0.0, 1.0)), grain(i + vec2(1.0, 1.0)), f.x);
	return mix(near, far, f.y);
}

void vertex() {
	vec3 world = vec3(VERTEX.x + center.x, ground + 0.06, VERTEX.z + center.z);
	spot = world.xz;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}

void fragment() {
	float shape = swell(spot * 0.42) * 0.66 + swell(spot * 1.63 + 9.0) * 0.34;
	float pool = smoothstep(0.74 - 0.20 * amount, 0.84 - 0.18 * amount, shape);
	float ripple = swell(spot * 6.5 + vec2(TIME * 0.9, -TIME * 0.7));
	float edge = 1.0 - smoothstep(16.0, 21.0, distance(spot, center.xz));
	ALBEDO = mix(vec3(0.012, 0.016, 0.024), tint.rgb, pool * (0.55 + 0.35 * ripple));
	ALPHA = amount * outdoors(spot) * edge * mix(0.18, 0.36, pool);
}
"""

## 바깥의 비와 바람 (0~1). 인물이 실내에 있어도 바깥의 값이다
var rain := 0.0
var wind := 0.0

var _camera: Camera3D
## 원래 환경과 이 노드가 고치는 사본. 카메라는 맵보다 오래 남으므로 환경을 카메라에서 얻었을 때만 되돌려 준다
var _on_camera := false
var _world: WorldEnvironment
var _given: Environment
var _env: Environment
var _key: DirectionalLight3D
var _lamps: Array[Light3D] = []
var _lamp_energy := PackedFloat32Array()
## 되돌릴 조명의 원래 값
var _kept: Array[Dictionary] = []

var _key_basis := Basis.IDENTITY
var _key_color := Color.WHITE
var _key_energy := 0.0
var _key_opacity := 1.0
var _sun_peak := 1.0
var _air_color := Color.WHITE
var _air_energy := 0.0
var _air_peak := 0.46
var _air_tinted := false
var _back_color := Color.BLACK
var _back_energy := 1.0
var _fogged := false
var _fog_color := Color.WHITE
var _fog_density := 0.0

var _seconds := 0.0
var _seed := 0
var _fresh := true
var _due := 0.0
## x 비, y 바람, z 안개, w 구름
var _sky := Vector4.ZERO
var _bearing := 0.0
var _sunny := false
var _key_now := 0.0
var _air_now := 0.0
var _flash := 0.0
var _clapped := -1
## 화면에 그리는 비, 바닥의 물기, 실내에 들어온 정도
var _shown := 0.0
var _wet := 0.0
var _shelter := 0.0
var _floor := 0.0

var _headless := false
var _paints: Array[ShaderMaterial] = []
var _streaks: MeshInstance3D
var _rings: MeshInstance3D
var _film: MeshInstance3D
var _drop_tint := Color.WHITE
var _pool_tint := Color.WHITE
## 셰이더를 시작할 때 미리 준비해서 첫 비가 내릴 때 화면이 끊기지 않게 한다
var _warm := 12


## 맵이 다 준비된 다음에 한 번 부른다. 다시 부르면 이전 조명을 되돌리고 새로 기억한다
func setup(lot: Node3D, camera: Camera3D) -> void:
	restore()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_headless = DisplayServer.get_name() == "headless"
	_camera = camera
	_keep_environment(lot, camera)
	_keep_lights(lot)
	_fresh = true
	if not _headless and _paints.is_empty():
		_build()


## 물리 틱마다 부른다. seconds는 세계 시계, at은 인물의 발밑, indoors는 지붕 아래에 있는지다
func update(seconds: float, seed_value: int, at: Vector3, indoors: bool, delta: float) -> void:
	var step := seconds - _seconds
	var jumped := _fresh or seed_value != _seed or absf(step) > 2.0
	_seconds = seconds
	_seed = seed_value
	_fresh = false
	if jumped:
		_bearing = _roll(0, 8) * TAU
		_clapped = -1
	_shelter = move_toward(_shelter, 1.0 if indoors else 0.0, delta * 1.4)
	_due -= delta
	var relit := jumped or _due <= 0.0
	if relit:
		_due = 0.5 if _headless else 0.1
		_sky = _sky_at(seconds)
		rain = clampf(_sky.x * (0.92 + 0.08 * sin(seconds * 0.21 + _bearing)), 0.0, 1.0)
		wind = clampf(_sky.y * (0.88 + 0.12 * sin(seconds * 0.37 + _bearing)), 0.0, 1.0)
	if jumped:
		_shelter = 1.0 if indoors else 0.0
		_shown = 0.0 if indoors else rain
		_wet = maxf(rain, _sky_at(seconds - 60.0).x * 0.8)
	_shown = move_toward(_shown, 0.0 if indoors else rain, delta * 1.6)
	_wet = move_toward(_wet, minf(rain * 1.25, 1.0), delta * (0.045 if rain > _wet else 0.01))
	var before := _flash
	_strike(seconds, 0.0 if jumped else step)
	if relit:
		_relight()
	if relit or _flash > 0.0 or before > 0.0:
		_glow()
	_show_rain(at, indoors)


## 지금 시각 (0~23)
func hour() -> int:
	return floori(_hour_at(_seconds)) % 24


## 환경과 조명을 원래대로 돌려놓는다. 트리를 떠날 때 저절로 부른다
func restore() -> void:
	if is_instance_valid(_world):
		_world.environment = _given
	elif _on_camera and is_instance_valid(_camera):
		_camera.environment = _given
	_on_camera = false
	for kept: Dictionary in _kept:
		if not is_instance_valid(kept.light):
			continue
		var light: Light3D = kept.light
		light.light_energy = kept.energy
		light.light_color = kept.color
		light.shadow_opacity = kept.opacity
		light.basis = kept.basis
		if light.is_inside_tree():
			light.reset_physics_interpolation()
	_kept.clear()
	_lamps.clear()
	_lamp_energy.clear()
	_world = null
	_given = null
	_env = null
	_key = null
	_sunny = false


func _exit_tree() -> void:
	restore()


func _hour_at(seconds: float) -> float:
	return fposmod(FIRST_HOUR + seconds * 24.0 / DAY, 24.0)


## 시드와 번호가 같으면 늘 같은 0~1의 값
func _roll(index: int, salt: int) -> float:
	return float(hash([_seed, index, salt]) & 0xffffff) / 16777216.0


func _sky_at(seconds: float) -> Vector4:
	var index := floori(seconds / SPELL)
	var into := seconds - index * SPELL
	var now := _spell(index)
	if into >= TURN:
		return now
	return _spell(index - 1).lerp(now, smoothstep(0.0, TURN, into))


## 날씨 하나. 첫 구간은 늘 맑고, 2~6분 사이에 한 번은 반드시 비가 온다. 새벽에는 안개가 잦다
func _spell(index: int) -> Vector4:
	if index <= 0:
		return Vector4(0.0, 0.16, 0.0, 0.0)
	var pick := _roll(index, 1)
	var much := _roll(index, 2)
	var breeze := 0.10 + 0.20 * _roll(index, 3)
	var starts := _hour_at(index * SPELL)
	if index == 1 + floori(_roll(0, 7) * 3.0):
		pick = 0.76 + 0.24 * pick
	elif starts > 4.0 and starts < 6.0 and pick < 0.62:
		pick = 0.55
	if pick < 0.36:
		return Vector4(0.0, breeze, 0.0, 0.14 * much)
	if pick < 0.50:
		return Vector4(0.0, breeze + 0.14, 0.05, 0.42 + 0.36 * much)
	if pick < 0.62:
		return Vector4(0.0, 0.04 + 0.06 * much, 0.6 + 0.4 * much, 0.5)
	if pick < 0.76:
		return Vector4(0.2 + 0.18 * much, breeze + 0.08, 0.2, 0.62)
	if pick < 0.90:
		return Vector4(0.48 + 0.2 * much, 0.36 + 0.2 * much, 0.18, 0.82)
	return Vector4(0.86 + 0.14 * much, 0.7 + 0.3 * much, 0.15, 1.0)


## 먼 번개는 주광을 한 번 부드럽게 들어 올렸다가 가라앉힌다. step이 0이면 소리는 알리지 않는다
func _strike(seconds: float, step: float) -> void:
	_flash = 0.0
	if rain < STORM:
		return
	var window := floori(seconds / STRIKE_GAP)
	for n: int in [window - 1, window]:
		if _roll(n, 11) > 0.5:
			continue
		var strength := 0.35 + 0.65 * _roll(n, 12)
		var struck := (n + 0.12 + 0.5 * _roll(n, 13)) * STRIKE_GAP
		var since := seconds - struck
		if since > 0.0 and since < 2.5:
			var pulse := smoothstep(0.0, 0.12, since) * exp(-3.0 * since) * strength
			_flash = maxf(_flash, pulse * (1.0 - _shelter))
		var clap := struck + 0.5 + 2.7 * (1.0 - strength)
		if step > 0.0 and clap > seconds - step and clap <= seconds and n != _clapped:
			_clapped = n
			thunder.emit(strength)


func _keep_environment(lot: Node3D, camera: Camera3D) -> void:
	if camera != null and camera.environment != null:
		_on_camera = true
		_given = camera.environment
	else:
		for node: Node in lot.find_children("*", "WorldEnvironment", true, false):
			var place := node as WorldEnvironment
			if place.environment != null:
				_world = place
				_given = place.environment
				break
	if _given == null:
		return
	# 장면 파일의 환경은 다른 장면과 함께 쓰므로 사본을 고친다.
	_env = _given.duplicate() as Environment
	_air_color = _env.ambient_light_color
	_air_energy = _env.ambient_light_energy
	_air_tinted = _env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR
	_back_color = _env.background_color
	_back_energy = _env.background_energy_multiplier
	_fogged = _env.fog_enabled
	if not _fogged:
		# 안개를 도중에 켜면 셰이더를 다시 준비하느라 끊긴다. 처음부터 켜고 농도만 0으로 둔다.
		_env.fog_enabled = true
		_env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
		_env.fog_density = 0.0
		_env.fog_height_density = 0.0
		_env.fog_aerial_perspective = 0.0
		_env.fog_sun_scatter = 0.0
		_env.fog_sky_affect = 0.0
		_env.fog_light_energy = 1.0
	_fog_color = _env.fog_light_color
	_fog_density = _env.fog_density
	if _world != null:
		_world.environment = _env
	else:
		camera.environment = _env


func _keep_lights(lot: Node3D) -> void:
	var others: Array[DirectionalLight3D] = []
	for node: Node in lot.find_children("*", "DirectionalLight3D", true, false):
		var light := node as DirectionalLight3D
		others.append(light)
		if _key == null or _rank(light) > _rank(_key):
			_key = light
	for light: DirectionalLight3D in others:
		_keep(light)
		if light != _key:
			_add_lamp(light)
	# 총구 화염과 가판대, 실내 등은 건드리지 않는다. 주차장 원본과 남쪽 거리의 등만 해가 뜨면 어두워진다.
	for child: Node in lot.get_children():
		var script: Script = child.get_script()
		var street := script != null and script.resource_path.ends_with("/overworld.gd")
		if child.name != &"Courtyard" and not street:
			continue
		for node: Node in child.find_children("*", "Light3D", true, false):
			if not node is DirectionalLight3D:
				var lamp := node as Light3D
				_keep(lamp)
				_add_lamp(lamp)
	# 원래 장면의 밝기와 노출을 기준으로, 한낮이 푸른 저녁보다 늘 확실히 밝게 한다.
	var unit := 1.0
	if _env != null:
		unit = 1.0 / clampf(_env.tonemap_exposure, 0.25, 4.0)
	_air_peak = clampf(_air_energy * _air_color.get_luminance() * 1.35, 0.46 * unit, 0.8 * unit)
	if _key == null:
		return
	_key_basis = _key.basis
	_key_color = _key.light_color
	_key_energy = _key.light_energy
	_key_opacity = _key.shadow_opacity
	_sun_peak = clampf(_key_energy * _key_color.get_luminance() * 1.5, 1.02 * unit, 1.6 * unit)


func _rank(light: DirectionalLight3D) -> float:
	return light.light_energy + (10.0 if light.shadow_enabled else 0.0) + (100.0 if light.visible else 0.0)


func _keep(light: Light3D) -> void:
	_kept.append({
		"light": light,
		"energy": light.light_energy,
		"color": light.light_color,
		"opacity": light.shadow_opacity,
		"basis": light.basis,
	})


func _add_lamp(light: Light3D) -> void:
	_lamps.append(light)
	_lamp_energy.append(light.light_energy)


func _mix(track: Array[float], i: int, f: float) -> float:
	return lerpf(track[i], track[i + 1], f)


func _tone(track: Array[Color], i: int, f: float) -> Color:
	return track[i].lerp(track[i + 1], f)


func _relight() -> void:
	var h := _hour_at(_seconds)
	var i := 0
	while i < HOURS.size() - 2 and h >= HOURS[i + 1]:
		i += 1
	var f := smoothstep(HOURS[i], HOURS[i + 1], h)
	var blend := smoothstep(HOLD, HOLD + SETTLE, _seconds)
	var own := _mix(OWN, i, f)
	var day := 1.0 - own
	var moon := _mix(MOON, i, f)
	var sun := _mix(SUN, i, f)
	var dark := own * (1.0 - smoothstep(0.8, 1.0, moon))
	var cloud := _sky.w
	# 해가 높을수록 안개가 걷힌다.
	var mist := _sky.z * (1.0 - 0.6 * sun)
	var air := _air_color.lerp(NIGHT_AIR, 0.25 * dark).lerp(_tone(AIR, i, f), day)
	air = air.lerp(GREY_AIR, 0.45 * cloud * day)
	var back := _back_color.lerp(NIGHT_SKY, 0.3 * dark).lerp(_tone(SKY, i, f), day)
	back = back.lerp(GREY_SKY, 0.7 * cloud * day)
	var haze := back.lerp(air, 0.28)
	back = back.lerp(haze, 0.6 * mist)
	if is_instance_valid(_key):
		var sunny := h > DAWN and h < DUSK
		var energy := moon * _key_energy * (1.0 - 0.2 * cloud)
		var tone := _key_color.lerp(NIGHT_KEY, 0.3 * dark)
		if sunny:
			energy = sun * _sun_peak * (1.0 - 0.6 * cloud) * (1.0 - 0.71 * _shelter)
			tone = _tone(SUNLIGHT, i, f).lerp(GREY_SUN, 0.6 * cloud)
		_key_now = lerpf(_key_energy, energy, blend)
		_key.light_color = _key_color.lerp(tone, blend)
		_key.shadow_opacity = _key_opacity * (1.0 - 0.45 * cloud * day * blend)
		_aim(h, sunny)
	if _env != null:
		# 실내는 원래 밝기에 맞춰 꾸몄으므로 밤에도 주변광을 줄이지 않는다.
		var night_fill := _air_energy * lerpf(_mix(NIGHT_FILL, i, f), 1.0, _shelter)
		var day_fill := _air_peak * _mix(DAY_FILL, i, f) * (1.0 + 0.08 * cloud) if _air_tinted else _air_energy
		_air_now = lerpf(_air_energy, own * night_fill + day * day_fill * (1.0 - 0.19 * _shelter), blend)
		if _air_tinted:
			_env.ambient_light_color = _air_color.lerp(air, blend)
		if _env.background_mode == Environment.BG_COLOR:
			_env.background_color = _back_color.lerp(back, blend)
		elif _env.background_mode == Environment.BG_SKY:
			_env.background_energy_multiplier = _back_energy * lerpf(1.0, 1.0 + 0.9 * day - 0.1 * dark, blend)
		if _env.fog_mode == Environment.FOG_MODE_EXPONENTIAL:
			var thick := (0.0145 * mist + 0.0035 * rain) * blend * (1.0 - 0.85 * _shelter)
			_env.fog_density = _fog_density + thick
		_env.fog_light_color = _fog_color.lerp(haze, blend * day) if _fogged else haze
	# 어두운 폭우에는 낮에도 등이 조금 켜진다.
	var lamp := lerpf(1.0, maxf(_mix(LAMP, i, f), 0.45 * cloud * cloud), blend)
	for n in _lamps.size():
		if is_instance_valid(_lamps[n]):
			var least := 0.06 if _lamps[n] is SpotLight3D else 0.5
			_lamps[n].light_energy = _lamp_energy[n] * lerpf(least, 1.0, lamp)
	_drop_tint = Color(0.52, 0.63, 0.80, 0.30).lerp(Color(0.86, 0.90, 0.95, 0.34), day)
	_pool_tint = back.lerp(air, 0.25 + 0.2 * day)


## 해는 동쪽에서 떠서 남쪽을 지나 서쪽으로 진다. 카메라와 같은 방향에서 비추지 않게 아침에는 낮게 지난다
func _aim(h: float, sunny: bool) -> void:
	if sunny:
		var along := (h - DAWN) / (DUSK - DAWN)
		var turn := deg_to_rad(58.0 - 150.0 * along)
		var rise := deg_to_rad(20.0 + 36.0 * pow(maxf(sin(PI * along), 0.0), 1.3))
		var toward := Vector3(cos(rise) * sin(turn), sin(rise), cos(rise) * cos(turn))
		_key.global_basis = Basis.looking_at(-toward, Vector3.UP)
	else:
		_key.basis = _key_basis
	if sunny != _sunny:
		_sunny = sunny
		_key.reset_physics_interpolation()


func _glow() -> void:
	if is_instance_valid(_key):
		_key.light_energy = _key_now + _flash * 0.3 * maxf(_key_energy, 0.4)
	if _env != null:
		_env.ambient_light_energy = _air_now * (1.0 + 0.1 * _flash)


func _show_rain(at: Vector3, indoors: bool) -> void:
	if _paints.is_empty():
		return
	# 연석이나 계단 한 칸으로는 바닥 높이를 바꾸지 않는다. 옥상에 올라서면 옥상 바닥에 비가 튄다.
	if not indoors and absf(at.y - _floor) > 0.6:
		_floor = at.y
	var damp := _wet * (1.0 - _shelter)
	var warming := _warm > 0
	_warm = maxi(_warm - 1, 0)
	_streaks.visible = warming or _shown > 0.004
	_rings.visible = _streaks.visible
	_film.visible = warming or damp > 0.01
	if not _streaks.visible and not _film.visible:
		return
	var center := at
	if is_instance_valid(_camera):
		center += (-_camera.global_basis.z * Vector3(1, 0, 1)).normalized() * 3.0
	var roof := 1.0 if _floor > 14.0 and absf(at.x) < 7.2 and at.z < -14.4 else 0.0
	for paint: ShaderMaterial in _paints:
		paint.set_shader_parameter(&"center", center)
		paint.set_shader_parameter(&"ground", _floor)
		paint.set_shader_parameter(&"roof", roof)
		paint.set_shader_parameter(&"amount", _shown)
		paint.set_shader_parameter(&"tint", _drop_tint)
	var way := Vector2.from_angle(_bearing + _seconds * 0.004)
	_paints[0].set_shader_parameter(&"slant", way * (0.03 + 0.30 * wind))
	_paints[2].set_shader_parameter(&"amount", damp)
	_paints[2].set_shader_parameter(&"tint", _pool_tint)


func _build() -> void:
	_streaks = _layer("Rain", _scatter(DROPS, 1), RAIN, 1)
	_rings = _layer("Splashes", _scatter(SPLASHES, 2), RINGS, 0)
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(44, 44)
	_film = _layer("WetGround", sheet, FILM, -1)


func _layer(title: String, mesh: Mesh, code: String, order: int) -> MeshInstance3D:
	var shader := Shader.new()
	shader.code = HEAD + code
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.render_priority = order
	_paints.append(paint)
	var layer := MeshInstance3D.new()
	layer.name = title
	layer.mesh = mesh
	layer.material_override = paint
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# 정점은 셰이더가 인물 주변으로 옮기므로 원래 자리로 잘라 내지 않게 한다.
	layer.custom_aabb = AABB(Vector3(-200, -60, -200), Vector3(400, 260, 500))
	add_child(layer)
	return layer


## 사각형마다 0~1의 자리와 나타나는 순서, 개성을 담는다. 움직임은 모두 셰이더가 계산한다
func _scatter(count: int, salt: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var spots := PackedVector3Array()
	var corners := PackedVector2Array()
	var quirks := PackedVector2Array()
	var order := PackedInt32Array()
	for n in count:
		var spot := Vector3(rng.randf(), rng.randf(), rng.randf())
		var quirk := Vector2(0.01 + 0.9 * float(n) / float(count), rng.randf())
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			spots.append(spot)
			corners.append(corner)
			quirks.append(quirk)
		for k: int in [0, 1, 2, 0, 2, 3]:
			order.append(n * 4 + k)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = spots
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = quirks
	arrays[Mesh.ARRAY_INDEX] = order
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
