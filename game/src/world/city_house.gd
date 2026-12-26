extends Node3D
## 외벽과 안쪽을 분리해 카메라만 잘라낸다. 문턱과 닫힌 문은 서버에서도 같은 위치다.
const Region:=preload("res://src/world/region.gd")
const LoftDecor := preload("res://src/world/loft_decor.gd")
const H := Region.HEIGHT
const X := Region.STAIR_X
const A := Region.START_Z
const B := Region.END_Z
const TRIM:=["754f41","c57631","247967","497eb2","475f70","825139","244371","885068","9b4b35","465861"]
const WALL:=["d2ba95","c3b99e","c6d5ce","bdd1d3","939896","b4a48a","adb6b9","cdc3b3","c49a77","818f98"]
const NAME:=["","한들 마트","온누리약국","푸른 의원","한길 자동차","동네 철물","치안센터","마루 의류","한밭 식당","물류센터"]
const COLORS:=["cdb472","b0623d","98ad74","afced1","ad9186","e4d2a1"]
var _batch:Array=[]
var _upper:=Node3D.new()
var _base:=Node3D.new()
var _roof:=Node3D.new()
var _loft:Node3D
var _steps:Node3D
var _shell:Node3D
var _inside:=Node3D.new()
var _door:=StaticBody3D.new()
var _closed:=Node3D.new()
var _dots:Array[Node3D]=[]
static var _mesh:BoxMesh
static var _cache:Dictionary={}

func _box(x:float,y:float,z:float,w:float,h:float,d:float,c:String) -> void:
	_batch.append([Transform3D(Basis.from_scale(Vector3(w,h,d)),Vector3(x,y,z)),Color(c)])

func _finish(root:Node3D,key:String)->void:
	if not _cache.has(key):
		var m:=MultiMesh.new()
		m.transform_format=MultiMesh.TRANSFORM_3D
		m.use_colors=true
		m.mesh=_mesh
		m.instance_count=_batch.size()
		for i in _batch.size():
			m.set_instance_transform(i,_batch[i][0])
			m.set_instance_color(i,_batch[i][1])
		_cache[key]=m
	_batch.clear()
	var visual:=MultiMeshInstance3D.new()
	visual.multimesh=_cache[key]
	root.add_child(visual)

func _barrier(parent:StaticBody3D,p:Vector3,d:Vector3)->void:
	var box:=BoxShape3D.new()
	box.size=d
	var shape:=CollisionShape3D.new()
	shape.shape=box
	shape.position=p
	parent.add_child(shape)

