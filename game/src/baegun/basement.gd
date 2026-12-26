extends RefCounted
## 좌표는 1층 현관을 기준으로 한다. 난간과 계단은 지상에서도 보이고 실내 가구는 지하층에만 둔다.
const Fixtures:=preload("res://src/baegun/fixtures.gd")
const TINT:={"garage":"dba13f","pantry":"88af72","metro":"36abb4","bunker":"cdb766",
	"morgue":"83b7ae","vault":"c0a775","shelter":"ed8857"}
const STOCK:={"garage":["tools","locker","tools"],"pantry":["pantry","grocery","grocery"],
	"metro":["locker","desk","grocery"],"bunker":["arms","locker","tools"],
	"morgue":["medicine","desk","medicine"],"vault":["locker","desk","locker"],
	"shelter":["pantry","medicine","grocery"]}
var f:Fixtures
var scheme:String
var stripe:String
var y:float
var a:Rect2


static func rail(room) -> void:
	var h=room.hall
	var plan=h.below
	var guard:=Fixtures.new()
	guard.collision_only=room.collision_only
	room.downstairs.add_child(guard)
	guard.global_transform=room.global_transform
	var x:float=h.foot.x
	var z:float=h.foot.y
	# 지상에서 보이는 계단 옆의 빈 공간을 어두운 옹벽으로 막는다.
	var lining:=Fixtures.new()
	lining.collision_only=room.collision_only
	room.add_child(lining)
	lining.name="Lining"
	for sign_z in [-1.,1.]:
		lining.detail(h.box.get_center().x,plan.bottom+1.48,z+sign_z*.91,5.64,2.93,.075,"373d3e")
	lining.detail(h.box.get_center().x,plan.bottom-.09,z,11.,.06,8.,"20282b")
	lining.finish()
	# 위층 계단이 없는 입구도 난간 너머로 떨어지지 않게 한다.
	if h.count==1:
		for side in [-1.,1.]:
			for i in 8:
				var px:float=x+h.direction*(h.RUN*i/7.)
				var pz:float=z+side*h.HALF
				guard.detail(px,room.height_at(Vector2(px,pz))+.46,pz,.064,.95,.064,"576263")
			var center:=Vector2(x+h.direction*h.RUN*.5,z+side*h.HALF)
			guard.piece(Vector3(center.x,room.height_at(center)+.85,center.y),Vector3(h.RUN,.105,.105),"f0b94f",true)
		guard.piece(Vector3(x,room.height_at(h.foot)+.44,z),Vector3(.11,.92,h.HALF*2),"6b7470",true)
	for j in 9:
		guard.detail(x+h.direction*(h.RUN+.095),plan.lip+.055,z+(j-4)*.18,.17,.018,.16,"efbc53" if j%2==0 else "343837")
	if plan.ladder.is_finite():
		var l:Vector2=plan.ladder
		for side in [-1.,1.]:
			guard.detail(l.x+side*.37,plan.bottom+2.,l.y-.32,.068,4.,.076,"e9a843")
			guard.piece(Vector3(l.x+side*.59,plan.lip+.43,l.y),Vector3(.075,.92,1.23),"606966",true)
			guard.detail(l.x+side*.59,plan.lip+.91,l.y,.095,.08,1.25,"dfa343")
		guard.piece(Vector3(l.x,plan.lip+.42,l.y-.59),Vector3(1.2,.9,.07),"4e5659",true)
		guard.piece(Vector3(l.x,plan.lip+.065,l.y+.575),Vector3(1.12,.13,.07),"d89239",true)
		for i in 12:
			guard.detail(l.x,plan.bottom+.22+i*.277,l.y-.32,.76,.058,.09,"c9c2a6")
	guard.finish()


