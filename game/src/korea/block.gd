extends StaticBody3D
## 셀 하나당 도로와 건물 메시 한 개씩, 양면 충돌체 한 개. 정점은 셀 내부 미터.
const Relief := preload("res://src/baegun/relief.gd")
const Stair := preload("res://src/baegun/stair.gd")
var relief: Relief
var soil: ShaderMaterial
var nw := Vector2.ZERO
var source: Dictionary
var _signs := {}
var streets := preload("res://src/baegun/streets.gd").new()
var _rails := preload("res://src/baegun/railings.gd").new()
var entries := []
var _doors := MultiMesh.new()
var _panes := MultiMesh.new()
var _windows := []
var _shape: ConcavePolygonShape3D
var _walls := PackedVector3Array()
# 카메라와 인물을 잇는 선분 근처의 건물만 가림 판정한다.
const BUCKET:=48.
var _buckets:={}
var _hidden_signs:=[]
var _lowered:={}


func build(data: Dictionary, asphalt: Material, facade: Material) -> void:
	source = data
	if not data.roads.is_empty():
		var roads := SurfaceTool.new()
		roads.begin(Mesh.PRIMITIVE_TRIANGLES)
		roads.set_normal(Vector3.UP)
		for road in data.roads:
			_street(roads, road)
		_finish(roads, asphalt, false)
		_rails.finish(self)
	if not data.buildings.is_empty():
		var houses := SurfaceTool.new()
		houses.begin(Mesh.PRIMITIVE_TRIANGLES)
		for b in data.buildings:
			_extrude(houses, b)
		_finish(houses, facade, true)
		_shape = ConcavePolygonShape3D.new()
		_shape.backface_collision = true
		if not entries.is_empty():
			_doors.transform_format = MultiMesh.TRANSFORM_3D
			_doors.use_custom_data = true
			_doors.mesh = BoxMesh.new()
			_doors.instance_count = entries.size()
			var frames := MultiMeshInstance3D.new()
			frames.multimesh = _doors
			var mat := ShaderMaterial.new()
			mat.shader=preload("res://src/baegun/door.gdshader")
			frames.material_override=mat
			add_child(frames)
			if not _windows.is_empty():
				_panes.transform_format=MultiMesh.TRANSFORM_3D
				_panes.use_custom_data=true
				_panes.mesh=BoxMesh.new()
				_panes.instance_count=_windows.size()
				var glazing:=MultiMeshInstance3D.new()
				glazing.multimesh=_panes
				var glass:=ShaderMaterial.new()
				glass.shader=preload("res://src/baegun/window.gdshader")
				glazing.material_override=glass
				add_child(glazing)
		refresh_doors()
		var collider := CollisionShape3D.new()
		collider.shape = _shape
		add_child(collider)
	if relief:streets.build(self)


func refresh_doors() -> void:
	if not _shape:return
	var faces := _walls.duplicate()
	for index in entries.size():
		var d: Dictionary = entries[index].entry
		var open: bool = relief.addresses.opened.has(d.id)
		var transform: Transform3D = d.transform
		if open:
			transform.origin.y -= 5
		else:
			faces.append_array(d.closed)
		_doors.set_instance_transform(index,transform)
		d.number=index
		_cut(d,_lowered.has(d.id))
	for i in _windows.size():
		var d:Dictionary=_windows[i]
		var broken:bool=relief.addresses.alterations.get(d.id,{}).has("glass")
		if not broken:faces.append_array(d.pane_closed)
		_panes.set_instance_transform(i,d.pane)
		_panes.set_instance_custom_data(i,Color(float(broken),0,float(_lowered.has(d.id))))
	_shape.set_faces(faces)


func _cut(d:Dictionary,lower:bool) -> void:
	var change:Dictionary=relief.addresses.alterations.get(d.id,{})
	_doors.set_instance_custom_data(d.number,Color(float(change.has("lock")),float(change.has("board")),float(lower)))
	if d.has("pane_index"):
		_panes.set_instance_custom_data(d.pane_index,Color(float(change.has("glass")),0,float(lower)))


func _finish(surface: SurfaceTool, material: Material, shadows: bool) -> void:
	var model := MeshInstance3D.new()
	model.mesh = surface.commit()
	model.material_override = material
	model.set_layer_mask_value(19,true)
	if not shadows:
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(model)


