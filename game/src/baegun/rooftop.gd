extends "res://src/baegun/fixtures.gd"
## 건물 옥상 하나. 난간과 계단실, 물탱크는 모든 지붕에 두고 살림은 용도와 건물 번호로 고른다.
## 방장과 손님은 같은 건물에서 같은 배치를 만든다. 보관함을 두지 않아 holders는 비어 있다.
const Stair := preload("res://src/baegun/stair.gd")
const SKIN := .19
const HEAD := 1.24
const LANE := .95
const REACH := 15.0
const STEEL := "5a6462"
const RAIL := "7f8c88"
const CEMENT := "9c988b"
const CAP := "bbb7a8"
const PIPE := "dbd8cb"
# 소품의 폭과 깊이. 벽 소품은 뒤를 난간에 대고 앞에 LANE만큼 통로를 남긴다.
const SIZES := {"tank":Vector2(1.66,1.66),"cistern":Vector2(3.4,2.5),"yard":Vector2(3.6,2.5),
	"jars":Vector2(2.1,1.02),"pots":Vector2(2.36,.72),"fans":Vector2(2.3,.64),"dish":Vector2(.9,.8),
	"mast":Vector2(.9,.9),"solar":Vector2(3.4,1.9),"duct":Vector2(3.5,1.0),"stock":Vector2(1.5,.64),
	"vent":Vector2(.5,.5)}
const OPEN := ["solar","duct","vent"]
const PLANS := {
	"home":["tank","yard","jars","pots","fans","solar","dish","vent","stock","vent"],
	"store":["tank","duct","fans","fans","dish","vent","pots","stock"],
	"food":["tank","duct","fans","jars","fans","stock","vent"],
	"office":["tank","fans","solar","mast","fans","vent","stock"]}
const PLAIN := ["tank","duct","fans","mast","vent","stock","fans"]
# 우레탄 방수 바닥. 덧칠한 구획, 이음매, 벗겨진 자리와 고인 물을 건물마다 다른 위치에 만든다.
const COAT := """shader_type spatial;
render_mode cull_disabled;
uniform vec3 coat = vec3(.09,.24,.15);
uniform vec2 shift = vec2(0.);
varying vec2 spot;
float speck(vec2 p){
	vec3 q=fract(p.xyx*vec3(.1031,.11369,.13787));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}
float cloud(vec2 p){
	vec2 i=floor(p);
	vec2 f=p-i;
	f=f*f*(3.-2.*f);
	return mix(mix(speck(i),speck(i+vec2(1.,0.)),f.x),mix(speck(i+vec2(0.,1.)),speck(i+vec2(1.)),f.x),f.y);
}
void vertex(){
	spot=VERTEX.xz+shift;
}
void fragment(){
	float px=max(max(fwidth(spot.x),fwidth(spot.y)),.0005);
	float close=clamp(1.3-px*18.,0.,1.);
	float broad=cloud(spot*.19)*.6+cloud(spot*.61+7.3)*.4;
	float fine=cloud(spot*4.3+2.7);
	vec2 slab=vec2(3.4,2.6);
	vec2 rim=slab*.5-abs(fract(spot/slab)-.5)*slab;
	float gap=min(rim.x,rim.y);
	vec3 color=coat*(.88+.2*speck(floor(spot/slab)+3.)+.2*(broad-.5));
	color*=1.+.08*close*(cloud(vec2(spot.x*.5,spot.y*7.))-.5);
	vec2 lot=floor(spot/vec2(5.1,4.3));
	vec2 off=abs(fract(spot/vec2(5.1,4.3))-.5)*vec2(5.1,4.3);
	float mend=step(.72,speck(lot+17.))*step(off.x,.8+.6*speck(lot+5.))*step(off.y,.5+.5*speck(lot+9.));
	color=mix(color,coat*vec3(.8,1.1,.92)*(.94+.12*fine),mend*.85);
	float worn=smoothstep(.655,.7,broad*.72+fine*.28);
	color=mix(color,vec3(.27,.262,.238)*(.84+.3*fine),worn*.78);
	float bowl=cloud(spot*.23+vec2(31.,12.))*.7+cloud(spot*.9+4.)*.3;
	float wet=smoothstep(.71,.735,bowl);
	color*=1.-.22*(1.-smoothstep(0.,.045,abs(bowl-.7)));
	color*=1.-.5*(1.-smoothstep(.014,.014+px*1.5,gap))-.26*fine*(1.-smoothstep(0.,.32,gap));
	color*=mix(1.,.93+.14*speck(floor(spot*34.)),close);
	ALBEDO=color*mix(1.,.47,wet);
	NORMAL=normalize((VIEW_MATRIX*vec4((fine-.5)*.05*(1.-wet),1.,(broad-.5)*.04,0.)).xyz);
	ROUGHNESS=mix(.86,.1,wet);
	SPECULAR=mix(.22,.5,wet);
}
"""
static var _shader: Shader
static var _glaze: StandardMaterial3D
static var _forms := {}
var _cast := {}
var _slots := []
var _spots := PackedVector2Array()
var _taken: Array[Rect2]=[]
var _metal := StaticBody3D.new()
var _rng := RandomNumberGenerator.new()
var _key := 0
var _deck := 0.0
var _facing := 0.0
var _south := Vector3.BACK
var _paint := ""
var _grime := ""
var _plaster := ""


