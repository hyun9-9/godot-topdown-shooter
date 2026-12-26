shader_type canvas_item;
render_mode unshaded;

// 실측 고도 음영과 토지 분류를 담은 백운시 바탕 지도. 하천과 도로 형상은 그대로 둔다.
float grain(vec2 p) {
	vec3 v=fract(p.xyx*vec3(.1031,.11369,.13787));
	v+=dot(v,v.yzx+19.19);
	return fract((v.x+v.y)*v.z);
}
void fragment(){
	vec3 base=texture(TEXTURE,UV).rgb;
	float green=smoothstep(.004,.14,base.g-base.r);
	float river=smoothstep(.02,.09,base.b-base.g)*green;
	float roads=smoothstep(.86,.98,base.r)*smoothstep(.81,.99,base.g);
	float contrast=clamp((base.g-.6)*1.9,-.42,.45);
	float detail=(grain(floor(UV*9200.))-.5)*.115+(grain(floor(UV*2100.))-.5)*.07;
	vec3 hills=mix(vec3(.19,.29,.205),vec3(.365,.43,.265),grain(floor(UV*360.))*.21);
	hills*=1.+contrast*1.62+detail*1.6;
	vec3 city=base*vec3(.64,.664,.68)+detail*vec3(.67);
	vec3 terrain=mix(city,hills,green);
	terrain=mix(terrain,vec3(.12,.305,.34)+.65*(base.g-.72)+.14*detail,river);
	terrain=mix(terrain,vec3(.84,.824,.75),roads*.93);
	COLOR=vec4(terrain,1.);
}
