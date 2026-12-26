shader_type spatial;
render_mode cull_disabled;
varying vec2 p;
varying float bank;
void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
	bank = UV.y;
}
float waves(vec2 loc) {
	float k=sin(loc.x*1.86+sin(loc.y*2.54)) + cos(loc.y*6.4+sin(loc.x*1.13)*1.9);
	k+=.54*sin(loc.x*3.6+loc.y*11.18+.45*sin(loc.x*7.02));
	return k;
}
void fragment(){
	vec2 stream = p*vec2(1.32,1.68)-vec2(TIME*.42,0.);
	float ripple=waves(stream);
	float foam=waves(p+vec2(-.23,.09)*TIME);
	float edge=abs(bank)+.016*ripple;
	vec3 water=mix(vec3(.064,.212,.258),vec3(.16,.4,.38),smoothstep(.32,1.,edge));
	water+=vec3(.015,.023,.028)*ripple;
	water+=vec3(.073,.11,.11)*smoothstep(1.65,2.24,ripple+foam*.24);
	water+=vec3(.18,.26,.26)*smoothstep(.89,1.,edge)*smoothstep(-.7,.7,foam);
	if(edge>1.) water=mix(vec3(.5,.48,.34),vec3(.24,.33,.20),smoothstep(1.,1.16,edge))+foam*.03;
	ALBEDO=OUTPUT_IS_SRGB?water:pow(max(vec3(0.),water),vec3(2.2));
	EMISSION=ALBEDO*(edge<1.?vec3(.07,.12,.14):vec3(.06));
	ROUGHNESS=edge<1.?.31:.95;
}