# 주택과 상가는 녹색 우레탄, 작업장은 청회색, 나머지는 회색 도막이다. 값은 선형 색이다.
static func tone(house: Dictionary, role: String) -> Vector3:
	var seeds: Vector2=house.tint
	if role in ["industrial","parts","tools","arms"]:return Vector3(.125,.205,.27)
	if role in ["home","store","food","barracks"] or seeds.x<.38:
		return Vector3(.078,.226,.142).lerp(Vector3(.116,.258,.2),seeds.y)
	return Vector3(.205,.226,.228).lerp(Vector3(.32,.306,.276),seeds.y)


static func coat(house: Dictionary, role: String) -> ShaderMaterial:
	if not _shader:
		_shader=Shader.new()
		_shader.code=COAT
	var seeds: Vector2=house.tint
	var finish_coat := ShaderMaterial.new()
	finish_coat.shader=_shader
	finish_coat.set_shader_parameter("coat",tone(house,role))
	finish_coat.set_shader_parameter("shift",seeds*157.)
	return finish_coat


static func _tint(linear: Vector3) -> String:
	return Color(linear.x,linear.y,linear.z).linear_to_srgb().to_html(false)


func build(room) -> void:
	var hall: Stair=room.hall
	var role: String=room.entry.role
	var seeds: Vector2=room.house.tint
	var goal := hall.foot+Vector2(hall.direction*(Stair.RUN+1.1),0)
	_deck=hall.crown()
	_key=hash(room.entry.id)
	_rng.seed=_key
	var hue := tone(room.house,role)
	_paint=_tint(hue)
	_grime=_tint(hue*.55)
	_plaster=_tint(Vector3(.46,.45,.414).lerp(Vector3(.761,.686,.555),seeds.x).lerp(Vector3(.66,.65,.6),.4))
	# 지도의 남쪽(+Z)을 건물 좌표로 옮긴다. 접시와 태양광 패널이 도시 전체에서 같은 쪽을 본다.
	_south=room.basis.inverse()*Vector3(-.34,0,.94)
	_facing=snappedf(atan2(_south.x,_south.z),PI*.5)
	_metal.set_meta("impact_sound",&"metal")
	add_child(_metal)
	_edges(room,goal)
	_stairhead(hall)
	_arrange(room,hall,role,goal)
	frame=Transform3D.IDENTITY
	finish()


# 외곽과 중정의 모든 변을 막는다. 외벽 꼭대기에서 난간까지 외관과 충돌면을 함께 잇는다.
func _edges(room, goal: Vector2) -> void:
	var over: float=room.house.top-_deck
	var low := minf(over-.16,-.50)
	var lip := Stair.LIP
	var crest := lip+.24
	var corners := []
	var longest := 0.
	var lead := Transform3D.IDENTITY
	for ring: PackedVector2Array in room.rings:
		var normals := PackedVector2Array()
		for i in ring.size():
			var a := ring[i-1]
			var b := ring[i]
			var along := a.direction_to(b)
			var inward := along.orthogonal()
			if not room.inside(a.lerp(b,.5)+inward*.08):inward=-inward
			normals.append(inward)
			var span := a.distance_to(b)
			if span<.03:continue
			_parapet((a+b)*.5,inward,span,low,lip,crest)
			if span>longest:
				longest=span
				lead=frame
			var places := floori((span-1.1)/.8)
			for k in places+1:_slots.append([(a+b)*.5+along*(k-places*.5)*.8,inward])
		# 안쪽으로 꺾인 모서리는 두 난간 사이가 비므로 기둥으로 메운다.
		for i in ring.size():
			var next := normals[(i+1)%ring.size()]
			if normals[i].dot(next)>.97:continue
			var both := normals[i]+next
			var p := ring[i]+both*.21/maxf(.6,both.length_squared())
			frame=Transform3D(Basis(Vector3.UP,atan2(normals[i].x,normals[i].y)),Vector3(p.x,_deck,p.y))
			detail(0,(lip+.1+low)*.5,0,.27,lip+.1-low,.27,_plaster)
			detail(0,lip+.12,0,.33,.06,.33,CAP)
			block(frame*Transform3D(Basis.IDENTITY,Vector3(0,(lip+low)*.5,0)),Vector3(.27,lip-low,.27))
			corners.append(ring[i]+both*.42)
	frame=lead
	if longest>3.:
		for k in 2:
			var h := .1+k*.07
			_rod(Vector3(.3-longest*.5,h,SKIN+.07),Vector3(longest*.5-.3,h,SKIN+.07),.018+k*.006,PIPE if k==0 else "5d6870")
		for k in floori(longest/1.6):detail((k+.5)*1.6-longest*.5,.135,SKIN+.06,.05,.17,.07,STEEL)
		detail(.4,.34,SKIN+.1,.34,.42,.14,"b9bdb4")
	corners.sort_custom(func(a: Vector2, b: Vector2) -> bool:return a.distance_squared_to(goal)<b.distance_squared_to(goal))
	for i in mini(6,corners.size()):
		var q: Vector2=corners[i]
		frame=Transform3D(Basis.IDENTITY,Vector3(q.x,_deck,q.y))
		_rod(Vector3.ZERO,Vector3(0,.03,0),.14,"414a47")
		_rod(Vector3(0,.02,0),Vector3(0,.075,0),.085,"262d2b")
		for k in 5:
			piece(Vector3(_rng.randf_range(-.26,.26),.008,_rng.randf_range(-.26,.26)),Vector3(.08,.007,.045),"7c5c34",false,_rng.randf()*TAU)


