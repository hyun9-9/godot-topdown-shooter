extends Node3D
## 바닥은 계속 두고 도로 주변 구조물만 48m 단위로 불러온다.
const Geo:=preload("res://src/world/geography.gd")
const River:=preload("res://src/world/river.gd")
const Region := preload("res://src/world/region.gd")
const Surface := preload("res://src/audio/surface.gd")
const CityHouse := preload("res://src/world/city_house.gd")
const CELL := Vector2(48,48)
const OFFSET := Vector2(24,18)
const FOLIAGE := ["5c774e","7b763c","49734e","916936","51694d","385942","627941","9a5631","547750","436258"]
var loaded := {}
var houses := {}
var _interest := {}
var _previous := []
var _mesh := BoxMesh.new()
var _leaf := SphereMesh.new()
var _lamps := BoxMesh.new()
var _seeds := {}
var _last_interior := -1
var _last_high:=false
var _blocked:={}
var _dirty := true

func _ready() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Region.DISTRICTS.size
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/world/intercity.gdshader")
	plane.material = mat
	mat.set_shader_parameter("streets",Geo.street_texture())
	ground.mesh = plane
	ground.position = Vector3(2329,0,1752)
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	_solid(self,Vector3(2329,-.25,1752),Vector3(4096,.5,3472),&"concrete")
	for z in [15.7,3488.3]:
		_solid(self,Vector3(2329,3,z),Vector3(4096,6,.6))
	_solid(self,Vector3(4377.3,3,1752),Vector3(.6,6,3472))
	_solid(self,Vector3(280.7,3,1823),Vector3(.6,6,3330))
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = .87
	_mesh.material = paint
	_leaf.material = paint
	_leaf.radial_segments = 7
	_leaf.rings = 3
	var light := paint.duplicate() as StandardMaterial3D
	light.emission_enabled = true
	light.emission = Color("ffda96")
	_lamps.material = light
	River.install(self)

func _solid(parent:Node3D, pos:Vector3, size:Vector3, surface:=&"concrete") -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.collision_mask = 0
	body.set_meta(&"surface",surface)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)

func _paint(mesh:Mesh, at:Vector3, dims:Vector3, color:Color) -> void:
	if not _seeds.has(mesh): _seeds[mesh] = []
	_seeds[mesh].append([Transform3D(Basis.from_scale(dims),at),color])

func _batch(root:Node3D) -> void:
	for mesh:Mesh in _seeds:
		var parts:Array = _seeds[mesh]
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_colors = true
		m.mesh = mesh
		m.instance_count = parts.size()
		for i in parts.size():
			m.set_instance_transform(i,parts[i][0])
			m.set_instance_color(i,parts[i][1])
		var view := MultiMeshInstance3D.new()
		view.multimesh = m
		root.add_child(view)
	_seeds.clear()

func _tree(root:Node3D, x:float, z:float, k:float, tint:Color) -> void:
	_paint(_mesh,Vector3(x,k,z),Vector3(.29,k*2,.29),Color("534237"))
	_paint(_leaf,Vector3(x,2.25*k,z),Vector3(k*2.3,k*2.55,k*2.3),tint)
	_paint(_leaf,Vector3(x-.36,3.13*k,z+.1),Vector3(k*1.54,k*1.68,k*1.7),tint.lightened(.14))
	_solid(root,Vector3(x,1.2,z),Vector3(.34,2.4,.34),&"wood")

func _lamp(x:float,z:float) -> void:
	_paint(_mesh,Vector3(x,2.5,z),Vector3(.15,5,.15),Color("5c6868"))
	_paint(_mesh,Vector3(x,5,z-.75),Vector3(.18,.15,1.68),Color("586268"))
	_paint(_lamps,Vector3(x,4.9,z-1.4),Vector3(.46,.12,.83),Color.WHITE)
	_paint(_mesh,Vector3(x,.42,z),Vector3(.31,.84,.31),Color("dfae43"))
	for i in 3: _paint(_mesh,Vector3(x,.19+i*.24,z),Vector3(.32,.11,.32),Color("232630"))

