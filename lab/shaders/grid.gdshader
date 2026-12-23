// 월드 좌표 기준 1m 격자 (5m마다 굵은 선). 어두운 청회색 바닥에 아주 옅은 선
shader_type spatial;

uniform vec3 base_color : source_color = vec3(0.205, 0.235, 0.265);
uniform vec3 minor_color : source_color = vec3(0.225, 0.257, 0.288);
uniform vec3 major_color : source_color = vec3(0.25, 0.283, 0.315);
uniform float line_width = 0.015;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid(vec2 p, float spacing, float w) {
	vec2 g = abs(fract(p / spacing - 0.5) - 0.5) * spacing;
	vec2 fw = fwidth(p);
	vec2 l = 1.0 - smoothstep(vec2(w) - fw, vec2(w) + fw, g);
	return max(l.x, l.y);
}

void fragment() {
	float minor = grid(world_pos.xz, 1.0, line_width);
	float major = grid(world_pos.xz, 5.0, line_width * 2.0);
	vec3 c = mix(base_color, minor_color, minor);
	c = mix(c, major_color, major);
	ALBEDO = c;
	ROUGHNESS = 0.95;
}
