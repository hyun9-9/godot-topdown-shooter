extends Control
## 도로망 위에 내 위치와 확인한 보급 지점만 표시한다. 적 좌표는 받지 않는다.
const INK := Color("d5e4df")
const LAND := Color("213839")
const TOWN := Color("405059")
const EDGE := Color("65817f")
const AMBER := Color("ffc565")
const TRAVEL := Color("71ecdd")
var start := Vector2(-45,-29)
var extent := Vector2(333,198)
var focus := Vector3.ZERO
var bearing := 0.0
var found: Array[Vector3] = []
var waypoint := Vector2.INF
var routes := []
var footprint:Array[Rect2]=[]
var claims := []
var _selected_kind:=-1
var _upper_only:=false
var _results:=[]
var _result:=-1

## 현재 화면 중심에서 가까운 현관을 순서대로 안내한다. 재고와 사람은 검색하지 않는다.
func locate(kind:int,upper:bool,again:=false)->String:
	if kind<0 or kind>=Region.KINDS.size():return ""
	if not again or kind!=_selected_kind or upper!=_upper_only:
		_selected_kind=kind
		_upper_only=upper
		_results.clear()
		_result=-1
		var anchor:=start+extent*.5
		for code in Region.COUNT:
			var h:=Region.lookup(code)
			if h.is_empty() or h.kind!=kind or (upper and not Region.upstairs(h)):continue
			var door:=Region.door(code)
			_results.append([anchor.distance_squared_to(door),code,door])
		_results.sort_custom(func(a,b):return a[0]<b[0] or (a[0]==b[0] and a[1]<b[1]))
	if _results.is_empty():return "해당 건물 없음"
	_result=(_result+1)%_results.size()
	var hit:Array=_results[_result]
	var house:=Region.lookup(hit[1])
	waypoint=hit[2]
	_view(waypoint,196)
	marked.emit(waypoint)
	var area:String=Region.South.VILLAGES[house.village] if house.has("village") else Region.NAMES[house.city]
	return "%s  %03d · %s"%[area,Region.number(house),"2층" if Region.upstairs(house) else "단층"]

var intel:Dictionary={}
const PINS := [Vector2(-12,-16),Vector2(-35,29),Vector2(8,97),Vector2(-35,146),Vector2(73,28),Vector2(232,80),Vector2(199,125)]
const NAMES := ["103동","주유소","농촌","전망대","동부 시가지","저수지","동부 산지"]
const FLAGS := [Color("ffaa66"),Color("a2c6ff"),Color("e8a2df")]
signal marked(where:Vector2)

func _init():
	custom_minimum_size = Vector2(0,254)
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true

func point(x:float,z:float) -> Vector2:
	return (Vector2(x,z)-start) / extent * size

const Region:=preload("res://src/world/region.gd")
const LEGEND:=["bba98a","77cca2","f3e7c0","ff986e","80aab5","79a2ba","e49e52","d29cd9","a9c766","8c9ba6"]
var _pressed:=Vector2.INF
var _origin:=Vector2.ZERO
var _hover:=Vector2.INF
var _lots:={}
var _streets:={}
var _routes:=Region.South.paths()
var _hamlets:=[]
var _bank:=Region.Geography.banks()
var _riverside:=Region.Geography.riverside_path()
var _drag:=false
var _width:=333.0

func recenter():
	if focus.x<281:
		_view(Vector2(119,69),345)
	else:
		_view(Vector2(focus.x,focus.z),212)

func _overview():
	_view(Vector2(2168,1732),maxf(4640,3840*size.x/maxf(size.y,1)))

func _notification(what:int):
	if what==NOTIFICATION_RESIZED and size.y>0:
		if _width>=4600: _overview()
		else: _view(start+extent*.5,_width)
	elif what==NOTIFICATION_MOUSE_EXIT:
		_hover=Vector2.INF
		queue_redraw()

func _view(at:Vector2,w:float):
	_width=w
	extent=Vector2(w, w*(size.y/size.x if size.x>0 else .59))
	start=at.clamp(Vector2(-40,-23),Vector2(4376,3487))-extent*.5
	queue_redraw()

func _zoom(loc:Vector2,factor:float):
	var ratio:=loc/size
	var fixed:=start+extent*ratio
	var w:=clampf(extent.x*factor,82,maxf(6000,3840*size.x/maxf(1,size.y)))
	_view(fixed+extent*(Vector2(.5,.5)-ratio)*(w/extent.x),w)