func build(room) -> void:
	var plan=room.hall.below
	f=room.fittings
	scheme=plan.kind
	stripe=TINT[scheme]
	y=plan.bottom
	a=plan.area
	var center:=a.get_center()
	var size:=a.size
	var lo:=a.position
	var hi:=a.end
	f.frame=Transform3D(Basis.IDENTITY,Vector3(0,y,0))
	f.block(Transform3D(Basis.IDENTITY,Vector3(center.x,y-.105,center.y)),Vector3(size.x,.21,size.y))
	if not f.collision_only:
		var floor_mesh:=MeshInstance3D.new()
		var tile:=PlaneMesh.new()
		tile.size=size
		floor_mesh.mesh=tile
		floor_mesh.position=Vector3(center.x,y,center.y)
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://src/baegun/finish.gdshader")
		mat.set_shader_parameter("base",3 if scheme in ["morgue","metro","vault"] else 5)
		mat.set_shader_parameter("hue",Color("829295") if scheme in ["morgue","metro"] else Color("787c76"))
		floor_mesh.material_override=mat
		f.add_child(floor_mesh)
	for side in [-1.,1.]:
		_wall(center.x,center.y+side*size.y*.5,size.x,.16)
		_wall(center.x+side*size.x*.5,center.y,.16,size.y)
	# 계단을 돌아가는 통로의 양 끝을 비운다.
	var split:=lo.y+4.35
	if size.y>10.:
		split=minf(split,room.hall.foot.y-2.23)
		var gap:=2.25 if scheme=="metro" else 1.85
		var w:float=(size.x-gap)*.5
		_wall(lo.x+w*.5,split,w,.14)
		_wall(hi.x-w*.5,split,w,.14)
		for s in [-1.,1.]:
			f.detail(center.x+s*gap*.5,.53,split,.13,1.06,.21,stripe)
			f.detail(center.x+s*.71,.017,split,.08,.022,1.5,"d5d4bf")
	# 동선을 침범하지 않는 벽 쪽 수납장. 지상과 키를 공유하지 않는다.
	var slots:Array=STOCK[scheme]
	for i in 3:
		var point:=Vector2(lo.x+1.5+i*2.14,lo.y+.65)
		if scheme=="metro":point=Vector2(lo.x+1.45+i*1.82,hi.y-.68)
		if room.hall.box.grow(1.24).has_point(point):continue
		var look=room.Habitat.look(room.entry.id,0,20+i,room.entry.role)
		room._shelf(point,slots[i],PI if scheme=="metro" else 0.,look)
	f.frame=Transform3D(Basis.IDENTITY,Vector3(0,y,0))
	for i in range(1,int(size.x/3.)):
		var px:=lo.x+i*3.
		f.detail(px,.014,hi.y-.35,.65,.014,.05,stripe)
	match scheme:
		"garage":_garage()
		"morgue":_morgue()
		"pantry":_pantry()
		"bunker":_bunker()
		"shelter":_shelter()
		"vault":_vault()
		"metro":_metro()
	if scheme not in ["garage","bunker"]:_work_area(room.hall,split)
	if not f.collision_only:
		# 출입부 비상등과 대피 유도선은 정전에도 남는다.
		var escape:=OmniLight3D.new()
		escape.position=Vector3(room.hall.foot.x,y+2.28,room.hall.foot.y+1.3)
		escape.light_color=Color("b7dbe2")
		escape.omni_range=6.7
		escape.light_energy=1.82
		f.add_child(escape)
		for i in range(1,int(size.x)):
			f.detail(lo.x+i,.029,hi.y-.95,.83,.017,.035,"bdb58e")
		for i in range(1,int(size.y)):
			f.detail(lo.x+.11,.41,lo.y+i,.08,.74,.12,"425558")
		_sign(plan.NAMES[scheme],Vector3(center.x,y+.84,lo.y+.135))
		for x in [lo.x+2.5,hi.x-2.5]:
			var light:=OmniLight3D.new()
			light.position=Vector3(x,y+2.15,lo.y+1.95)
			light.omni_range=5.8
			light.light_color=Color("ffc982" if scheme in ["bunker","garage","vault"] else "a7e3ed")
			light.light_energy=3.18
			light.light_specular=.32
			f.add_child(light)
			f.detail(x,1.36,lo.y+.16,1.43,.105,.12,"faffdd")
	f.frame=Transform3D.IDENTITY


func _wall(x:float,z:float,w:float,d:float) -> void:
	f.block(Transform3D(Basis.IDENTITY,Vector3(x,y+1.47,z)),Vector3(w,2.94,d))
	f.occlude(Vector3(x,y+1.89,z),Vector3(w if w>d else 0.,2.04,d if d>w else 0.))
	f.detail(x,.47,z,w,.94,d,"798380")
	f.detail(x,.11,z,w+.029,.2,d+.029,"374347")
	f.detail(x,.68,z,w+.023,.13,d+.023,stripe)
	f.detail(x,.965,z,w+.03,.074,d+.03,"b3b6aa")


func _sign(caption:String, where:Vector3) -> void:
	var plate:=Label3D.new()
	plate.text="B1   "+caption
	plate.position=where
	plate.pixel_size=.006
	plate.font_size=46
	plate.modulate=Color("f8edce")
	plate.outline_modulate=Color("183136")
	plate.outline_size=10
	plate.double_sided=true
	f.add_child(plate)


