extends CanvasLayer
const Survivor := preload("res://src/baegun/survivor.gd")
const Slot := preload("res://src/baegun/save_slot.gd")
const Model := preload("res://src/character/civilian_model.tscn")
const GOLD := Color("ffc575")
const PAPER := Color("f1f4ef")
const MUTED := Color("afc6c5")
const BUILDS := ["마름","보통","근육질","통통","비만"]
const ORIGINS := ["시민","군인","정치인"]
var shell
var base := Control.new()
var page := VBoxContainer.new()
var side := Control.new()
var sites: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/baegun/city.json")).sites
var state := ""
var slot := 0
var profile := Survivor.DEFAULT.duplicate()
var origin := 0
var site := 0
var preview: Node3D
var first: Button


class Beacon extends Control:
	var pos := Vector2.ZERO
	func _draw() -> void:
		var aspect := size.x / size.y
		var p := ((pos / 20000.0 - Vector2(.48,.44))*maxf(1.,aspect*.78)/.71)*size.y + size*Vector2(.72,.5)
		draw_circle(p,32,Color(1,.68,.24,.1))
		for r in [12,31]:
			draw_arc(p,r,0,TAU,56,Color("f7bf71"),1.3,true)
		draw_circle(p,5,Color("ffcc7b"))
		draw_polyline(PackedVector2Array([p+Vector2(14,-15),p+Vector2(42,-43),p+Vector2(165,-43)]),Color("ffd28d"),1.4,true)
		draw_string(ThemeDB.fallback_font,p+Vector2(48,-52),"청솔아파트 103동",HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color.WHITE)


func _ready() -> void:
	layer=140
	process_mode=PROCESS_MODE_ALWAYS
	add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var atlas:=TextureRect.new()
	atlas.texture=preload("res://data/baegun/city.png")
	atlas.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	atlas.material=ShaderMaterial.new()
	atlas.material.shader=preload("res://src/title/atlas.gdshader")
	base.add_child(atlas)
	atlas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.add_child(side)
	side.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	side.mouse_filter=Control.MOUSE_FILTER_IGNORE
	base.add_child(page)
	page.add_theme_constant_override("separation",8)
	page.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	page.resized.connect(_arrange)
	base.resized.connect(_arrange)
	var credit:=_label("© OpenStreetMap contributors    ·    openstreetmap.org/copyright    ·    Mapzen",11,MUTED)
	base.add_child(credit)
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	credit.position-=Vector2(22,14)
	home()


func _arrange() -> void:
	var scale_factor:=clampf(minf(base.size.x/1080.,base.size.y/710.),.45,1.25)
	page.scale=Vector2.ONE*scale_factor
	page.position=Vector2(base.size.x*.095,(base.size.y-page.size.y*scale_factor)*.5)


func clear_page() -> void:
	first=null
	preview=null
	for box in [page,side]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	page.size=Vector2(338,0)


func _label(value:String,sz:int,tint:Color) -> Label:
	var l:=Label.new()
	l.text=value
	l.add_theme_font_size_override("font_size",sz)
	l.add_theme_color_override("font_color",tint)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return l


func _line(value:String,sz:=14,tint:=MUTED) -> void:
	page.add_child(_label(value,sz,tint))


func _start(key:String,title:String,detail:="") -> void:
	clear_page()
	state=key
	show()
	_line("생 존   /   백 운 시" if key!="home" else "생 존   기 록     ━━     1 0 3",13,GOLD)
	_line(title,60 if key=="home" else 32,PAPER)
	if detail!="":_line(detail,14)
	var gap:=Control.new()
	gap.custom_minimum_size.y=14
	page.add_child(gap)
	_arrange.call_deferred()


func _box(color:Color) -> StyleBoxFlat:
	var b:=StyleBoxFlat.new()
	b.bg_color=color
	b.content_margin_left=17
	b.content_margin_right=17
	b.set_corner_radius_all(3)
	return b