func build(kind:int, variant_id:int,city:int,tall:bool=false)->void:
	if _mesh==null:
		_mesh=BoxMesh.new()
		var mat:=StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo=true
		mat.vertex_color_is_srgb=true
		mat.roughness=.83
		_mesh.material=mat
	var variant:=(variant_id+city)%4
	var key:="%d.%d."%[kind,variant]
	var paint:String=TRIM[kind]
	var wall:=Color(WALL[kind]).darkened(variant*.052).to_html(false)
	var roof:String=["66777a","746456","675d54","516171"][variant]
	var body:=StaticBody3D.new()
	add_child(body)
	add_child(_door)
	add_child(_closed)
	add_child(_upper)
	add_child(_base)
	add_child(_roof)
	add_child(_inside)
	for b in [body,_door]:
		b.collision_mask=0
		b.set_meta(&"surface",&"concrete")
	_door.set_meta(&"surface",&"metal")
	_barrier(_door,Vector3(0,1.3,5.93),Vector3(2.4,2.6,.16))
	_barrier(body,Vector3(0,1.7,-5.9),Vector3(14,3.4,.2))
	_barrier(body,Vector3(0,3,5.9),Vector3(2.4,.8,.2))
	for signum in [-1.0,1.0]:
		_barrier(body,Vector3(signum*6.9,1.7,0),Vector3(.2,3.4,12))
		_barrier(body,Vector3(signum*4.1,1.7,5.9),Vector3(5.8,3.4,.2))
		_barrier(body,Vector3(4.7*signum,.65,-2),Vector3(3.2,1.3,1.05))
	_box(0,1.48,5.93,2.36,2.96,.14,"344448")
	for s in [-1,1]:
		_box(s*.59,1.65,6.01,1.02,1.52,.04,"69878c")
		_box(s*.13,1.18,6.06,.055,.64,.08,"dfd5ad")
		_box(s*.59,1.65,5.85,1.02,1.52,.04,"69878c")
	_finish(_closed,key+"doors")
	if kind in [0,7,8]:
		preload("res://src/audio/surface.gd").finish(self,Vector3(0,.055,0),Vector2(13.8,11.8),&"wood")
	# 북향일 때 카메라 앞의 뒷벽과 높은 수납장을 걷어 낸다.
	var north := absf(rotation.y)>1.0
	key += "N" if north else "S"
	# 골목에 있는 인물 뒤로 남향 건물의 뒷벽도 내려야 한다.
	_box(0,.28,-5.9,14,.56,.22,wall)
	for s in [-1,1]:
		_box(s*6.9,.28,0,.21,.56,12,wall)
		_box(s*4.1,.28,5.9,5.8,.56,.21,wall)
	_box(0,.032,0,13.82,.06,11.78,"ae9372" if kind in [0,7,8] else "a4afaf")
	_box(0,.054,6.42,2.65,.09,.84,"b9b2a4")
	_box(0,.104,6.33,1.95,.012,.62,paint)
	_finish(_base,key+"base")
	_box(0,1.99,-5.9,14,2.9,.22,wall)
	_box(0,.62,-6.03,14,.14,.07,paint)
	for x in [-4.8,-1.6,1.6,4.8]:
		_box(x,1.96,-6.04,2.21,1.61,.11,paint)
		_box(x,1.97,-6.11,1.97,1.42,.06,"4b5f69")
		_box(x,1.97,-6.16,.1,1.5,.045,wall)
		_box(x,1.17,-6.17,2.35,.1,.36,wall)
	for s in [-1,1]:
		_box(s*6.89,1.99,0,.2,2.9,12,wall)
		_box(s*4.1,1.99,5.89,5.8,2.9,.2,wall)
		for z in [-3.3,.0,3.3]:
			_box(s*7.01,1.88,z,.1,1.76,2.3,paint)
			_box(s*7.07,1.89,z,.04,1.47,2.05,"43555c")
			_box(s*7.1,1.89,z,.06,1.5,.08,"9da9a5")
			_box(s*7.11,1.06,z,.21,.1,2.4,wall)
		_box(s*4,1.71,6.01,4.5,1.91,.11,paint)
		_box(s*4,1.74,6.09,4.26,1.65,.07,"415159")
		_box(s*4,2.26,6.14,4.26,.36,.07,"71807d")
		for j in [-1,0,1]:
			_box(s*4+j,1.73,6.17,.075,1.78,.07,wall)
		_box(s*4,.8,6.15,4.66,.14,.32,wall)
		_box(s*1.26,1.36,6.02,.14,2.72,.24,paint)
	_box(0,3.14,6,13.93,.93,.36,paint)
	_finish(_upper,key+"walls")
	_box(0,3.54,0,14.12,.35,12.23,roof)
	_box(0,3.85,0,13.9,.31,11.92,wall)
	_box(0,4.02,0,13.36,.04,11.35,roof)
	for x in [-5,5]:
		_box(x,4.29,-4,1.6,.52,1.4,"adaea8")
		for j in 7: _box(x,4.57,-4.5+j*.16,1.25,.05,.09,"454e50")
	for j in 4:
		_box(-4.5+j*3,4.05,0,.04,.023,11.28,"464d52")
	_finish(_roof,key+"roof")
	if kind in [1,2,3,7,8]:
		for j in 22:
			_box(-5.25+j*.5,2.72,6.64,.51,.16,1.19,paint if j%2 else "e1d5bd")
	if kind in [2,3]:
		_box(-4.5,3.26,6.28,.82,.21,.2,"e2eee1")
		_box(-4.5,3.26,6.28,.21,.82,.2,"e2eee1")
	if not _batch.is_empty(): _finish(_upper,key+"top")
	if kind!=0:
		var signboard:=Label3D.new()
		signboard.text=NAME[kind]
		signboard.position=Vector3(0,3.19,6.25)
		signboard.font_size=62
		signboard.pixel_size=.009
		signboard.outline_size=5
		signboard.modulate=Color("fff5d8")
		_upper.add_child(signboard)
	if not north:
		_box(0,1.99,-5.9,14,2.9,.22,wall)
		_box(0,.5,-5.77,13.8,1,.08,paint)
	_furnish(kind,variant,paint,body)
	_finish(_inside,key+"interior")
	_markers(_inside,0)
	if tall:
		_roof.position.y=H
		_build_loft(kind,variant,paint,wall,key,body)
	update_view(false,false)

