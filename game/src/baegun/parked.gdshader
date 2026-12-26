shader_type spatial;
// 카메라에서 픽셀로 보낸 선 뒤에 내 인물이 있을 때만 그 주변을 점차 성글게 그린다.
// 깊이와 그림자를 유지하고, 겹쳐 있는 여러 차체 조각에서 같은 픽셀만 비운다.
uniform bool factory_colors=true;
uniform vec3 feet;
uniform float height;
varying flat vec3 foot_view;
varying flat vec3 head_view;

void vertex(){
	foot_view=(VIEW_MATRIX * vec4(feet+vec3(0.,.18,0.),1.)).xyz;
	head_view=(VIEW_MATRIX * vec4(feet+vec3(0.,height-.2,0.),1.)).xyz;
	if (factory_colors && !OUTPUT_IS_SRGB){
		COLOR.rgb=mix(COLOR.rgb/12.92,pow((COLOR.rgb+.055)/1.055,vec3(2.4)),step(vec3(.04045),COLOR.rgb));
	}
}

void fragment(){
	vec3 ray=normalize(VERTEX);
	vec3 axis=head_view-foot_view;
	vec3 across=axis-ray*dot(axis,ray);
	float t=clamp(-dot(foot_view,across)/max(.0001,dot(across,across)),0.,1.);
	vec3 target=foot_view+axis*t;
	float gap=length(target-ray*dot(target,ray));
	float depth=dot(target-VERTEX,ray);
	float fade=(1.-smoothstep(.34,.68,gap))*smoothstep(.0,.48,depth);
	vec2 cell=mod(floor(FRAGCOORD.xy),2.);
	float mask=mod(2.*cell.x+3.*cell.y,4.);
	if (fade*.78>(mask+.5)*.25) discard;
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.54;
	float fresnel=pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),3.);
	RIM=.34*fresnel;
	RIM_TINT=.35;
}