func _street(s: SurfaceTool, way: Dictionary) -> void:
	var pts: PackedVector2Array = way.pts
	var phase: float = way.phase
	var kind: int = way.type
	var flags: int = way.flags
	var half: float = way.size_m * 0.5
	var edge := half + (0.52 if kind <= 6 else 0.14)
	# 교차하는 같은 도로의 조각은 같은 높이를 쓴다. 교량과 터널은 표면 표시만 구분한다.
	var y := _road_lift(kind, flags)
	s.set_uv2(Vector2(half, float(flags & 15)))
	s.set_color(Color(kind / 10.0, float(bool(flags & 128)), float(bool(flags & 32)), 1))
	var previous := pts[0].direction_to(pts[1])
	var left := Vector2(-previous.y, previous.x) * edge
	for i in range(1, pts.size()):
		var a := pts[i-1]
		var b := pts[i]
		var forward := a.direction_to(b)
		var tangent := forward
		if i + 1 < pts.size():
			tangent = (forward + b.direction_to(pts[i+1])).normalized()
			if tangent.is_zero_approx():
				tangent = forward
		var right := Vector2(-tangent.y, tangent.x) * edge / maxf(0.55, tangent.dot(forward))
		var end := phase + a.distance_to(b)
		# 짧은 겹침으로 다른 way와의 이음새를 닫는다.
		if i == 1:
			a -= forward * minf(half, 0.55)
		if i == pts.size()-1:
			b += forward * minf(half, 0.55)
		var p := [a-left, a+left, b-right, b+right]
		if relief:
			relief.strip(s,nw,p,edge,phase,end,y)
			if flags & 16 and kind<=6:
				_rails.edge(relief,nw,p[0],p[2],phase)
				_rails.edge(relief,nw,p[1],p[3],phase)
			phase = end
			left = right
			continue
		for j in [0, 1, 2, 2, 1, 3]:
			s.set_uv(Vector2(-edge if j%2 == 0 else edge, phase if j < 2 else end))
			s.add_vertex(Vector3(p[j].x, y, p[j].y))
		phase = end
		left = right


func _extrude(s: SurfaceTool, b: Dictionary) -> void:
	var h: float = b.size_m
	var seed_value := absi(hash([b.osm,b.pts[0],b.pts[1]])) if relief else absi(hash(b.osm))
	s.set_color(Color((seed_value & 255)/255.0, ((seed_value >> 8)&255)/255.0, (b.type-16)*0.25,0.0 if b.has("post") else 1.0))
	var bounds := Rect2(b.pts[0], Vector2.ZERO)
	for p in b.pts:
		bounds = bounds.expand(p)
	b.bounds = bounds
	var lo:=Vector2i((bounds.position/BUCKET).floor())
	var hi:=Vector2i((bounds.end/BUCKET).floor())
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			var cell:=Vector2i(x,z)
			if not _buckets.has(cell):_buckets[cell]=[]
			_buckets[cell].append(b)
	b.tint = Vector2((seed_value & 255)/255.0, ((seed_value >> 8)&255)/255.0)
	# 경사면에서 낮은 쪽 기초를 연장하고 지붕은 수평으로 둔다.
	var bottom := 0.0
	var highest := 0.0
	if relief:
		bottom = INF
		highest = -INF
		for p in b.pts:
			var height := relief.altitude(nw+p)
			bottom = minf(bottom,height)
			highest = maxf(highest,height)
		bottom -= 1.2
		h += highest-bottom
	b.top = bottom+h
	if relief:
		b.entry = relief.addresses.match_entry(b,nw-relief.START)
		if not b.entry.is_empty():
			entries.append(b)
			b.top = highest + Stair.facade_height(b.size_m)
			if b.size_m<5.8 and not b.has("post"):
				b.top+=.12*(seed_value%6)
			h = b.top - bottom
		var sign := relief.signboard(self,nw,b)
		if sign:
			_signs[b.osm] = sign
	var up := Vector3.UP * h
	for k in b.rings.size():
		var ring: PackedVector2Array = b.rings[k]
		var flip: bool = Geometry2D.is_polygon_clockwise(ring) != (k > 0)
		for i in ring.size():
			var a := Vector3(ring[i-1].x, bottom, ring[i-1].y)
			var c := Vector3(ring[i].x, bottom, ring[i].y)
			var length := a.distance_to(c)
			var normal := Vector3.UP.cross(c-a).normalized()
			s.set_normal(-normal if flip else normal)
			s.set_uv2(Vector2(length, h))
			if relief and k==0 and not b.entry.is_empty() and b.entry.edge==i:
				var d: Dictionary=b.entry
				var y := relief.altitude(nw+d.at)
				var middle := Vector3(d.at.x,bottom,d.at.y)
				var half: Vector3=a.direction_to(c)*d.width*.5
				var l := middle-half
				var r := middle+half
				var ht := clampf(y+2.52-bottom,.01,h)
				var g := Vector3.UP*ht
				var on_left:=a.distance_to(l)>r.distance_to(c)
				if on_left:
					_window(s,a,l,up,a,d,-a.direction_to(c))
					_segment(s,r,c,up,a)
				else:
					_segment(s,a,l,up,a)
					_window(s,r,c,up,a,d,a.direction_to(c))
				if h>ht: _segment(s,l+g,r+g,up-g,a)
				d.closed = PackedVector3Array([l,r,l+g,l+g,r,r+g])
				var basis := Basis(Vector3.UP,atan2(d.out.x,d.out.y))*Basis.from_scale(Vector3(d.width,2.75,.14))
				d.transform=Transform3D(basis,Vector3(d.at.x,y+1.15,d.at.y))
			else:
				_segment(s,a,c,up,a)
	s.set_normal(Vector3.UP)
	s.set_uv2(Vector2(-1.0, h))
	for j in b.roof:
		var p: Vector2 = b.pts[j]
		s.set_uv(p)
		s.add_vertex(Vector3(p.x, bottom+h, p.y))