# 충돌은 콘크리트 높이까지만 둔다. 서면 난간 너머로 쏠 수 있고 웅크리면 가려진다.
func _parapet(center: Vector2, inward: Vector2, span: float, low: float, lip: float, crest: float) -> void:
	frame=Transform3D(Basis(Vector3.UP,atan2(inward.x,inward.y)),Vector3(center.x,_deck,center.y))
	var mid := SKIN*.5+.02
	detail(0,(lip+low)*.5,mid,span,lip-low,SKIN,_plaster)
	block(frame*Transform3D(Basis.IDENTITY,Vector3(0,(lip+low)*.5,mid)),Vector3(span,lip-low,SKIN))
	detail(0,lip+.03,mid,span+.02,.07,SKIN+.1,CAP)
	detail(0,.15,SKIN+.03,span,.3,.025,_paint)
	detail(0,.004,SKIN+.13,span,.006,.19,_grime)
	for k in floori(span/2.3):
		var h := _rng.randf_range(.18,.5)
		detail(_rng.randf_range(-.47,.47)*span,lip-h*.5,SKIN+.0225,_rng.randf_range(.04,.11),h,.005,"8b877a")
	var bars := maxi(1,roundi((crest-lip)/.27))
	for k in bars:
		var y := lerpf(lip,crest,float(k+1)/bars)
		_rod(Vector3(-span*.5,y,mid),Vector3(span*.5,y,mid),.022,RAIL)
	var posts := roundi(span/1.75)
	for k in posts:
		var x := (k+.5)*span/posts-span*.5
		_rod(Vector3(x,lip,mid),Vector3(x,crest,mid),.02,RAIL)


func _over_stairs(hall: Stair) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,0. if hall.direction>0 else PI),Vector3(hall.foot.x,_deck,hall.foot.y))


# 계단 구멍의 세 면을 막고 올라온 쪽만 연다. 실내 가벽처럼 허리 위를 잘라 인물을 가리지 않는다.
func _stairhead(hall: Stair) -> void:
	frame=_over_stairs(hall)
	var edge := Stair.HALF+.1
	var reach := Stair.RUN+.165
	var middle := Stair.RUN*.5-.0825
	for side: float in [-1.,1.]:
		piece(Vector3(middle,HEAD*.5,side*edge),Vector3(reach,HEAD,.13),_plaster,true)
		detail(middle,.14,side*(edge+.075),reach,.28,.022,_paint)
		detail(middle,HEAD+.025,side*edge,reach+.04,.05,.17,"4b4a43")
		detail(Stair.RUN*.5,-Stair.RISE*.5,side*(Stair.HALF+.065),Stair.RUN,Stair.RISE,.03,"858174")
		detail(Stair.RUN+.02,HEAD*.5+.05,side*edge,.1,HEAD+.1,.18,"445a51")
	piece(Vector3(-.1,HEAD*.5,0),Vector3(.13,HEAD,edge*2+.13),_plaster,true)
	detail(-.176,.14,0,.022,.28,edge*2+.17,_paint)
	detail(-.1,HEAD+.025,0,.17,.05,edge*2+.17,"4b4a43")
	# 구멍 아래로 바깥이 비치지 않게 계단실 안벽과 최상층 바닥 일부를 그린다.
	detail(-.05,-.57,0,.05,1.12,Stair.HALF*2+.1,"858174")
	detail(-.9,-Stair.RISE-.03,0,1.9,.04,Stair.HALF*2+.9,"4f4c45")
	detail(Stair.RUN+.07,.012,0,.12,.022,Stair.HALF*2,"9a9c95")
	detail(Stair.RUN+.16,.008,0,.05,.014,Stair.HALF*2,"d5a04e")
	# 활짝 열어 바깥벽에 붙인 철문
	piece(Vector3(Stair.RUN-.5,HEAD*.5-.01,edge+.1),Vector3(.92,HEAD-.06,.045),"64786f",true)
	detail(Stair.RUN-.5,HEAD*.5,edge+.126,.72,HEAD-.32,.01,"74897f")
	detail(Stair.RUN-.87,.98,edge+.15,.13,.03,.05,"c3c7c2")
	_label("추락 주의",Vector3(Stair.RUN-.46,.8,edge+.134),.0021,"f3d46b")
	if hall.count>=7:
		_rod(Vector3(-.1,HEAD,edge),Vector3(-.1,3.8,edge),.022,STEEL)
		_turn("ball",Vector3(-.1,3.84,edge),.13,"c8321f")


func _arrange(room, hall: Stair, role: String, goal: Vector2) -> void:
	var area: Rect2=room.dims
	var found := []
	for j in range(ceili(maxf(area.position.y,goal.y-REACH)/1.5),ceili(minf(area.end.y,goal.y+REACH)/1.5)):
		for i in range(ceili(maxf(area.position.x,goal.x-REACH)/1.5),ceili(minf(area.end.x,goal.x+REACH)/1.5)):
			var p := Vector2(i,j)*1.5
			if hall.clear_space(Rect2(p,Vector2.ZERO).grow(.25)) and room.inside(p):found.append(p)
	found.sort_custom(func(a: Vector2, b: Vector2) -> bool:return a.distance_squared_to(goal)<b.distance_squared_to(goal))
	_spots=PackedVector2Array(found)
	_slots.sort_custom(func(a: Array, b: Array) -> bool:return a[0].distance_squared_to(goal)<b[0].distance_squared_to(goal))
	var plan: Array=PLANS.get(role,PLAIN)
	for index in plan.size():
		var kind: String=plan[index]
		# 앞 소품이 놓이지 못해도 다음 소품의 난수는 밀리지 않는다.
		_rng.seed=_key+(index+1)*7919
		if kind=="tank":
			_water(room,hall)
			continue
		if not _settle(room,hall,kind):continue
		match kind:
			"yard":_yard()
			"jars":_jars()
			"pots":_pots()
			"fans":_fans()
			"dish":_dish()
			"mast":_mast(not role in ["home","store"])
			"solar":_solar()
			"duct":_duct()
			"stock":_stock()
			"vent":_vent()