func _markers(parent:Node3D, y:float)->void:
	for s in [-1,1]:
		var marker:=MeshInstance3D.new()
		var dot:=SphereMesh.new()
		dot.radius=.091
		dot.height=.182
		dot.radial_segments=6
		dot.rings=3
		var glow:=StandardMaterial3D.new()
		glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.albedo_color=Color("ffd57e")
		dot.material=glow
		marker.mesh=dot
		marker.position=Vector3(s*4.7,y+1.61,-1.58)
		parent.add_child(marker)
		_dots.append(marker)
	var light:=OmniLight3D.new()
	light.position=Vector3(0,y+3.1,.35)
	light.omni_range=9.4
	light.light_energy=1.5
	light.light_color=Color("fff4d2")
	parent.add_child(light)

func _furnish(k:int,v:int,trim:String,body:StaticBody3D)->void:
	for i in range(-6,7): _box(i,.065,0,.016,.01,11.7,"787769")
	for i in range(-5,6): _box(0,.065,i,13.67,.01,.016,"787769")
	for s in [-1,1]:
		var x:float=s*4.7
		if absf(rotation.y)<1:
			_barrier(body,Vector3(x,1.5,-5.28),Vector3(3.4,3,.94))
		_box(x,.68,-2,3.2,1.24,1.05,trim)
		_box(x,1.33,-2,3.28,.08,1.13,"e2dac3")
		for j in 4:
			_box(x-1.16+j*.77,.74,-1.45,.72,1.03,.06,"bfc2b7")
			_box(x-1.16+j*.77,1.05,-1.39,.23,.045,.06,"353832")
		for j in 7:
			var color:String=COLORS[(j+v)%6]
			_box(x-1.27+j*.38,1.53,-2.12,.27,.31,.32,"e9ede2" if k in [2,3] else color)
			_box(x-1.27+j*.38,1.68,-2.12,.21,.12,.19,trim)
		_barrier(body,Vector3(x,.57,3.5),Vector3(2.9,1.14,1.55))
		match k:
			0,3:
				_box(x,.42,3.5,2.85,.77,1.52,trim)
				_box(x,.89,3.5,2.87,.2,1.49,"ebe6d8")
				_box(x+s,1.06,3.5,.53,.16,1.12,"faf5e5")
				_box(x-s*.38,1.06,3.5,1.87,.17,1.49,"91b6bb" if k==3 else "d4a269")
			4,5,6:
				_box(x,.54,3.5,2.85,1.0,1.48,"475052")
				_box(x,1.1,3.5,3,.15,1.57,"b6936d")
				_box(x+.5,1.32,3.56,.86,.32,.61,trim)
				_box(x-.5,1.22,3.17,1.65,.12,.16,"35363a")
			8:
				_box(x,.6,3.5,2.9,1.2,1.55,"946549")
				for j in [-1,1]:
					_box(x+j*.85,1.23,3.5,.47,.065,.47,"ebd9b9")
					_box(x+j*.85,1.29,3.5,.31,.075,.32,trim)
			9:
				for j in 3:
					_box(x-.94+j*.94,.65,3.5,.91,1.22,1.44,"ac895c")
					_box(x-.94+j*.94,1.27,3.5,.16,.05,1.45,"ebcd90")
			_:
				for j in 3:
					_box(x,.2+j*.61,3.5,2.92,.12,1.53,trim)
					for a in 7:
						_box(x-1.23+a*.4,.45+j*.61,3.5,.31,.37,1.09,COLORS[(a+j+v)%6])
		if absf(rotation.y)>1: continue
		for j in 3:
			_box(x-1.14+j*1.14,1.51,-5.28,1.07,2.89,.78,trim)
			_box(x-1.14+j*1.14,1.51,-4.84,.96,2.7,.1,"c1baaa")
			for line in 5:
				_box(x-1.14+j*1.14,.42+line*.54,-4.76,.91,.055,.06,"686654")
	if k in [2,3] and absf(rotation.y)<1:
		_box(0,1.87,-5.62,1.46,.43,.12,trim)
		_box(0,1.87,-5.62,.43,1.46,.12,trim)

