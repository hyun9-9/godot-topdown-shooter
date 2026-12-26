shader_type spatial;
render_mode cull_disabled;
// 한 층의 바닥 전체. 방마다 다른 장판, 마루, 타일을 한 재질로 그린다.
// 1층은 지형을 따라 기울어 있어서 바닥재를 얇은 판으로 덧대면 뜨거나 묻힌다.
// 무늬: 1 장판, 2 강화마루, 3 폴리싱 타일, 4 인조석, 5 에폭시, 6 카펫 타일, 7 데코타일
uniform int base = 4;
uniform vec3 hue : source_color = vec3(.69,.68,.62);
// 5 m 칸마다 한 점. rgb는 바닥색, a는 무늬 + 구역(1 주방, 2 욕실) × 8 + 낡은 정도 × 32다.
uniform sampler2D plan : source_color, filter_nearest, repeat_disable, hint_default_transparent;
// 메시 좌표를 현관 기준 좌표로 옮긴다. xy는 회전, zw는 이동이다.
uniform vec4 pose = vec4(1.,0.,0.,0.);
// 공동 현관에서 이어지는 복도의 경계. 방 중심에서 안쪽으로 잰다.
uniform vec4 shaft = vec4(0.);
uniform vec4 hatch = vec4(0.);
uniform float aisle = 0.;
varying vec2 spot;

void vertex(){
	spot=vec2(pose.x*VERTEX.x+pose.y*VERTEX.z+pose.z,pose.x*VERTEX.z-pose.y*VERTEX.x+pose.w);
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
	return (1.-smoothstep(wide,wide+px*.8,min(r.x,r.y)))*min(1.,.21+wide/px);
}

vec3 tiles(vec2 p, float size, vec3 tone, float px){
	vec3 c=tone*(.92+.1*fleck(floor(p/size)));
	return mix(c,tone*.58,seam(p,vec2(size),.0028,px));
}

vec3 lay(int kind, vec2 p, vec3 tone, float px, out float rough){
	float close=clamp(1.25-px*22.,0.,1.);
	rough=.6;
	if(kind==1){
		float strip=floor(p.x/.3);
		float board=fleck(vec2(strip,floor(p.y/1.2+fleck(vec2(strip,3.)))));
		float grain=cloud(vec2(p.x*38.,p.y*2.1+strip*5.));
		vec3 c=tone*(.92+.1*board+.12*close*(grain-.5));
		c*=1.-.16*close*seam(p,vec2(.3,900.),.0015,px);
		c*=1.-.34*seam(p,vec2(1.8,900.),.003,px);
		rough=.48;
		return c;
	}
	if(kind==2){
		float row=floor(p.x/.125);
		vec2 q=vec2(p.x,p.y+fleck(vec2(row,9.))*.9);
		float id=fleck(vec2(row,floor(q.y/.9)));
		float grain=cloud(vec2(p.x*64.,p.y*3.+id*40.));
		vec3 c=tone*(.82+.3*id+.16*close*(grain-.5));
		c*=1.-.5*seam(q,vec2(.125,.9),.0016,px);
		rough=.46+.1*id;
		return c;
	}
	if(kind==3){
		vec2 id=floor(p/.6);
		float vein=abs(cloud(p*1.7+id*3.1)+.5*cloud(p*5.3+id)-.75);
		vec3 c=tone*(.95+.07*fleck(id))*(1.-.22*close*(1.-smoothstep(0.,.07,vein)));
		rough=.26;
		return mix(c,tone*.52,seam(p,vec2(.6),.0025,px));
	}
	if(kind==4){
		vec2 grit=floor(p*46.);
		vec3 c=tone*(.9+.1*cloud(p*.6));
		c=mix(c,tone*mix(.74,1.18,fleck(grit+5.)),step(.66,fleck(grit))*close*.75);
		rough=.42;
		return mix(c,tone*.70,seam(p,vec2(.9),.0024,px));
	}
	if(kind==5){
		float stain=cloud(p*.45)*.6+cloud(p*1.9+4.)*.4;
		vec3 c=tone*(.84+.24*stain+.06*close*(fleck(floor(p*60.))-.5));
		c=mix(c,tone*.52,smoothstep(.64,.72,stain)*.45);
		rough=.56+.22*stain;
		return c*(1.-.42*seam(p,vec2(3.),.005,px));
	}
	if(kind==6){
		vec2 id=floor(p/.5);
		float turn=mod(id.x+id.y,2.);
		vec2 nap=turn>.5?vec2(p.x,p.y*.2):vec2(p.y,p.x*.2);
		rough=.96;
		return tone*(.86+.1*turn+.1*fleck(id)+.2*close*(fleck(floor(nap*150.))-.5))*(1.-.2*seam(p,vec2(.5),.002,px));
	}
	vec2 id=floor(p/.45);
	vec2 grit=floor(p*70.);
	vec3 c=tone*(.92+.09*mod(id.x+id.y,2.)+.05*fleck(id));
	c*=1.+close*(.12*step(.87,fleck(grit))-.12*step(.89,fleck(grit+8.)));
	rough=.4;
	return c*(1.-.3*seam(p,vec2(.45),.0018,px));
}