func _build(cell:Vector2i) -> void:
	var coord := OFFSET + Vector2(cell)*CELL
	var mid := coord+CELL*.5
	var city := Region.city_at(mid.clamp(Vector2(282,17),Vector2(4376,3487)))
	var center := Region.center(city)
	var block := Vector2i(((mid-center)/CELL).floor())
	var town := block.x>=-5 and block.x<=4 and block.y>=-5 and block.y<=4
	var root := Node3D.new()
	root.position = Vector3(coord.x,0,coord.y)
	add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(cell)+2046
	var tint := Color(FOLIAGE[city])
	var ids := []
	if mid.y>1760:
		for h in Region.South.draw_block(self,root,coord,rng,tint):
			_house(root,h,coord,ids)
	elif town:
		for s in 4:
			var h := Region.lot(city,block.x,block.y,s)
			if h.is_empty():
				var x := 15.0 if s%2==0 else 33.0
				var z := 15.0 if s<2 else 33.0
				_paint(_mesh,Vector3(x,.015,z),Vector3(15,.03,15),tint.darkened(.2))
				Surface.finish(root,Vector3(x,.03,z),Vector2(15,15),&"grass")
				for t in 4:
					_tree(root,x+rng.randf_range(-5,5),z+rng.randf_range(-5,5),rng.randf_range(1.2,2.1),tint)
				continue
			_house(root,h,coord,ids)
		# 공유하는 길은 서쪽·북쪽부터 한 번씩만 배치한다.
		_lane(root,city,block.x,block.y,true,0,tint)
		_lane(root,city,block.x,block.y,false,0,tint)
		if block.x==4: _lane(root,city,5,block.y,true,48,tint)
		if block.y==4: _lane(root,city,block.x,5,false,48,tint)
		_lamp(6.4,6.4)
		_lamp(41.6,41.6)
		for x in [7.0,41.0]:
			_tree(root,x,24,rng.randf_range(.85,1.2),tint)
		# 도로 표지와 도심 주소. 중심부의 횡단보도를 가리지 않는다.
		if block in [Vector2i.ZERO,Vector2i(0,-5),Vector2i(-5,0)]:
			_sign(root,Vector3(9,2.7,6),Region.NAMES[city]+"  ·  "+Region.PROFILE[city])
	else:
		# 잘려 나간 첫 블록을 제외하면 간선도로는 블록 모서리 또는 중앙에 있다.
		var left := 4.75 if absf(coord.x-center.x)<.1 else 0.0
		var right := 43.25 if absf(coord.x+48-center.x)<.1 else 48.0
		var top := 4.75 if absf(coord.y-center.y)<.1 else 0.0
		var bottom := 43.25 if absf(coord.y+48-center.y)<.1 else 48.0
		left=maxf(left,281.0-coord.x)
		var strips: Array[Vector2]=[Vector2(top,bottom)]
		if absf(mid.y-42)<.1: strips=[Vector2(0,19.25),Vector2(28.75,48)]
		for strip in strips:
			Surface.finish(root,Vector3((left+right)*.5,.026,(strip.x+strip.y)*.5),Vector2(right-left,strip.y-strip.x),&"grass")
		var furrow := (cell.x+cell.y*7)%5==0
		for i in (8 if furrow else 23):
			var x := rng.randf_range(1,47)
			var z := rng.randf_range(1,47)
			var pos := coord+Vector2(x,z)
			var d := (pos-center).abs()
			if not Region.DISTRICTS.has_point(pos) or minf(d.x,minf(d.y,absf(pos.y-42)))<8: continue
			if d.x<248 and d.y<248: continue
			if absf(pos.y-Geo.river(pos.x))<27: continue
			if pos.x>690 and pos.x<3966 and absf(pos.y-Geo.riverside(pos.x))<6: continue
			_tree(root,x,z,rng.randf_range(1.0,2.75),tint.lightened(rng.randf()*.15))
		if absf(mid.y-Geo.river(mid.x))<100:
			_reeds(coord,rng,tint)
		if absf(mid.y-42)<4:
			_lamp(30,30)
			if absf(coord.x-center.x)<1:
				_sign(root,Vector3(8,2.7,17),"↓  "+Region.NAMES[city]+"    400 m")
		elif (absf(coord.x-center.x)<1 or absf(coord.y-center.y)<1) and absf(mid.y-Geo.river(mid.x))>58:
			_lamp(6.4,6.4)
	_batch(root)
	loaded[cell] = {"node":root,"ids":ids}
	_dirty = true

func _house(root:Node3D,h:Dictionary,coord:Vector2,ids:Array)->void:
	var house:=CityHouse.new()
	house.position=Vector3(h.at.x-coord.x,0,h.at.y-coord.y)
	if h.id%4<2:house.rotation.y=PI
	root.add_child(house)
	house.build(h.kind,h.variant,h.city,Region.upstairs(h))
	if h.id<4000 and h.id%400==220:
		var ground:=_seeds
		_seeds={}
		preload("res://src/world/civic.gd").dress(self,Vector3(0,4.04,0),h.city)
		_batch(house._roof)
		_seeds=ground
	houses[h.id]=house
	ids.append(h.id)

func _sign(parent:Node3D, at:Vector3, words:String) -> void:
	_paint(_mesh,at,Vector3(4.9,1.12,.13),Color("17534d"))
	_paint(_mesh,at+Vector3(0,.55,0),Vector3(4.9,.04,.14),Color.WHITE)
	for dx in [-1.9,1.9]:
		_paint(_mesh,at+Vector3(dx,-1.37,0),Vector3(.12,2.7,.12),Color("687d79"))
	var label := Label3D.new()
	label.text = words
	label.font_size = 41
	label.outline_size = 6
	label.pixel_size = .007
	label.position = at+Vector3(0,0,.08)
	label.modulate = Color("e4f3d8")
	parent.add_child(label)

func changed() -> void:
	_dirty = true

