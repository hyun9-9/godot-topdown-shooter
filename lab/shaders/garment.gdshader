// 의복의 UV2는 섬 경계에서 끊길 수 있다. 가림 마스크는 피부에만 적용한다.
shader_type spatial;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float roughness = 0.85;
uniform float ease = 0.0;

void vertex() {
	// 기본 셔츠의 소매 끝에는 허리용 여유를 적용하지 않는다.
	VERTEX += NORMAL * ease * COLOR.r;
}

void fragment() {
	vec4 base = texture(albedo_tex, UV);
	ALBEDO = base.rgb + tint * base.a;
	ROUGHNESS = roughness;
}
