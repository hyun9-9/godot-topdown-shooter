shader_type spatial;
// 실내 시야: CPU가 만든 가시성 필드를 월드 XZ로 읽어 프래그먼트마다 가린다(불투명 전용).

uniform sampler2D field : filter_linear, repeat_disable; // R8, 0=가려짐, 1=보임
uniform vec2 origin; // 필드가 시작되는 월드 XZ
uniform vec2 extent = vec2(1.0); // 필드가 덮는 월드 XZ 크기(기본값은 0 나눗셈 방지)
uniform vec4 paint : source_color;
uniform float glow;
uniform bool floor_surface; // true면 버리지 않고 어둡게만 칠한다

const vec3 SLATE = vec3(0.026, 0.036, 0.058); // 가려진 곳의 차가운 암회색(선형 색)
const float HIDDEN_AT = 0.12; // 이하는 완전히 가려짐
const float VISIBLE_AT = 0.9; // 이상은 완전히 보임

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = (world_xz - origin) / extent;
	// 문설주 그림자에 생기는 톱니를 완화한다. 벽 밖의 가구는 중심 표본으로 먼저 가린다.
	float center = texture(field, uv).r;
	vec2 d = vec2(0.092) / extent;
	float soft = (texture(field,uv + d).r + texture(field,uv - d).r
		+ texture(field,uv + vec2(d.x,-d.y)).r + texture(field,uv - vec2(d.x,-d.y)).r) * 0.25;
	float seen = mix(center,soft,0.64);
	// 바닥이 아닌 가려진 형상은 버려서 실루엣과 그림자로 정보가 새지 않게 한다.
	if (!floor_surface && center <= HIDDEN_AT) {
		discard;
	}
	// 버림 경계에서 0부터 시작하므로 가려진 바닥색과 부드럽게 이어진다.
	float lit = smoothstep(HIDDEN_AT, VISIBLE_AT, seen);
	// 확산광과 반사광을 함께 0으로 낮춰 강한 조명 아래에서도 어둡게 유지한다.
	ALBEDO = paint.rgb * lit;
	ROUGHNESS = 0.84;
	SPECULAR = 0.5 * lit;
	EMISSION = mix(SLATE, paint.rgb * glow, lit);
}
