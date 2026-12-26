extends "res://src/korea/walker_layer.gd"
## 전국 좌표를 공유한다. 길찾기와 전도 좌표는 백운시 북서쪽을 기준으로 한다.
const Relief := preload("res://src/baegun/relief.gd")
const Plain := preload("res://src/ui/plain_label.gd")
const Route := preload("res://src/baegun/route.gd")
const ORIGIN := Relief.START

var city := preload("res://src/baegun/world_map.gd").new()
var chart := preload("res://src/korea/chart.gd").new()
var route := Route.new()
var relief := Relief.new()
var survival := preload("res://src/baegun/survival.gd").new()
var drive := preload("res://src/baegun/drive.gd").new()
var credit:=Plain.new("© OpenStreetMap contributors   ·   openstreetmap.org/copyright   ·   Mapzen",10)
var _label := Plain.new("",14)
var guide:=false
var campaign_mode := false
var origin_choice := 0
var start_site := 0
signal pause_requested
var _help := Plain.new("",12)
var _distance := Plain.new("",14,Color("ffe298"))
var _direction := Polygon2D.new()
var _pin := -1
var _next := 0
var _travelled := PackedFloat32Array()
var _nearest := -1
var _map_origin := Vector2.INF


func _ready() -> void:
	walk.relief = relief
	mount()
	walk.add_child(drive)
	drive.switched.connect(_switch)
	city.sites = relief.plan.sites
	city.atlas=walk.atlas
	city.relief=relief
	city.picked.connect(select)
	city.custom.connect(_point)
	city.depart.connect(depart)
	city.resume.connect(_walk)
	chart.atlas = walk.atlas
	chart.addresses = relief.addresses
	chart.bounds = Rect2(ORIGIN,Vector2.ONE*Relief.SIZE)
	for site in city.sites:
		chart.landmarks[String(site[0])] = ORIGIN + Vector2(site[1],site[2])
	chart.requested.connect(func(p:Vector2): _point(p-ORIGIN))
	for panel in [city,chart]:
		add_child(panel)
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		panel.hide()
	for caption in [_label,_help,_distance]:
		add_child(caption)
	_label.position = Vector2(18,15)
	_help.position = Vector2(18,42)
	_direction.polygon = PackedVector2Array([Vector2(0,-9),Vector2(7,7),Vector2(0,3),Vector2(-7,7)])
	_direction.color = Color("ffc768")
	add_child(_direction)
	add_child(credit)
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	credit.position += Vector2(15,-7)
	if not route.load_graph(FileAccess.get_file_as_bytes(Relief.DIR+"walk.bwg")):
		push_error("백운시 보행로 파일 오류")
	var start := start_site
	for arg in OS.get_cmdline_user_args():
		if not campaign_mode and arg.begins_with("--site="):
			start = clampi(arg.trim_prefix("--site=").to_int()-1,0,city.sites.size()-1)
	_spawn(access(start))
	walk._goal_distance = 24
	walk.camera.set_view(-174.5 if start==0 else 0.,-47,24)
	add_child(survival)
	survival.setup(self)
	if not campaign_mode and get_parent().has_meta("baegun_session") and not "--fresh" in OS.get_cmdline_user_args():
		survival.load_game("user://baegun-session.dat",true)
	_walk()


func access(index: int) -> Vector2:
	var p: Array = relief.plan.access[index]
	return Vector2(p[0],p[1])


func _spawn(pos: Vector2) -> bool:
	if not relief.contains(pos+ORIGIN) or not walk.atlas.clear_at(pos+ORIGIN):
		return false
	if not walk.jump(pos+ORIGIN,true):
		return false
	_nearest = -1
	return true


func _switch() -> void:
	if not city.visible and not chart.visible:
		if city.target.is_finite():
			_trace(access(_pin) if _pin>=0 else city.target)
		_walk()


func _walk() -> void:
	city.hide()
	chart.hide()
	walk.get_node("LocalPlayer").ui_blocked = false
	_label.show()
	_help.show()
	_guide_text()
	_update_hud()


func toggle_guide() -> void:
	guide=not guide
	_guide_text()


func _guide_text() -> void:
	_help.position=Vector2(18,38)
	if not guide:
		_help.text="F1   조작"
		return
	var lines:=PackedStringArray()
	if walk.hero.driving:
		lines.append("W S   가속·후진     A D   조향     Shift   제동     V   내리기")
	else:
		lines.append("WASD   이동     Shift   달리기     Alt   전력질주     Ctrl   웅크리기     Space   점프")
		lines.append("우클릭   조준     좌클릭   공격     X   밟기     R   장전     H   투척")
		lines.append("E   문·줍기·사다리     F   조사     I   가방     B   붕대     N   휴식     V   탑승")
	lines.append("F5   가족·세력     F6   현장     F11   LAN     T   손전등")
	lines.append("M   전도     Tab   동네     Q C   회전     휠 드래그   시점     휠   줌     Z   높이")
	lines.append("K   저장     L   불러오기     Esc   메뉴     F1   닫기" if campaign_mode else "K   저장     L   불러오기     O   복귀     F1   닫기")
	_help.text="\n".join(lines)


