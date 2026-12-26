shader_type spatial;
// 가게 차양 한 장에 줄무늬와 아래쪽 테두리를 그린다.
uniform vec3 canvas : source_color = vec3(.70,.22,.13);
uniform vec3 cream : source_color = vec3(.94,.82,.62);
uniform float span=4.2;
varying float along;
void vertex(){ along=VERTEX.x/span; }
void fragment(){
	float x=along*6.5;
	float edge=clamp(fwidth(x)*.45,.001,.24);
	float stripe=smoothstep(.25-edge,.25+edge,abs(fract(x)-.5));
	ALBEDO=mix(canvas,cream,stripe);
	if(UV.y>.89)ALBEDO*=.8;
	ROUGHNESS=.91;
}
