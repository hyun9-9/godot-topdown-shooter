extends RefCounted
## m 단위 지형. 그래픽과 보행 충돌 모두 16m 격자 안에서 같은 두 삼각형을 쓴다.
const START := Vector2(258560,137216)
const SIZE := 20000
const LIMIT := START + Vector2(SIZE,SIZE)
const WIDTH := 1315
const STEP := 16
const WALLS := 1 << 14
const PAD := 512
const DIR := "res://data/baegun/"

var land_tiles := {}
var groves := preload("res://src/baegun/groves.gd").new()
var _boards := {}
var _power := 0.0
var _letters := {}
var _dim := 0.0
var data := FileAccess.get_file_as_bytes(DIR+"terrain.bwh")
var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR+"city.json"))


var addresses := preload("res://src/baegun/addresses.gd").new()


func _init() -> void:
	addresses.setup(plan)
	# 가상 부대의 연병장. 16 m 격자 바깥 한 칸은 기존 사면으로 이어진다.
	for i in addresses.BASES.size():
		var center := addresses.center(i)
		var y := roundi(altitude(START+center)*10)
		var cell := Vector2i((center+Vector2.ONE*PAD)/STEP)
		for z in range(cell.y-2,cell.y+3):
			for x in range(cell.x-2,cell.x+3):
				data.encode_s16((z*WIDTH+x)*2,y)


func contains(p: Vector2) -> bool:
	return p.is_finite() and p.x >= START.x and p.y >= START.y and p.x < LIMIT.x and p.y < LIMIT.y


func altitude(p: Vector2) -> float:
	var q := ((p - START + Vector2(PAD,PAD))/STEP).clampf(0.0,WIDTH-1.001)
	var x := int(q.x)
	var z := int(q.y)
	var i := (z*WIDTH+x)*2
	var u := q.x-x
	var v := q.y-z
	var b := data.decode_s16(i+2)
	var c := data.decode_s16(i+WIDTH*2)
	if u+v <= 1.0:
		return .1*(data.decode_s16(i)*(1.0-u-v)+b*u+c*v)
	return .1*(data.decode_s16(i+(WIDTH+1)*2)*(u+v-1.0)+b*(1.0-v)+c*(1.0-u))


func surface(body: StaticBody3D, nw: Vector2, material: ShaderMaterial) -> void:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset := nw.posmod(2048.0)
	for j in 17:
		for i in 17:
			var p := Vector2(i,j)*STEP
			var h := altitude(nw+p)
			var dx := altitude(nw+p-Vector2(STEP,0))-altitude(nw+p+Vector2(STEP,0))
			var dz := altitude(nw+p-Vector2(0,STEP))-altitude(nw+p+Vector2(0,STEP))
			mesh.set_normal(Vector3(dx,STEP*2,dz).normalized())
			mesh.set_uv((offset+p)/2048.0)
			mesh.add_vertex(Vector3(p.x,h,p.y))
	for j in 16:
		for i in 16:
			var n := j*17+i
			for index in [n,n+1,n+17, n+17,n+1,n+18]:
				mesh.add_index(index)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh.commit()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.material_override = groves.populate(body,(nw-START)/256.0,self,material)
	body.soil = instance.material_override
	body.add_child(instance)
	var collider := CollisionShape3D.new()
	collider.shape = instance.mesh.create_trimesh_shape()
	body.collision_layer |= WALLS
	var land := preload("res://src/baegun/excavation.gd").new()
	land.add_child(collider)
	body.add_child(land)
	land.setup(instance,collider)
	land_tiles[nw]=land
	land.tree_exiting.connect(func():
		if land_tiles.get(nw)==land:land_tiles.erase(nw)
	,CONNECT_ONE_SHOT)


