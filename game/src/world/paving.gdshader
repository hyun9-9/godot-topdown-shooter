shader_type spatial;
// 2m 단위 포장. 월드 좌표로 계산해 이동해도 줄눈과 골재가 바닥에 고정된다.
uniform vec3 slab_color : source_color = vec3(0.35, 0.385, 0.41);
uniform float slab_size = 2.0;

varying vec2 floor_xz;

float hash(vec2 cell) {
	vec3 p = fract(cell.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float mottling(vec2 point) {
	vec2 cell = floor(point);
	vec2 w = smoothstep(vec2(0.0), vec2(1.0), fract(point));
	return mix(mix(hash(cell), hash(cell + vec2(1, 0)), w.x),
			mix(hash(cell + vec2(0, 1)), hash(cell + vec2(1, 1)), w.x), w.y);
}

void vertex() {
	floor_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 slab = floor_xz / slab_size;
	vec2 edge = (0.5 - abs(fract(slab) - 0.5)) * slab_size;
	float dist = min(edge.x, edge.y);
	float aa = length(fwidth(floor_xz)) * 0.5;
	float joint = 1.0 - smoothstep(0.003, 0.014 + aa, dist);
	float grime = mottling(floor_xz * 1.3) - 0.5;
	float grain = mottling(floor_xz * 46.0) - 0.5;
	float tone = mix(0.96, 1.04, hash(floor(slab))) + grime * 0.16 + grain * 0.135;
	tone -= 0.07 * (1.0 - smoothstep(0.0, 0.11, dist));
	ALBEDO = slab_color * (tone - 0.29 * joint);
	ROUGHNESS = 0.93;
}
