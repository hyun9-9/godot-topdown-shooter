extends Control
## 게임과 같은 셀, 도로 폭, 지붕 삼각형으로 그리는 북쪽 고정 상세도.
signal requested(at: Vector2)

const Atlas := preload("res://src/korea/atlas.gd")
const LAND := 2048
const INK := Color("1a333b")
const BUILDING := [Color("b9b4ab"),Color("c2a78f"),Color("9daeb0"),Color("99a7ae"),Color("aa9e9d")]
const ROAD := [Color.WHITE, Color("ed995f"),Color("f6bb72"),Color("f8cb7d"),
	Color("ffe3a3"),Color("fff0c1"),Color("fffdf7"),Color("fffdf7"),
	Color("c1ac88"),Color("f9f5e9"),Color("a9a397")]
var atlas: Atlas
var addresses: RefCounted
var bounds := Rect2()
var trail := PackedVector2Array()
var landmarks := {}
var destination := Vector2.INF
var center := Vector2.ZERO
var here := Vector2.ZERO
var scale_m := 1.65
var _from := Vector2.INF
var _panned := false
var _terrain := Control.new()
var _features := Control.new()
var _tiles := {}


func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	for part in [_terrain,_features]:
		add_child(part)
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://src/korea/chart_land.gdshader")
	_terrain.material = mat
	_terrain.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_terrain.draw.connect(_land)
	_features.draw.connect(_streets)
	resized.connect(_refresh)
	hide()


func open(p: Vector2) -> void:
	center = p
	here = p
	_from = Vector2.INF
	show()
	_refresh()


func _refresh() -> void:
	if visible and atlas:
		if bounds.has_area():
			center = center.clamp(bounds.position,bounds.end)
		_terrain.queue_redraw()
		_features.queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _from.is_finite() and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if event.position.distance_to(_from) > 4 or _panned:
			_panned = true
			center -= event.relative / scale_m
			_refresh()
	if not event is InputEventMouseButton:
		return
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_from = event.position
			_panned = false
		else:
			if not _panned and _from.is_finite():
				requested.emit(center + (event.position-size*0.5)/scale_m)
			_from = Vector2.INF
	elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
		var old := scale_m
		scale_m = clampf(old * (1.3 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/1.3), maxf(size.x/1950.0,0.58),12)
		center += (event.position-size*0.5) * (1.0/old-1.0/scale_m)
		_refresh()


func _land() -> void:
	var half := size * .5 / scale_m
	var lo := ((center-half)/LAND).floor()
	var hi := ((center+half)/LAND).floor()
	var active := {}
	for y in range(int(lo.y), int(hi.y)+1):
		for x in range(int(lo.x), int(hi.x)+1):
			var key := y*Atlas.STRIDE+x
			active[key] = true
			if not _tiles.has(key):
				var raw := atlas.cell_bytes(key, "land")
				if raw.is_empty():
					raw.resize(1024*1024)
				var surface := Image.create_from_data(1024,1024,false,Image.FORMAT_R8,raw)
				_tiles[key] = ImageTexture.create_from_image(surface)
			var xy := size*.5 + (Vector2(x,y)*LAND-center)*scale_m
			_terrain.draw_texture_rect(_tiles[key], Rect2(xy, Vector2.ONE*LAND*scale_m), false)
	for key in _tiles.keys():
		if not active.has(key):
			_tiles.erase(key)