# 옥상에서는 물을 길을 수 있으므로 물탱크 없는 지붕을 남기지 않는다. 바닥에 자리가 없으면 계단실 위에 올린다.
func _water(room, hall: Stair) -> void:
	if hall.count>=6 and _settle(room,hall,"cistern"):
		_cistern()
	elif _settle(room,hall,"tank"):
		_tank()
	else:
		_perched(hall)


func _settle(room, hall: Stair, kind: String) -> bool:
	var extent: Vector2=SIZES[kind]
	if kind in OPEN and _in_open(room,hall,extent):return true
	if kind!="vent" and _at_wall(room,hall,extent):return true
	return kind in ["tank","cistern","yard"] and _in_open(room,hall,extent)


func _at_wall(room, hall: Stair, extent: Vector2) -> bool:
	var first := _rng.randi_range(0,_slots.size()>>2)
	for k in _slots.size():
		var slot: Array=_slots[(first+k)%_slots.size()]
		var inward: Vector2=slot[1]
		var center: Vector2=slot[0]+inward*(SKIN+.13+extent.y*.5)
		if _claim(room,hall,center,atan2(inward.x,inward.y),extent,Vector3(.3,LANE,0)):return true
	return false


func _in_open(room, hall: Stair, extent: Vector2) -> bool:
	var first := _rng.randi_range(0,_spots.size()>>2)
	for k in _spots.size():
		var center := _spots[(first+k)%_spots.size()]
		for turn: float in [0.,PI*.5]:
			if _claim(room,hall,center,_facing+turn,extent,Vector3.ONE*1.16):return true
	return false


# 소품과 둘레 통로가 지붕 안에 들어오고, 계단과 다른 소품에서 떨어진 자리만 쓴다. margin은 옆, 앞, 뒤 여유다.
func _claim(room, hall: Stair, center: Vector2, yaw: float, extent: Vector2, margin: Vector3) -> bool:
	var across := Vector2(cos(yaw),-sin(yaw))
	var ahead := Vector2(sin(yaw),cos(yaw))
	var bounds := Rect2(center,Vector2.ZERO)
	for u: float in [-.5,.5]:
		for v: float in [-.5,.5]:
			bounds=bounds.expand(center+across*extent.x*u+ahead*extent.y*v)
	if not hall.clear_space(bounds):return false
	for used in _taken:
		if used.grow(LANE).intersects(bounds):return false
	var wide := extent.x+margin.x*2
	var deep := extent.y+margin.y+margin.z
	var columns := ceili(wide/.7)
	var rows := ceili(deep/.7)
	for i in columns+1:
		for j in rows+1:
			var p := center+across*wide*(float(i)/columns-.5)+ahead*(deep*j/rows-extent.y*.5-margin.z)
			if not room.inside(p):return false
	_taken.append(bounds)
	frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(center.x,_deck,center.y))
	return true


# 집과 상가의 둥근 물통. 받침까지 1.97 m다.
func _tank() -> void:
	for x: float in [-.5,.5]:
		for z: float in [-.5,.5]:detail(x,.09,z,.28,.18,.28,CEMENT)
		detail(x,.23,0,.1,.1,1.36,STEEL)
	for i in 4:detail(0,.31,-.48+i*.32,1.36,.06,.1,STEEL)
	_turn("vat",Vector3(0,.34,0),1.,"d7a42c" if _rng.randf()<.62 else "2d6c98")
	for y: float in [.78,1.22]:_hoop(Vector3(0,y,0),.7,STEEL)
	_rod(Vector3(-.3,1.76,-.2),Vector3(-.3,1.9,-.2),.022,PIPE)
	_rod(Vector3(-.3,1.9,-.2),Vector3(-.3,1.9,-.8),.022,PIPE)
	_rod(Vector3(-.3,1.9,-.8),Vector3(-.3,.06,-.8),.022,PIPE)
	_rod(Vector3(.42,.5,.4),Vector3(.42,.5,.78),.03,STEEL)
	_rod(Vector3(.42,0,.78),Vector3(.42,.62,.78),.024,STEEL)
	_hoop(Vector3(.42,.63,.78),.075,"b3392b")
	_drum(Vector3(0,.98,0),.72,1.96)


func _perched(hall: Stair) -> void:
	frame=_over_stairs(hall)
	for x: float in [.08,.62,1.16]:detail(x,HEAD+.1,0,.09,.1,Stair.HALF*2+.46,STEEL)
	detail(.62,HEAD+.17,0,1.3,.04,1.3,STEEL)
	_turn("vat",Vector3(.62,HEAD+.19,0),.8,"d7a42c")
	_hoop(Vector3(.62,HEAD+.7,0),.56,STEEL)
	_rod(Vector3(.2,HEAD+.3,.26),Vector3(.2,HEAD+.3,Stair.HALF+.24),.025,PIPE)
	_rod(Vector3(.2,HEAD+.3,Stair.HALF+.24),Vector3(.2,0,Stair.HALF+.24),.025,PIPE)
	_drum(Vector3(.62,HEAD+.84,0),.56,1.3)


