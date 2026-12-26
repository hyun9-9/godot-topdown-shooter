shader_type spatial;
// 허리 높이로 자른 가벽 한 구간. 앞뒤 집의 벽지가 다르다.
// COLOR는 + 쪽 벽지색, INSTANCE_CUSTOM.rgb는 - 쪽 벽지색이고 a에 양쪽 무늬와 낡은 정도를 담는다.
// 무늬: 0 실크, 1 세로줄, 2 꽃무늬, 3 징두리 널, 4 타일, 5 두 색 페인트, 6 블록, 7 골판
varying vec3 at;
varying vec3 face;
varying flat vec3 span;
varying flat vec3 front;
varying flat vec4 back;

void vertex(){
	span=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	at=VERTEX*span;
	face=NORMAL;
	front=COLOR.rgb;
	back=INSTANCE_CUSTOM;
}

float fleck(vec2 p){
	vec3 v=fract(p.xyx*vec3(.1371,.1191,.1067));
	v+=dot(v,v.yxz+19.19);
	return fract((v.x+v.y)*v.z);
}

float cloud(vec2 p){
	vec2 i=floor(p);
	vec2 f=p-i;
	f=f*f*(3.-2.*f);
	return mix(mix(fleck(i),fleck(i+vec2(1.,0.)),f.x),mix(fleck(i+vec2(0.,1.)),fleck(i+vec2(1.)),f.x),f.y);
}

float seam(vec2 p, vec2 size, float wide, float px){
	vec2 r=size*.5-abs(fract(p/size)-.5)*size;
	return 1.-smoothstep(wide,wide+px*1.5,min(r.x,r.y));
}

vec3 paper(int kind, vec2 p, vec3 tone, float px, out float rough){
	float close=clamp(1.2-px*24.,0.,1.);
	rough=.78;
	vec3 silk=tone*(.97+.06*close*(cloud(p*vec2(90.,24.))-.5));
	if(kind==1){
		float band=abs(fract(p.x/.17)-.5)*.17;
		return silk*mix(.88,1.05,smoothstep(.042-px,.042+px,band));
	}
	if(kind==2){
		vec2 grid=p/vec2(.19,.17);
		grid.x+=.5*mod(floor(grid.y),2.);
		vec2 c=(fract(grid)-.5)*vec2(.19,.17);
		float angle=atan(c.y,c.x)+fleck(floor(grid))*3.;
		float petal=.026+.012*cos(angle*5.);
		float bloom=1.-smoothstep(petal,petal+px*1.5,length(c));
		return mix(silk,mix(tone,vec3(.42,.20,.15),.42),bloom*.75);
	}
	if(kind==3&&p.y<.66){
		vec3 board=mix(tone,vec3(.30,.17,.09),.55)*(.9+.16*fleck(vec2(floor(p.x/.11),2.)));
		board*=1.+.14*close*(cloud(vec2(p.x*70.,p.y*5.))-.5);
		rough=.55;
		return board*(1.-.45*seam(p,vec2(.11,900.),.002,px))*mix(1.,1.35,step(.625,p.y));
	}
	if(kind==4){
		vec2 q=p;
		q.x+=.075*mod(floor(q.y/.1),2.);
		rough=.28;
		return mix(tone*(.95+.07*fleck(floor(q/vec2(.15,.1)))),tone*.66,seam(q,vec2(.15,.1),.002,px));
	}
	if(kind==5){
		vec3 low=mix(tone,vec3(.10,.17,.12),.62);
		rough=.6;
		return mix(mix(low,tone*.35,step(.68,p.y)),silk,step(.71,p.y));
	}
	if(kind==6){
		vec2 q=p;
		q.x+=.2*mod(floor(q.y/.2),2.);
		vec3 c=tone*(.86+.12*fleck(floor(q/vec2(.4,.2)))+.14*close*(cloud(p*46.)-.5));
		rough=.92;
		return c*(1.-.34*seam(q,vec2(.4,.2),.005,px));
	}
	if(kind==7){
		float rib=abs(fract(p.x/.2)-.5)*.2;
		rough=.42;
		return tone*mix(.72,1.04,smoothstep(.018,.034,rib));
	}
	return silk;
}

void fragment(){
	bool slim=span.x<span.z;
	float along=slim?at.z:at.x;
	float out_side=slim?face.x:face.z;
	// 벽 아래 4 cm는 바닥에 묻는다.
	float tall=span.y-.04;
	float y=at.y+span.y*.5-.04;
	float px=max(max(fwidth(along),fwidth(y)),.0004);
	int code=int(back.a+.5);
	int kind=out_side>0.?code&15:(code>>4)&15;
	float wear=float((code>>8)&3)/3.;
	vec3 tone=out_side>0.?front:back.rgb;
	float rough=.8;
	vec3 color;
	if(abs(face.y)>.5){
		// 잘린 윗면. 석고보드 두 겹과 안쪽 틀이 보인다.
		float rim=(slim?span.x:span.z)*.5-abs(slim?at.x:at.z);
		color=rim<.013?vec3(.50,.47,.41):vec3(.115,.088,.066);
	}else if(abs(out_side)<.5){
		color=vec3(.30,.21,.14);
		rough=.55;
	}else{
		color=paper(kind,vec2(along,y),tone,px,rough);
		float stain=cloud(vec2(along*2.1,y*3.4)+tone.xy*9.)*.6+cloud(vec2(along,y)*11.)*.4;
		color*=1.-wear*.5*smoothstep(.42,.72,stain);
		color=mix(color,vec3(.40,.37,.32),wear*step(.735,stain));
		// 걸레받이와 윗선
		if(kind!=4&&kind<6){
			color=mix(color,mix(vec3(.15,.095,.06),tone,.18),1.-smoothstep(.072,.072+px,y));
			color*=1.+.5*(1.-smoothstep(.004,.004+px,abs(y-.07)));
		}
		color*=mix(1.,.62,smoothstep(tall-.018-px,tall-.018,y));
		color*=.82+.18*smoothstep(.0,.3,y);
	}
	ALBEDO=color;
	ROUGHNESS=rough;
	SPECULAR=.3;
}
