shader_type spatial;
render_mode cull_disabled;
// UV 단위는 m. 인도 블록과 점자블록. 멀어지면 돌기와 가는 줄눈을 지운다.
void fragment(){
	vec2 cell=UV*vec2(2.,3.);
	vec2 width=max(fwidth(cell),vec2(.01));
	vec2 d=abs(fract(cell)-.5);
	float near=1.-smoothstep(.12,.7,max(width.x,width.y));
	vec2 seam=smoothstep(vec2(.475)-.4*width,vec2(.485)+.4*width,d);
	float difference=fract(dot(floor(cell),vec2(.313,.741)));
	vec3 paver=mix(vec3(.39,.406,.398),vec3(.56,.54,.48),difference);
	if(abs(UV.x)>1.5 || UV.y>1.665)paver*=.6;
	if(abs(UV.x)<1. && UV.y>.67 && UV.y<1.333){
		vec2 spot=fract(cell*vec2(8.,5.))-.5;
		paver=vec3(.92,.53,.087)*(1.+near*.64*spot.y*(1.-smoothstep(.18,.37,length(spot))));
	}
	if(abs(UV.x)<.99 && UV.y<.24)
		paver=vec3(.135,.15,.142)*(1.+.35*near*sin(135.*UV.x));
	ALBEDO=paver*(1.-.4*near*max(seam.x,seam.y))*mix(.55,1.,smoothstep(.0,.37,UV.y));
	ROUGHNESS=.84;
}
