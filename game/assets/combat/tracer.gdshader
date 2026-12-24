shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// 가로축은 실제로 통과한 구간이다. 탄착점 뒤로 번지지 않도록 끝에서 닫는다.
uniform float fade : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	float d = abs(UV.y * 2.0 - 1.0);
	float hot = 1.0 - smoothstep(0.10, 0.31, d);
	float rim = 1.0 - smoothstep(0.14, 0.85, d);
	float edge = smoothstep(0.0, 0.075, UV.x) * (1.0 - smoothstep(0.98, 1.0, UV.x));
	ALBEDO = mix(vec3(1.0, 0.38, 0.035), vec3(1.0, 0.99, 0.78), hot);
	ALPHA = (hot + 0.56 * rim * (1.0 - hot)) * edge * fade;
}
