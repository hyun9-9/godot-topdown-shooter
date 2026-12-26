shader_type spatial;
// 글자와 바탕의 대비를 지키고, 간판 아래의 좁은 확산판만 밝게 켠다.
uniform vec3 tint : source_color;
uniform float power = 0.;
uniform float box_height = 1.17;
varying float front;
varying float high;
void vertex() {
	front = max(NORMAL.z,0.);
	high = VERTEX.y;
}
void fragment() {
	// BoxMesh 여섯 면의 UV 배치와 관계없이 아래쪽 가장자리를 따라간다.
	float pixel = max(fwidth(high),.003);
	float inset = high+.5*box_height;
	float strip = front*(1.-smoothstep(.013,.033+pixel*.5,abs(inset-.068)));
	strip *= min(1.,.06/pixel);
	ALBEDO = mix(tint,vec3(.77,.69,.48),strip);
	EMISSION = power * (tint*.56 + vec3(3.8,2.45,1.18)*strip);
	ROUGHNESS = .39;
}