func _button(text:String,action:Callable,primary:=false) -> Button:
	var b:=Button.new()
	b.text=text
	b.custom_minimum_size=Vector2(338,46)
	b.alignment=HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size",17)
	b.add_theme_stylebox_override("normal",_box(GOLD if primary else Color("1b3035dd")))
	b.add_theme_stylebox_override("hover",_box(Color("ffdfa6") if primary else Color("335051")))
	b.add_theme_stylebox_override("pressed",_box(Color("d5af77")))
	b.add_theme_color_override("font_color",Color("172227") if primary else PAPER)
	for prop in ["font_hover_color","font_focus_color","font_pressed_color"]:
		b.add_theme_color_override(prop,Color("172227") if primary else PAPER)
	b.pressed.connect(action)
	page.add_child(b)
	if first==null:
		first=b
		b.grab_focus()
	return b


func _present(index:int) -> bool:
	var key:String=Survivor.SLOTS[index]
	return FileAccess.file_exists(key) or FileAccess.file_exists(key+".bak")


func _latest() -> int:
	var latest:=-1
	var best:=-1
	for i in 3:
		if not _present(i):continue
		var path:String=Survivor.SLOTS[i]
		var stamp:=FileAccess.get_modified_time(path if FileAccess.file_exists(path) else path+".bak")
		if stamp>best or (stamp==best and shell.options.get_value("play","slot",0)==i):
			best=stamp
			latest=i
	return latest


func home(message:="") -> void:
	_start("home","백운시",message)
	var beacon:=Beacon.new()
	beacon.pos=Vector2(sites[0][1],sites[0][2])
	side.add_child(beacon)
	beacon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	beacon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	beacon.resized.connect(beacon.queue_redraw)
	var recent:=_latest()
	if recent>=0:_button("이어하기     ·     기록 %d"%(recent+1),shell.begin.bind(recent,true),true)
	_button("새 생존자",slots.bind(false),recent<0)
	if recent>=0:_button("기록 불러오기",slots.bind(true))
	_button("설정",settings)
	_button("기존 지역   ·   103동",shell.legacy)
	_button("게임 종료",get_tree().quit)
	_line("백운시에서 F11로 근거리 멀티플레이",12)


func slots(load_slot:bool) -> void:
	_start("load" if load_slot else "new","기록 불러오기" if load_slot else "저장할 자리")
	for i in 3:
		var present:=_present(i)
		if load_slot and not present:continue
		var path:String=Survivor.SLOTS[i]
		var desc:="빈 기록"
		if present:
			var data:=Slot.record(path)
			var backup:=data.is_empty()
			if backup:data=Slot.record(path+".bak")
			if data.is_empty():desc="기록 확인 필요"
			else:
				var who:Variant=data.get("survivor",Survivor.DEFAULT)
				var stamp:=FileAccess.get_modified_time(path+".bak" if backup else path)
				var day:=Time.get_datetime_string_from_unix_time(stamp,true).substr(5,5)
				var name_text:String=who.name if Survivor.valid(who) else "생존자"
				if name_text.length()>8:name_text=name_text.left(7)+"…"
				desc="%s    ·    %s"%[name_text,"백업" if backup else day]
		_button("%02d      %s"%[i+1,desc],shell.begin.bind(i,true) if load_slot else create.bind(i))
	_button("돌아가기",home)


func _pick(caption:String,values:Array,index:int,apply:Callable) -> void:
	var pick:=OptionButton.new()
	pick.custom_minimum_size=Vector2(200,38)
	pick.add_theme_font_size_override("font_size",16)
	for variant in ["normal","hover","pressed"]:
		pick.add_theme_stylebox_override(variant,_box(Color("233d41")))
	for value in values:pick.add_item(value)
	pick.select(index)
	pick.item_selected.connect(apply)
	_row(caption,pick)


func _row(caption:String,control:Control) -> void:
	var row:=HBoxContainer.new()
	var l:=_label(caption,15,MUTED)
	l.custom_minimum_size.x=96
	row.add_child(l)
	control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(control)
	page.add_child(row)