func _segment(s: SurfaceTool, l: Vector3, r: Vector3, up: Vector3, start: Vector3) -> void:
	var points := [l,r,l+up,r+up]
	for j in [0,1,2,2,1,3]:
		var v: Vector3=points[j]
		s.set_uv(Vector2(Vector2(v.x-start.x,v.z-start.z).length(),v.y-start.y))
		s.add_vertex(v)
		_walls.append(v)


static func _road_lift(kind: int, flags: int) -> float:
	var y := 0.013 + (10 - kind) * 0.004
	if flags & 16:
		return y + 0.05
	return 0.006 if flags & 32 else y


## 지형 충돌면 위에 그리는 도로의 실제 높이. 교차로는 가장 높은 포장면을 따른다.
func pavement_lift(at: Vector3, margin: float) -> float:
	var p := Vector2(at.x - position.x, at.z - position.z)
	var lift := 0.0
	for way in source.roads:
		var pts: PackedVector2Array = way.pts
		var edge: float = way.size_m * 0.5 + (0.52 if way.type <= 6 else 0.14) + margin
		for j in range(1, pts.size()):
			if p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, pts[j-1], pts[j])) <= edge * edge:
				lift = maxf(lift, _road_lift(way.type, way.flags))
				break
	return lift


func surface(at: Vector3) -> StringName:
	var p := Vector2(at.x - position.x, at.z - position.z)
	for way in source.roads:
		var pts: PackedVector2Array = way.pts
		for j in range(1, pts.size()):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[j-1], pts[j])) <= way.size_m*0.5 + 0.3:
				return &"gravel" if way.type == 8 else &"concrete"
	return &""


