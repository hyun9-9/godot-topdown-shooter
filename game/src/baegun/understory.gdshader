shader_type spatial;
render_mode cull_disabled;
// 군락 메시 하나에 바위(1)·고사리(2)·풀(3)·삭정이(4)를 담는다. 쓰지 않는 부분은 제 뿌리로 접는다.
// UV = (부분 번호, 흔들림), UV2 = 부분의 뿌리 xz, INSTANCE_CUSTOM = 부분별 크기.
uniform vec3 focus;
uniform float fade_start = 60.0;
uniform float fade_end = 84.0;
varying flat float plant;
uniform sampler2D stone : filter_linear_mipmap, repeat_enable;
varying vec2 rock_uv;

void vertex(){
	float part = UV.x;
	float size = part<1.5 ? INSTANCE_CUSTOM.x : (part<2.5 ? INSTANCE_CUSTOM.y
		: (part<3.5 ? INSTANCE_CUSTOM.z : INSTANCE_CUSTOM.w));
	plant = step(1.5,part)*step(part,3.5);
	vec3 pivot = vec3(UV2.x,0.,UV2.y);
	vec3 root = (MODEL_MATRIX*vec4(pivot,1.)).xyz;
	size *= 1.-smoothstep(fade_start,fade_end,distance(CAMERA_POSITION_WORLD,root));
	vec3 shape = VERTEX-pivot;
	vec3 axis = abs(NORMAL.y)>.7 ? vec3(0.,0.,1.) : vec3(0.,1.,0.);
	TANGENT = normalize(cross(NORMAL,axis));
	BINORMAL = cross(TANGENT,NORMAL);
	rock_uv = vec2(dot(shape,TANGENT),dot(shape,BINORMAL))*.86+fract(root.xz*.25);
	// 발밑의 풀은 눕히고 바위는 낮춘다. 웅크리거나 쓰러진 인물도 가리지 않는다.
	float press = (1.-smoothstep(.6,1.4,distance(root.xz,focus.xz)))*(1.-smoothstep(1.6,2.6,abs(root.y-focus.y)));
	shape.y *= mix(1.,.14,press);
	shape.xz *= 1.+.25*press*plant;
	// 위상 계수는 TAU/256의 정수배다. 로컬 원점이 256m 단위로 옮겨져도 바람이 튀지 않는다.
	float phase = TIME*1.5+root.x*.343612+root.z*.269981;
	shape.xz += plant*UV.y*(1.-press)*vec2(sin(phase),cos(phase+1.3))*.035;
	VERTEX = pivot+shape*size;
}

void fragment(){
	ALBEDO = COLOR.rgb;
	// 얇은 잎은 뒷면도 땅과 같은 방향으로 빛을 받는다.
	if (plant>.5) NORMAL = normalize(mix(NORMAL,(VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz,.82));
	ROUGHNESS = .95;
	SPECULAR = .18;
	vec4 relief = texture(stone,rock_uv);
	float rock = 1.-step(1.5,UV.x);
	NORMAL_MAP = vec3(mix(vec2(.5),relief.rg,rock),1.);
	ALBEDO *= mix(1.,relief.a,rock*.62);
	ROUGHNESS = mix(.95,relief.b,rock);
	AO = mix(1.,relief.a,rock);
	AO_LIGHT_AFFECT = .35;
	BACKLIGHT = plant*COLOR.rgb*.24;
}