func create(index:int) -> void:
	slot=index
	_start("create","새 생존자","기록 %d  ·  장비는 현장에서 구해야 해."%(index+1))
	var who:=LineEdit.new()
	who.max_length=12
	who.text=profile.name
	who.custom_minimum_size.y=38
	who.text_changed.connect(func(value:String):profile.name=value.strip_edges())
	_row("이름",who)
	_pick("성별",["남성","여성"],Survivor.SEX.find(profile.sex),func(i:int):profile.sex=Survivor.SEX[i];_dress())
	_pick("체형",BUILDS,Survivor.BUILD.find(profile.build),func(i:int):profile.build=Survivor.BUILD[i];_dress())
	_pick("출신",ORIGINS,origin,func(i:int):origin=i)
	_pick("시작 지점",sites.slice(0,16).map(func(r):return r[0]),site,func(i:int):site=i)
	var go:=_button("생존 시작",_confirm,true)
	go.disabled=not Survivor.valid(profile)
	who.text_changed.connect(func(_text:String):go.disabled=not Survivor.valid(profile))
	_button("돌아가기",slots.bind(false))
	_preview()


func _confirm() -> void:
	if not Survivor.valid(profile):return
	if _present(slot):
		_start("replace","기록 %d 교체"%(slot+1),"현재 세계를 새 기록으로 교체할까?")
		_button("취소",create.bind(slot),true)
		_button("교체하고 시작",shell.begin.bind(slot,false,profile,origin,site))
	else:shell.begin(slot,false,profile,origin,site)


func _preview() -> void:
	var c:=SubViewportContainer.new()
	c.stretch=true
	side.add_child(c)
	c.anchor_left=.49
	c.anchor_right=.96
	c.anchor_top=.09
	c.anchor_bottom=.91
	var viewport:=SubViewport.new()
	viewport.transparent_bg=true
	viewport.own_world_3d=true
	viewport.msaa_3d=Viewport.MSAA_2X
	c.add_child(viewport)
	var cam:=Camera3D.new()
	viewport.add_child(cam)
	cam.position=Vector3(0,.84,4)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=2.05
	var light:=DirectionalLight3D.new()
	viewport.add_child(light)
	light.rotation_degrees=Vector3(-38,32,0)
	var env:=Environment.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("e7eeee")
	env.ambient_light_energy=.55
	cam.environment=env
	preview=Model.instantiate()
	viewport.add_child(preview)
	preview.rotation.y=PI-.45
	_dress()


func _dress() -> void:
	preview.set_appearance(profile.sex,profile.build)


func _process(dt:float) -> void:
	if is_instance_valid(preview):preview.animate(Vector3.ZERO,false,0.,dt)


func settings() -> void:
	_start("options","설정")
	var buses:={"Master":"전체 음량","SFX":"효과음","Ambience":"환경음","BGM":"음악"}
	for bus in buses:
		var bar:=HSlider.new()
		bar.min_value=0
		bar.max_value=100
		bar.value=round(shell.mixer().get_volume(bus)*100.)
		bar.custom_minimum_size.y=38
		bar.value_changed.connect(func(value:float):shell.mixer().set_volume(bus,value*.01))
		_row(buses[bus],bar)
	var shake:=CheckButton.new()
	shake.button_pressed=shell.shake()
	shake.toggled.connect(shell.set_shake)
	_row("화면 흔들림",shake)
	var impact:=CheckButton.new()
	impact.button_pressed=shell.impact_enabled()
	impact.toggled.connect(shell.set_impact)
	_row("명중 정지와 섬광",impact)
	var optics:=CheckButton.new()
	optics.button_pressed=shell.enhanced()
	optics.toggled.connect(shell.set_enhanced)
	_row("고급 조명과 수면 반사",optics)
	_button("돌아가기",_go_back)


func paused(issue:="") -> void:
	_start("pause","잠시 멈춤",shell.world.survival.profile.name)
	_button("계속하기",shell.back,true)
	_button("설정",settings)
	_button("저장 후 시작 화면",shell.leave)
	if issue!="":_line(issue,13,GOLD)


func loading() -> void:
	_start("loading","백운시","주변을 불러오는 중…")


func _go_back() -> void:
	if state=="pause":shell.back()
	elif state=="replace":create(slot)
	elif state=="create":slots(false)
	elif shell.world:paused()
	else:home()


func _input(event:InputEvent) -> void:
	if visible and not shell.busy and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()
