shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// 가로축은 실제로 통과한 구간이다. 끝은 메시가 자른다. 틱 경계마다 양끝을 투명하게 만들면 잔상이 끊긴다.
uniform float fade : hint_range(0.0, 1.0) = 1.0;
void fragment() {
	float d = abs(UV.y * 2.0 - 1.0);
	float hot = 1.0 - smoothstep(0.10, 0.31, d);
	float rim = 1.0 - smoothstep(0.14, 0.85, d);
	ALBEDO = mix(vec3(1.0, 0.38, 0.035), vec3(1.0, 0.99, 0.78), hot);
	ALPHA = (hot + 0.56 * rim * (1.0 - hot)) * fade;
}