func overview() -> void:
	walk.hero.cancel_jump_input()
	survival.field.response.clear_view()
	chart.hide()
	walk.get_node("LocalPlayer").ui_blocked = true
	_label.hide()
	_help.hide()
	_distance.hide()
	_direction.hide()
	survival.board.markers()
	city.shared=survival.link.room.online()
	city.show_at(walk.at()-ORIGIN)
	if city.target.is_finite() and _map_origin.distance_to(walk.at())>4.0:
		_trace(city.target)


func detail() -> void:
	walk.hero.cancel_jump_input()
	survival.field.response.clear_view()
	city.hide()
	walk.get_node("LocalPlayer").ui_blocked = true
	_label.show()
	_label.text = "백운시"
	_help.show()
	_help.text = "주황 점  출입구    클릭  목적지    휠  확대    드래그  이동    M  전도    Tab  닫기"
	_distance.hide()
	_direction.hide()
	chart.open(walk.at())
	if city.target.is_finite() and _map_origin.distance_to(walk.at())>4.0:
		_trace(city.target)


func select(i: int) -> void:
	survival.board.following=0
	if i<0:
		_pin = -1
		city.chosen = -1
		city.track.clear()
		city.target = Vector2.INF
		city.summary = ""
		chart.trail.clear()
		chart.destination = Vector2.INF
		chart.queue_redraw()
		chart._refresh()
		city.queue_redraw()
		return
	_pin = i
	city.chosen = i
	_trace(access(i))


func _point(p: Vector2) -> void:
	survival.board.following=0
	select(-1)
	if not relief.contains(p+ORIGIN):
		city.summary = "백운시 경계 밖"
		return
	var picked: Vector2 = walk.atlas.landing(p+ORIGIN)
	if not relief.contains(picked) or picked.distance_to(p+ORIGIN)>260:
		city.summary = "주변에 걸을 수 있는 길이 없어"
		if chart.visible: _label.text = city.summary
		return
	_trace(picked-ORIGIN)


func _trace(p: Vector2) -> void:
	_map_origin = walk.at()
	var graph := drive.route if walk.hero.driving else route
	var pts := graph.path(_map_origin-ORIGIN,p)
	if pts.is_empty() or pts[-1].distance_to(p)>260 or not relief.contains(pts[-1]+ORIGIN):
		select(-1)
		city.summary = "연결된 보행로를 찾을 수 없어"
		if chart.visible: _label.text = city.summary
		return
	city.track = pts
	city.target = pts[-1]
	_next = 0
	_travelled.resize(pts.size())
	_travelled[-1] = 0.0
	for i in range(pts.size()-2,-1,-1):
		_travelled[i] = _travelled[i+1]+pts[i+1].distance_to(pts[i])
	var distance := _travelled[0] + (_map_origin-ORIGIN).distance_to(pts[0])
	city.summary = "%s   ·   %s %s" % [_destination(),"차량" if walk.hero.driving else "도보",_format(distance)]
	city.queue_redraw()
	chart.trail = PackedVector2Array()
	for v in pts:
		chart.trail.append(ORIGIN+v)
	chart.destination = ORIGIN+city.target
	if chart.visible:
		_label.text = city.summary
		chart._refresh()


func depart() -> void:
	if survival.link.busy():
		city.summary="함께 플레이할 때는 길 안내만 사용 가능"
		city.queue_redraw()
		return
	if city.track.is_empty():
		return
	survival.leave()
	if not _spawn(city.target):
		# 출발점이 벽과 지나치게 가까우면 안전한 노면으로 보정한다.
		if not walk.jump(ORIGIN+city.target):
			city.summary = "출발할 수 없는 지점"
			city.queue_redraw()
			return
	select(-1)
	drive.stop()
	_walk()


func _destination() -> String:
	return city.sites[_pin][0] if _pin>=0 else "선택한 길"


func _format(m: float) -> String:
	return "%.2f km"%(m*.001) if m>=1000.0 else "%d m"%roundi(m)


func _process(_delta: float) -> void:
	credit.visible=not city.visible and not chart.visible
	if not city.visible and not chart.visible and walk.active:
		_update_hud()