func _garage() -> void:
	# 103동 동쪽 끝의 이중 배관과 제어반은 기계실 안쪽에 둔다.
	var right:=a.end.x
	var z:=a.end.y
	_wall(right-3.5,z-2.35,.16,4.7)
	_wall(right-3.5,a.position.y+1.81,.16,3.62)
	for i in 3:
		var x:=right-2.65+i*.83
		f.piece(Vector3(x,.73,z-1.),Vector3(.72,1.46,.6),"55666a",true)
		f.detail(x,.96,z-1.31,.52,.34,.04,"252f36")
		f.detail(x+.13,1.15,z-1.34,.075,.075,.045,"e4774b")
		f.detail(x,1.4,z-.57,.105,.89,.105,"b38a46")
	for i in 2:f.detail(right-.29,.68+i*.32,a.get_center().y,.18,.17,a.size.y-.4,"be6846" if i==0 else "628f93")
	var spaces:=clampi(int((a.size.x-16.)/2.85),2,7)
	for i in spaces+1:f.detail(right-4.5-2.85*i,.018,z-2.74,.084,.012,5.1,"dee1cd")
	for i in spaces:
		var x:=right-5.925-i*2.85
		f.detail(x,.05,z-.55,1.54,.10,.19,"deaa45")
		if i%3==0:
			var at:=Vector3(x,y,z-2.84)
			f.block(Transform3D(Basis.IDENTITY,at+Vector3.UP*.76),Vector3(1.87,1.52,4.21))
			if not f.collision_only:
				var car:=preload("res://src/world/road_car.gd").new()
				f.add_child(car)
				car.position=at
				car.build(1+i)
				car.collision(false)
		if i%3==1:
			var column:=x-1.43
			f.piece(Vector3(column,.79,z-5.26),Vector3(.38,1.58,.38),"7d807c",true)
			f.detail(column,.72,z-5.26,.399,.53,.399,"e19b35")
			for j in 3:f.detail(column,.52+j*.177,z-5.26,.41,.094,.41,"2e3436")
			if not f.collision_only:
				var lamp:=OmniLight3D.new()
				lamp.position=Vector3(column,y+2.6,z-4.4)
				lamp.omni_range=7.
				lamp.light_color=Color("c9e9f6")
				lamp.light_energy=3.4
				f.add_child(lamp)
	for i in 3:
		f.detail(right-1.73,.82+i*.27,z-1.34,2.68,.067,.062,"9a7252")
	for i in range(1,int(a.size.x/2.)):
		f.detail(a.position.x+2.*i,.022,z-6.03,1.19,.012,.085,"dddcca")
	if not f.collision_only:
		_sign("기계실",Vector3(right-1.62,y+1.45,a.position.y+.23))
		_fill(Vector2(right-1.6,z-2.4),"a4daca",2.4)


func _morgue() -> void:
	var x:=a.end.x-3.2
	var z:=a.position.y
	f.piece(Vector3(x,.91,z+.72),Vector3(5.72,1.82,1.29),"67797f",true)
	for j in 5:
		for k in 3:
			var pos:=x-2.22+j*1.11
			f.detail(pos,.32+k*.58,z+1.39,1.055,.54,.041,"abbaba")
			f.detail(pos,.37+k*.58,z+1.43,.35,.08,.07,"46565d")
			f.detail(pos-.33,.48+k*.58,z+1.43,.19,.1,.03,"e6e5cf")
	for j in 2:
		var px:=x-1.35+2.69*j
		f.piece(Vector3(px,.79,z+2.72),Vector3(2.1,.11,.78),"ced9d4",true)
		for s in [-1.,1.]:f.detail(px+s*.77,.36,z+2.72,.096,.78,.61,"76888e")
		f.detail(px,.87,z+2.72,1.89,.082,.68,"6b9297")


func _pantry() -> void:
	# 가장 작은 지점에서도 왼쪽 식품 수납장 세 개의 조사 공간을 남긴다.
	for j in clampi(floori((a.size.x-7.12)/1.45),1,6):
		var x:=a.end.x-1.3-j*1.45
		f.piece(Vector3(x,.47,a.position.y+.86),Vector3(1.33,.94,1.18),"785239",true)
		for k in 3:
			for n in 2:
				var px:=x+n*.66-.33
				f.detail(px,.21+k*.405,a.position.y+.86,.61,.38,1.13,["c68d54","d6c29c","798655"][(j+n+k)%3])
				f.detail(px,.23+k*.405,a.position.y+1.436,.25,.112,.018,"f2e6c8")


