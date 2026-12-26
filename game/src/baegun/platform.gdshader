shader_type spatial;
render_mode cull_disabled;
// 종방향 줄눈과 승강장 가장자리의 노란 유도 블록.
void fragment(){
	vec2 p=UV*vec2(3.,2.);
	vec2 fw=max(fwidth(p),vec2(.003));
	vec2 d=abs(fract(p)-.5);
	vec2 line=smoothstep(vec2(.468)-fw*.4,vec2(.487)+fw*.4,d);
	float grain=fract(dot(floor(p),vec2(.321,.87)));
	vec3 color=mix(vec3(.28,.305,.31),vec3(.47,.44,.4),grain);
	if(UV.x>.68 && UV.x<1.0){
		vec2 studs=fract(p*vec2(5.,8.))-.5;
		color=vec3(.93,.55,.091)*(1.+.71*studs.y*(1.-smoothstep(.19,.4,length(studs))));
	}
	if(UV.x>1.05)color=vec3(.64,.62,.52);
	ALBEDO=color*(1.-max(line.x,line.y)*.43*(1.-smoothstep(.16,.48,max(fw.x,fw.y))));
	ROUGHNESS=.84;
}