# 6층 이상 건물의 조립식 저수조. 패널 이음과 맨홀, 사다리를 드러낸다.
func _cistern() -> void:
	for x: float in [-1.2,-.4,.4,1.2]:detail(x,.13,0,.22,.26,2.2,CEMENT)
	for z: float in [-.86,.86]:detail(0,.34,z,3.06,.16,.12,STEEL)
	detail(0,1.17,0,2.96,1.5,1.96,"86918c")
	for row in 2:
		var y := .8+row*.75
		for side: float in [-1.,1.]:
			for i in 3:
				detail(i-1.,y,side*.985,.94,.69,.05,"cbd0c5")
				detail(i-1.,y,side*1.015,.55,.36,.04,"dcdfd5")
			for i in 2:
				detail(side*1.485,y,i-.5,.05,.69,.94,"cbd0c5")
				detail(side*1.515,y,i-.5,.04,.36,.55,"dcdfd5")
	detail(0,1.95,0,3.06,.06,2.06,"b0b7ac")
	_rod(Vector3(-.85,1.96,.35),Vector3(-.85,2.07,.35),.31,"78847f")
	_hoop(Vector3(-.85,2.07,.35),.33,STEEL)
	detail(-.85,2.1,.35,.24,.04,.04,"39413f")
	_rod(Vector3(.9,1.96,-.5),Vector3(.9,2.2,-.5),.045,PIPE)
	for x: float in [1.,1.34]:_rod(Vector3(x,0,1.21),Vector3(x,2.28,1.1),.018,STEEL)
	for k in 7:_rod(Vector3(1.,.28+k*.28,1.196-k*.0135),Vector3(1.34,.28+k*.28,1.196-k*.0135),.012,STEEL)
	_rod(Vector3(-1.2,.56,.9),Vector3(-1.2,.56,1.18),.05,STEEL)
	_rod(Vector3(-1.2,.7,1.18),Vector3(-1.2,0,1.18),.04,STEEL)
	_hoop(Vector3(-1.2,.71,1.18),.1,"b3392b")
	detail(-.5,1.62,1.045,.74,.22,.012,"255a90")
	_label("저수조",Vector3(-.5,1.62,1.054),.0024,"f2f1e6")
	_iron(Vector3(0,1.,0),Vector3(3.08,2.,2.1))


# 빨랫줄 앞 평상. 주전자와 신발을 남겨 사람이 쓰던 자리로 보이게 한다.
func _yard() -> void:
	for x: float in [-1.62,1.62]:
		_rod(Vector3(x,0,-.9),Vector3(x,.17,-.9),.16,CEMENT)
		_rod(Vector3(x,.1,-.9),Vector3(x,1.94,-.9),.028,STEEL)
		_rod(Vector3(x,1.9,-1.16),Vector3(x,1.9,-.64),.02,STEEL)
		_drum(Vector3(x,.97,-.9),.1,1.94)
	var dyes: Array[String]=["ddd9ca","5f7f9a","b5523f","e1c574","6c8768","3d4858","d6a09b"]
	for z: float in [-1.12,-.68]:
		_rod(Vector3(-1.62,1.9,z),Vector3(1.62,1.9,z),.006,"e4e5dc")
		var x := -1.4
		while x<1.:
			var wide := _rng.randf_range(.3,.72)
			var drop := _rng.randf_range(.42,.84)
			var dye := dyes[_rng.randi_range(0,dyes.size()-1)]
			if x+wide>1.45:break
			detail(x+wide*.5,1.9-drop*.5,z,wide,drop,.016,dye)
			if wide>.4 and wide<.56:
				for arm: float in [x-.05,x+wide+.05]:detail(arm,1.74,z,.13,.28,.014,dye)
			for peg: float in [x+.05,x+wide-.05]:detail(peg,1.91,z,.022,.06,.034,"d7b24c")
			x+=wide+_rng.randf_range(.12,.28)
	for x: float in [-1.32,.32]:
		for z: float in [-.1,.94]:detail(x,.17,z,.09,.34,.09,"5d3f29")
	detail(-.5,.36,.42,1.9,.09,1.36,"6f4c31")
	for i in 7:detail(-.5,.42,-.15+i*.19,1.94,.035,.165,"b58855" if i%2==0 else "a97b49")
	detail(-.68,.443,.42,1.24,.012,1.12,"c9a552")
	for x: float in [-.82,-.38]:
		for z: float in [.26,.58]:detail(x,.52,z,.04,.15,.04,"552a1d")
	detail(-.6,.6,.42,.6,.03,.44,"6b3322")
	_turn("ball",Vector3(-.72,.68,.4),.15,"d8b04c")
	_rod(Vector3(-.72,.74,.4),Vector3(-.72,.78,.4),.02,"3a3630")
	_rod(Vector3(-.45,.615,.5),Vector3(-.45,.67,.5),.032,"dfe2dc")
	for x: float in [.64,.76]:detail(x,.025,.9,.09,.05,.24,"3c6ea0")
	_turn("basin",Vector3(1.24,0,.5),.86,"9a4233")
	block(frame*Transform3D(Basis.IDENTITY,Vector3(-.5,.22,.42)),Vector3(1.96,.44,1.4))
	_iron(Vector3(1.24,.12,.5),Vector3(.5,.24,.5))


# 장독대. 벽돌 단 위에 큰 독과 작은 항아리를 두 줄로 놓는다.
func _jars() -> void:
	detail(0,.09,0,2.06,.18,.98,CEMENT)
	for i in 9:detail(-.92+i*.23,.09,.495,.21,.15,.03,"8d4a36" if i%2==0 else "9c5a43")
	for i in 3:_turn("jar",Vector3(-.66+i*.66,.18,-.17),_rng.randf_range(.92,1.06),"5a3526" if i!=1 else "472a20")
	for i in 4:
		if _rng.randf()<.15:continue
		_turn("jar",Vector3(-.72+i*.48,.18,.27),_rng.randf_range(.52,.7),"6b4330" if i%2==0 else "4f3024")
	block(frame*Transform3D(Basis.IDENTITY,Vector3(0,.45,0)),Vector3(2.06,.9,.98))


