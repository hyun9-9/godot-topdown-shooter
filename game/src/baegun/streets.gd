extends RefCounted
## 구역 내부 미터로 시설을 만들고 사람, 차량, 길찾기에 같은 바닥 윤곽을 제공한다.
const Props := preload("res://src/baegun/props.gd")
const STOP := Vector2(9431.8,7725.5)
const CAP := 14
const NAMES := {
	"store":["골목상회","온누리잡화","동네문구","한결생활"],
	"food":["싱싱청과","우리식품","해솔마트","한끼식당"],
	"med":["샘물약국","한빛의원","마을약국","연두의원"],
	"tools":["삼거리철물","동네공구","대성철물","우리설비"],
	"office":["새봄기획","다온사무소","동림상사","한결인쇄"],
	"police":["치안센터"],
	"parts":["백운카센터","한길정비","동양부품"],
	"industrial":["한성공업","신흥금속","유진물류"],
	"rescue":["안전센터"],"station":["교통안내소"],
}
const TONES := {"store":"19564e","food":"ac452b","med":"116d71","tools":"334466","office":"544761","police":"244979","industrial":"414b54","parts":"814930","rescue":"a73728","station":"224f75"}
var debris
var _props:=Props.new()
var _placed:Array[Vector2]=[]
var footprints:Array[PackedVector2Array]=[]
var _stop:Transform3D
var _roof:ShaderMaterial
var _street_lights:Array[Vector3]=[]
var _sign_focus:=Vector2.INF
var _shops:={}


func _solid(patch, pose:Transform3D, size:Vector3) -> void:
	var hit:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size
	hit.shape=shape
	hit.transform=pose
	patch.add_child(hit)
	if pose.origin.y-patch.relief.altitude(patch.nw+Vector2(pose.origin.x,pose.origin.z))-size.y*.5>1.8:return
	var ring:=PackedVector2Array()
	for p in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
		var q:=pose*Vector3(p.x*size.x*.5,0,p.y*size.z*.5)
		ring.append(Vector2(q.x,q.z))
	footprints.append(ring)


func _place(patch,id:String,p:Vector2,angle:float,size:Vector3,grade:=false) -> Transform3D:
	var pos:=Vector3(p.x,patch.relief.altitude(patch.nw+p),p.y)
	var basis:=Basis(Vector3.UP,angle)
	if grade:
		var axis:=Vector2(basis.x.x,basis.x.z)*3.8
		var rise:float=patch.relief.altitude(patch.nw+p+axis)-patch.relief.altitude(patch.nw+p-axis)
		basis*=Basis(Vector3.BACK,atan2(rise,7.6))
	var pose:=Transform3D(basis,pos)
	_props.put(id,pose,Vector3.ZERO,0.)
	if size!=Vector3.ZERO:_solid(patch,pose.translated_local(Vector3.UP*size.y*.5),size)
	if id=="lamp":_street_lights.append(pose*Vector3(0,7.51,1.89))
	_placed.append(p)
	return pose


func _shelter(patch,p:Vector2) -> void:
	var yaw:=PI*.5+.17
	var shelter:=_place(patch,"shelter",p,yaw,Vector3.ZERO,true)
	_stop=shelter
	var edge:=Vector2(sin(yaw),cos(yaw))*1.18
	var along:=edge.orthogonal().normalized()*7.35
	var path:=SurfaceTool.new()
	path.begin(Mesh.PRIMITIVE_TRIANGLES)
	path.set_normal(Vector3.UP)
	patch.relief.strip(path,patch.nw,[p-edge-along,p+edge-along,p-edge+along,p+edge+along],1.18,0.,14.7,.028)
	var pad:=MeshInstance3D.new()
	pad.mesh=path.commit()
	var paving:=ShaderMaterial.new()
	paving.shader=preload("res://src/baegun/platform.gdshader")
	pad.material_override=paving
	pad.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.add_child(pad)
	# 도로 쪽은 열어 두고 뒤판·양 끝 기둥·좌석만 막는다. 차양 아래로 걸을 수 있다.
	_solid(patch,shelter.translated_local(Vector3(0,1.14,-.54)),Vector3(7.67,2.28,.17))
	_solid(patch,shelter.translated_local(Vector3(-1.18,.24,-.14)),Vector3(1.68,.48,.52))
	_solid(patch,shelter.translated_local(Vector3(0,2.72,0)),Vector3(8.,.17,1.6))
	for side in [-1.,1.]:
		_solid(patch,shelter.translated_local(Vector3(3.81*side,1.28,-.39)),Vector3(.14,2.56,.26))
	_place(patch,"lamp",p+Vector2(-.94,-5.6),yaw,Vector3(.29,7.7,.29))
	_place(patch,"bench",p+Vector2(.96,5.57),yaw,Vector3(1.8,.77,.59))
	_place(patch,"hydrant",p+Vector2(-1.42,-7.64),yaw,Vector3(.48,.79,.42))


