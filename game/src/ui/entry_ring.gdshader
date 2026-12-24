shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;

// 도착 반경이 1이다. 바깥쪽 여백에 테두리를 그린다.
uniform float padding;
uniform vec3 teal : source_color = vec3(0.30, 0.92, 0.88);
uniform vec3 ink : source_color = vec3(0.035, 0.12, 0.15);

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * padding;
	float radius = length(p);
	float aa = max(fwidth(radius) * 0.6, 0.001);
	float angle = atan(p.y, p.x + 0.00001);
	// 20개 호의 양 끝과 안팎에 같은 폭으로 테두리를 두른다.
	float step_angle = TAU / 20.0;
	float end = abs(mod(angle, step_angle) - step_angle * 0.5) - step_angle * 0.36;
	float edge = max(abs(radius - 1.0) - 0.022, end);
	ALBEDO = mix(teal, ink, smoothstep(-aa, aa, edge));
	ALPHA = 0.94 * (1.0 - smoothstep(0.019 - aa, 0.019 + aa, edge));
}