func _bunker() -> void:
	for j in 2:
		var x:=a.end.x-1.6-j*2.36
		f.piece(Vector3(x,.4,a.position.y+.78),Vector3(2.1,.8,.96),"464f4b",true)
		for k in 3:
			f.detail(x+k*.64-.64,.82,a.position.y+.8,.56,.21,.68,"63694c")
			f.detail(x+k*.64-.64,.84,a.position.y+1.15,.16,.067,.02,"e7c16b")
	for i in 5:
		f.detail(a.position.x+.23,.53,a.end.y-1.83-i*1.29,.27,1.04,.77,"4d5b50")


func _shelter() -> void:
	for i in 3:
		var x:=a.end.x-1.8-i*2.61
		f.piece(Vector3(x,.23,a.position.y+2.5),Vector3(2.24,.46,.92),"4b504a",true)
		for h in [.52,1.45]:
			f.detail(x,h,a.position.y+2.5,2.23,.15,.9,"788c76")
			f.detail(x-.77,h+.14,a.position.y+2.5,.51,.13,.8,"d1c7ac")
		for side in [-1,1]:f.detail(x+side*1.07,.86,a.position.y+2.5,.075,1.72,.91,"586464")


func _vault() -> void:
	var x:=a.end.x-.65
	var z:=a.position.y+2.2
	if a.size.x<11.:z+=.58
	f.piece(Vector3(x,.98,z),Vector3(.89,1.96,3.8),"3e494e",true)
	for i in 6:
		for j in 4:
			f.detail(x-.46,.31+j*.45,z-1.53+i*.61,.075,.39,.562,"929991")
			f.detail(x-.514,.31+j*.45,z-1.53+i*.61,.046,.08,.18,"c8b388")
	f.piece(Vector3(x-2.14,.99,z-.36),Vector3(.31,1.98,2.08),"53606a",true)
	for i in 12:
		var angle:=i*TAU/12.
		f.detail(x-2.36,.98+.54*sin(angle),z-.36+.54*cos(angle),.11,.2,.24,"bdb299")


func _metro() -> void:
	# 두 줄의 방호벽 사이를 걸어서 개찰구에서 승강장까지 이동한다.
	var x0:=a.position.x
	var z:=a.position.y
	f.piece(Vector3(a.get_center().x,1.,z+.56),Vector3(a.size.x-.36,2.,.96),"adbab7",true)
	f.detail(a.get_center().x,.66,z+1.07,a.size.x-.36,.18,.067,"177981")
	for i in int(a.size.x/2.1):
		var x:=x0+1.4+i*2.1
		if i%2==0:
			f.detail(x,1.36,z+1.08,1.59,.78,.06,"30454b")
			f.detail(x,1.87,z+1.1,1.59,.073,.06,"dbded4")
		else:
			for s in [-1.,1.]:
				f.detail(x+s*.37,.96,z+1.09,.70,1.86,.07,"77878a")
				f.detail(x+s*.37,1.32,z+1.15,.47,.70,.06,"2b4349")
	for i in 2:
		var px:=a.end.x-1.05-i*1.4
		f.piece(Vector3(px,.86,a.end.y-.79),Vector3(1.07,1.72,1.),"315a61" if i else "9d5143",true)
		f.detail(px,1.24,a.end.y-1.312,.94,.59,.06,"bccecd")
		f.detail(px,.31,a.end.y-1.312,.75,.24,.055,"262f36")
		for j in 5:f.detail(px-.34+.17*j,1.25,a.end.y-1.36,.107,.27,.063,"546868" if j%2 else "a88244")
	var mid:=a.get_center().x
	for side in [-1.,1.]:
		_wall(mid+side*1.47,a.position.y+6.23,.16,3.75)
		f.piece(Vector3(mid+side*.98,.51,a.position.y+3.27),Vector3(.45,1.02,1.48),"64777b",true)
		f.detail(mid+side*.98,1.05,a.position.y+3.27,.33,.049,.45,"82cda5")
		f.detail(mid+side*.53,.018,a.position.y+5.56,.14,.02,6.77,"dcb751")
	for i in range(1,int(a.size.x)-1):
		f.detail(a.position.x+i,.015,a.position.y+1.7,.91,.02,.22,"ecc859")


func _fill(p:Vector2,tint:String,strength:float) -> void:
	if f.collision_only:return
	var lamp:=OmniLight3D.new()
	lamp.position=Vector3(p.x,y+2.35,p.y)
	lamp.light_color=Color(tint)
	lamp.light_energy=strength
	lamp.light_specular=.26
	lamp.omni_range=5.75
	f.add_child(lamp)


