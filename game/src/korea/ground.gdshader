shader_type spatial;
uniform sampler2D classes : filter_linear, repeat_disable;
uniform bool has_detail = false;
uniform sampler2D detail : filter_nearest, repeat_disable;
varying vec2 pos;
varying vec3 facing; // 지표는 회전하지 않으므로 정점 법선이 곧 세계 방향이다
void vertex() {
	pos = VERTEX.xz;
	facing = NORMAL;
}
float hash2(vec2 p){
	vec3 q = fract(p.xyx * vec3(.1031,.11369,.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}
float noise(vec2 p){
	vec2 k=floor(p);
	vec2 f=smoothstep(vec2(0.),vec2(1.),fract(p));
	return mix(mix(hash2(k),hash2(k+vec2(1.,0.)),f.x),
		mix(hash2(k+vec2(0.,1.)),hash2(k+1.),f.x),f.y);
}
// wrap 칸마다 되풀이한다. 2,048m 지표 타일의 양 끝이 이어진다.
float lattice(vec2 p, float wrap){
	vec2 k = floor(p);
	vec2 f = p-k;
	f = f*f*(3.-2.*f);
	vec2 e = mod(k+1.,wrap);
	k = mod(k,wrap);
	return mix(mix(hash2(k),hash2(vec2(e.x,k.y)),f.x),
		mix(hash2(vec2(k.x,e.y)),hash2(e),f.x),f.y);
}
vec3 palette(float i) {
	if (i < .5 || i > 7.5) return vec3(.057,.211,.254);
	if (i < 1.5) return vec3(.305,.304,.275);
	if (i < 2.5) return vec3(.099,.201,.102);
	if (i < 3.5) return vec3(.285,.347,.142);
	if (i < 4.5) return vec3(.375,.359,.317);
	if (i < 5.5) return vec3(.216,.227,.229);
	if (i < 6.5) return vec3(.186,.283,.157);
	return vec3(.606,.514,.341);
}
float read_class(ivec2 p){
	return round(texelFetch(classes,clamp(p,ivec2(0),ivec2(1023)),0).r*255.);
}
// 물은 통행 판정과 맞아야 하므로 흔든 자리에서 새로 나타나지 않게 한다.
float dry_class(ivec2 p, float own){
	float i = read_class(p);
	return (i<.5 || i>7.5) ? own : i;
}
float share(vec4 ids, vec2 a, float k){
	vec4 m = 1.-step(vec4(.5),abs(ids-vec4(k)));
	return mix(mix(m.x,m.y,a.x),mix(m.z,m.w,a.x),a.y);
}
vec2 local_shade(ivec2 coord){
	float data = round(texelFetch(detail,coord,0).r*255.);
	return vec2(mod(data,128.) / 128.,step(128.,data));
}
// 밭 한 필지. 두둑 방향과 작물이 필지마다 다르고 둘레에는 풀 난 두렁을 둔다.
vec3 field(vec2 site, float px, float mottle){
	vec2 q = vec2(.956*site.x-.292*site.y,.292*site.x+.956*site.y);
	vec2 lot = q/vec2(46.,27.);
	lot.x += .37*floor(lot.y);
	vec2 key = floor(lot);
	vec2 g = lot-key;
	float crop = hash2(key+7.);
	vec3 col = crop<.36 ? vec3(.158,.218,.076) : (crop<.7 ? vec3(.292,.256,.134) : vec3(.196,.146,.097));
	float row = .5+.5*cos((hash2(key+3.)<.5 ? q.x : q.y)*TAU/1.15);
	col *= mix(1.,.76+.42*row,clamp(1.3-px*2.4,0.,1.));
	float bank = min(min(g.x,1.-g.x)*46.,min(g.y,1.-g.y)*27.);
	return mix(vec3(.132,.183,.074),col,smoothstep(.3,1.,bank+(mottle-.5)*.7));
}
void fragment(){
	vec2 tile = UV*1024. - .5;
	ivec2 base = ivec2(floor(tile));
	float id = read_class(ivec2(UV*1024.));
	vec4 ids = vec4(read_class(base),read_class(base+ivec2(1,0)),
		read_class(base+ivec2(0,1)),read_class(base+ivec2(1,1)));
	vec2 a = smoothstep(vec2(.04),vec2(.96),fract(tile));
	vec2 site = UV*2048.; // 256m 셀 경계에서도 이어지는 좌표(m)
	vec2 spread = fwidth(site);
	float px = max(spread.x,spread.y);
	bool land = has_detail && id>.5 && id<7.5;
	if (land && min(min(ids.x,ids.y),min(ids.z,ids.w))>.5 && max(max(ids.x,ids.y),max(ids.z,ids.w))<7.5) {
		// 2m 계단으로 보이던 숲과 밭의 경계를 자연스럽게 흔든다.
		tile += (vec2(lattice(site*.25,512.),lattice(site*.25+vec2(91.,37.),512.))-.5)*1.5;
		base = ivec2(floor(tile));
		ids = vec4(dry_class(base,id),dry_class(base+ivec2(1,0),id),
			dry_class(base+ivec2(0,1),id),dry_class(base+ivec2(1,1),id));
		a = smoothstep(vec2(.04),vec2(.96),fract(tile));
	}
	vec3 ground = mix(mix(palette(ids.x),palette(ids.y),a.x),mix(palette(ids.z),palette(ids.w),a.x),a.y);
	float n;
	if(land) {
		float broad = lattice(site*.0625,128.);
		float mid = lattice(site*.5,1024.);
		float grit = hash2(floor(site*5.));
		float fine = clamp(1.5-px*11.,0.,1.); // 0.2m 무늬가 화면 두 점보다 작아지면 지운다
		n = broad*.14+mid*.08+hash2(floor(pos*8.))*.052;
		float wood = share(ids,a,2.);
		float bare = share(ids,a,1.);
		float farm = share(ids,a,3.);
		float turf = share(ids,a,6.);
		float patchy = broad*.6+mid*.4;
		// 숲 바닥: 이끼와 풀, 낙엽, 드러난 흙
		vec3 litter = mix(vec3(.080,.138,.058),vec3(.152,.110,.060),smoothstep(.36,.66,patchy));
		litter = mix(litter,vec3(.176,.128,.080),smoothstep(.70,.84,patchy)*.8);
		litter *= 1.+(grit-.5)*.5*fine;
		litter = mix(litter,vec3(.262,.158,.060),step(.915,grit)*.55*fine);
		ground = mix(ground,litter,wood*.94);
		// 맨땅에는 마른 흙과 성긴 풀, 공원에는 고르지 않은 잔디
		ground = mix(ground,mix(vec3(.262,.226,.166),vec3(.168,.194,.094),smoothstep(.42,.68,patchy)),bare*.8);
		ground = mix(ground,mix(vec3(.128,.196,.084),vec3(.206,.234,.108),smoothstep(.3,.75,patchy)),turf*.85);
		if (farm>.001) ground = mix(ground,field(site,px,mid),farm*.92);
		// 가파른 비탈은 흙이 쓸리고 바위가 드러난다. 농지와 시가지는 그대로 둔다.
		float steep = 1.-normalize(facing).y+(patchy-.5)*.13;
		float wilds = clamp(wood+bare+turf,0.,1.);
		ground = mix(ground,vec3(.188,.136,.086)*(1.+(grit-.5)*.3*fine),smoothstep(.06,.15,steep)*.7*wilds);
		float crag = smoothstep(.135,.225,steep)*wilds; // 얼룩에 따라 25~40도에서 드러난다
		float crack = 1.-smoothstep(.012,.05+px*.3,abs(mid-.5));
		ground = mix(ground,vec3(.272,.262,.236)*(.82+.36*broad)*(1.-.42*crack*fine),crag);
		vec2 coord = pos * .5 + .5;
		ivec2 q = ivec2(floor(coord));
		vec2 f = smoothstep(vec2(0.),vec2(1.),fract(coord));
		vec2 cover = mix(mix(local_shade(q),local_shade(q+ivec2(1,0)),f.x),
			mix(local_shade(q+ivec2(0,1)),local_shade(q+ivec2(1,1)),f.x),f.y);
		ground = mix(ground,vec3(.155,.215,.097),smoothstep(.14,.85,cover.y+.07*(mid-.5)));
		ground *= 1.-.72*cover.x;
	} else {
		n = noise(pos*.13)*.14 + noise(pos*1.7)*.08 + hash2(floor(pos*8.))*.052;
	}
	float water = float(id < .5 || id > 7.5);
	if(water > .5) n += .15*noise(pos*vec2(.3,2.)+vec2(TIME*.2,0.));
	ALBEDO = ground * (.86+n);
	ROUGHNESS = mix(.97,.42,water);
}