func _gui_input(event):
	if event is InputEventMouseMotion:
		_hover=event.position
		if _pressed.is_finite() and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			if _drag or _pressed.distance_to(_hover)>4:
				_drag=true
				_view(_origin+(_pressed-_hover)*extent/size,extent.x)
		queue_redraw()
	if not event is InputEventMouseButton: return
	var loc:Vector2=event.position
	var target:=start+loc*extent/size
	if event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed=Vector2.INF
			if Rect2(6,6,165,25).has_point(loc):
				if loc.x<54: _overview()
				elif loc.x<111: recenter()
				else: _zoom(size*.5,.58 if loc.x<141 else 1.72)
			elif event.double_click:
				_view(target,520.0 if extent.x>660 else 148.0)
			else:
				_origin=start+extent*.5
				_pressed=loc
				_drag=false
			return
		if not _pressed.is_finite(): return
		_pressed=Vector2.INF
		if _drag: return
		if not Region.DISTRICTS.has_point(target) and not Rect2(-41,17,322,141).has_point(target) and not Rect2(-26,-23,45,40).has_point(target): return
		waypoint=target
	elif not event.pressed: return
	elif event.button_index==MOUSE_BUTTON_RIGHT: waypoint=Vector2.INF
	elif event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		_zoom(loc,.7 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1/.7)
		accept_event()
		return
	else: return
	accept_event()
	marked.emit(waypoint)
	queue_redraw()

func _tint(h:Dictionary)->Color:
	if _selected_kind>=0 and (h.kind!=_selected_kind or (_upper_only and not Region.upstairs(h))):
		return Color("506464")
	return Color(LEGEND[h.kind])

func _towns():
	if start.x+extent.x<=281: return
	tile(281,16,4096,3472,LAND)
	tile(281,1760,4096,514,Color("485637"))
	tile(281,2274,4096,576,Color("2e4c3d"))
	tile(281,2850,4096,638,Color("394842"))
	var zone:=Rect2(start,extent)
	for i in 10:
		var c:=Region.center(i)
		if not zone.intersects(Rect2(c-Vector2(246,246),Vector2(492,492))): continue
		tile(c.x-244,c.y-244,488,488,Color("2d4147"))
		if not _streets.has(i): _streets[i]=Region.Geography.grid(i)
		if _width<780:
			for j in range(-5,6):
				var offset:=j*48
				tile(c.x+offset-1.5,c.y-240,3,480,Color("567056"))
				tile(c.x-240,c.y+offset-1.5,480,3,Color("567056"))
		for road in _streets[i]:
			var origin:=c+Vector2(road[0],road[1])*48
			if not zone.grow(54).has_point(origin): continue
			var w:=maxf(6,_width/size.x)
			if road[2]: tile(origin.x-w*.5,origin.y-w*.5,w,48+w,EDGE)
			else: tile(origin.x-w*.5,origin.y-w*.5,48+w,w,EDGE)
		if _width>1960: continue
		if not _lots.has(i):
			var rows:=[]
			for j in 400:
				var h:=Region.lookup(i*400+j)
				if not h.is_empty(): rows.append(h)
			_lots[i]=rows
		for h:Dictionary in _lots[i]:
			var a:Vector2=h.at
			if not zone.grow(8).has_point(a): continue
			tile(a.x-7,a.y-6,14,12,_tint(h))
			if _width<470 and Region.upstairs(h):
				tile(a.x+1,a.y-5,5,2,Color("283a42"))
				tile(a.x+3,a.y-3,3,1.5,Color("283a42"))
			if _width<=235:
				var gate:=Region.door(h.id)
				tile(gate.x-1.4,gate.y-.45,2.8,.9,Color.WHITE)
				if h.kind!=0 and a.distance_to(Vector2(focus.x,focus.z))>8:
					caption(point(a.x,a.y)-Vector2(6,0),Region.KINDS[h.kind].left(1))
	if zone.end.y>700 and zone.position.y<1010:
		var river:=[]
		for knot in _bank:
			river.append(Vector2(knot[0],knot[1]))
		stroke(river,Color("548789"),maxf(3.5,50.0*size.x/_width))
		stroke(river,Color("236481"),maxf(2.5,42.0*size.x/_width))
		var route:=[]
		for turn in _riverside: route.append(Vector2(turn[0],turn[1]))
		stroke(route,EDGE,maxf(1.8,7.4*size.x/_width))
		stroke(route,Color("cba776"),1.2)
	if start.y+extent.y>1760:
		for trail in _routes:
			var way:=[]
			for turn in trail:way.append(Vector2(turn[0],turn[1]))
			stroke(way,Color("c7ad7c"),maxf(1.4,8*size.x/_width))
		if _width<3200:
			if _hamlets.is_empty():
				for code in range(Region.South.START,Region.COUNT,2):
					var h:=Region.lookup(code)
					if not h.is_empty():_hamlets.append(h)
			for h in _hamlets:
				var a:Vector2=h.at
				if not zone.grow(10).has_point(a):continue
				tile(a.x-7,a.y-6,14,12,_tint(h))
				if _width<480:
					var gate:=Region.door(h.id)
					tile(gate.x-1.4,gate.y-.4,2.8,.8,INK)
					caption(point(a.x,a.y)-Vector2(6,0),Region.KINDS[h.kind].left(1))
		if _width>=430:
			for j in 15:
				var u:=Region.center(j%5).x
				var site:=Vector2(u,Region.South.lane(j/5,u))
				if zone.has_point(site):caption(point(site.x,site.y)-Vector2(19,14),Region.South.VILLAGES[j],INK)
	for z in [42,450,1314]:
		tile(281,z-4.6,4096,9.2,EDGE)
		stroke([Vector2(281,z),Vector2(4377,z)],Color("cfaa70"),1.4)
	for i in 5:
		var x:=Region.center(i).x
		tile(x-4.6,42,9.2,3446,EDGE)
		stroke([Vector2(x,42),Vector2(x,3488)],Color("cfaa70"),1.4)
		var z:=Region.Geography.river(x)
		if zone.has_point(Vector2(x,z)):
			stroke([Vector2(x,z-31),Vector2(x,z+31)],AMBER,maxf(3,10.5*size.x/_width))
			if _width<2000:
				caption(point(x,z)+Vector2(17,-17),Region.Geography.BRIDGES[i],INK)
	if _width>=430:
		for i in 10:
			var c:=Region.center(i)
			if not zone.has_point(c): continue
			var color:Color=INK if claims.size()<17 or claims[7+i]<0 else FLAGS[claims[7+i]%3]
			caption(point(c.x,c.y)+Vector2(-18,17),Region.NAMES[i],color)

