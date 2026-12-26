extends Node3D
## 승용차의 앞은 -Z. 운전 중에는 Fleet이 충돌과 피해를 직접 계산한다.
const PAINT:=["958d72","356760","874637","9aabad","565c60","57494b","9a8658","71817e","7d4940","59637d","875d3d"]
const RUBBER:="1c2023"
const GLASS:="23333e"
const STEEL:="a6afad"
var _solid:=StaticBody3D.new()
var _wheels:Array[Node3D]=[]
var _light:=Node3D.new()
var _dust:=CPUParticles3D.new()
var _parts:=[]
var _original:MultiMesh
var _factory_wheels:Array[Node3D]=[]
var _radius:=.34
var _shell:MultiMeshInstance3D
static var _box_mesh:BoxMesh

func _box(x:float,y:float,z:float,w:float,h:float,d:float,color:String,angle:=0.0)->void:
	var basis:=Basis(Vector3.RIGHT,angle)*Basis.from_scale(Vector3(w,h,d))
	_parts.append([Transform3D(basis,Vector3(x,y,z)), Color(color)])

func _finish(root:Node3D)->void:
	var m:=MultiMesh.new()
	m.transform_format=MultiMesh.TRANSFORM_3D
	m.use_colors=true
	m.mesh=_box_mesh
	m.instance_count=_parts.size()
	for i in _parts.size():
		m.set_instance_transform(i,_parts[i][0])
		m.set_instance_color(i,_parts[i][1])
	_parts.clear()
	var visual:=MultiMeshInstance3D.new()
	visual.multimesh=m
	root.add_child(visual)

func _tire(root:Node3D,r:float,depth:float,color:String)->void:
	var part:=MeshInstance3D.new()
	var m:=CylinderMesh.new()
	m.top_radius=r
	m.bottom_radius=r
	m.height=depth
	m.radial_segments=16
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=Color(color)
	m.material=mat
	part.mesh=m
	part.rotation.z=PI*.5
	root.add_child(part)

