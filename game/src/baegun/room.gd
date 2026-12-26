extends Node3D
## 셀의 외벽을 그대로 두고 외곽선 안에만 바닥과 가구, 통로를 만든다.
const Fixtures := preload("res://src/baegun/fixtures.gd")
const Furnish := preload("res://src/baegun/furniture.gd")
const Stair := preload("res://src/baegun/stair.gd")
const Rooftop := preload("res://src/baegun/rooftop.gd")
const Habitat := preload("res://src/baegun/habitat.gd")
const Builder := preload("res://src/baegun/habitat_rooms.gd")
const BOOK := {
	"home":["pantry","wardrobe","desk","medicine"], "store":["grocery","desk","tools"],
	"police":["locker","arms","desk"], "med":["medicine","medicine","desk","wardrobe"],
	"food":["grocery","pantry","grocery"], "office":["desk","wardrobe","desk"],
	"rescue":["medicine","tools","locker"],"station":["desk","grocery","wardrobe"],
	"arms":["arms","locker","tools"],"barracks":["locker","wardrobe","pantry","arms"],
	"tools":["tools","locker","desk"],"industrial":["tools","locker","tools"],
	"parts":["tools","tools","desk"]}
var body
var house: Dictionary
var entry: Dictionary
var rings := []
var hall := Stair.new()
var layers := []
var stairs := []
const Basement := preload("res://src/baegun/basement.gd")
var downstairs:Node3D
var _cut_tiles := []
var active := -2
var surfaces := []
var collision_only:=false # 경로 계산과 방장에게 안 보이는 방문자 실내는 충돌과 수납 정보만 쓴다.
var fittings: Fixtures
var ground_material := ShaderMaterial.new()
var anchors: Array[Dictionary] = [] # 지금 층의 큰 가구 위치. {kind, slot, story, pose, size}
var _earth := ShaderMaterial.new() # 1층 바닥은 구역 좌표로 만든 메시라서 좌표를 옮기는 재질을 따로 쓴다.
var _rooms: Builder
var floor_kind := &"concrete" # 지금 층의 바닥. 옥상에서는 실내 재질과 관계없이 concrete다.
var _lining := &"concrete"
var partitions := []
var dims := Rect2()


# 메시나 물리 객체를 만들지 않아도 동일한 외곽선과 계단 배치를 검사할 수 있다.
func layout(patch, building: Dictionary) -> PackedVector2Array:
	body=patch
	house=building
	entry=house.entry
	position=Vector3(entry.at.x,0,entry.at.y)
	rotation.y=atan2(entry.out.x,entry.out.y)
	var points := PackedVector2Array()
	for ring in building.rings:
		var vertices := PackedVector2Array()
		for p in ring:
			var local := transform.affine_inverse()*Vector3(p.x,0,p.y)
			var point := Vector2(local.x,local.z)
			vertices.append(point)
			points.append(point)
			dims=dims.expand(point)
		rings.append(vertices)
	hall.choose(self,building.size_m)
	hall.below.plan(self,hall)
	return points