func _tools():
	for i in 4:
		var x:float=[6,55,112,142][i]
		var w:float=[47,55,28,28][i]
		var box:=Rect2(x,6,w,24)
		draw_rect(box,Color("446365") if box.has_point(_hover) else Color("132329"))
		draw_rect(box,Color("648582"),false,1)
		caption(Vector2(x+8,18),["전체","내 위치","＋","－"][i])
	var scale:=float([10,25,50,100,250,500][int(clampi(ceili(log(_width/100.0)/log(2.3)),0,5))])
	var w:=size.x*scale/_width
	draw_line(Vector2(10,size.y-13),Vector2(10+w,size.y-13),INK,2)
	caption(Vector2(16+w,size.y-14),"%d m"%scale)
	if _hover.is_finite() and _width<1500:
		var at:=start+_hover/size*extent
		var h:=Region.closest(at)
		if Region.contains(h,at):
			caption(Vector2(size.x-151,size.y-14),"%s %03d  %s"%[Region.KINDS[h.kind],Region.number(h),"2층" if Region.upstairs(h) else "단층"],AMBER)

func stroke(track:Array, color:Color, width:float):
	var l:=PackedVector2Array()
	for v:Vector2 in track:
		l.append(point(v.x,v.y))
	if l.size()>1: draw_polyline(l,color,width,true)

func tile(x:float,z:float,w:float,h:float,color:Color):
	draw_rect(Rect2(point(x,z),point(w+start.x,h+start.y)),color)

func caption(at:Vector2, s:String, col:=INK):
	var font:=get_theme_default_font()
	var pos:=at+Vector2(0,4)
	var len:=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
	pos.x=clampf(pos.x,5,maxf(5,size.x-len-4))
	draw_string_outline(font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,12,4,Color("13212b"))
	draw_string(font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,12,col)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("101c25"))
	_towns()
	if start.x<281:
		_original()
	_markers()
	_tools()

