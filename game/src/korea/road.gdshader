shader_type spatial;
render_mode cull_disabled;
varying vec2 surface_pos;
void vertex(){
	surface_pos = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}
float grain(vec2 p) {
	vec3 a = fract(p.xyx * vec3(.1031,.11369,.13787));
	a += dot(a, a.yzx + 19.19);
	return fract((a.x + a.y) * a.z);
}
// 월드 원점은 256m 단위로 이동한다. 해시도 같은 주기로 이어 붙인다.
float stains(vec2 p, float scale) {
	vec2 base = floor(p*scale);
	vec2 f = smoothstep(vec2(0.),vec2(1.),fract(p*scale));
	vec2 a = mod(base,256.*scale);
	vec2 b = mod(base+1.,256.*scale);
	return mix(mix(grain(a),grain(vec2(b.x,a.y)),f.x),
		mix(grain(vec2(a.x,b.y)),grain(b),f.x),f.y);
}
float line_mask(float d, float aa) {
	return 1.0 - smoothstep(.07 - aa, .07 + aa, d);
}
void fragment(){
	float kind = round(COLOR.r * 10.);
	float half_width = UV2.x;
	float lanes = UV2.y;
	float x = abs(UV.x);
	float edge = half_width - x;
	float aa = clamp(fwidth(UV.x) * .55, .01, .32);
	vec3 asphalt = vec3(.171,.179,.179);
	if (kind > 5.5) asphalt = vec3(.21,.215,.212);
	if (kind > 7.5) asphalt = vec3(.354,.288,.197);
	if (kind > 8.5) {
		vec2 slab = fract(UV * vec2(1.8, kind > 9.5 ? 3. : 1.8));
		asphalt = vec3(.42,.389,.341) - .07 * (1. - smoothstep(.0,.048,min(slab.x,slab.y)));
	}
	vec3 col = mix(vec3(.36,.345,.31),asphalt,smoothstep(-.04 - aa, aa, edge));
	if (kind < 5.5 && COLOR.b < .5) {
		float lane_width = 2. * half_width / max(lanes,1.);
		bool divided = lanes >= 2. && COLOR.g < .5;
		float stripe = line_mask(abs(fract((UV.x+half_width)/lane_width + .5)-.5)*lane_width,aa);
		float dash = 1. - smoothstep(2.95,3.05,mod(UV.y,6.));
		float marking = max(line_mask(abs(edge-.18),aa),stripe*dash*step(.5,edge));
		col = mix(col,vec3(.78,.76,.68),marking*.83);
		if(divided) col = mix(col, vec3(.96,.55,.072), line_mask(x,aa));
	}
	if (COLOR.b > .5) col *= .56;
	float grit = stains(surface_pos,8.);
	float stain = .56*stains(surface_pos,.25)+.28*stains(surface_pos,1.)+.16*grit;
	float dark = smoothstep(.53,.79,stain);
	float lane = abs(fract((UV.x+half_width)*max(lanes,1.)/(2.*max(half_width,.1)))-.5);
	float tread = (1.-smoothstep(.03,.115,abs(lane-.26)))*step(kind,5.);
	float fine = 1.-smoothstep(.04,.16,length(fwidth(surface_pos)));
	ALBEDO = col*(1.+.16*(grit-.5)*fine-.19*dark-.085*tread);
	ROUGHNESS = .91-.39*dark-.12*tread;
	AO = 1.-.09*(1.-smoothstep(.0,.22,abs(edge)));
}
