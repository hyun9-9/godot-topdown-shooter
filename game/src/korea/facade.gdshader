shader_type spatial;
render_mode cull_disabled;

uniform vec2 cut_ids[12];
uniform int cut_count;
uniform float openness = 1.;
uniform vec2 occupied = vec2(-2.);
uniform float cut_height = 0.55;
varying flat float cut;
uniform float pane_power = 0.0;
uniform float pane_share = 0.4;
void vertex() {
	cut = 0.;
	if (distance(COLOR.rg,occupied)<.003) {
		if (UV2.x>0.) VERTEX.y = min(cut_height + (1.-openness)*1.2,VERTEX.y);
		cut=2.;
	}
	for (int i=0; i<cut_count; i++) {
		if (cut<1.5 && distance(COLOR.rg,cut_ids[i]) < .003) {
			VERTEX.y = min(cut_height, VERTEX.y);
			cut = 1.;
			if (UV2.x > 0.) UV.y = VERTEX.y;
		}
	}
}
float rand2(vec2 p){
	vec3 q = fract(p.xyx * vec3(.1031,.11369,.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}
float span(float x, float half_size, float w) {
	return clamp((half_size - abs(x)) / max(w,.001) + .5,0.,1.);
}
void fragment(){
	vec2 seed = COLOR.rg;
	float use = round(COLOR.b * 4.);
	float h = UV2.y;
	float w = UV2.x;
	vec3 color = mix(vec3(.46,.45,.414),vec3(.761,.686,.555),seed.x);
	float gloss = 0.;
	vec3 pane = vec3(0.0);
	vec2 fw = max(fwidth(UV),vec2(.002));
	if (w < .0){
		if(cut>1.5 && (openness>=.99 || rand2(floor(FRAGCOORD.xy))<openness)) discard;
		vec2 seam = abs(fract(UV*.25)-.5);
		float lines = smoothstep(.479,.5,max(seam.x,seam.y));
		color = mix(vec3(.233,.26,.262),vec3(.422,.395,.361),seed.y);
		if (seed.x < .38 && h < 26.) color = vec3(.148,.252,.218);
		if (use==3.) color = vec3(.195,.34,.455);
		if (COLOR.a<.5) {
			float rib=smoothstep(.31,.49,abs(fract(UV.x*3.6)-.5));
			color = vec3(.19,.255,.16)*(.96-.23*rib);
		}
		color *= 1. - .09*lines;
		if(cut > .5) color = vec3(.178,.158,.137);
	} else {
		float floors = max(1.,round(h / (use == 3. ? 4.6 : 3.12)));
		float columns = max(1.,round(w / mix(2.48,3.45,seed.y)));
		vec2 grid = UV * vec2(columns/w,floors/h);
		vec3 v_grid = vec3(w/columns,h/floors,(use==0. && h<14. && seed.x<.34) ? min(12.4,h) : 0.);
		vec2 p = (fract(grid)-vec2(.5,.0))*v_grid.xy;
		float rnd = rand2(floor(grid)+13.*seed);
		bool shop = grid.y < 1. && (use==1. || (seed.y < .28 && use==0.));
		if (use==2.) color = mix(color,vec3(.64,.667,.676),.64);
		if(COLOR.a<.5) color=mix(vec3(.27,.305,.22),vec3(.48,.485,.39),step(2.1,UV.y));
		vec3 wall = color;
		float top = h-UV.y;
		vec3 win = vec3(v_grid.x*(shop?.455:(use==2.?.4:.32)),v_grid.y*(shop?.07:.27),v_grid.y*(shop?.79:.775));
		if (w < 1.65 || h < 1.9 || cut>.5) win.x=-.25;
		vec3 eye = VIEW;
		if (UV.y < v_grid.z) { // 저층 벽돌, 멀어지면 줄눈을 지운다
			vec2 b = vec2(UV.x / 0.28 + 0.5 * mod(floor(UV.y / 0.09), 2.0), UV.y / 0.09);
			vec2 joint = smoothstep(vec2(0.45, 0.38), vec2(0.49, 0.46), abs(fract(b) - 0.5));
			float fine = clamp(1.6 - max(fw.x * 8.0, fw.y * 25.0), 0.0, 1.0);
			color = mix(vec3(0.30, 0.11, 0.07), vec3(0.42, 0.30, 0.20), step(0.55, seed.x)) * (1.0 + fine * (0.36 * rand2(floor(b)) - 0.18));
			color = mix(color, vec3(0.40, 0.36, 0.30), 0.65 * fine * max(joint.x, joint.y));
		}
		vec3 trim = mix(wall, vec3(0.76, 0.72, 0.64), 0.65);
		color *= (0.97 + 0.06 * rnd) * mix(0.80, 1.0, smoothstep(0.09, 0.45, v_grid.y - p.y));
		color = mix(color, trim, span(min(p.y, v_grid.y - p.y), 0.09, fw.y)); // 층간 띠
		color = mix(color, trim, span(p.x, win.x + 0.1, fw.x) * span(p.y - win.y + 0.05, 0.05, fw.y)); // 창턱
		vec3 board = rnd < 0.4 ? vec3(0.05, 0.09, 0.13) : (rnd < 0.75 ? vec3(0.60, 0.55, 0.45) : vec3(0.38, 0.14, 0.08));
		color = mix(color, board, float(shop) * span(p.x, win.x, fw.x) * span(p.y - v_grid.y * 0.87, v_grid.y * 0.08, fw.y)); // 1층 간판 띠
		// 창턱 밑 빗물 자국, 벽체 이음부, 지면의 먼지 띠.
		float streak=rand2(vec2(floor(UV.x*11.),seed.x));
		float waterline=span(abs(p.x)-win.x,.082+.12*streak,fw.x);
		float runoff=waterline*(1.-smoothstep(.03,.9,win.y-p.y))*step(p.y,win.y);
		float damp=1.-smoothstep(1.2,1.94+.38*streak,UV.y);
		float crust=rand2(floor(UV*vec2(4.,2.))+seed);
		color*=1.-(.11+.18*crust)*damp-.31*runoff*(.5+.5*streak);
		color*=1.-.17*span(abs(p.x)-win.x-.045,.044,fw.x)*step(win.y,p.y)*step(p.y,win.z);
		float up = clamp((p.y - win.y) / (win.z - win.y), 0.0, 1.0);
		float sheen = 0.2 * sin(UV.x * 0.45 + UV.y * 0.3 + seed.x * 6.28 + (eye.x + eye.y) * 2.5) + 0.6 * pow(1.0 - clamp(dot(NORMAL, eye), 0.0, 1.0), 3.0);
		vec3 glass = mix(vec3(0.10, 0.24, 0.37), vec3(0.32, 0.49, 0.61), clamp(0.3 + 0.5 * up + sheen, 0.0, 1.0)); // 하늘빛 반사
		glass += 0.12 * span(p.x * 0.8 + (p.y - win.y) * 0.6 - rnd, 0.16, max(fw.x, fw.y)); // 사선 광택
		glass = mix(glass, vec3(0.02, 0.032, 0.045) + 0.07 * up, 0.92 * step(0.62, rnd)); // 어두운 창
		float leaf = 2.0 * win.x / max(floor(2.0 * win.x / (shop ? 1.6 : 0.95) + 0.5), 1.0); // 창짝 폭
		float bar = (0.5 - abs(fract((p.x + win.x) / leaf) - 0.5)) * leaf; // 세로 창살까지 거리
		vec2 d = vec2(win.x - abs(p.x), min(p.y - win.y, win.z - p.y)); // 창 테두리 안쪽 거리
		vec4 m = clamp(vec4(d, d - 0.07) / fw.xyxy + 0.5, 0.0, 1.0); // xy는 창 전체, zw는 유리
		gloss = m.z * m.w * (1.0 - span(bar, 0.03, fw.x));
		gloss *= 1.0 - span(p.y - mix(win.y, win.z, shop ? 0.78 : 0.3), 0.025, fw.y) * step(1.5, win.z - win.y); // 높은 창의 가로 창살
		float shade = mix(0.55, 1.0, smoothstep(0.0, 0.28, min(win.z - p.y, p.x + win.x))); // 창 깊이 그늘
		vec3 sash = mix(vec3(0.72, 0.72, 0.69), vec3(0.055, 0.06, 0.065), max(seed.y, float(shop)));
		color = mix(mix(color, sash * shade, m.x * m.y), glass * shade, gloss);
		float wake = rand2(floor(grid) * 1.7 + seed * 31.0);
		pane = mix(vec3(1.0, 0.60, 0.26), vec3(0.72, 0.86, 1.0), step(0.78, fract(wake * 17.0)));
		pane *= gloss * shade * step(wake, shop ? pane_share * 1.5 : pane_share);
		color *= (1.0 - 0.35 * span(top - 0.24, 0.05, fw.y)) * mix(0.78, 1.0, smoothstep(0.0, 1.2, UV.y));
		color = mix(color, trim * 1.08, span(top, 0.18, fw.y)); // 옥상 가장자리 두겁(지붕 UV에는 가장자리 거리가 없어 벽 상단에 표현)
	}
	ALBEDO = color;
	EMISSION = pane * pane_power * 1.46;
	ROUGHNESS = mix(0.92, 0.12, gloss);
	SPECULAR = mix(0.2, 0.65, gloss);
}
