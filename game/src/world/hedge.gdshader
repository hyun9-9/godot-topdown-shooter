shader_type spatial;
// 화단의 잎 덩어리를 하나의 메시로 처리한다. 충돌용 상자에는 영향을 주지 않는다.
uniform vec3 leaf : source_color = vec3(0.22, 0.36, 0.19);
varying float tone;

void vertex() {
	// 같은 모서리를 공유하는 이웃 면도 같은 위치로 옮긴다.
	vec3 p = round(VERTEX * 100.0);
	float variation = fract(sin(dot(p, vec3(7.1, 89.4, 31.9))) * 1483.2);
	vec3 edge = smoothstep(vec3(0.9, 0.07, 0.18), vec3(1.4, 0.225, 0.4), abs(VERTEX));
	float corner = edge.y * (edge.x + edge.z);
	VERTEX += sign(VERTEX) * edge * ((variation - 0.5) * 0.12 - corner * 0.05);
	tone = 0.65 + 0.54 * variation + 0.5 * VERTEX.y;
}

void fragment() {
	ALBEDO = leaf * tone;
	ROUGHNESS = 1.0;
}