func searched(slot:int,taken:bool)->void:
	_dots[slot].visible=not taken

func update_view(inside:bool,opened:bool,high:=false,occluding:=false)->void:
	_upper.visible=not inside and not occluding
	_roof.visible=_upper.visible
	_inside.visible=inside and not high
	_base.visible=not high
	_closed.visible=not opened and not high and not occluding
	var desired:=0 if opened else 1
	if _door.collision_layer!=desired: _door.collision_layer=desired
	if _loft:
		_shell.visible=_upper.visible
		_steps.visible=inside
		_loft.visible=high

## 계단의 빈 공간 양쪽에 바닥판 네 장을 둔다. 층을 숨겨도 탄도와 보행면은 유지한다.
func _slab(body:StaticBody3D,x0:float,z0:float,x1:float,z1:float,wood:bool)->void:
	var p:=Vector3((x0+x1)*.5,H-.09,(z0+z1)*.5)
	var d:=Vector3(x1-x0,.18,z1-z0)
	_barrier(body,p,d)
	_box(p.x,p.y,p.z,d.x,d.y,d.z,"a3815a" if wood else "98a5a4")
	# 판재와 타일의 이음매는 계단 구멍에 걸치지 않도록 바닥판마다 자른다.
	for col in range(ceili(x0),ceili(x1)):
		_box(col,H+.002,p.z,.013,.004,d.z,"79593c" if wood else "7f8d91")
	if not wood:
		for row in range(ceili(z0),ceili(z1)):
			_box(p.x,H+.002,row,d.x,.004,.012,"7f8d91")
	if wood:
		preload("res://src/audio/surface.gd").finish(self,p+Vector3.UP*.12,Vector2(d.x,d.z),&"wood")

