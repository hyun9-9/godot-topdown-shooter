extends RefCounted
## 수면과 물살, 둔치 경계, 교량을 같은 꺾은선으로 생성한다.
const Geo:=preload("res://src/world/geography.gd")
const Surface:=preload("res://src/audio/surface.gd")
const Overpass:=preload("res://src/world/overpass.gd")

static func _water(st:SurfaceTool, body:StaticBody3D, x0:float,x1:float)->void:
	var zs:=[Geo.river(x0),Geo.river(x1)]
	for corner:Vector2i in [Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,1),Vector2i(1,1),Vector2i(0,1),Vector2i(0,-1)]:
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0,corner.y*25.0/21))
		st.add_vertex(Vector3(x0 if corner.x==0 else x1,.023,zs[corner.x]+25*corner.y))
	if not Geo.on_water(Vector2((x0+x1)*.5,(zs[0]+zs[1])*.5)): return
	# 둔치 너머로 쏜 총탄은 통과하고, 사람과 바퀴는 둔치에서 멈춘다.
	var points:=PackedVector3Array()
	for i in 2:
		for bank in [-21,21]:
			for y in [-.12,.6]:
				points.append(Vector3(x0 if i==0 else x1,y,zs[i]+bank))
	var boundary:=ConvexPolygonShape3D.new()
	boundary.points=points
	var collision:=CollisionShape3D.new()
	collision.shape=boundary
	body.add_child(collision)

static func install(road:Node3D)->void:
	_roadway(road)
	var bank:=StaticBody3D.new()
	bank.collision_mask=0
	bank.set_meta(&"surface",&"gravel")
	road.add_child(bank)
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cuts:=[]
	for point in Geo.banks(): cuts.append(point[0])
	for i in 5:
		var x:=Geo.bridge_x(i)
		cuts.append(x-4.83)
		cuts.append(x+4.83)
		var deck:=Node3D.new()
		deck.position=Vector3(x,0,Geo.river(x))
		road.add_child(deck)
		road._paint(road._mesh,Vector3(0,.044,0),Vector3(10.75,.09,62),Color("484f51"))
		Surface.finish(deck,Vector3(0,.078,0),Vector2(10,62),&"concrete")
		for side in [-1,1]:
			road._solid(deck,Vector3(4.96*side,.58,0),Vector3(.28,1.16,62),&"metal")
			road._sign(deck,Vector3(side*6.34,2.3,side*35.5),Geo.BRIDGES[i])
		# 교각을 멀리서도 구분할 수 있게 양측 경광등의 색을 나눈다.
		for j in 4:
			var light:=OmniLight3D.new()
			light.position=Vector3(4.52 if j%2 else -4.52,5.72,(j-1.5)*14.0)
			light.light_color=Color("f5c587") if i%2 else Color("ffda9e")
			light.omni_range=11.0
			light.light_energy=1.45
			light.distance_fade_enabled=true
			light.distance_fade_begin=36
			light.distance_fade_length=16
			deck.add_child(light)
		Overpass.decorate(road,Vector3.ZERO,i)
		road._batch(deck)
	cuts.sort()
	for j in cuts.size()-1: _water(surface,bank,cuts[j],cuts[j+1])
	var view:=MeshInstance3D.new()
	view.mesh=surface.commit()
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var water:=ShaderMaterial.new()
	water.shader=preload("res://src/world/river.gdshader")
	view.material_override=water
	road.add_child(view)

static func _strip(surface:SurfaceTool,x0:float,x1:float,y:float,width:float,offset:float,c:Color)->void:
	for v:Vector2i in [Vector2i(0,-1),Vector2i(1,-1),Vector2i(1,1),Vector2i(1,1),Vector2i(0,1),Vector2i(0,-1)]:
		var x:=x0 if v.x==0 else x1
		surface.set_normal(Vector3.UP)
		surface.set_color(c)
		surface.add_vertex(Vector3(x,y,Geo.riverside(x)+offset+v.y*width*.5))

static func _roadway(road:Node3D)->void:
	var asphalt:=SurfaceTool.new()
	asphalt.begin(Mesh.PRIMITIVE_TRIANGLES)
	var track:=Geo.riverside_path()
	var area:=Area3D.new()
	area.collision_layer=Surface.FINISH_LAYER
	area.collision_mask=0
	area.monitoring=false
	area.monitorable=false
	area.set_meta(&"surface",&"concrete")
	road.add_child(area)
	for index in track.size()-1:
		var x0:float=track[index][0]
		var x1:float=track[index+1][0]
		_strip(asphalt,x0,x1,.022,9.0,0,Color("7c755e"))
		_strip(asphalt,x0,x1,.029,7.4,0,Color("43484a"))
		var points:=PackedVector3Array()
		for x:float in [x0,x1]:
			for side in [-1,1]:
				for y in [.03,.083]:
					points.append(Vector3(x,y,Geo.riverside(x)+side*3.74))
		var shape:=ConvexPolygonShape3D.new()
		shape.points=points
		var path:=CollisionShape3D.new()
		path.shape=shape
		area.add_child(path)
		var left:=x0+5 if absf(x0-Geo.bridge_x(Geo.crossing(x0)))<1 else x0
		var right:=x1-5 if absf(x1-Geo.bridge_x(Geo.crossing(x1)))<1 else x1
		for side in [-1,1]:
			_strip(asphalt,left,right,.033,.13,side*3.36,Color("e5e1c7"))
			_strip(asphalt,left,right,.033,.54,side*1.84,Color("3a3e42"))
		for j in 8:
			var at:=x0+j*6+1.6
			if at<left or at+2.8>right: continue
			_strip(asphalt,at,at+2.8,.04,.14,0,Color("ffc868"))
	var visual:=MeshInstance3D.new()
	visual.mesh=asphalt.commit()
	visual.material_override=road._mesh.material
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	road.add_child(visual)