func _clear(patch, p:Vector2) -> bool:
	# 열지 않은 이웃 구역의 집, 현관, 작은 교차로와 겹치지 않게 경계와 모서리를 비운다.
	if not Rect2(7.,7.,242.,242.).has_point(p):return false
	var at:Vector2=p+patch.nw-patch.relief.START
	if at.distance_squared_to(STOP)<144. or patch.relief.addresses.plot(at)>=0:return false
	for other in _placed:
		if other.distance_squared_to(p)<100.:return false
	var low:=Vector2i(((p-Vector2.ONE*3.)/patch.BUCKET).floor())
	var high:=Vector2i(((p+Vector2.ONE*3.)/patch.BUCKET).floor())
	for x in range(low.x,high.x+1):
		for y in range(low.y,high.y+1):
			for b in patch._buckets.get(Vector2i(x,y),[]):
				if b.bounds.grow(3.).has_point(p):return false
	for way in patch.source.roads:
		var pts:PackedVector2Array=way.pts
		for i in range(1,pts.size()):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p,pts[i-1],pts[i]))<way.size_m*.5+.87:return false
	return true


func build(patch) -> void:
	debris=preload("res://src/baegun/kerb.gd").new()
	var here:Vector2=STOP-(patch.nw-patch.relief.START)
	if Rect2(0,0,256,256).has_point(here):_shelter(patch,here)
	for way in patch.source.roads:
		if _placed.size()>=CAP:break
		if way.type>6 or way.flags&48:continue
		var pts:PackedVector2Array=way.pts
		for i in range(1,pts.size()):
			var a:=pts[i-1]
			var b:=pts[i]
			if a.distance_squared_to(b)<324.:continue
			var seed_value:=absi(hash([way.osm,a,b]))
			var normal:=a.direction_to(b).orthogonal()*(1. if seed_value%2 else -1.)
			var p:Vector2=(a+b)*.5+normal*(way.size_m*.5+1.38)
			if not _clear(patch,p):continue
			var yaw:=atan2(-normal.x,-normal.y)
			debris.scatter(patch,p,yaw,seed_value)
			if not debris.wreck.is_finite() and seed_value%7==0 and a.distance_to(b)>26. and way.type>=4:
				var at:=p+normal*.31
				var forward:=a.direction_to(b)
				if _clear(patch,at) and _clear(patch,at+forward*2.) and _clear(patch,at-forward*2.):
					var pose:Transform3D=debris.wreck_at(patch,at,yaw+PI*.5)
					_solid(patch,pose.translated_local(Vector3.UP*.63),Vector3(1.82,1.26,4.1))
					_placed.append(at)
					break
			match seed_value%10:
				0:_place(patch,"hydrant",p,yaw,Vector3(.48,.79,.42))
				1:_place(patch,"bench",p,yaw,Vector3(1.8,.76,.58))
				2,3:_place(patch,["pine","tall","oak"][seed_value%3],p,yaw,Vector3(.32,1.9,.32))
				_:_place(patch,"lamp",p,yaw,Vector3(.29,7.7,.29))
			break
	for b in patch.entries:
		if b.entry.site==0 or b.entry.id==preload("res://src/baegun/below_plan.gd").SHOP:
			debris.threshold(patch,b.entry)
	debris.finish(patch)
	_props.finish(patch,145.)
	if patch.has_node("shelter"):
		var model:MultiMeshInstance3D=patch.get_node("shelter")
		_roof=ShaderMaterial.new()
		_roof.shader=preload("res://src/baegun/shelter.gdshader")
		_roof.set_shader_parameter("board",model.multimesh.mesh.surface_get_material(0).albedo_texture)
		model.material_override=_roof