# 시선에 걸친 동만 지붕과 벽을 함께 낮춘다. 실물 높이와 충돌체는 바뀌지 않는다.
func blocked_buildings(eye: Vector3, focus: Vector3, keys: PackedVector2Array) -> void:
	var a := Vector2(focus.x-position.x,focus.z-position.z)
	var b := Vector2(eye.x-position.x,eye.z-position.z)
	var box := Rect2(a,Vector2.ZERO).expand(b).grow(1.0)
	for sign in _hidden_signs:sign.show()
	_hidden_signs.clear()
	if relief:streets.signs(self,a)
	if _buckets.is_empty():return
	var lo:=Vector2i((box.position/BUCKET).floor())
	var hi:=Vector2i((box.end/BUCKET).floor())
	var nearby:=[]
	for x in range(lo.x,hi.x+1):
		for z in range(lo.y,hi.y+1):
			var cell:=Vector2i(x,z)
			if not _buckets.has(cell):continue
			for candidate in _buckets[cell]:
				var bounds:Rect2=candidate.bounds
				if not box.intersects(bounds):continue
				# 한 건물이 여러 칸에 걸칠 때 두 사각형이 겹치기 시작하는 칸에서만 검사한다.
				if cell==Vector2i((box.position.max(bounds.position)/BUCKET).floor()):
					nearby.append(candidate)
	var next:={}
	if relief:
		for item in nearby:
			var d:Dictionary=item.entry
			if d.is_empty():continue
			var start:Vector2=a
			var end:Vector2=a.lerp(b,clampf((d.transform.origin.y+1.4-focus.y)/maxf(eye.y-focus.y,.01),0.,1.))
			if end==start:continue
			var door:Vector2=d.at
			var near:bool=Geometry2D.get_closest_point_to_segment(door,start,end).distance_squared_to(door)<1.52
			if d.has("window") and not near:
				near=Geometry2D.get_closest_point_to_segment(d.window,start,end).distance_squared_to(d.window)<1.3
			if near and (d.id==relief.addresses.occupied or (door-start).dot(end-start)>0.):
				next[d.id]=d
				if not _lowered.has(d.id):_cut(d,true)
		for id in _lowered:
			if not next.has(id):_cut(_lowered[id],false)
		_lowered=next
	for item in nearby:
		if relief and not item.entry.is_empty() and item.entry.id==relief.addresses.occupied:
			if _signs.has(item.osm):
				_signs[item.osm].hide()
				_hidden_signs.append(_signs[item.osm])
			continue
		if not box.intersects(item.bounds):
			continue
		var t := clampf((item.top-focus.y)/maxf(eye.y-focus.y,0.01),0,1)
		var end := a.lerp(b,t)
		for ring: PackedVector2Array in item.rings:
			var cut := false
			for j in ring.size():
				var pair := Geometry2D.get_closest_points_between_segments(a,end,ring[j-1],ring[j])
				if pair[0].distance_squared_to(pair[1]) < 0.72:
					cut = true
					break
			if cut:
				if _signs.has(item.osm):
					_signs[item.osm].hide()
					_hidden_signs.append(_signs[item.osm])
				keys.append(item.tint)
				break


# 창의 양쪽에 서 있을 수 있고 실내 가벽·중정과 겹치지 않는 긴 외벽만 자른다.
func _window(s:SurfaceTool, l:Vector3, r:Vector3, up:Vector3, start:Vector3, d:Dictionary, axis:Vector3) -> void:
	var center:Vector2=d.at+Vector2(axis.x,axis.z)*3.38
	var y:=relief.altitude(nw+center)
	var rise:=Vector3.UP*(y+2.32-l.y)
	var offset:=Vector3(center.x,l.y,center.y)
	if l.distance_to(r)<3.71 or rise.y>=up.y or minf(offset.distance_to(l),offset.distance_to(r))<1.05:
		_segment(s,l,r,up,start)
		return
	var b:Dictionary=entries.back()
	for side in [-.77,.77]:
		var foot:Vector2=center+Vector2(axis.x,axis.z)*side
		if absf(relief.altitude(nw+foot)-y)>.36 or not Geometry2D.is_point_in_polygon(foot-d.out*1.45,b.rings[0]) or Geometry2D.is_point_in_polygon(foot+d.out*.86,b.rings[0]):
			_segment(s,l,r,up,start)
			return
	var a:=offset-l.direction_to(r)*.81
	var c:=offset+l.direction_to(r)*.81
	_segment(s,l,a,up,start)
	_segment(s,c,r,up,start)
	_segment(s,a+rise,c+rise,up-rise,start)
	d.window=center
	d.pane_closed=PackedVector3Array([a,c,a+rise,a+rise,c,c+rise])
	var basis:=Basis(Vector3.UP,atan2(d.out.x,d.out.y))*Basis.from_scale(Vector3(1.62,2.52,.105))
	d.pane=Transform3D(basis,Vector3(center.x,y+1.06,center.y))
	d.pane_index=_windows.size()
	_windows.append(d)
