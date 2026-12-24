// 조립식 캐릭터의 몸, 옷, 장비가 같이 쓰는 재질.
// - 색: "텍스처 RGB + tint × 텍스처 알파". 알파가 1인 곳은 tint 색(살, 옷감)이고, 알파가 0인 곳은
//   텍스처에 적힌 색 그대로다(속옷, 눈, 단추). RGB는 (1 - 알파)를 미리 곱해 저장한다.
//   텍스처가 없으면(use_albedo_tex = false) 전체가 tint 색이다.
// - 마스크: 바깥에 입은 옷이 덮는 곳은 그리지 않는다. 마스크는 몸의 UV 배치 위에 그린 흑백 그림이고,
//   몸은 UV로, 옷은 UV2(바로 아래 몸 표면의 UV)로 읽는다. 바깥 옷이 여러 벌이면 mask_a~mask_f에 한 장씩 넣는다.
shader_type spatial;

uniform bool use_albedo_tex = false;
uniform sampler2D albedo_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform bool use_normal_map = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform bool mask_from_uv2 = false;
uniform sampler2D mask_a : hint_default_black, filter_linear;
uniform sampler2D mask_b : hint_default_black, filter_linear;
uniform sampler2D mask_c : hint_default_black, filter_linear;
uniform sampler2D mask_d : hint_default_black, filter_linear;
uniform sampler2D mask_e : hint_default_black, filter_linear;
uniform sampler2D mask_f : hint_default_black, filter_linear;

void fragment() {
	vec2 body_uv = mask_from_uv2 ? UV2 : UV;
	float covered = max(max(texture(mask_a, body_uv).r, texture(mask_b, body_uv).r),
			max(max(texture(mask_c, body_uv).r, texture(mask_d, body_uv).r),
			max(texture(mask_e, body_uv).r, texture(mask_f, body_uv).r)));
	if (covered > 0.5) {
		discard;
	}
	if (use_albedo_tex) {
		vec4 base = texture(albedo_tex, UV);
		ALBEDO = base.rgb + tint * base.a;
	} else {
		ALBEDO = tint;
	}
	ROUGHNESS = roughness;
	if (use_normal_map) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
}