func _build_loft(k:int,v:int,trim:String,wall:String,key:String,body:StaticBody3D)->void:
	_steps=Node3D.new()
	_loft=Node3D.new()
	_shell=Node3D.new()
	add_child(_steps)
	add_child(_loft)
	add_child(_shell)
	_loft.position.y=H
	var timber:=k in [0,1,7,8]
	_slab(body,-7,-6,7,B,timber)
	_slab(body,-7,B,X-.94,A,timber)
	_slab(body,X+.94,B,7,A,timber)
	_slab(body,-7,A,7,6,timber)
	# 2층은 자체 원점을 갖는다. 바닥판의 메시를 아래로 보정한다.
	for part in _batch: part[0].origin.y-=H
	for d:int in [-1,1]:
		_barrier(body,Vector3(d*6.9,H+1.72,0),Vector3(.2,3.5,12))
		_barrier(body,Vector3(0,H+1.72,d*5.9),Vector3(14,3.5,.2))
		_box(d*6.9,.28,0,.22,.56,12,wall)
		_box(0,.28,d*5.9,14,.56,.22,wall)
		_box(d*6.9,.59,0,.24,.06,12,trim)
		_box(0,.59,d*5.9,14,.06,.24,trim)
		_barrier(body,Vector3(d*4.7,H+.625,-2),Vector3(3.2,1.25,1.1))
		_barrier(body,Vector3(d*4.5,H+.5,3.45),Vector3(3.35,1,1.82))
	# 안쪽 침실, 처치실, 자재실의 출입구는 항상 중앙 복도로 통한다.
	if k not in [4,5,9]:
		for z:float in [-4.15,3.65]:
			var length:=3.34 if z<0 else 4.3
			_barrier(body,Vector3(-2.5,H+1.54,z),Vector3(.16,3.08,length))
			_box(-2.5,.54,z,.16,1.08,length,wall)
			_box(-2.5,1.11,z,.2,.06,length,trim)
		_box(-2.5,.018,-.48,.28,.035,3.94,trim)
	_box(-.83,.013,.5,1.65,.022,7.9,"466c65" if k in [2,3] else "725141")
	LoftDecor.furnish(self,k,v)
	_finish(_loft,key+"loft")
	_markers(_loft,0)
	# 열린 계단의 경사면은 한 장이고, 눈에 보이는 발판과 미끄럼방지 띠는 20개다.
	var slope:=CollisionShape3D.new()
	var ramp:=BoxShape3D.new()
	var angle:=atan2(H,A-B)
	ramp.size=Vector3(1.9,.16,Vector2(H,A-B).length())
	slope.rotation.x=angle
	slope.position=Vector3(X,H*.5,(A+B)*.5)-Vector3.UP.rotated(Vector3.RIGHT,angle)*.08
	slope.shape=ramp
	body.add_child(slope)
	for j in 20:
		var z:=lerpf(A,B,(j+.5)/20.0)
		var y:=H*(j+.5)/20.0
		_box(X,y*.5,z,1.88,y,(A-B)/20+.005,"74604b" if timber else "677679")
		_box(X,y+.01,z,1.88,.04,(A-B)/20,"cab18b" if timber else "a9b3af")
		_box(X,y+.037,z+.135,1.78,.018,.054,"f0d391" if j%5==0 else "475657")
		for signum:int in [-1,1]:
			var x:=X+.93*signum
			if j%2==0: _box(x,y+.39,z,.055,.81,.055,"2c4348")
			_box(x,y+.81,z,.086,.13,.36,trim)
	_box(X,H*.5,B,1.88,H,.13,"647071")
	_finish(_steps,key+"steps")
	for signum:int in [-1,1]:
		var x:=X+.94*signum
		_barrier(body,Vector3(x,2.3,(A+B)*.5),Vector3(.105,4.6,A-B))
		_box(x,H+.48,(A+B)*.5,.075,.97,A-B,"485f61")
		_box(x,H+1,(A+B)*.5,.125,.075,A-B,trim)
	_barrier(body,Vector3(X,H+.48,A),Vector3(2,.96,.12))
	_barrier(body,Vector3(X,H*.5,B),Vector3(1.88,H-.08,.12))
	_box(X,H+.47,A,2,.94,.1,"506262")
	_box(X,H+.96,A,2,.08,.11,trim)
	for rail in _batch: rail[0].origin.y-=H
	_finish(_loft,key+"guard")
	# 층 사이의 띠, 창대, 난간, 창문의 일부에만 점등한 외관
	_box(0,H,0,14.16,.25,12.18,trim)
	for s:int in [-1,1]:
		_box(s*6.9,H+1.71,0,.2,3.42,12,wall)
		_box(0,H+1.71,s*5.9,14,3.42,.2,wall)
		for i in 4:
			var x:float=-5.1+i*3.4
			var tint:="bd9967" if (i+v+k)%5==0 else "3b515b"
			_box(x,H+1.74,s*6.04,2.45,1.97,.11,trim)
			_box(x,H+1.75,s*6.11,2.19,1.72,.07,tint)
			_box(x,H+1.75,s*6.17,.07,1.74,.09,wall)
			_box(x,H+.76,s*6.12,2.55,.14,.36,"d7cec0")
		for z:float in [-3.3,0,3.3]:
			_box(s*7.01,H+1.72,z,.12,1.96,2.22,trim)
			_box(s*7.09,H+1.73,z,.07,1.72,2.01,"455861")
			_box(s*7.13,H+1.73,z,.04,1.75,.08,wall)
	_finish(_shell,key+"shell")
