extends Control
## 20 km 전도를 확대해도 3D와 동일한 출발 지점과 길을 사용한다.
signal picked(site: int)
signal custom(point: Vector2)
signal depart
signal resume

const MAP := preload("res://data/baegun/city.png")
const AREA := 20000.0
const INK := Color("183739")
const PAPER := Color("f7f3e6")
const RED := Color("c34327")
const MUTE := Color("516b68")
const SAND := Color("f0ce95")

const FLAGS:=[Color("b57a15"),Color("216998"),Color("a63d68")]
var alarm:=Vector2.INF
var routes:=[]
var claims: Array=[]
var haven:=-1
var shared:=false
var sites: Array
var here := Vector2.ZERO
var target := Vector2.INF
var chosen := -1
var track := PackedVector2Array()
var summary := ""
var _center := Vector2.ONE*10000
var _zoom := 1.0
var _window := Rect2()
var _picks: Array[Rect2] = []
var _enter := Rect2()
var _back := Rect2()
var _drag := Vector2.INF
var _moved := false
var _hover := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)


func show_at(p: Vector2) -> void:
	here = p
	_drag = Vector2.INF
	_zoom = 1.0
	_center = Vector2.ONE*10000
	show()
	queue_redraw()


func screen(p: Vector2) -> Vector2:
	return _window.get_center()+(p-_center)*_window.size.x*_zoom/AREA


func metric(at: Vector2) -> Vector2:
	return _center + (at-_window.get_center())*AREA/_window.size.x/_zoom


func _text(pos: Vector2, s: String, sz: int, col: Color, width: float = -1, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(get_theme_default_font(),pos,s,align,width,sz,col)


func _marker(pos: Vector2, i: int, radius: float) -> void:
	var color := RED if i==chosen else (Color("91452e") if sites[i][4]=="army" else INK)
	if i<claims.size() and claims[i]>=0:
		color=FLAGS[claims[i]]
	if i==haven:
		var peak:=pos+Vector2.UP*(radius+5)
		draw_colored_polygon(PackedVector2Array([peak+Vector2(-7,0),peak+Vector2(0,-6),peak+Vector2(7,0)]),Color("fff6b0"))
	if i==chosen:draw_circle(pos,radius+4,RED,true,-1,true)
	draw_circle(pos,radius+1.5,PAPER,true,-1,true)
	draw_circle(pos,radius,color,true,-1,true)
	_text(pos+Vector2(-14,4),"%02d"%(i+1),11,Color.WHITE,28,HORIZONTAL_ALIGNMENT_CENTER)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("0e2225"))
	# 헤드리스, 최소화 등 뷰포트가 아직 없는 프레임은 투영하지 않는다.
	if size.x<320 or size.y<240:
		_window = Rect2(Vector2.ZERO,Vector2.ONE)
		return
	var side := clampf(size.x*.31,255,445)
	var span := minf(size.y,size.x-side)
	var left := floorf((size.x-side-span)*.5)
	_window = Rect2(Vector2(left,(size.y-span)*.5),Vector2.ONE*span)
	var extent := Vector2.ONE*MAP.get_width()/_zoom
	var src := Rect2(_center/AREA*MAP.get_width()-extent*.5,extent)
	draw_texture_rect_region(MAP,_window,src)
	if track.size()>1:
		var line := PackedVector2Array()
		for p in track:
			line.append(screen(p))
		draw_polyline(line,Color("fff7db"),6,true)
		draw_polyline(line,RED,3.1,true)
	for station in preload("res://src/baegun/waystations.gd").STOPS:
		var p:=screen(station[1])
		if not _window.grow(-10).has_point(p):continue
		draw_rect(Rect2(p-Vector2.ONE*4,Vector2.ONE*8),PAPER)
		draw_rect(Rect2(p-Vector2.ONE*3,Vector2.ONE*6),Color("278575"))
		if _zoom>1.8:_text(p+Vector2(6,-5),station[0],12,INK)
	for point in routes:
		var p:=screen(point)
		if _window.has_point(p):
			draw_circle(p,6.5,PAPER)
			draw_circle(p,5.,Color("c78218"))
	if alarm.is_finite() and _window.has_point(screen(alarm)):
		draw_circle(screen(alarm),23,Color(1.,.18,.06,.3))
		draw_arc(screen(alarm),22,0,TAU,40,RED,2.,true)
	for i in sites.size():
		var pos := screen(Vector2(sites[i][1],sites[i][2]))
		if _window.grow(-8).has_point(pos):
			_marker(pos,i,12 if i==chosen else clampf(span/73,8,11))
	if target.is_finite() and chosen<0:
		draw_circle(screen(target),8,RED,true,-1,true)
		draw_circle(screen(target),4,PAPER,true,-1,true)
	var player := screen(here)
	if _window.has_point(player):
		draw_circle(player,6,Color.WHITE,true,-1,true)
		draw_circle(player,4,Color("1a7fba"),true,-1,true)
	# 확대 시 가장자리 밖의 경로는 가린다.
	var right := _window.end.x
	draw_rect(Rect2(0,0,left,size.y),Color("0e2225"))
	draw_rect(Rect2(right+side,0,left+1,size.y),Color("0e2225"))
	if _window.position.y>0:
		draw_rect(Rect2(left,0,span,_window.position.y),INK)
		draw_rect(Rect2(left,_window.end.y,span,_window.position.y+1),INK)
	var north := _window.position+Vector2(28,27)
	draw_circle(north,18,PAPER,true,-1,true)
	_text(north+Vector2(-5,-1),"N",12,INK)
	draw_colored_polygon(PackedVector2Array([north+Vector2(-5,10),north+Vector2(0,1),north+Vector2(5,10)]),RED)
	var bar := _window.position+Vector2(16,span-33)
	var km := 2 if _zoom<1.8 else 1
	var pixels := km*_zoom*span/20.0
	draw_rect(Rect2(bar,Vector2(pixels+55,22)),PAPER)
	draw_line(bar+Vector2(7,11),bar+Vector2(7+pixels,11),INK,3)
	_text(bar+Vector2(14+pixels,15),"%d km"%km,11,INK)
	draw_rect(Rect2(right,0,side,size.y),PAPER)
	var header := clampf(size.y*.123,59,105)
	var bottom := clampf(size.y*.215,110,164)
	draw_rect(Rect2(right,0,side,header),INK)
	_text(Vector2(right+19,header*.38),"103    /    BAEGUN CITY",12,SAND)
	_text(Vector2(right+19,header*.82),"백운시",clampi(int(header*.35),18,33),PAPER)
	_text(Vector2(right,header*.8),"20 × 20 km",14,PAPER,side-20,HORIZONTAL_ALIGNMENT_RIGHT)
	var row := (size.y-header-bottom)/float(sites.size())
	_picks.clear()
	for i in sites.size():
		var box := Rect2(right,header+row*i,side,row)
		_picks.append(box)
		var cy := box.get_center().y
		if i==chosen or i==_hover:
			draw_rect(box,Color("efdeca" if i==chosen else "e9ebdc"))
		_marker(Vector2(right+28,cy),i,clampf(row*.34,7,11))
		_text(Vector2(right+49,cy+5),sites[i][0],clampi(int(row*.51),11,16),RED if i==chosen else INK)
		if i==haven:
			draw_circle(Vector2(right+8,cy),3.2,Color("279268"))
		if side>=333:
			_text(Vector2(right,cy+4),sites[i][3],12,MUTE,side-18,HORIZONTAL_ALIGNMENT_RIGHT)
	var y := size.y-bottom
	draw_line(Vector2(right+18,y),Vector2(right+side-18,y),Color("9aafa8"))
	_text(Vector2(right+18,y+23),summary if not summary.is_empty() else "지도나 목록에서 목적지 선택",13,INK,side-30)
	_enter = Rect2(right+16,y+35,side*.5-20,clampf(bottom*.28,28,44))
	_back = Rect2(_enter.end.x+8,_enter.position.y,_enter.size.x,_enter.size.y)
	var live := track.size()>0 and not shared
	draw_rect(_enter,RED if live else Color("b2b5a8"))
	draw_rect(_back,INK)
	_text(Vector2(_enter.position.x,_enter.get_center().y+5),"방에서 이동 중" if shared else "출발지 변경  ↵",13,PAPER,_enter.size.x,HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(_back.position.x,_back.get_center().y+5),"걸어서 이동  M",13,PAPER,_back.size.x,HORIZONTAL_ALIGNMENT_CENTER)
	if bottom>128:
		_text(Vector2(right+18,y+bottom-39),"황색 시민    파랑 군인    분홍 정치    지붕 표시 가족",11,MUTE)
	_text(Vector2(right+18,size.y-13),"© OpenStreetMap contributors  ·  Mapzen",10,MUTE)