# 말라 버린 화분. 옥상 텃밭에서 실제로 키우는 작물과 헷갈리지 않게 푸른 잎을 두지 않는다.
func _pots() -> void:
	for i in 4:
		var x := -.87+i*.58
		var soil := .3
		if _rng.randf()<.5:
			detail(x,.14,0,.49,.28,.6,"dddcd2")
			detail(x,.285,0,.53,.03,.64,"e9e8e0")
			detail(x,soil,0,.42,.02,.53,"5b4634")
		else:
			soil=.15
			_turn("basin",Vector3(x,0,0),.72,"9a4233")
			_rod(Vector3(x,.1,0),Vector3(x,soil,0),.232,"5b4634")
		for k in _rng.randi_range(1,4):
			var stem := Vector3(x+_rng.randf_range(-.14,.14),soil,_rng.randf_range(-.17,.17))
			var tip := stem+Vector3(_rng.randf_range(-.13,.13),_rng.randf_range(.16,.44),_rng.randf_range(-.13,.13))
			_rod(stem,tip,.008,"8a6f48")
			piece(tip,Vector3(.11,.012,.05),"9b7c4c",false,_rng.randf()*TAU)
	block(frame*Transform3D(Basis.IDENTITY,Vector3(0,.2,0)),Vector3(2.3,.4,.66))


# 실외기 두 대. 팬 덮개와 배관이 보이는 쪽을 통로로 둔다.
func _fans() -> void:
	for x: float in [-.62,.5]:
		for foot: float in [-.32,.32]:detail(x+foot,.07,0,.06,.14,.46,STEEL)
		detail(x,.47,0,.86,.66,.34,"d3d2c6")
		detail(x,.81,0,.9,.03,.38,"b9b9ae")
		detail(x+.31,.47,.171,.2,.58,.008,"c2c2b7")
		for i in 6:detail(x+.31,.25+i*.07,.178,.16,.018,.008,"8d8f88")
		detail(x+.31,.72,.178,.12,.04,.006,"2c4f7c")
		_rod(Vector3(x-.12,.47,.166),Vector3(x-.12,.47,.176),.27,"1d2426")
		_rod(Vector3(x-.12,.47,.17),Vector3(x-.12,.47,.19),.055,"707877")
		for r: float in [.27,.2,.13]:_hoop(Vector3(x-.12,.47,.185),r,"c9c9bf",true)
		detail(x-.12,.47,.187,.52,.012,.008,"c9c9bf")
		detail(x-.12,.47,.187,.012,.52,.008,"c9c9bf")
		_rod(Vector3(x+.43,.32,-.04),Vector3(x+.52,.32,-.04),.028,PIPE)
		_rod(Vector3(x+.52,.32,-.04),Vector3(x+.52,.03,-.04),.028,PIPE)
		_rod(Vector3(x+.52,.03,-.04),Vector3(x+.52,.03,-.31),.028,PIPE)
		_iron(Vector3(x,.42,0),Vector3(.9,.84,.4))


func _dish() -> void:
	detail(0,.08,-.05,.46,.16,.46,CEMENT)
	_rod(Vector3(0,.12,-.05),Vector3(0,1.02,-.05),.03,STEEL)
	var aim := frame.basis.inverse()*_south
	var pose := Transform3D(Basis(Vector3.UP,atan2(aim.x,aim.z))*Basis(Vector3.RIGHT,deg_to_rad(46.)),Vector3(0,1.06,-.05))
	_put("dish",pose,"d4d6d1")
	_rod(pose*Vector3(0,.03,.38),pose*Vector3(0,.42,.05),.012,STEEL)
	_rod(pose*Vector3(0,.36,.05),pose*Vector3(0,.46,.03),.035,"e5e3d6")
	_iron(Vector3(0,.65,-.05),Vector3(.5,1.3,.5))


# 업무 시설은 판형 기지국 안테나, 주택과 상가는 가지 달린 TV 안테나를 단다.
func _mast(relay: bool) -> void:
	detail(0,.1,0,.5,.2,.5,CEMENT)
	_rod(Vector3(0,.1,0),Vector3(0,2.75,0),.03,STEEL)
	for i in 3:
		var a := i*TAU/3+.5
		var out := Vector3(sin(a),0,cos(a))
		_rod(Vector3(0,2.05,0),out*.42,.006,"9aa3a0")
		if relay:
			_rod(Vector3(0,2.2,0),Vector3(0,2.2,0)+out*.28,.014,STEEL)
			piece(Vector3(0,2.2,0)+out*.32,Vector3(.19,.98,.09),"dcdfdb",false,a)
	if relay:
		detail(0,.62,-.2,.46,.72,.2,"b8bdb4")
		detail(.1,.72,-.095,.14,.2,.012,"3a5a7e")
	else:
		_rod(Vector3(-.5,2.66,0),Vector3(.62,2.66,0),.012,"b5bcb9")
		for i in 8:
			var half := .36-i*.024
			_rod(Vector3(-.46+i*.145,2.66,-half),Vector3(-.46+i*.145,2.66,half),.007,"b5bcb9")
	_iron(Vector3(0,.6,-.05),Vector3(.5,1.2,.5))