func setup(patch, building: Dictionary) -> void:
	var points:=layout(patch,building)
	var inverse := transform.affine_inverse()
	ground_material.shader=preload("res://src/baegun/finish.gdshader")
	_earth.shader=ground_material.shader
	_earth.set_shader_parameter("pose",Vector4(inverse.basis.x.x,inverse.basis.z.x,inverse.origin.x,inverse.origin.z))
	_lining=&"wood" if entry.role in ["home","office","barracks"] else &"concrete"
	floor_kind=_lining
	var slab := SurfaceTool.new()
	slab.begin(Mesh.PRIMITIVE_TRIANGLES)
	slab.set_normal(Vector3.UP)
	for j in range(0,house.roof.size(),3):
		var a: Vector2=house.pts[house.roof[j]]
		var b: Vector2=house.pts[house.roof[j+1]]
		var c: Vector2=house.pts[house.roof[j+2]]
		body.relief.strip(slab,body.nw,[a,b,c,c],.5,0,1,.034)
	var base := MeshInstance3D.new()
	base.mesh=slab.commit()
	base.transform=inverse
	base.material_override=_earth
	base.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(base)
	surfaces.append(base)
	if hall.count>1:
		var upper := hall.upper_mesh(points,house.roof)
		var shape := upper.create_trimesh_shape()
		shape.backface_collision=true
		# 마지막 판은 옥상이다. 계단 구멍과 충돌체는 다른 층과 같고 표면만 방수 도장으로 바꾼다.
		for i in range(1,hall.count+1):
			var open_air := i==hall.count
			var deck := StaticBody3D.new()
			deck.set_meta("impact_sound",&"concrete" if open_air else _lining)
			deck.position.y=hall.y0+i*hall.RISE
			var display := MeshInstance3D.new()
			display.mesh=upper
			display.material_override=Rooftop.coat(house,entry.role) if open_air else ground_material
			display.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			deck.add_child(display)
			var solid := CollisionShape3D.new()
			solid.shape=shape
			deck.add_child(solid)
			add_child(deck)
			surfaces.append(deck)
			stairs.append(hall.make_steps(self,i-1))
	if hall.below.kind:
		downstairs=hall.make_steps(self,-1)
		downstairs.name="Downstairs"
		_shaft(hall.box,"shaft")
		if hall.below.ladder.is_finite():_shaft(hall.below.opening,"hatch")
		Basement.rail(self)
	level(0)


func _shaft(rect:Rect2, slot:String) -> void:
	_earth.set_shader_parameter(slot,Vector4(rect.get_center().x,rect.get_center().y,rect.size.x*.5,rect.size.y*.5))
	var id:String=entry.id+slot
	var c:=transform*Vector3(rect.get_center().x,0,rect.get_center().y)
	var mid:Vector2=body.nw+Vector2(c.x,c.z)
	for nw:Vector2 in body.relief.land_tiles:
		if not Rect2(nw,Vector2(256,256)).grow(rect.size.length()*.5).has_point(mid):continue
		var tile=body.relief.land_tiles[nw]
		var offset:Vector2=body.nw-nw
		tile.open(id,transform.translated(Vector3(offset.x,0,offset.y)),rect)
		_cut_tiles.append([tile,id])


func _exit_tree() -> void:
	for cut in _cut_tiles:
		if is_instance_valid(cut[0]) and cut[0].is_inside_tree():cut[0].close(cut[1])
	_cut_tiles.clear()


func height_at(p: Vector2) -> float:
	var v := transform*Vector3(p.x,0,p.y)
	return body.relief.altitude(body.nw+Vector2(v.x,v.z))


func inside(p: Vector2) -> bool:
	if not dims.has_point(p) or not Geometry2D.is_point_in_polygon(p,rings[0]):return false
	for j in range(1,rings.size()):
		if Geometry2D.is_point_in_polygon(p,rings[j]):return false
	return true


func fits(r: Rect2) -> bool:
	for p in [r.position,r.end,Vector2(r.position.x,r.end.y),Vector2(r.end.x,r.position.y),r.get_center()]:
		if not inside(p):return false
	for ring in rings:
		for j in ring.size():
			var a: Vector2=ring[j-1]
			var b: Vector2=ring[j]
			if r.has_point(a):return false
			if not Rect2(a,Vector2.ZERO).expand(b).intersects(r):continue
			var t0 := 0.0
			var t1 := 1.0
			for axis in 2:
				if absf(a[axis]-b[axis])<.001:continue
				var f := (r.position[axis]-a[axis])/(b[axis]-a[axis])
				var g := (r.end[axis]-a[axis])/(b[axis]-a[axis])
				t0=maxf(t0,minf(f,g))
				t1=minf(t1,maxf(f,g))
			if t0<t1:return false
	return true


func surface(p: Vector2) -> float:
	if active==-1:return hall.below.bottom
	return height_at(p)+.03 if active==0 else hall.y0+active*hall.RISE


func is_roof() -> bool:
	return hall.count>1 and active==hall.count


