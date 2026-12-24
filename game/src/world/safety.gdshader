shader_type spatial;
// 통로의 높이 제한과 콘크리트 방호벽을 멀리서도 구분할 수 있도록 띠를 칠한다.
uniform bool overhead = false;
uniform vec3 paint : source_color = vec3(0.87, 0.60, 0.18);
uniform vec3 dark : source_color = vec3(0.145, 0.17, 0.17);
uniform vec3 base : source_color = vec3(0.58, 0.57, 0.55);
varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	float band = overhead ? step(0.8, abs(local.x)) : step(0.22,local.y);
	float stripe = (local.x + local.y - local.z) / (overhead ? 0.25 : 0.43);
	float t = sin(stripe * TAU);
	float aa = max(0.0001, fwidth(t));
	vec3 warning = mix(dark, paint, smoothstep(-aa, aa, t));
	ALBEDO = mix(base, warning, band);
	ROUGHNESS = 0.8;
}
