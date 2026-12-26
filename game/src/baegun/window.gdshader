shader_type spatial;
varying flat float broken;
varying vec2 panel;
void vertex(){
	panel=vec2(.5+VERTEX.x,.5-VERTEX.y);
	if(INSTANCE_CUSTOM.z>.5) VERTEX.y=(VERTEX.y+.5)*.24-.5;
	broken=INSTANCE_CUSTOM.x;
}
void fragment(){
	vec2 uv=panel;
	float edge=min(uv.x,1.-uv.x);
	float border=min(edge,min(uv.y,1.-uv.y));
	vec3 paint=vec3(.28,.31,.32);
	if(border>.041){
		float shard=abs(fract(uv.x*13.+uv.y*9.)-.5)*.13;
		if(broken>.5 && border>.043+shard) discard;
		paint=mix(vec3(.075,.172,.222),vec3(.32,.48,.54),1.-uv.y);
		paint*=mix(.45,1.,smoothstep(.04,.095,border));
		float line=fract(uv.x*.88+.69*uv.y);
		if(line<.062 || (line>.11 && line<.133) || broken>.5) paint+=vec3(.17);
		if(abs(uv.x-.5)<.02 || abs(uv.y-.33)<.014) paint=vec3(.42,.45,.45);
	}
	ALBEDO=paint;
	ROUGHNESS=.29;
}