func level(number: int) -> void:
	if number==active:return
	active=number
	partitions.clear()
	anchors=[]
	_rooms=null
	for j in surfaces.size():surfaces[j].visible=(j==active)
	for j in stairs.size():stairs[j].visible=(j==active or j==active-1)
	if downstairs:
		downstairs.visible=active<=0
		$Lining.visible=active==0
	if fittings:
		remove_child(fittings)
		fittings.queue_free()
	floor_kind=&"concrete" if is_roof() else _lining
	# 층마다 비워야 하는 값은 이 분기보다 앞에서 초기화한다. 옥상에는 가구와 가벽을 만들지 않는다.
	if is_roof():
		var top := Rooftop.new()
		fittings=top
		add_child(top)
		top.build(self)
		return
	fittings=Fixtures.new()
	fittings.collision_only=collision_only
	fittings.set_meta("impact_sound",&"wood" if floor_kind==&"wood" else &"metal")
	add_child(fittings)
	if active==-1:
		floor_kind=&"concrete"
		fittings.set_meta("impact_sound",&"concrete")
		Basement.new().build(self)
		fittings.finish()
		return
	_rooms=Builder.new(fittings,surface)
	var kinds: Array=BOOK[entry.role]
	var cells: Array[Vector2] = []
	var total := 0
	var used := []
	# 5 m 너비의 방마다 중앙을 비운다. 모서리나 중정과 겹치는 칸은 사용하지 않는다.
	var sites := []
	for j in range(maxi(-12,floori(-dims.end.y/5)),mini(13,ceili(-dims.position.y/5))):
		for i in range(maxi(-12,floori(dims.position.x/5)),mini(13,ceili(dims.end.x/5))):
			var p := Vector2(2.5+i*5,-2.5-j*5)
			sites.append(p)
	sites.sort_custom(func(a,b): return a.length_squared()<b.length_squared())
	# 문을 낼 이웃 방을 알아야 하므로 자리를 먼저 모은다. 이 순서가 보관함 번호이므로 바꾸지 않는다.
	for p: Vector2 in sites:
		if cells.size()>=65:break
		var room := Rect2(p-Vector2.ONE*2.29,Vector2.ONE*4.58)
		if not hall.clear_space(room) or not fits(room):continue
		used.append(room)
		cells.append(p)
	if not collision_only:_pave(cells)
	for p: Vector2 in cells:
		var side := 1 if p.x>0 else -1
		var slot: int=fittings.holders.size()
		var look: Dictionary=Habitat.look(entry.id,active,slot,entry.role)
		var dining:=active==0 and hall.below.kind=="pantry"
		var area:="" if not dining else ("hall" if total>=4 else str(["hall","kitchen","bath","store"][total]))
		_shelf(p+Vector2(0,-1.81),kinds[total%kinds.size()],0,look)
		if not entry.role in ["home","barracks","med"]:
			if dining and area in ["kitchen","bath"]:
				_shelf(p+Vector2(-side*1.39,.65),"medicine" if area=="bath" else "pantry",side*PI*.5,look)
			else:_shelf(p+Vector2(side*1.72,.60),kinds[(total+1)%kinds.size()],-side*PI*.5,look)
		if dining:_rooms.restaurant(p,side,slot,look,_has_pane(p),area)
		else:_rooms.furnish(entry.role,p,side,slot,look,_has_pane(p))
		if (dining and area!="hall") or absf(p.x)>2.6 or entry.role in ["home","med","barracks","office"]:
			_enclose(p,side,slot,look,cells,area)
		total+=1
	# 좁은 주택과 긴 상점의 현관 양쪽에도 수납장을 둔다.
	for p in [Vector2(-1.6,-1.37),Vector2(1.6,-1.37),Vector2(0,-2.9),Vector2(0,-2.05)]:
		var spot := Rect2(p-Vector2(.88,.46),Vector2(1.76,.92))
		if not hall.clear_space(spot) or not fits(spot):continue
		if used.any(func(r): return r.intersects(spot.grow(.12))):continue
		if p.x==0 and not fittings.holders.is_empty():continue
		var kind: String=kinds[total%kinds.size()]
		if entry.role=="home":kind="wardrobe" if p.x<0 else "pantry"
		_shelf(p,kind,PI if p.x!=0 else 0.,Habitat.look(entry.id,active,fittings.holders.size(),entry.role),true)
		total+=1
		used.append(spot)
	if fittings.holders.is_empty():
		# 폭이 좁은 부속 건물에서는 통행을 막지 않는 벽걸이 상자를 사용한다.
		var p := Vector2(.28,-1.02)
		if not inside(p):p=Vector2(0,-.65)
		fittings.detail(p.x,surface(p)+.2,p.y,.36,.38,.26,"905b31")
		_record(p,kinds[0],.42)
	if not collision_only:_rooms.finish()
	anchors=_rooms.anchors
	fittings.finish()