void fragment(){
	if (all(lessThan(abs(spot-shaft.xy),shaft.zw)) || all(lessThan(abs(spot-hatch.xy),hatch.zw))) discard;
	float px=max(max(fwidth(spot.x),fwidth(spot.y)),.0004);
	vec2 cell=floor(vec2(spot.x,-spot.y)/5.);
	float side=cell.x<0.?-1.:1.;
	// 방 중심 기준 좌표. x는 복도에서 멀어지는 쪽, y는 현관 쪽이 +다.
	vec2 q=vec2(side*(spot.x-(cell.x+.5)*5.),spot.y+(cell.y+.5)*5.);
	vec4 room=vec4(0.);
	if(abs(cell.x)<12.5&&abs(cell.y)<12.5) room=texelFetch(plan,ivec2(cell)+ivec2(12),0);
	int code=int(room.a*255.+.5);
	int kind=code&7;
	int zone=(code>>3)&3;
	float wear=float((code>>5)&3)/3.;
	float sill=(aisle>0.&&abs(cell.x+.5)<1.)?q.x+aisle:9.;
	if(sill<0.) kind=0;
	float rough=.6;
	vec3 color=lay(kind==0?base:kind,spot,kind==0?hue:room.rgb,px,rough);
	if(kind!=0){
		// 싱크대 앞과 욕실은 문턱에서 타일로 바뀐다.
		float inset=-1.;
		if(zone==1) inset=min(-.43-q.y,q.x+1.15);
		if(zone==2) inset=min(q.x-.35,min(q.y+.35,1.15-q.y));
		if(inset>0.){
			vec3 tone=zone==1?vec3(.60,.57,.49):vec3(.42,.53,.55);
			color=tiles(q,zone==1?.3:.2,tone,px);
			float damp=zone==2?smoothstep(.45,.7,cloud(spot*2.4)):0.;
			color*=1.-.25*damp;
			rough=mix(.38,.14,damp);
		}
		color=mix(color,vec3(.32,.30,.27),(1.-smoothstep(.018,.018+px,abs(inset)))*step(.5,float(zone)));
		color=mix(color,vec3(.17,.11,.07),1.-smoothstep(.045,.045+px,abs(sill-.03)));
		float grime=cloud(spot*1.3)*.6+cloud(spot*6.1+3.)*.4;
		color=mix(color,vec3(.19,.16,.12)*(.7+.6*grime),wear*smoothstep(.46,.74,grime)*.72);
		rough=mix(rough,.9,wear*.6);
	}
	float polish=cloud(spot*vec2(1.4,4.3))-.5;
	float rub=cloud(spot*.67)*.65+cloud(spot*2.2)*.35;
	float mark=smoothstep(.52,.83,rub);
	ALBEDO=color*.6*(1.+.075*polish-.085*mark);
	ROUGHNESS=clamp(rough+.11*polish+.095*mark,.12,.98);
	SPECULAR=.35;
}