# 가까운 상점만 간판을 만든다. 카메라가 건물을 낮출 때 해당 간판도 같이 사라진다.
func signs(patch, at:Vector2) -> void:
	if _roof:
		var delta:=at-Vector2(_stop.origin.x,_stop.origin.z)
		var axis:=Vector2(_stop.basis.z.x,_stop.basis.z.z)
		_roof.set_shader_parameter("person",Vector2(delta.dot(axis.orthogonal()),delta.dot(axis)))
	if at.distance_squared_to(_sign_focus)<64.:return
	_sign_focus=at
	for key in _shops.keys():
		if _shops[key].at.distance_squared_to(at)>52.*52.:
			_shops[key].deck.queue_free()
			patch._signs[key].queue_free()
			patch._signs.erase(key)
			_shops.erase(key)
	var c:=Vector2i((at/patch.BUCKET).floor())
	for x in range(c.x-1,c.x+2):
		for z in range(c.y-1,c.y+2):
			for b in patch._buckets.get(Vector2i(x,z),[]):
				if _shops.size()>=16:return
				var d:Dictionary=b.entry
				if d.is_empty() or d.site>=0 or b.has("post") or not NAMES.has(d.role) or patch._signs.has(b.osm):continue
				if at.distance_squared_to(d.at)>40.*40.:continue
				var span:float=minf(d.at.distance_to(b.rings[0][d.edge-1]),d.at.distance_to(b.rings[0][d.edge]))
				if span<1.2:continue
				var board:=Node3D.new()
				var width:=minf(4.2,span*1.9)
				var pos:Vector2=d.at+d.out*.115
				board.position=Vector3(pos.x,patch.relief.altitude(patch.nw+pos)+2.79,pos.y)
				board.rotation.y=atan2(d.out.x,d.out.y)
				patch.relief.lightbox(board,Vector3(width,.72,.18),Color(TONES[d.role]))
				if d.role in ["store","food"]:
					_canopy(board,width,d.role=="store")
				else:
					patch.relief._panel(board,Vector3(0,-.41,.16),Vector3(width,.11,.58),Color("f4d8a1"))
				if d.role in ["med","rescue"] and width>=2.9:
					var hinge:=Vector3(width*.5-.12,.38,.61)
					patch.relief._panel(board,hinge,Vector3(.12,.78,.78),Color("e9eee7"))
					for size in [Vector3(.15,.56,.16),Vector3(.15,.16,.56)]:
						patch.relief._panel(board,hinge,size,Color("196854"))
				var deck:MeshInstance3D=patch.relief._entry_tiles(patch,patch.nw,d.at,d.out,width*.5,1.54)
				var letters:=Label3D.new()
				var words:Array=NAMES[d.role]
				letters.text=d.title if ("은행" in d.title or "식당" in d.title) else words[absi(hash(d.id))%words.size()]
				patch.relief.letter(letters,Color("fff7de"))
				letters.font_size=56
				letters.outline_size=0
				letters.pixel_size=minf(.007,(width-.28)/(56.*letters.text.length()))
				letters.position.z=.10
				board.add_child(letters)
				patch.add_child(board)
				patch._signs[b.osm]=board
				_shops[b.osm]={"at":d.at,"deck":deck}

# 천막 아래끝은 바닥에서 약 2m 위로 띄운다. 간판을 숨길 때 같은 노드에서 함께 숨긴다.
func _canopy(board:Node3D,width:float,green:bool) -> void:
	var part:=MeshInstance3D.new()
	var cover:=BoxMesh.new()
	cover.size=Vector3(width,.15,.93)
	part.mesh=cover
	part.position=Vector3(0,-.53,.4)
	part.rotation.x=.28
	var stripe:=ShaderMaterial.new()
	stripe.shader=preload("res://src/baegun/awning.gdshader")
	stripe.set_shader_parameter("span",width)
	if green:stripe.set_shader_parameter("canvas",Color("136552"))
	part.material_override=stripe
	board.add_child(part)
