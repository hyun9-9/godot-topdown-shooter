shader_type spatial;
// BoxMesh의 UV는 여섯 면을 한 장에 넣는다. 앞뒷면은 문짝 자체의 좌표로 그린다.
varying vec2 panel;
varying flat vec2 state;
varying flat float front;
void vertex(){
	panel=vec2(VERTEX.x+.5,.5-VERTEX.y);
	front=abs(NORMAL.z);
	state=INSTANCE_CUSTOM.xy;
	if(INSTANCE_CUSTOM.z>.5) VERTEX.y=(VERTEX.y+.5)*.24-.5;
}
void fragment(){
	vec2 uv=panel;
	float x=abs(uv.x-.5);
	vec3 steel=vec3(.36,.42,.43);
	vec3 col=steel*.6;
	float shine=0.;
	if(front>.5){
		float rim=min(min(x-.023,.457-x),min(uv.y-.082,.85-uv.y));
		col=steel*mix(.58,1.,smoothstep(.0,.2,uv.y));
		if(rim>0.){
			shine=smoothstep(.004,.014,rim);
			float stripe=1.-smoothstep(.0,.023,abs(uv.x*.69+uv.y-.78)-.048);
			vec3 pane=mix(vec3(.21,.36,.41),vec3(.043,.091,.119),uv.y);
			pane+=.047*stripe+.12*pow(1.-abs(dot(NORMAL,VIEW)),2.);
			pane*=mix(.53,1.,smoothstep(.0,.052,rim));
			col=mix(vec3(.038,.059,.064),pane,shine);
			if(uv.y>.51 && uv.y<.555) col=vec3(.89,.49,.12);
			if(abs(x-.081)<.019 && abs(uv.y-.54)<.114) col=vec3(.91,.9,.75);
		}
		if(x<.006 || x>.484 || uv.y<.012)col*=.23;
		float dust=smoothstep(.72,.94,uv.y)*(.1+.19*fract(sin(floor(uv.x*65.))*82.19));
		col*=1.-dust;
		if(abs(x-.47)<.008)col+=vec3(.13);
		if(abs(x-.422)<.015 && (abs(uv.y-.18)<.029 || abs(uv.y-.74)<.029))col=vec3(.45,.43,.37);
		if(state.x>.5 && x<.122 && abs(uv.y-.54)<.048){
			col=vec3(.23,.065,.044);
			if(x<.084 && abs(uv.y-.54)<.024)col=vec3(.99,.14,.04);
		}
		if(state.y>.5 && (abs(uv.y-.33-.32*uv.x)<.048 || abs(uv.y-.65+.32*uv.x)<.048)){
			col=vec3(.56,.32,.13)*(1.+.11*sin(395.*uv.y+137.*uv.x));
			shine=0.;
		}
	}
	ALBEDO=col;
	ROUGHNESS=mix(.47,.19,shine);
}
