shader_type spatial;
render_mode depth_draw_never, cull_disabled, skip_vertex_transform;

// 탄착의 연분진과 총구의 잔연. 빛을 받는 재질이라 밤과 정전에는 함께 어두워진다. 텍스처와 깊이 버퍼는 쓰지 않는다.
//   x축 = 처음 속도 (m/s)                      y축 = 시작 시각, 수명, 바닥까지의 깊이
//   z축 = 처음 반지름, 마지막 반지름, 늘어짐    원점 = 나온 자리 (월드)
//   INSTANCE_CUSTOM = 시드, 공기 저항, 뜨는 빠르기 (m/s)    COLOR = 선형 색, 짙기

uniform float clock = 0.0;

// 진행, 시드, 짙기, 늘어짐
varying flat vec4 v_info;
varying flat vec2 v_along;
varying vec2 v_p;

const vec2 DRIFT = vec2(0.20, 0.12);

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

void vertex() {
	vec3 way = MODEL_MATRIX[0].xyz;
	vec3 span = MODEL_MATRIX[1].xyz;
	vec3 form = MODEL_MATRIX[2].xyz;
	vec3 pos = MODEL_MATRIX[3].xyz;
	float t = clock - span.x;
	float prog = clamp(t / max(span.y, 0.001), 0.0, 1.0);

	// 뿜어져 나오다 공기에 막혀 곧 멈추고, 그 뒤로는 부풀며 천천히 흐른다
	float drag = max(INSTANCE_CUSTOM.y, 0.1);
	float held = exp(-drag * max(t, 0.0));
	float radius = mix(form.x, form.y, sqrt(prog));
	float ground = pos.y - span.z;
	pos += way * (1.0 - held) / drag;
	pos.xz += DRIFT * t * prog;
	pos.y = max(pos.y + INSTANCE_CUSTOM.z * t, ground + radius * 0.35);
	if (t < 0.0 || prog >= 1.0) {
		radius = 0.0;
	}

	vec3 center = (VIEW_MATRIX * vec4(pos, 1.0)).xyz;
	vec2 dash = (VIEW_MATRIX * vec4(way, 0.0)).xy;
	v_along = length(dash) > 0.01 ? normalize(dash) : vec2(0.0, 1.0);
	v_p = VERTEX.xy;
	float pull = 1.0 + form.z * mix(0.5, 1.0, held);
	vec2 offset = v_along * v_p.y * radius * pull + vec2(-v_along.y, v_along.x) * v_p.x * radius;
	// 카메라 쪽으로 당겨 벽과 바닥에 잘린 선이 드러나지 않게 한다
	VERTEX = center + normalize(-center) * radius * 0.7 + vec3(offset, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	float fade = smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(0.25, 1.0, prog));
	v_info = vec4(prog, INSTANCE_CUSTOM.x, COLOR.a * fade, form.z);
}

void fragment() {
	float r = length(v_p);
	if (r >= 1.0) {
		discard;
	}
	float prog = v_info.x;
	float seed = v_info.y;
	// 길게 늘어진 가닥은 시간이 지나며 구불거린다
	float sway = vnoise(vec2(v_p.y * 1.8 + seed * 31.0, prog * 1.6 + seed * 7.0)) - 0.5;
	sway *= 0.5 * min(v_info.w, 2.0) * (0.3 + 0.7 * prog);
	float n = fbm(v_p * 1.6 + vec2(seed * 37.3, seed * 19.1 - prog * 0.7));

	// 옅은 곳부터 뚫리며 흩어진다
	float body = 1.0 - smoothstep(0.05, 1.0, length(vec2(v_p.x + sway, v_p.y)) + (n - 0.5) * 0.9);
	float erode = prog * 0.38;
	float density = smoothstep(erode, erode + 0.55, body * (0.5 + n)) * (1.0 - smoothstep(0.55, 1.0, r));

	vec2 lean = v_along * v_p.y + vec2(-v_along.y, v_along.x) * v_p.x;
	NORMAL = normalize(vec3(lean * 0.8, sqrt(max(1.0 - r * r, 0.0)) + 0.35));
	ALBEDO = COLOR.rgb * (0.82 + 0.3 * n);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	ALPHA = clamp(density * v_info.z, 0.0, 1.0);
}

// 빛이 먼지 속으로 번지는 산란광. 총구 불빛이나 손전등 바로 앞에서도 하얗게 타지 않는다
void light() {
	float wrap = clamp((dot(NORMAL, LIGHT) + 0.6) / 1.6, 0.0, 1.0);
	vec3 glow = LIGHT_COLOR * ATTENUATION / PI;
	glow /= 1.0 + 0.5 * max(glow.r, max(glow.g, glow.b));
	DIFFUSE_LIGHT += glow * wrap;
}