# 도면마다 계단 위치가 다르다. 좌우에 작업대를 두되 출입구, 양쪽 계단참과 중앙 통로를 비운다.
func _work_area(hall,split:float) -> void:
	var narrow:=a.size.y<10.
	var back:=a.position.y+1.72 if narrow else split
	var front:=a.end.y-(1.3 if scheme=="metro" else 0.)
	if front-back<4.65:return
	for side:float in [-1.,1.]:
		var x:=a.get_center().x+side*(a.size.x*.5-3.18)
		if absf(x-a.get_center().x)<3.5:continue
		var z:=lerpf(back,front,.43 if side<0 else .58)
		var occupied:=Rect2(x-1.45,z-.67,2.9,1.34)
		if hall.box.grow(1.72).intersects(occupied):
			z=back+2.08
			occupied.position.y=z-.67
			if hall.box.grow(1.72).intersects(occupied):continue
		if z>front-1.87:continue
		var cool:=scheme in ["morgue","metro"]
		_fill(Vector2(x,z),"b4dbed" if cool else "f3ce94",1.67)
		for end in [-1.,1.]:
			f.detail(x,.013,z+end*.85,3.09,.014,.044,stripe)
			f.detail(x+end*1.55,.013,z,.044,.014,1.74,stripe)
		match scheme:
			"vault":
				# 현금 분류대, 지폐 계수기와 봉인 봉투
				f.piece(Vector3(x,.42,z),Vector3(2.58,.84,1.06),"464f4c",true)
				f.detail(x,.87,z,2.73,.086,1.14,"937960")
				f.detail(x-.72,1.04,z,.57,.27,.47,"c6c4ac")
				f.detail(x-.72,1.18,z,.36,.029,.15,"273c3f")
				for j in 6:
					var px:=x+.12+(j%3)*.35
					var pz:=z-.18+floorf(j/3.)*.37
					f.detail(px,.97,pz,.27,.125,.19,"aabc8e" if j%2 else "c5b082")
					f.detail(px,1.04,pz,.058,.019,.19,"efe5cd")
			"pantry":
				# 벽면 수납장 앞에 운반용 통로를 남긴다
				f.detail(x,.1,z,2.66,.2,1.04,"685641")
				f.block(f.frame.translated(Vector3(x,.75,z)),Vector3(2.6,1.38,1.01))
				for j in 3:
					f.detail(x,.2+.51*j,z,2.66,.085,1.04,"76817b")
					for k in 4:
						var px:=x-.96+.64*k
						f.detail(px,.419+.51*j,z,.6,.34,.91,["9f704c","959751","c09961"][(j+k)%3])
						f.detail(px,.46+.51*j,z+.47,.25,.14,.02,"fbedd6")
				for end in [-1.,1.]:f.detail(x+end*1.31,.76,z,.072,1.49,1.03,"465a58")
			"morgue":
				f.piece(Vector3(x,.48,z),Vector3(2.1,.96,.84),"778583",true)
				f.detail(x,.98,z,2.25,.068,.94,"e3ebe2")
				f.detail(x,1.03,z,1.85,.044,.7,"809a9b")
				for i in 11:
					f.detail(x-1.19+i*.231,1.06,z-.55,.235,1.38,.05,"6d9596" if i%2 else "81a8aa")
				f.detail(x,1.81,z-.55,2.77,.058,.06,"c0ceca")
				for end in [-1.,1.]:f.detail(x+end*1.32,.91,z-.55,.054,1.8,.06,"a2b5b7")
			"metro":
				f.piece(Vector3(x,.27,z),Vector3(2.42,.54,.62),"496567",true)
				for i in 4:
					f.detail(x-.91+i*.61,.56,z,.57,.086,.67,"87b1b8")
					f.detail(x-.91+i*.61,.79,z-.32,.57,.49,.083,"6895a3")
				f.detail(x,.3,z-.5,.49,.6,.28,"42565d")
				f.detail(x,1.48,z-.5,1.62,.69,.11,"dbdfd3")
				f.detail(x,1.48,z-.43,1.43,.09,.038,"187476")
				for i in 6:f.detail(x-.65+.26*i,1.48,z-.4,.113,.14,.023,"e3b04a" if i==2 else "28393e")
			"shelter":
				f.piece(Vector3(x,.25,z),Vector3(2.47,.5,1.03),"575f4d",true)
				f.detail(x,.55,z,2.55,.12,1.08,"788469")
				f.detail(x-.87,.69,z,.59,.18,.88,"e7dcc3")
				f.detail(x+.59,.7,z,1.26,.19,1.06,"9e6949" if side<0 else "577889")
				f.detail(x+.02,.81,z,.06,.04,1.03,"d0bb90")