func build(index:int)->void:
	if _box_mesh==null:
		_box_mesh=BoxMesh.new()
		var material:=StandardMaterial3D.new()
		material.vertex_color_use_as_albedo=true
		material.vertex_color_is_srgb=true
		material.roughness=.54
		_box_mesh.material=material
	var paint:String=PAINT[index%PAINT.size()]
	var top:=Color(paint).lightened(.1).to_html(false)
	var dark:=Color(paint).darkened(.27).to_html(false)
	add_child(_solid)
	_solid.set_meta(&"surface",&"metal")
	_solid.collision_mask=0
	var shape:=CollisionShape3D.new()
	var hull:=BoxShape3D.new()
	hull.size=Vector3(1.84,1.48,4.18)
	shape.shape=hull
	shape.position.y=.75
	_solid.add_child(shape)
	_box(0,.43,0,1.75,.37,4,RUBBER)
	_box(0,.705,0,1.8,.53,4.09,paint)
	_box(0,.96,-1.51,1.73,.15,1.03,top,.056)
	_box(0,1.22,.35,1.59,.59,2.5,GLASS)
	_box(0,1.22,-.93,1.55,.11,.95,GLASS,-.69)
	_box(0,1.21,1.73,1.58,.1,.75,GLASS,.98)
	_box(0,1.56,.48,1.69,.12,2.33,top)
	_box(0,.67,-2.058,.82,.34,.039,RUBBER)
	for j in 4: _box(0,.58+.076*j,-2.08,.78,.022,.025,STEEL)
	for s:int in [-1,1]:
		_box(.81*s,1.21,-.93,.072,.126,.94,paint,-.69)
		_box(.81*s,1.22,1.74,.085,.15,.78,paint,.98)
		_box(.881*s,.56,.03,.072,.115,3.97,dark)
		_box(.9*s,.93,.37,.036,.046,2.8,STEEL)
		_box(.812*s,1.23,.28,.05,.54,.14,RUBBER)
		_box(.817*s,1.23,1.12,.065,.54,.13,paint)
		_box(.816*s,1.22,1.52,.07,.57,.23,paint)
		_box(.925*s,1.03,-.84,.23,.126,.15,dark)
		_box(.94*s,1.04,-.756,.166,.09,.03,STEEL)
		for dz in [-.87,.23,1.21]:
			_box(.902*s,.735,dz,.009,.38,.017,dark)
			if dz>0: _box(.922*s,.85,dz-.19,.065,.041,.172,STEEL)
		_box(.69*s,1.66,.45,.07,.095,2.02,RUBBER)
		_box(.61*s,.8,-2.066,.436,.185,.058,"fff2c7")
		_box(.825*s,.8,-2.065,.09,.184,.061,"e19644")
		_box(.76*s,.806,2.053,.202,.278,.06,"be3c29")
		_box(.76*s,.845,2.087,.185,.051,.022,"f6bd60")
		_box(0,.465,s*2.036,1.85,.203,.126,RUBBER)
		_box(0,.522,s*2.092,.5,.138,.034,"e7deba")
		_box(0,.527,s*2.114,.32,.055,.016,"637374")
	_finish(self)
	_shell=get_child(-1)
	_original=_shell.multimesh
	for s:int in [-1,1]:
		for z in [-1.34,1.36]:
			var wheel:=Node3D.new()
			wheel.position=Vector3(s*.839,.333,z)
			add_child(wheel)
			_wheels.append(wheel)
			_tire(wheel,.343,.228,RUBBER)
			_tire(wheel,.224,.238,"576064")
			for j in 3:
				_box(0,0,0,.25,.065,.41,STEEL,PI*j/3.0)
			_finish(wheel)
	_factory_wheels.assign(_wheels)
	add_child(_light)
	var beam:=SpotLight3D.new()
	_light.add_child(beam)
	beam.position=Vector3(0,.89,-2.14)
	beam.rotation.x=-.132
	beam.light_color=Color("ffebbc")
	beam.light_energy=4
	beam.spot_angle=32
	beam.spot_range=18
	_light.visible=false
	add_child(_dust)
	_dust.position=Vector3(0,.29,1.68)
	_dust.amount=18
	_dust.direction=Vector3(0,.22,1)
	_dust.gravity=Vector3(0,.23,0)
	_dust.initial_velocity_min=.42
	_dust.initial_velocity_max=1.5
	_dust.scale_amount_min=.09
	_dust.scale_amount_max=.27
	_dust.lifetime=.39
	_dust.emitting=false
	var puff:=BoxMesh.new()
	var dust_mat:=StandardMaterial3D.new()
	dust_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.albedo_color=Color(.69,.64,.54,.19)
	puff.material=dust_mat
	_dust.mesh=puff

## 본편의 세 차는 같은 판정 크기를 쓴다. 조향 기준 -Z에 맞춰 원본 +Z 차량을 돌린다.
## 바퀴 축에는 크기 변환을 넣지 않아 회전 중 바퀴가 찌그러지지 않는다.
func coachwork(id:String, fit:=true)->void:
	for wheel in _wheels:
		if not wheel in _factory_wheels:wheel.queue_free()
	for wheel in _factory_wheels:wheel.visible=id.is_empty()
	if id.is_empty():
		_wheels.assign(_factory_wheels)
		_shell.multimesh=_original
		_radius=.34
		return
	var body:ArrayMesh=load("res://assets/polyfork/"+id+".res")
	var bounds:AABB=body.get_meta("bounds")
	var size:=Vector3(1.89,1.52,4.16)/bounds.size if fit else Vector3.ONE
	var turn:=Basis(Vector3.UP,PI)
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=body
	batch.instance_count=1
	batch.set_instance_transform(0,Transform3D(turn*Basis.from_scale(size),Vector3.ZERO))
	_shell.multimesh=batch
	_wheels.clear()
	for pair:Array in body.get_meta("wheels"):
		var wheel:=MeshInstance3D.new()
		wheel.mesh=pair[1]
		wheel.position=turn*(pair[0]*size)
		_radius=wheel.position.y
		wheel.basis=turn*Basis.from_scale(Vector3(size.x,size.y,size.y))
		add_child(wheel)
		_wheels.append(wheel)


func collision(enable:bool)->void:
	if (_solid.collision_layer==1)!=enable:
		_solid.collision_layer=1 if enable else 0

func display(speed:float, active:bool, delta:float)->void:
	_light.visible=active
	_dust.emitting=active and absf(speed)>6
	if not active: return
	for wheel in _wheels: wheel.rotate_x(-speed*delta/_radius)