func _update_hud() -> void:
	var p: Vector2 = walk.at()-ORIGIN
	var near := 140.0
	_nearest = -1
	for i in city.sites.size():
		var d := p.distance_to(access(i))
		if d<near:
			near=d
			_nearest=i
	var loc: String = city.sites[_nearest][0] if _nearest>=0 else "해발 %d m"%roundi(walk.hero.position.y)
	if is_instance_valid(survival.current):
		var room=survival.current
		if room.active<0:loc=room.entry.title+"  /  지하 1층  "+room.hall.below.NAMES[room.hall.below.kind]
		elif not room.is_roof():loc=room.entry.title+"  /  %d층"%(room.active+1)
	_label.text = "백운시   /   "+loc
	_help.visible=not survival.storage.life.dead and not survival.panel.active()
	if not drive.notice.is_empty():
		_label.text += "     "+drive.notice
	_distance.hide()
	_direction.hide()
	if survival.storage.life.dead:return
	var id:int=survival.board.following
	if id:
		var rec:Dictionary=survival.community.kin.records.get(id,{})
		if not rec.get("alive",false) or id!=survival.board.family_id():
			select(-1)
			return
		var goal:=survival.community.site(rec.zone)
		if _pin!=goal and _pin>=0:
			select(goal)
			survival.board.following=id
		var offset:Vector2=survival.family.position_in_city(id)-p
		if offset.length()<38:
			if survival.family.near(survival.link.owner,survival.hero):
				select(-1)
			else:
				_pointer(offset,"가족   "+_format(offset.length()))
			return
	if city.track.is_empty():
		return
	if p.distance_to(city.target)<4:
		select(-1)
		return
	# 가장 가까운 연결점부터 다음 굽이를 가리킨다. 매 프레임 경로를 다시 풀지 않는다.
	var best := INF
	for i in range(_next,mini(_next+7,city.track.size())):
		var gap := p.distance_to(city.track[i])
		if gap<best:
			best=gap
			_next=i
	while _next<city.track.size()-1 and p.distance_to(city.track[_next])<3.5:
		_next+=1
	var to := city.track[_next]-p
	_pointer(to,_destination()+"   "+_format(to.length()+_travelled[_next]))


func _pointer(to:Vector2,caption:String) -> void:
	var view := get_viewport().get_visible_rect().size
	var flat := Vector3(to.x,0,to.y)
	var dir := Vector2(flat.dot(walk.camera.global_basis.x),-flat.dot(walk.camera.global_basis.y)).normalized()
	_direction.position = view*.5 + dir*clampf(view.y*.134,60,135)
	_direction.rotation = dir.angle()+PI*.5
	_direction.show()
	_distance.text = caption
	_distance.reset_size()
	_distance.position = Vector2((view.x-_distance.size.x)*.5,view.y-65)
	_distance.show()


func _input(event: InputEvent) -> void:
	if not survival.is_inside_tree():return
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_MIDDLE and not (city.visible or chart.visible or survival.panel.active()):
		walk.camera.yaw=wrapf(walk.camera.yaw-event.relative.x*.32,-180.,180.)
		walk.camera.pitch=clampf(walk.camera.pitch-event.relative.y*.19,-74.,-31.)
		walk.camera.rotation_degrees=Vector3(walk.camera.pitch,walk.camera.yaw,0)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if not event.pressed:survival.field.trigger=false
		elif survival.link.client() and not city.visible and not chart.visible and not survival.panel.active():
			survival.link.attack()
			survival.field.trigger=true
		elif not city.visible and not chart.visible and not survival.panel.active():
			survival.field.primary=true
			survival.field.trigger=true
		return
	if survival.panel.active():return
	if event is InputEventMouseButton and event.pressed and not city.visible and not chart.visible:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			walk.zoom(.8 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.25)
			get_viewport().set_input_as_handled()
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode if event.physical_keycode else event.keycode
	if survival.key(key):
		get_viewport().set_input_as_handled()
		return
	match key:
		KEY_O: close()
		KEY_ESCAPE:
			if city.visible or chart.visible: _walk()
			else: close()
		KEY_M:
			if city.visible: _walk()
			else: overview()
		KEY_TAB:
			if chart.visible: _walk()
			else: detail()
		KEY_ENTER,KEY_KP_ENTER:
			if city.visible: depart()
		KEY_V:
			if not city.visible and not chart.visible: drive.requested=true
		KEY_Z:
			if not city.visible and not chart.visible: walk.toggle_height()
		_: return
	get_viewport().set_input_as_handled()


func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST and survival.link.room.online():
		if survival.link.leave_room():get_tree().quit()


func close() -> void:
	if survival.link.busy():
		survival.note("F11에서 먼저 방 나가기")
		return
	if campaign_mode:
		pause_requested.emit()
		return
	if not survival.save_game("user://baegun-session.dat"):return
	get_parent().set_meta("baegun_session",true)
	super.close()
