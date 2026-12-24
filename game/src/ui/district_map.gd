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

func _gui_input(event):
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index==MOUSE_BUTTON_LEFT:
		var target:Vector2 = event.position / size * extent + start
		if target.y < 17.0 and (target.x>19 or target.x< -26):
			return
		waypoint=target.clamp(Vector2(-40,-23),Vector2(280,157))
	elif event.button_index==MOUSE_BUTTON_RIGHT:
		waypoint=Vector2.INF
	else:
		return
	accept_event()
	marked.emit(waypoint)
	queue_redraw()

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
	tile(-41,17,322,141,LAND)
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
		if claims.size()==PINS.size() and claims[i]>=0:
			color=FLAGS[claims[i]%3]
			draw_rect(Rect2(anchor-Vector2(7,3),Vector2(4,7)),color)
		caption(anchor,NAMES[i],color)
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