# 1층에서 현관 옆 창을 마주한 방. 창으로 드나들 자리를 비워야 한다.
func _has_pane(p: Vector2) -> bool:
	if active!=0 or p.y<-5. or not entry.has("window"):return false
	return absf(to_local(body.to_global(entry.pane.origin)).x-p.x)<2.5


# 방마다 바닥재를 칸 하나에 적어 셰이더로 넘긴다. 여러 층인 주택은 현관에서 이어진 복도만 인조석으로 둔다.
func _pave(cells: Array[Vector2]) -> void:
	var home: bool=entry.role=="home"
	var shared: bool=home and hall.count>1 and not cells.is_empty()
	var common: Dictionary=Habitat.look(entry.id,active,0,entry.role)
	var sheet := Image.create_empty(25,25,false,Image.FORMAT_RGBA8)
	if home:
		for i in cells.size():
			var look: Dictionary=Habitat.look(entry.id,active,i,"home")
			var zone: int={"kitchen":1,"bath":2}.get(Habitat.space(i),0)
			var tint := Color(look.hue as String)
			tint.a=(int(look.floor)+zone*8+int(look.wear)*32+.25)/255.
			sheet.set_pixel(roundi((cells[i].x-2.5)/5.)+12,roundi((-cells[i].y-2.5)/5.)+12,tint)
	var plan := ImageTexture.create_from_image(sheet)
	for coat: ShaderMaterial in [ground_material,_earth]:
		coat.set_shader_parameter("plan",plan)
		coat.set_shader_parameter("base",4 if shared else int(common.floor))
		coat.set_shader_parameter("hue",Color("aaa595" if shared else common.hue as String))
		coat.set_shader_parameter("aisle",1.6 if shared else 0.)


# 벽 너머의 벽지. 이웃 방이 없으면 복도나 발코니의 흰 페인트다.
func _beyond(at: Vector2, cells: Array[Vector2], accent: bool) -> Array:
	var next: int=cells.find(at)
	if entry.role!="home":
		var own: Dictionary=Habitat.look(entry.id,active,0,entry.role)
		return [own.paper,own.print]
	if next<0:return ["d6d1c3",5 if hall.count>1 else 0]
	var look: Dictionary=Habitat.look(entry.id,active,next,"home")
	return [look.accent,look.motif] if accent else [look.paper,look.print]