# 긴 도로를 격자선과 대각선에서 자른다. 산길과 긴 차선이 땅 속으로 들어가지 않는다.
# Vector4에는 셀 내부 x, z와 원래 노면의 u, v가 들어 있다.
func strip(s: SurfaceTool, nw: Vector2, corners: Array, edge: float, begin: float, end: float, lift: float) -> void:
	var quad := PackedVector4Array()
	for j in [0,1,3,2]:
		quad.append(Vector4(corners[j].x,corners[j].y,-edge if j%2==0 else edge,begin if j<2 else end))
	var pieces := [quad]
	for plane in [Vector4(1,0,0,0),Vector4(0,1,0,0),Vector4(1,1,0,0)]:
		var parts := []
		for polygon: PackedVector4Array in pieces:
			var lo := INF
			var hi := -INF
			for v in polygon:
				var a: float = plane.dot(v)
				lo = minf(lo,a)
				hi = maxf(hi,a)
			var line := (floorf(lo/STEP)+1.0)*STEP
			while line < hi-.0001:
				var lower := PackedVector4Array()
				var upper := PackedVector4Array()
				for j in polygon.size():
					var a := polygon[j-1]
					var b := polygon[j]
					var da: float = plane.dot(a)-line
					var db: float = plane.dot(b)-line
					if da*db<0.0:
						var intersection := a.lerp(b,da/(da-db))
						lower.append(intersection)
						upper.append(intersection)
					if db<=0.0:
						lower.append(b)
					if db>=0.0:
						upper.append(b)
				if lower.size()>=3:
					parts.append(lower)
				polygon = upper
				line += STEP
			if polygon.size()>=3:
				parts.append(polygon)
		pieces = parts
	for polygon: PackedVector4Array in pieces:
		for j in range(2,polygon.size()):
			for i in [0,j-1,j]:
				var v := polygon[i]
				s.set_uv(Vector2(v.z,v.w))
				s.add_vertex(Vector3(v.x,altitude(nw+Vector2(v.x,v.y))+lift,v.y))


# 실재 건물명 대신 설정상의 지점을 표시한다. 벽을 낮출 때 표지판도 같이 감춘다.
func signboard(parent: Node3D, nw: Vector2, house: Dictionary) -> Node3D:
	var entry: Dictionary=house.entry
	if entry.is_empty() or (entry.site<0 and not house.has("post")):
		return null
	var i: int=entry.site
	var face: Vector2=entry.out
	var center: Vector2=entry.at+face*.14
	var width := 6.1 if i>=0 else 4.3
	var sign := Node3D.new()
	sign.name = "Site%d"%(i+1)
	var high := minf(house.top-1.0,altitude(nw+center)+3.34)
	sign.position = Vector3(center.x,high,center.y)
	sign.rotation.y = atan2(face.x,face.y)
	var side: String = entry.role
	var paint := Color("254746")
	if side=="med" or i==11:
		paint = Color("9f3622")
	elif side=="police" or side=="office":
		paint = Color("234575")
	lightbox(sign,Vector3(width,1.17,.24),paint)
	_panel(sign,Vector3(-width*.5+.08,0,.128),Vector3(.15,1.17,.015),Color("e9ad4d"))
	_panel(sign,Vector3(0,.61,.03),Vector3(width+.09,.07,.31),Color("c9cabd"))
	_panel(sign,Vector3(0,-.68,.28),Vector3(width,.18,.88),Color("566267"))
	_panel(sign,Vector3(0,-.68,.725),Vector3(width,.14,.025),Color("d4d2c2"))
	if side in ["med","rescue"]:
		# 치료 거점의 돌출 십자 표지. 복도와 같은 청록색을 사용한다.
		var mount:=Vector3(width*.5-.45,1.35,.25)
		_panel(sign,mount,Vector3(.94,.94,.16),Color("edf4ef"))
		_panel(sign,mount+Vector3(0,0,.1),Vector3(.23,.66,.07),Color("116856"))
		_panel(sign,mount+Vector3(0,0,.11),Vector3(.66,.23,.07),Color("116856"))
	if side in ["food","store"]:
		for stripe in 15:
			_panel(sign,Vector3(width*(stripe-7)/15.,-.73,.754),Vector3(width/15.,.23,.04),Color("a94e34" if stripe%2 else "ffdf99"))
	if i==0:
		# 공동현관 우편함, 안내 게시판과 유리 비가림의 지지대는 외벽에 붙인다.
		var trim:=preload("res://src/baegun/fixtures.gd").new()
		sign.add_child(trim)
		trim.detail(-2.18,-2.08,.02,1.32,1.26,.22,"4d5551")
		for col in 3:
			for row in 5:
				var x:float=-2.6+col*.42
				var y:float=-1.64-row*.22
				trim.detail(x,y,.15,.39,.197,.065,"8c9591" if (row+col)%2==0 else "aab2ac")
				trim.detail(x,y+.04,.187,.28,.029,.012,"303c40")
				if row==col:trim.detail(x,y+.015,.204,.22,.066,.033,"e6dbc2")
		trim.detail(2.22,-1.96,.03,1.26,1.17,.17,"728685")
		trim.detail(2.22,-1.96,.124,1.14,1.04,.03,"26444b")
		for k in 5:
			trim.detail(1.86+.36*(k%3),-1.72-.45*(k/3),.146,.298,.37,.012,"eee7d9" if k%2 else "f3c476")
		for x in [-2.86,2.86]:
			trim.detail(x,-.83,.89,.083,.085,1.8,"485359")
		trim.detail(0,-.80,1.17,5.75,.06,1.06,"546968")
		trim.detail(0,-.84,1.72,5.84,.14,.08,"aab2ad")
		for x in [-1.6,0.,1.6]:
			trim.detail(x,-.86,1.23,.92,.042,.14,"f9eace")
		trim.finish()
		var number:=Label3D.new()
		number.text="103"
		number.font_size=96
		number.pixel_size=.016
		number.outline_size=0
		letter(number,Color("eef2df"))
		number.position=Vector3(0,3.05,.12)
		_panel(sign,Vector3(0,3.05,-.02),Vector3(3.6,2.15,.19),Color("214647"))
		_panel(sign,Vector3(0,1.96,-.01),Vector3(3.6,.14,.22),Color("df9944"))
		sign.add_child(number)
	if i>=0:
		# 안내판 아래의 알루미늄 문틀과 공동현관 인터폰. 문 자체의 유효 폭은 유지한다.
		var rim:float=entry.width*.5+.058
		for side_x in [-rim,rim]:
			_panel(sign,Vector3(side_x,-2.08,-.055),Vector3(.105,3.,.18),Color("9da5a0"))
		_panel(sign,Vector3(rim+.16,-2.02,-.015),Vector3(.21,.43,.11),Color("28373b"))
		_panel(sign,Vector3(rim+.16,-1.93,.045),Vector3(.14,.085,.015),Color("9fd4c7"))
		_entry_tiles(parent,nw,entry.at,face)
	var title := Label3D.new()
	title.text = entry.title
	title.font_size = 72
	title.pixel_size = minf(.0095,(width-.52)/(title.font_size*title.text.length()))
	title.outline_size = 2
	letter(title,Color("fffbdd"))
	title.position = Vector3(.09,0,.135)
	sign.add_child(title)
	parent.add_child(sign)
	return sign


