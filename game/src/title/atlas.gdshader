shader_type canvas_item;
render_mode unshaded;
void fragment(){
	vec2 p=UV;
	vec2 a=vec2(SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x,1.);
	vec2 q=(p-vec2(.72,.5))*a/max(1.,a.x*.78)*.71+vec2(.48,.44);
	vec3 col=texture(TEXTURE,clamp(q,vec2(.001),vec2(.999))).rgb;
	float shade=dot(col,vec3(.27,.6,.13));
	float water=smoothstep(.01,.16,col.b-col.r);
	vec3 paper=mix(vec3(.04,.105,.115),vec3(.37,.50,.475),pow(shade,2.4));
	paper=mix(paper,vec3(.032,.104,.139),water);
	vec2 grid=abs(fract(q*20.-.5)-.5)/max(fwidth(q*20.),vec2(.00001));
	paper+=.036*(1.-clamp(min(grid.x,grid.y),0.,1.));
	paper*=1.-.55*smoothstep(.22,.9,length((p-vec2(.72,.5))*a));
	COLOR=vec4(mix(vec3(.04,.082,.098),paper,smoothstep(.16,.77,p.x)),1.);
}
