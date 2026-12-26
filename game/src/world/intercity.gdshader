shader_type spatial;
render_mode cull_disabled;
uniform sampler2D streets : filter_nearest, repeat_disable;
varying vec2 p;
void vertex() {
	p = (MODEL_MATRIX * vec4(VERTEX,1.)).xz;
}
float noise2(vec2 v) {
	vec3 x = fract(v.xyx * vec3(.1031,.1030,.0973));
	x += dot(x, x.yzx + 33.33);
	return fract((x.x+x.y)*x.z);
}
float knot(float k, float x) {
	return 2010.+528.*k+96.*step(1.5,k)+sin(x*.004+k*2.9)*(62.+k*18.)+sin(x*.0091+k*1.3)*(12.+k*3.);
}
void fragment() {
	vec2 c = clamp(round((p-vec2(696.,450.))/vec2(816.,864.)), vec2(0.),vec2(4.,1.));
	vec2 offset = p - vec2(696.,450.) - c*vec2(816.,864.);
	vec2 r = abs(offset);
	float d = max(r.x,r.y);
	float band = abs(p.y - 42.);
	vec2 local = abs(mod(r + 24., 48.) - 24.);
	vec2 line = vec2(p.y>=42. ? r.x : 100., min(band,r.y));
	bool city = d <= 245.;
	bool walk = false;
	if (city) {
		vec2 b = offset/48. + 5.;
		float town = c.x + c.y*5.;
		vec2 start = vec2(.5, .5+11.*town);
		vec2 dims = vec2(11.,110.);
		bool v = texture(streets,(start+vec2(round(b.x),clamp(floor(b.y),0.,9.)))/dims).g>.5;
		bool h = texture(streets,(start+vec2(clamp(floor(b.x),0.,9.),round(b.y)))/dims).r>.5;
		walk = (!v && local.x<5.6 && local.y>5.5) || (!h && local.y<5.6 && local.x>5.5);
		if(v || local.y<5.6) line.x = min(line.x,local.x);
		if(h || local.x<5.6) line.y = min(line.y,local.y);
	}
	float rural = step(2274.,p.y)+step(2850.,p.y);
	if (p.y>1760.) {
		float xx = floor(p.x/24.)*24.;
		float z = mix(knot(rural,xx),knot(rural,xx+24.),fract(p.x/24.));
		line.y=abs(p.y-z);
	}
	float lane = min(line.x,line.y);
	float crosslane = max(line.x,line.y);
	float wide = (lane == r.x || lane == r.y || lane == band) ? 4.6 : 3.35;
	if(p.y>1760.) wide=4.6;
	float seed = noise2(floor(p/vec2(48.,36.)));
	float grain = noise2(floor(p*13.))*.063 + noise2(floor(p*2.))*.027;
	vec3 paint = mix(vec3(.21,.32,.2),vec3(.49,.44,.24),seed);
	if(p.y>=2274.) paint=mix(vec3(.17,.265,.18),vec3(.31,.39,.21),seed);
	if(p.y>=2850.) paint=mix(vec3(.29,.325,.245),vec3(.38,.35,.29),seed);
	if(!city) paint *= .94+.06*sin((seed>.5?p.x:p.y)*4.);
	if(city) {
		paint = mix(vec3(.38,.40,.39), vec3(.5,.44,.36),seed);
		if(lane < wide+2.2) {
			paint = vec3(.59,.55,.49);
			if(min(fract(p.x*.75),fract(p.y*.75))<.033) paint*=.77;
			if(lane<wide+.18) paint = vec3(.79,.78,.7);
		}
	}
	if(walk) {
		float path=min(local.x,local.y);
		paint=path<1.35?vec3(.54,.51,.44):vec3(.21,.32,.21);
		if(abs(path-1.4)<.12) paint=vec3(.68,.61,.5);
	}
	if(lane < wide) {
		float along = line.x<line.y ? p.y : p.x;
		paint = vec3(.205,.228,.255) + grain;
		if(abs(lane-wide*.49)<.56) paint *= .94;
		if(crosslane>6.6 && abs(lane-wide+.3)<.065) paint = vec3(.82,.8,.69);
		if(crosslane>7.6 && lane<.068 && mod(along,5.)<3.2) paint=vec3(.97,.71,.25);
		if(city && crosslane<6.8 && crosslane>5.35 && lane<wide-.6 && mod(lane,.75)<.4)
			paint = vec3(.77,.8,.75);
	}
	paint*=.94+grain+noise2(floor(p*0.25))*.04;
	ALBEDO=OUTPUT_IS_SRGB?paint:pow(paint,vec3(2.2));
	ROUGHNESS=.87;
	EMISSION=ALBEDO*(OUTPUT_IS_SRGB?vec3(.08,.14,.21):vec3(.022,.045,.08));
}