func update(actors:Array,world) -> void:
	var cells := []
	for actor:Vector3 in actors:
		var p := Vector2(actor.x,actor.z)
		if p.x < 210: continue
		cells.append(Vector2i(((p-OFFSET)/CELL).floor()))
	if cells != _previous:
		_previous = cells
		_interest.clear()
		for cell:Vector2i in cells:
			for x in range(-1,2):
				for z in range(-1,2):
					var target := cell+Vector2i(x,z)
					if Rect2(OFFSET+Vector2(target)*CELL,CELL).intersects(Region.DISTRICTS):
						_interest[target] = true
		for old in loaded.keys():
			if not _interest.has(old):
				for id in loaded[old].ids: houses.erase(id)
				loaded[old].node.queue_free()
				loaded.erase(old)
		for cell in cells:
			if _interest.has(cell) and not loaded.has(cell): _build(cell)
	if _interest.size()!=loaded.size():
		for cell in _interest:
			if not loaded.has(cell):
				_build(cell)
				break
	if houses.is_empty(): return
	var p := Vector2(actors[0].x,actors[0].z)
	var here := Region.closest(p)
	var inside:int = here.id if Region.contains(here,p) else -1
	var high:bool=inside>=0 and actors[0].y>Region.HEIGHT*.64 and Region.upstairs(here)
	# 이동과 조준 중에도 현재 카메라에서 머리와 몸통으로 내려가는 선을 사용한다.
	var camera:=get_viewport().get_camera_3d()
	var eye:Vector3=camera.global_position if camera else actors[0]+Vector3(6,10,6)
	var hidden:={}
	for id:int in houses:
		if id==inside: continue
		var house=houses[id]
		var offset:=Vector2(house.global_position.x,house.global_position.z)-p
		if offset.length_squared()>600: continue
		var height:=8.25 if house._loft else 4.64
		var shell:=AABB(house.global_position-Vector3(7.42,0,6.45),Vector3(14.84,height,12.9))
		var body:Vector3=actors[0]+Vector3.UP*.44
		if shell.intersects_segment(body,eye)!=null or shell.intersects_segment(body+Vector3.UP,eye)!=null:
			hidden[id]=true
		elif id<4000 and id%400==220:
			var tower:=AABB(house.global_position+Vector3(-5.25,height-.65,-4.25),Vector3(10.5,6.65,8.5))
			if tower.intersects_segment(body,eye)!=null or tower.intersects_segment(body+Vector3.UP,eye)!=null:
				hidden[id]=true
	if _dirty or inside!=_last_interior or high!=_last_high or hidden!=_blocked:
		for id:int in houses:
			var house=houses[id]
			house.update_view(inside==id,world.city_doors.has(id),inside==id and high,hidden.has(id))
			if _dirty:
				for s in house._dots.size(): house.searched(s, Region.taken(world,id,s))
		_blocked=hidden
		_last_high=high
		_last_interior = inside
		_dirty = false

## 보행 골목은 중앙으로 걸어서 통과하고 차는 다음 교차로로 돌아간다.
func _lane(root:Node3D,city:int,x:int,z:int,vertical:bool,edge:float,tint:Color)->void:
	if Geo.drive(city,x,z,vertical): return
	var along:=Vector3.BACK if vertical else Vector3.RIGHT
	var across:=Vector3.RIGHT if vertical else Vector3.BACK
	var origin:=across*edge
	Surface.finish(root,origin+along*24+Vector3.UP*.032,Vector2(3,36) if vertical else Vector2(36,3),&"gravel")
	# 양쪽 입구에 1.4m 간격의 낮은 황색 볼라드.
	for length in [7.,41.]:
		for slot in range(-3,4):
			var at:Vector3=origin+along*length+across*slot*1.5
			_paint(_mesh,at+Vector3.UP*.38,Vector3(.2,.76,.2),Color("314242"))
			_paint(_mesh,at+Vector3.UP*.67,Vector3(.21,.14,.21),Color("ffbf46"))
			_solid(root,at+Vector3.UP*.4,Vector3(.21,.80,.21),&"metal")
	for length in [13.,20.,28.,35.]:
		for side in [-1,1]:
			var at:Vector3=origin+along*length+across*side*3.25
			if (int(length)+city)%3==0:
				_tree(root,at.x,at.z,1.15,tint)
			else:
				_paint(_leaf,at+Vector3.UP*.36,Vector3(1.64,.85,1.53),tint.lightened(.05))

func _reeds(coord:Vector2,rng:RandomNumberGenerator,tint:Color)->void:
	for side in [-1,1]:
		for j in 24:
			var x:=rng.randf_range(.2,47.8)
			var gx:=x+coord.x
			if absf(gx-Geo.bridge_x(Geo.crossing(gx)))<7: continue
			var z:float=Geo.river(gx)-coord.y+side*rng.randf_range(20.7,25.4)
			if z<0 or z>48: continue
			var k:=rng.randf_range(.28,.68)
			_paint(_leaf,Vector3(x,.12,z),Vector3(1.9*k,k,1.5*k),Color("706f61"))
			for n in 4:
				var h:=rng.randf_range(.31,1.04)
				_paint(_mesh,Vector3(x+.17*n,h*.5,z+side*.49),Vector3(.066,h,.07),tint.lightened(.28))