# 앞이 낮은 패널 석 장. 남쪽에 가장 가까운 건물 축을 본다.
func _solar() -> void:
	var ground := frame
	for x: float in [-1.5,0.,1.5]:
		detail(x,.06,0,.2,.12,1.7,CEMENT)
		_rod(Vector3(x,.1,-.74),Vector3(x,1.06,-.74),.024,STEEL)
		_rod(Vector3(x,.1,.74),Vector3(x,.33,.74),.024,STEEL)
		_rod(Vector3(x,.12,.6),Vector3(x,.96,-.7),.016,STEEL)
	frame=ground*Transform3D(Basis(Vector3.RIGHT,deg_to_rad(27.)),Vector3(0,.72,0))
	for i in 3:
		var x := (i-1)*1.12
		detail(x,0,0,1.07,.045,1.72,"a9b1b4")
		detail(x,.022,0,1.01,.016,1.66,"14233b")
		for k in 5:detail(x-.336+k*.168,.031,0,.008,.004,1.64,"53698a")
		for k in 9:detail(x,.031,-.664+k*.166,1.,.004,.008,"53698a")
	frame=ground
	detail(1.2,.5,-.86,.42,.5,.14,"c9ccc4")
	_iron(Vector3(0,.6,0),Vector3(3.36,1.2,1.7))


# 주방과 기계실 배기 덕트, 끝에 단 원심 송풍기.
func _duct() -> void:
	detail(-1.45,.46,-.1,.5,.92,.5,"a2aaa9")
	detail(-1.45,.03,-.1,.66,.06,.66,STEEL)
	detail(-.15,.66,-.1,2.2,.5,.5,"a9b1b0")
	for i in 5:detail(-1.16+i*.52,.66,-.1,.04,.57,.57,"879190")
	for x: float in [-.7,.3]:
		for z: float in [-.3,.1]:detail(x,.2,z,.05,.42,.05,STEEL)
	_rod(Vector3(1.3,.66,-.36),Vector3(1.3,.66,.16),.42,"728890")
	_rod(Vector3(1.3,.66,.16),Vector3(1.3,.66,.42),.15,"2f5c86")
	_hoop(Vector3(1.3,.66,.17),.42,"55676d",true)
	detail(1.3,.12,-.1,.8,.24,.56,STEEL)
	detail(1.3,1.2,-.1,.44,.4,.44,"a9b1b0")
	for x: float in [1.12,1.48]:detail(x,1.46,-.1,.025,.14,.4,STEEL)
	detail(1.3,1.55,-.1,.62,.04,.62,"879190")
	detail(-.15,.004,.3,2.6,.006,.34,_grime)
	_iron(Vector3(-.4,.6,-.1),Vector3(2.62,1.2,.62))
	_iron(Vector3(1.3,.78,.02),Vector3(.86,1.56,.82))


# 방수 도료 통과 호스. 통의 색은 이 지붕에 칠한 색과 같다.
func _stock() -> void:
	for i in 4:
		var at := Vector3(-.58+(i%3)*.3,.36*floori(i/3.),-.1)
		_rod(at,at+Vector3.UP*.33,.135,"cdcfc6")
		_rod(at+Vector3.UP*.33,at+Vector3.UP*.355,.142,_paint)
		detail(at.x,at.y+.17,.036,.15,.12,.012,_paint)
	for i in 4:_hoop(Vector3(.45,.025+i*.035,0),.24-i*.012,"3b8652")
	_rod(Vector3(.45,.13,.2),Vector3(.2,.02,.29),.012,"3b8652")
	_rod(Vector3(-.72,0,.16),Vector3(-.66,1.22,-.27),.013,"ad8a55")
	_rod(Vector3(-.76,1.22,-.27),Vector3(-.56,1.22,-.27),.035,"d8d4c4")
	_iron(Vector3(-.28,.19,-.1),Vector3(.9,.38,.3))


func _vent() -> void:
	detail(0,.12,0,.46,.24,.46,_paint)
	_rod(Vector3(0,.2,0),Vector3(0,.5,0),.13,"a9b0ad")
	_rod(Vector3(0,.48,0),Vector3(0,.53,0),.19,"8e9693")
	_turn("ball",Vector3(0,.68,0),.36,"b9bfbb")
	for i in 14:
		var a := i*TAU/14
		piece(Vector3(sin(a)*.18,.68,cos(a)*.18),Vector3(.012,.27,.07),"dfe3df",false,a+.7)
	_rod(Vector3(0,.84,0),Vector3(0,.88,0),.07,"8e9693")
	_drum(Vector3(0,.45,0),.26,.9)


func _put(form: String, pose: Transform3D, tint: String) -> void:
	if not _cast.has(form):_cast[form]=[]
	_cast[form].append([frame*pose,Color(tint)])


func _turn(form: String, at: Vector3, size: float, tint: String) -> void:
	_put(form,Transform3D(Basis.from_scale(Vector3.ONE*size),at),tint)


func _rod(a: Vector3, b: Vector3, radius: float, tint: String) -> void:
	var span := a.distance_to(b)
	if span<.001:return
	var up := (b-a)/span
	var side := Vector3.RIGHT if absf(up.x)<.9 else Vector3.BACK
	var depth := side.cross(up).normalized()
	side=up.cross(depth)
	_put("rod",Transform3D(Basis(side*radius*2,up*span,depth*radius*2),(a+b)*.5),tint)


func _hoop(at: Vector3, radius: float, tint: String, upright := false) -> void:
	var pose := Basis(Vector3.RIGHT,PI*.5) if upright else Basis.IDENTITY
	_put("hoop",Transform3D(pose.scaled(Vector3.ONE*radius*2),at),tint)


func _label(words: String, at: Vector3, pixel: float, tint: String) -> void:
	var board := Label3D.new()
	board.text=words
	board.font_size=64
	board.pixel_size=pixel
	board.outline_size=0
	board.modulate=Color(tint)
	board.transform=frame*Transform3D(Basis.IDENTITY,at)
	add_child(board)