# 입구 표시를 지형에 밀착시킨다. 충돌체를 추가하지 않아 계단처럼 걸리지 않는다.
func _entry_tiles(parent:Node3D,nw:Vector2,at:Vector2,face:Vector2,half_width:=2.,depth:=2.) -> MeshInstance3D:
	var side:=face.orthogonal()*half_width
	var end:=at+face*depth
	var surface_mesh:=SurfaceTool.new()
	surface_mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface_mesh.set_normal(Vector3.UP)
	strip(surface_mesh,nw,[at-side,at+side,end-side,end+side],half_width,0.,depth,.056)
	var deck:=MeshInstance3D.new()
	deck.mesh=surface_mesh.commit()
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://src/baegun/entry_tiles.gdshader")
	deck.material_override=mat
	deck.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(deck)
	return deck


func letter(label: Label3D, color: Color) -> void:
	_letters[label] = color
	label.modulate = color.darkened(_dim)
	label.tree_exiting.connect(func(): _letters.erase(label),CONNECT_ONE_SHOT)


func supply(value: float, dark: float) -> void:
	var dim := .69*dark*(1.-value)
	if absf(dim-_dim)>.005 or (is_zero_approx(dim) and _dim>0.):
		_dim = dim
		for label: Label3D in _letters:
			label.modulate = _letters[label].darkened(dim)
	if is_equal_approx(value,_power):
		return
	_power = value
	for paint: ShaderMaterial in _boards.values():
		paint.set_shader_parameter("power",value)


func lightbox(parent: Node3D, size: Vector3, color: Color) -> void:
	var key := Vector2i(color.to_rgba32()>>8,roundi(size.y*100.))
	if not _boards.has(key):
		var paint := ShaderMaterial.new()
		paint.shader = preload("res://src/baegun/sign.gdshader")
		paint.set_shader_parameter("tint",color)
		paint.set_shader_parameter("box_height",size.y)
		paint.set_shader_parameter("power",_power)
		_boards[key] = paint
	var box := BoxMesh.new()
	box.size = size
	box.material = _boards[key]
	var board := MeshInstance3D.new()
	board.mesh = box
	board.set_layer_mask_value(19,true)
	parent.add_child(board)


func _panel(node: Node3D, offset: Vector3, size: Vector3, color: Color) -> void:
	var box := BoxMesh.new()
	box.size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	box.material = paint
	var part := MeshInstance3D.new()
	part.mesh = box
	part.position = offset
	node.add_child(part)