func _original():
	tile(-41,17,322,141,LAND)
	if _width>1450:
		var origin:=point(0,0)
		draw_line(origin,origin+Vector2(-18,26),TRAVEL,1.25,true)
		caption(origin+Vector2(-33,36),"103동",TRAVEL)
		return
	tile(-26,-23,45,40,TOWN)
	tile(-41,17,322,45,Color("293942"))
	for i in 16:
		tile(-39+i*20,64,18,40,Color("374d41") if i%3==0 else Color("35473f"))
	for i in 9:
		var y:=112.0+i*5
		var contour: Array=[]
		for j in 51:
			var x:float=-41+j*6.4
			contour.append(Vector2(x,y+sin(x*.06+i*.45)*3))
		stroke(contour,Color("304b48"),1)
	var stream := []
	for z in range(17,159,3):
		stream.append(Vector2(150+5*sin(z*.05),z))
	stroke(stream,Color("20566a"),size.x*.033)
	var lake:=PackedVector2Array()
	for k in 32:
		var angle:=TAU*k/32
		lake.append(point(244+18*cos(angle),80+12*sin(angle)))
	draw_colored_polygon(lake,Color("206278"))
	for r in footprint:
		tile(r.position.x,r.position.y,r.size.x,r.size.y,Color("495c60"))
	for i in 17:
		draw_line(point(-40+i*20,-29),point(-40+i*20,169),Color(0.8,1,1,0.047),1)
	for i in 10:
		draw_line(point(-45,-20+i*20),point(288,-20+i*20),Color(0.8,1,1,0.047),1)
	for line in routes:
		stroke(line,Color("18282d"),6)
		stroke(line,EDGE,2)
	for at:Vector3 in found:
		var p:=point(at.x,at.z)
		draw_circle(p,2.1,Color("a8c2af"))
	for i in PINS.size():
		var label:Vector2 = PINS[i]
		var anchor:=point(label.x,label.y)
		var color:=INK
		if not Rect2(Vector2.ZERO,size).has_point(anchor): continue
		if claims.size()>=PINS.size() and claims[i]>=0:
			color=FLAGS[claims[i]%3]
			draw_rect(Rect2(anchor-Vector2(7,3),Vector2(4,7)),color)
		caption(anchor,NAMES[i],color)

func _pin(zone:int)->Vector2:
	var where:Vector2=Region.center(zone-7) if zone>=7 else PINS[zone]
	return point(where.x,where.y)

func _operations()->void:
	var view:=Rect2(Vector2.ZERO,size)
	for route in intel.get("routes",[]):
		var a:=_pin(route[0])
		var b:=_pin(route[1])
		if a.distance_to(b)>1:draw_dashed_line(a,b,TRAVEL,1.5,6.0)
		if view.has_point(b):
			draw_rect(Rect2(b-Vector2(4,4),Vector2(8,8)),TRAVEL)
			if _width<2100:caption(b+Vector2(7,-12),"보급",TRAVEL)
	for key:String in ["front","threat"]:
		var zone:int=intel.get(key,-1)
		if zone<0:continue
		var dest:=_pin(zone)
		if not view.has_point(dest):continue
		var tint:=Color("f07258") if key=="threat" else AMBER
		draw_arc(dest,11,0,TAU,28,tint,1.7,true)
		caption(dest+Vector2(-11,-15),"위험" if key=="threat" else "교전",tint)
	if intel.has("kin"):
		var friend:=point(intel.kin.x,intel.kin.y)
		if view.has_point(friend):
			draw_circle(friend,4,TRAVEL)
			caption(friend+Vector2(-11,-12),"가족",TRAVEL)

func _markers():
	_operations()
	var p := point(focus.x,focus.z)
	if waypoint.is_finite():
		var to := point(waypoint.x,waypoint.y)
		if p.distance_to(to)>2.0: draw_dashed_line(p,to,AMBER,1.3,4.0)
		draw_arc(to,6,0,TAU,24,AMBER,1.7,true)
		draw_circle(to,2,AMBER,true,-1,true)
		caption(to+Vector2(7,-9),"%dm"%roundi(Vector2(focus.x,focus.z).distance_to(waypoint)),AMBER)
	draw_circle(p,8,Color("102124"),true,-1,true)
	draw_circle(p,6,TRAVEL,false,1.2,true)
	var axis:=Vector2.UP.rotated(-bearing)
	var side:=axis.orthogonal()
	draw_colored_polygon(PackedVector2Array([p+axis*8,p-axis*3+side*3,p-axis*3-side*3]),TRAVEL)
	draw_rect(Rect2(Vector2.ZERO,size),Color("476065"),false,1)
	caption(Vector2(size.x-20,11),"N",AMBER)
