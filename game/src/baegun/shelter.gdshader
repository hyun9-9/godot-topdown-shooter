shader_type spatial;
// 글자와 노선도는 원본 UV를 유지한다. 차양 밑과 정류장 뒤에서만 시야를 연다.
uniform sampler2D board : source_color, filter_linear_mipmap;
uniform float board_power=0.;
uniform vec2 person=vec2(100.);
varying vec3 local;
void vertex(){ local=VERTEX; }
void fragment(){
	float dx=abs(person.x);
	if(dx<4.35 && abs(person.y)<1.25 && local.y>2.64) discard;
	if(abs(local.x-person.x)<.64 && person.y<-.36 && person.y> -2.0 && local.y>.22){
		if(mod(floor(FRAGCOORD.x)+floor(FRAGCOORD.y),3.)>0.)discard;
	}
	ALBEDO=texture(board,UV).rgb;
	// 뒤판의 노선도와 광고판에만 전원에 따라 빛을 더한다.
	if(local.z<-.29 && local.y>.32 && local.y<2.37 && abs(local.x)<3.72)
		EMISSION=ALBEDO*.36*board_power;
	ROUGHNESS=.82;
}