# 철제 소품에 맞은 탄은 금속음을 낸다. 난간과 벽, 콘크리트 단은 옥상 몸체의 충돌을 쓴다.
func _iron(at: Vector3, extent: Vector3) -> void:
	var hull := BoxShape3D.new()
	hull.size=extent
	_solid(hull,at)


func _drum(at: Vector3, radius: float, tall: float) -> void:
	var hull := CylinderShape3D.new()
	hull.radius=radius
	hull.height=tall
	_solid(hull,at)


func _solid(hull: Shape3D, at: Vector3) -> void:
	var collider := CollisionShape3D.new()
	collider.shape=hull
	collider.transform=frame*Transform3D(Basis.IDENTITY,at)
	_metal.add_child(collider)


func finish() -> void:
	super()
	if not _glaze:
		_glaze=StandardMaterial3D.new()
		_glaze.vertex_color_use_as_albedo=true
		_glaze.vertex_color_is_srgb=true
		_glaze.roughness=.52
		_glaze.cull_mode=BaseMaterial3D.CULL_DISABLED
	for form: String in _cast:
		var rows: Array=_cast[form]
		var batch := MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.use_colors=true
		batch.mesh=_form(form)
		batch.instance_count=rows.size()
		for i in rows.size():
			batch.set_instance_transform(i,rows[i][0])
			batch.set_instance_color(i,rows[i][1])
		var visual := MultiMeshInstance3D.new()
		visual.multimesh=batch
		visual.material_override=_glaze
		add_child(visual)
	_cast.clear()


static func _form(id: String) -> Mesh:
	if _forms.has(id):return _forms[id]
	var mesh: Mesh
	match id:
		"ball":
			var globe := SphereMesh.new()
			globe.radial_segments=18
			globe.rings=9
			mesh=globe
		"hoop":
			var torus := TorusMesh.new()
			torus.inner_radius=.465
			torus.outer_radius=.5
			torus.rings=26
			torus.ring_segments=6
			mesh=torus
		"vat":
			var rim := PackedVector3Array([Vector3(0,0,.6),Vector3(.63,0,.6),Vector3(.66,.05,.78)])
			for k in 5:
				var y := .14+k*.22
				rim.append_array(PackedVector3Array([Vector3(.66,y,.84),Vector3(.685,y+.03,.98),
					Vector3(.685,y+.1,.98),Vector3(.66,y+.13,.8)]))
			rim.append_array(PackedVector3Array([Vector3(.66,1.27,.92),Vector3(.6,1.39,.97),Vector3(.42,1.47,1),
				Vector3(.25,1.5,1),Vector3(.25,1.56,.75),Vector3(.275,1.56,.8),Vector3(.275,1.61,.92),
				Vector3(.1,1.63,.98),Vector3(0,1.63,.98)]))
			mesh=_lathe(rim,28)
		"jar":
			mesh=_lathe(PackedVector3Array([Vector3(0,0,.5),Vector3(.15,0,.55),Vector3(.2,.07,.75),Vector3(.25,.2,.92),
				Vector3(.27,.31,1),Vector3(.258,.41,.95),Vector3(.215,.5,.85),Vector3(.178,.54,.72),Vector3(.19,.565,.9),
				Vector3(.205,.575,.8),Vector3(.21,.6,.95),Vector3(.13,.635,1),Vector3(.055,.65,.8),Vector3(.05,.685,.9),
				Vector3(0,.69,.95)]),20)
		"basin":
			mesh=_lathe(PackedVector3Array([Vector3(0,0,.55),Vector3(.255,0,.6),Vector3(.355,.245,.9),Vector3(.385,.25,1),
				Vector3(.385,.272,1),Vector3(.345,.272,.95),Vector3(.25,.03,.55),Vector3(0,.03,.5)]),22)
		"dish":
			mesh=_lathe(PackedVector3Array([Vector3(0,0,1),Vector3(.12,.009,1),Vector3(.24,.036,1),Vector3(.34,.072,.98),
				Vector3(.42,.11,.94)]),26)
		_:
			var tube := CylinderMesh.new()
			tube.top_radius=.5
			tube.bottom_radius=.5
			tube.height=1.
			tube.radial_segments=14
			tube.rings=1
			mesh=tube
	_forms[id]=mesh
	return mesh


# (반지름, 높이, 밝기) 단면을 한 바퀴 돌린다. 꺾인 모서리는 남기고 완만한 곳만 부드럽게 잇는다.
static func _lathe(rim: PackedVector3Array, sides: int) -> ArrayMesh:
	var pen := SurfaceTool.new()
	pen.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slopes := PackedVector2Array()
	for i in range(1,rim.size()):
		slopes.append(Vector2(rim[i].y-rim[i-1].y,rim[i-1].x-rim[i].x).normalized())
	for i in range(1,rim.size()):
		var own := slopes[i-1]
		var lower := own
		var upper := own
		if i>1 and own.dot(slopes[i-2])>.6:lower=(own+slopes[i-2]).normalized()
		if i<slopes.size() and own.dot(slopes[i])>.6:upper=(own+slopes[i]).normalized()
		for j in sides:
			for corner: Vector2i in [Vector2i(0,0),Vector2i(1,1),Vector2i(1,0),Vector2i(0,0),Vector2i(0,1),Vector2i(1,1)]:
				var v := rim[i-1+corner.x]
				var n := upper if corner.x==1 else lower
				var angle := TAU*(j+corner.y)/sides
				pen.set_normal(Vector3(n.x*cos(angle),n.y,n.x*sin(angle)))
				pen.set_color(Color(v.z,v.z,v.z))
				pen.add_vertex(Vector3(v.x*cos(angle),v.y,v.x*sin(angle)))
	return pen.commit()