func _constrain() -> void:
	var pad := AREA*.5/_zoom
	_center = _center.clampf(pad,AREA-pad)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _drag.is_finite() and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if _moved or _drag.distance_to(event.position)>4:
				_moved = true
				_center -= event.relative*AREA/_zoom/_window.size.x
				_constrain()
		else:
			var h := -1
			for i in _picks.size():
				if _picks[i].has_point(event.position):
					h=i
			if _hover!=h:
				_hover=h
				queue_redraw()
		return
	if not event is InputEventMouseButton:
		return
	var at: Vector2 = event.position
	if event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
		picked.emit(-1)
	elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN] and _window.has_point(at):
		var fixed := metric(at)
		_zoom = clampf(_zoom*(1.3 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1/1.3),1,5)
		_center += fixed-metric(at)
		_constrain()
	elif event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:
			_drag = at if _window.has_point(at) else Vector2.INF
			_moved=false
			for i in _picks.size():
				if _picks[i].has_point(at):
					picked.emit(i)
					return
			if _enter.has_point(at) and not track.is_empty():
				depart.emit()
			elif _back.has_point(at):
				resume.emit()
		else:
			var pick := not _moved and _drag.is_finite() and _window.has_point(at)
			_drag=Vector2.INF
			if pick:
				var index := -1
				var best := 15.0
				for i in sites.size():
					var gap := at.distance_to(screen(Vector2(sites[i][1],sites[i][2])))
					if gap<best:
						best=gap
						index=i
				if index>=0:
					picked.emit(index)
				else:
					custom.emit(metric(at))
