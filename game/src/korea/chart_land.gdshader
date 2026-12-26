shader_type canvas_item;
void fragment(){
	float i = round(texture(TEXTURE, UV).r*255.);
	vec3 col = vec3(.915,.902,.855);
	if (i<.5 || i>7.5) col = vec3(.455,.713,.785);
	else if (i==2.) col = vec3(.605,.732,.564);
	else if (i==3.) col = vec3(.834,.847,.654);
	else if (i==4.) col = vec3(.902,.886,.840);
	else if (i==5.) col = vec3(.802,.807,.785);
	else if (i==6.) col = vec3(.714,.816,.642);
	else if (i==7.) col = vec3(.916,.844,.664);
	COLOR = vec4(col,1.);
}