# 옆방으로 0.95 m 문을 내고 앞쪽은 안쪽 1.63 m를 비운다. 문을 낸 벽의 긴 쪽은 예전 저장본의 벽 번호를 잇는다.
func _enclose(p: Vector2, side: int, slot: int, look: Dictionary, cells: Array[Vector2], zone:="") -> void:
	var middle := p+Vector2(side*2.24,0)
	var next := p+Vector2(side*5,0)
	var strip := Rect2(p+Vector2(side*2.95,-.9)-Vector2(.6,.75),Vector2(1.2,1.5))
	var through: bool=next in cells or (hall.clear_space(strip) and fits(strip))
	var own: Array=[look.paper,look.print]
	var far: Array=_beyond(next,cells,false)
	var plus: Array=far if side>0 else own
	var minus: Array=own if side>0 else far
	var outer: bool
	if through:
		_wall(p+Vector2(side*2.24,-1.8075),Vector2(.13,.815),plus,minus,look.wear)
		outer=_wall(p+Vector2(side*2.24,.8825),Vector2(.13,2.665),plus,minus,look.wear,middle)
		_rooms.doorway(outer and entry.role=="home")
	else:
		outer=_wall(middle,Vector2(.13,4.43),plus,minus,look.wear)
	var front := false
	var wall:=p+Vector2(side*.76,2.23)
	if active!=0 or not entry.has("window") or absf(wall.y)>.6 or signf(wall.x)!=signf(to_local(body.to_global(entry.pane.origin)).x):
		front=_wall(wall,Vector2(2.84,.13),_beyond(p+Vector2(0,5),cells,false),[look.accent,look.motif],look.wear)
	if zone=="bath" or (entry.role=="home" and Habitat.space(slot)=="bath"):
		var tile: Array=["cfdcdd",4]
		_wall(p+Vector2(side*.35,.8),Vector2(.09,.7),tile if side>0 else own,own if side>0 else tile,0)
		_wall(p+Vector2(side*1.26,-.35),Vector2(1.82,.09),tile,own,0)
		_wall(p+Vector2(side*1.26,1.15),Vector2(1.82,.09),own,tile,0)
	if collision_only:return
	# 같은 세대가 복도 쪽으로 이어지면 호수는 앞방에만 단다.
	var lead := true
	for near: Vector2 in [p-Vector2(side*5,0),p+Vector2(0,5)]:
		var k: int=cells.find(near)
		if k>=0 and Habitat.household(k)==Habitat.household(slot):lead=false
	_rooms.adorn(entry.role,outer,front,lead)
	if lead and entry.role=="home":
		var mat := Vector2(-1.45,2.2)
		if p.y>-5.:mat=Vector2(-1.75,-.18) if absf(p.x)<2.6 else Vector2(-2.12,-.93)
		_rooms.doormat(mat)
	_rooms.rest()


func _wall(p: Vector2, size: Vector2, plus: Array, minus: Array, wear: int, origin := Vector2.INF) -> bool:
	var named := origin if origin.is_finite() else p
	var key:="%d:%d:%d"%[active,roundi(named.x*100),roundi(named.y*100)]
	partitions.append({"id":key,"at":p,"size":size})
	if body.relief.addresses.alterations.get(entry.id,{}).get("walls",{}).has(key):return false
	if not collision_only:_rooms.panel(p,size,plus,minus,wear)
	fittings.occlude(Vector3(p.x,surface(p)+1.92,p.y),Vector3(size.x if size.x>size.y else 0.,1.98,size.y if size.y>size.x else 0.))
	fittings.block(Transform3D(Basis.IDENTITY,Vector3(p.x,surface(p)+.49,p.y)),Vector3(size.x,1.18,size.y))
	return true


func _record(p: Vector2, kind: String, h: float) -> void:
	var pt := Vector3(p.x,surface(p),p.y)
	var key := "%s/%d/%d"%[entry.id,active,fittings.holders.size()]
	fittings.holders.append({"id":key,"kind":kind,"pos":pt,"high":h})


func _shelf(p: Vector2, kind: String, yaw: float, look: Dictionary, annex:=false) -> void:
	var old:=p
	if active==0 and body.relief.addresses.alterations.get(entry.id,{}).get("board",-1)==fittings.holders.size():
		p=Vector2(0,-.48)
		yaw=PI
	var height := .82 if kind in ["desk","pantry","arms"] else 1.32
	var origin := Vector3(p.x,surface(p),p.y)
	fittings.frame=Transform3D(Basis(Vector3.UP,yaw),origin)
	if not collision_only:
		if annex and entry.role=="home" and hall.count>1:
			Furnish.lobby(kind,fittings.detail,active)
		else:
			Furnish.furnish(kind,fittings.detail,look)
	fittings.block(fittings.frame.translated(Vector3.UP*height*.5),Vector3(1.57,height,.76))
	var marker := fittings.parts.size()
	fittings.detail(-.5,height+.03,.31,.26,.047,.15,"e6ad4b")
	fittings.frame=Transform3D.IDENTITY
	_record(p,kind,height)
	if not collision_only:fittings.tags[fittings.holders.back().id]={"marker":marker,"seen":0}
	fittings.holders.back().original=old
	if annex and entry.role=="home" and hall.count>1:fittings.holders.back().shared=true
