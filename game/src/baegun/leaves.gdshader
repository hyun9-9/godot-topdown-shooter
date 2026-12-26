shader_type spatial;
render_mode cull_disabled;
// UV = (수형 번호, 흔들림). 수형 0은 늘 그리고 1과 2는 나무마다 하나만 고른다.
// INSTANCE_CUSTOM = (수형 선택, 바람 빠르기, 바람 위상, 0)
uniform vec3 focus;
varying vec3 place;
varying vec3 leaf;
float fleck(vec3 p){
	vec3 q = fract(p * vec3(.1031,.11369,.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}
void vertex(){
	float form = 1.+step(.5,INSTANCE_CUSTOM.x);
	if (UV.x>.5 && abs(UV.x-form)>.5) {
		// 고르지 않은 수형은 밑동 한 점으로 접는다. 수종이 늘어도 그리기 횟수는 그대로다.
		VERTEX = vec3(0.);
	} else {
		float phase = TIME*(.7+.5*INSTANCE_CUSTOM.y)+INSTANCE_CUSTOM.z*TAU;
		VERTEX.xz += UV.y*UV.y*vec2(sin(phase),cos(phase*.79+1.))*.09;
	}
	leaf = VERTEX;
	place = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment(){
	vec3 w = fwidth(leaf);
	// 인물을 가리는 앞쪽 가지에만 작은 시야를 낸다.
	vec3 ray = normalize(CAMERA_POSITION_WORLD-focus);
	vec3 offset = place-focus;
	float t = dot(offset,ray);
	float gap = length(offset-t*ray);
	float core = 1.55+.1*t;
	if (t>0. && gap<core) discard;
	// 구멍 둘레를 성기게 이어 인물 옆의 길과 사람도 읽힌다. 직교 투영인 태양 그림자에는 넣지 않는다.
	float rim = 1.3+.04*t;
	if (t>0. && gap<core+rim && PROJECTION_MATRIX[3][3]<.5) {
		float dither = fract(52.9829189*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))));
		if (dither>(gap-core)/rim) discard;
	}
	// 가까이에서만 잎 뭉치의 얼룩을 보인다.
	float fine = clamp(1.4-7.*max(w.x,max(w.y,w.z)),0.,1.);
	ALBEDO = COLOR.rgb * vec3(.69,.68,.65) * (1.+(fleck(floor(leaf*4.2)+64.)-.5)*.36*fine);
	ROUGHNESS = .93;
	float thin = smoothstep(.12,.56,UV.y)*smoothstep(.012,.062,COLOR.g-COLOR.r);
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	SSS_STRENGTH = .36*thin;
	SSS_TRANSMITTANCE_COLOR = vec4(COLOR.rgb*vec3(1.2,1.22,.64),thin);
	SSS_TRANSMITTANCE_DEPTH = .24;
	SSS_TRANSMITTANCE_BOOST = .15;
#else
	BACKLIGHT = thin*COLOR.rgb*.38;
#endif
	RIM = .24*thin;
	RIM_TINT = .82;
}
