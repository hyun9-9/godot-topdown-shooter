shader_type spatial;
render_mode skip_vertex_transform;

// 탄착에서 튀어나온 파편. 포물선으로 날아 바닥에서 한 번 튀고, 납작하게 누웠다가 수명이 다하면 줄어든다.
//
// 인스턴스 행렬을 변환이 아니라 자료로 쓴다. Compatibility는 COLOR와 INSTANCE_CUSTOM을 16비트로 줄여 넘기므로
// 시각처럼 자릿수가 필요한 값은 32비트로 남는 행렬에 둔다.
//   x축 = 처음 속도 (m/s)       y축 = 시작 시각, 수명, 바닥까지의 깊이
//   z축 = 폭, 두께, 길이 (m)    원점 = 튀어나온 자리 (월드)
//   INSTANCE_CUSTOM = 시드, 회전 (rad/s), 튀는 비율    COLOR = 선형 색, 매끄러움

uniform float clock = 0.0;

const float FALL = 9.8;

vec3 turn(vec3 v, vec3 axis, float a) {
	return v * cos(a) + cross(axis, v) * sin(a) + axis * dot(axis, v) * (1.0 - cos(a));
}

void vertex() {
	vec3 way = MODEL_MATRIX[0].xyz;
	vec3 span = MODEL_MATRIX[1].xyz;
	vec3 form = MODEL_MATRIX[2].xyz;
	vec3 pos = MODEL_MATRIX[3].xyz;
	float t = clock - span.x;
	float prog = t / max(span.y, 0.001);

	// 바닥에 닿는 빠르기와 시각, 그 뒤 낮게 튀어 오르는 시간
	float impact = sqrt(way.y * way.y + 2.0 * FALL * span.z);
	float land = (way.y + impact) / FALL;
	float hop = impact * INSTANCE_CUSTOM.z;
	float rest = 2.0 * hop / FALL;
	float air = clamp(t, 0.0, land);
	float skip = clamp(t - land, 0.0, rest);
	float ground = pos.y - span.z;
	pos += way * air;
	pos.xz += way.xz * 0.4 * skip;
	pos.y += hop * skip - 0.5 * FALL * (air * air + skip * skip);

	// 한 픽셀보다 작은 조각은 깜박이므로 조금 키워 그린다
	float depth = max(-(VIEW_MATRIX * vec4(pos, 1.0)).z, 0.1);
	float pixels = 0.5 * VIEWPORT_SIZE.y * abs(PROJECTION_MATRIX[1][1]) / depth;
	form *= clamp(1.5 / (pixels * max(form.x, form.z) + 0.001), 1.0, 2.2);
	form *= (t >= 0.0 && prog < 1.0) ? 1.0 - smoothstep(0.84, 1.0, prog) : 0.0;
	pos.y = max(pos.y, ground + form.y * 0.5 + 0.008);

	// 쐐기 모양을 눕혀 y를 두께, z를 길이로 쓴다. 땅에 닿으면 가까운 쪽 면으로 눕는다
	float yaw = INSTANCE_CUSTOM.x * 41.0;
	float roll = INSTANCE_CUSTOM.x * TAU + INSTANCE_CUSTOM.y * air;
	roll = mix(roll, round(roll / PI) * PI, smoothstep(0.0, max(rest, 0.08), t - land));
	vec3 axis = vec3(cos(yaw), 0.0, sin(yaw));
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 body = turn(vec3(VERTEX.x, VERTEX.z, -VERTEX.y) * form, up, yaw * 1.7);
	vec3 face = turn(normalize(vec3(NORMAL.x, NORMAL.z, -NORMAL.y) / max(form, vec3(0.0001))), up, yaw * 1.7);
	VERTEX = (VIEW_MATRIX * vec4(pos + turn(body, axis, roll), 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(turn(face, axis, roll), 0.0)).xyz);
}

void fragment() {
	// 유리는 돌면서 햇빛과 손전등을 받는 순간에만 반짝인다. 스스로 빛나지는 않는다
	ALBEDO = COLOR.rgb;
	ROUGHNESS = mix(0.95, 0.14, COLOR.a);
	SPECULAR = mix(0.15, 0.8, COLOR.a);
}
