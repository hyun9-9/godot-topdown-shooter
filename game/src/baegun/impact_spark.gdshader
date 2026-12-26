shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;

// 철판에 잠깐 남아 식는 광점과, 짧게 날아 바닥에 한 번 튀는 불티.
// 속도와 깊이가 0이면 제자리에 머무는 둥근 점이 된다.
//   x축 = 처음 속도 (m/s)             y축 = 시작 시각, 수명, 바닥까지의 깊이
//   z축 = 굵기, 꼬리 (초), 튀는 비율   원점 = 튀어나온 자리 (월드)
//   INSTANCE_CUSTOM.x = 시드    COLOR.a = 세기

uniform float clock = 0.0;

varying vec2 v_p;
varying float v_heat;
varying float v_gain;

const float FALL = 9.8;

void vertex() {
	vec3 way = MODEL_MATRIX[0].xyz;
	vec3 span = MODEL_MATRIX[1].xyz;
	vec3 form = MODEL_MATRIX[2].xyz;
	vec3 pos = MODEL_MATRIX[3].xyz;
	float t = clock - span.x;
	float prog = clamp(t / max(span.y, 0.001), 0.0, 1.0);

	// 궤적은 impact_debris.gdshader와 같다
	float impact = sqrt(way.y * way.y + 2.0 * FALL * span.z);
	float land = (way.y + impact) / FALL;
	float hop = impact * form.z;
	float rest = 2.0 * hop / FALL;
	float air = clamp(t, 0.0, land);
	float skip = clamp(t - land, 0.0, rest);
	pos += way * air;
	pos.xz += way.xz * 0.4 * skip;
	pos.y += hop * skip - 0.5 * FALL * (air * air + skip * skip);

	// 지금 움직이는 쪽으로 꼬리를 늘인다. 멈추면 점으로 줄어든다
	vec3 pace = way * (t < land ? 1.0 : 0.4);
	pace.y = t < land ? way.y - FALL * air : hop - FALL * skip;
	pace *= step(t, land + rest);
	vec3 center = (VIEW_MATRIX * vec4(pos, 1.0)).xyz;
	vec2 dash = (VIEW_MATRIX * vec4(pace, 0.0)).xy * form.y;
	float tail = min(length(dash), 0.16);
	vec2 along = tail > 0.001 ? normalize(dash) : vec2(0.0, 1.0);

	float pixels = 0.5 * VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]) / max(-center.z, 0.1);
	float size = form.x * clamp(1.25 / (pixels * form.x + 0.001), 1.0, 3.5) * (1.0 - 0.5 * prog);
	if (t < 0.0 || prog >= 1.0) {
		size = 0.0;
		tail = 0.0;
	}
	v_p = VERTEX.xy;
	vec2 offset = along * (v_p.y * (size + tail * 0.5) - tail * 0.5) + vec2(-along.y, along.x) * v_p.x * size;
	VERTEX = center + vec3(offset, 0.04);
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_heat = 1.0 - prog;
	v_gain = COLOR.a * (1.0 - prog * prog) * (0.85 + 0.15 * sin(t * 55.0 + INSTANCE_CUSTOM.x * 40.0));
}

void fragment() {
	float shape = clamp(1.0 - length(v_p), 0.0, 1.0);
	ALBEDO = mix(vec3(0.85, 0.15, 0.03), vec3(1.0, 0.74, 0.42), v_heat * (0.4 + 0.6 * shape));
	ALPHA = clamp(shape * shape * 1.5 * v_gain, 0.0, 1.0);
}