func _streets() -> void:
	var cells := {}
	var half := size*0.5
	var scale2 := Vector2.ONE*scale_m
	for key in atlas.nearby(center, maxf(half.x,half.y)/scale_m):
		cells[key] = atlas.read(key)
		if addresses:cells[key] = addresses.augment(cells[key],Atlas.corner(key)-bounds.position)
	for pass_id in 2:
		for key in cells:
			_features.draw_set_transform(half + (Atlas.corner(key)-center)*scale_m,0,scale2)
			for way in cells[key].roads:
				var path: PackedVector2Array = way.pts
				var w: float = way.size_m
				var col: Color = ROAD[way.type]
				if way.flags & 32:
					col = Color("c5c1b9")
				if pass_id == 0:
					if way.type >= 8:
						continue
					w += 1.2/scale_m
					col = Color("ae9e86")
				_features.draw_polyline(path,col,w,true)
	for key in cells:
		_features.draw_set_transform(half + (Atlas.corner(key)-center)*scale_m,0,scale2)
		for b in cells[key].buildings:
			var col: Color = BUILDING[b.type-16]
			RenderingServer.canvas_item_add_triangle_array(_features.get_canvas_item(),b.roof,b.pts,PackedColorArray([col]))
			for ring in b.rings:
				var outline: PackedVector2Array = ring.duplicate()
				outline.append(ring[0])
				_features.draw_polyline(outline,col.darkened(.19),.7/scale_m,true)
			if addresses and scale_m>2.1:
				var door: Dictionary = b.entry if b.has("entry") else addresses.match_entry(b,Atlas.corner(key)-bounds.position)
				if not door.is_empty():
					_features.draw_circle(door.at,3.65/scale_m,INK)
					_features.draw_circle(door.at,2.4/scale_m,Color("ffae42") if not addresses.opened.has(door.id) else Color("72e6bd"))
	_features.draw_set_transform(Vector2.ZERO)
	var dot := half+(here-center)*scale_m
	if bounds.has_area():
		var start := half+(bounds.position-center)*scale_m
		var end := start + bounds.size*scale_m
		var tint := Color("1b333ccf")
		if start.x>0: _features.draw_rect(Rect2(0,0,start.x,size.y),tint)
		if start.y>0: _features.draw_rect(Rect2(0,0,size.x,start.y),tint)
		if end.x<size.x: _features.draw_rect(Rect2(end.x,0,size.x-end.x,size.y),tint)
		if end.y<size.y: _features.draw_rect(Rect2(0,end.y,size.x,size.y-end.y),tint)
		if trail.size()>1:
			var line := PackedVector2Array()
			for q in trail:
				line.append(half+(q-center)*scale_m)
			_features.draw_polyline(line,Color.WHITE,6,true)
			_features.draw_polyline(line,Color("c5502f"),3.5,true)
		if destination.is_finite():
			var goal := half+(destination-center)*scale_m
			_features.draw_circle(goal,10,Color("b03e28"),true,-1,true)
			_features.draw_circle(goal,5,Color.WHITE,true,-1,true)
		for label in landmarks:
			var pos: Vector2 = half+(landmarks[label]-center)*scale_m
			if Rect2(Vector2.ZERO,size).has_point(pos):
				_features.draw_string_outline(get_theme_default_font(),pos+Vector2(-90,5),label,HORIZONTAL_ALIGNMENT_CENTER,180,15,5,Color("fffaf0"))
				_features.draw_string(get_theme_default_font(),pos+Vector2(-90,5),label,HORIZONTAL_ALIGNMENT_CENTER,180,15,INK)
	else:
		_names(cells,dot)
	_features.draw_circle(dot,10,Color.WHITE,true,-1,true)
	_features.draw_circle(dot,7,Color("ea5732"),true,-1,true)
	var meters := 100 if scale_m < 2.5 else (50 if scale_m < 5 else 20)
	var base := Vector2(28,size.y-30)
	var bar := Vector2.RIGHT*scale_m*meters
	_features.draw_rect(Rect2(base-Vector2(10,29),Vector2(bar.x+20,41)),Color("eef1eadf"))
	_features.draw_polyline(PackedVector2Array([base+Vector2.UP*5,base,base+bar,base+bar+Vector2.UP*5]),INK,2)
	_features.draw_string(ThemeDB.fallback_font,base-Vector2(0,10),"%d m"%meters,HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)


func _names(cells: Dictionary, dot: Vector2) -> void:
	var placed := {}
	var used: Array[Rect2] = [Rect2(dot-Vector2.ONE*15,Vector2.ONE*30),Rect2(0,0,620,76)]
	var options := []
	for key in cells:
		var offset := size*.5+(Atlas.corner(key)-center)*scale_m
		for way in cells[key].roads:
			if way.label.is_empty() or way.type >= 8 or way.flags & 32:
				continue
			var path: PackedVector2Array = way.pts
			var mid := path.size() >> 1
			var point := offset + (path[mid]+path[mid-1])*scale_m*.5
			if Rect2(Vector2.ZERO,size).has_point(point):
				options.append([way.type,way.label,point,14])
		for b in cells[key].buildings:
			if b.label.is_empty():
				continue
			var rect := Rect2(b.pts[0],Vector2.ZERO)
			for p in b.pts:
				rect = rect.expand(p)
			if rect.get_area()*scale_m*scale_m < 900:
				continue
			var point := offset + rect.get_center()*scale_m
			if Rect2(Vector2.ZERO,size).has_point(point):
				options.append([8,b.label,point,12])
	options.sort_custom(func(a,b):return a[0]<b[0])
	var font := get_theme_default_font()
	for item in options:
		var text: String = item[1]
		if text.length() > 19 or placed.has(text):
			continue
		var extent := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,item[3])
		var rect := Rect2(item[2]-extent*.5,extent)
		if not Rect2(Vector2(8,9),size-Vector2(16,60)).encloses(rect):
			continue
		if used.any(func(other):return other.intersects(rect)):
			continue
		placed[text] = true
		var road: bool = item[0]<8
		used.append(rect.grow_individual(17,11,17,11))
		var pos := rect.position+Vector2(0,font.get_ascent(item[3]))
		_features.draw_string_outline(font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,item[3],4,Color("fffdf2df"))
		_features.draw_string(font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,item[3],Color("6c4927") if road else INK)
