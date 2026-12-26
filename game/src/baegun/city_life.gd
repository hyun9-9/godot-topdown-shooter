extends RefCounted
## 현장 메뉴는 조작만 보낸다. 대상·권한·비용은 방장 화면의 인물과 물리 공간으로 정한다.
const Estate:=preload("res://src/baegun/estate.gd")
const Front:=preload("res://src/baegun/frontline.gd")
const Stops:=preload("res://src/baegun/waystations.gd")
const Food:=preload("res://src/baegun/provisions.gd")
const Residents:=preload("res://src/baegun/residents.gd")
const Partners:=preload("res://src/baegun/partners.gd")
const Drive:=preload("res://src/baegun/drive.gd")
const TABS:=["건물","이웃","생활","동행","교통","전선"]
const Workshop:=preload("res://src/baegun/workbench.gd")
const COMMANDS:=[Estate.OPS,Residents.OPS,Food.OPS,Partners.OPS,["fuel","repair","collect","vehicle"],Front.OPS,Workshop.OPS]
var s
var work:=Workshop.new()
var estate:=Estate.new()
var front:=Front.new()
var stops:=Stops.new()
var residents:=Residents.new()
var partners:=Partners.new()
var food:=Food.new()
var raid:=preload("res://src/baegun/air_raid.gd").new()
var flashlight:=false
var page:=0
var start:=0
var result:=""
var _previous:=[]
var _wait:=0.


func setup(survival) -> void:
	s=survival
	s.field.citylife=self
	work.s=s
	estate.s=s
	front.s=s
	stops.s=s
	s.walk.add_child(raid)
	s.walk.add_child(residents)
	raid.setup(s)
	residents.setup(s)
	partners.setup(s)
	food.setup(s)
	for group in COMMANDS.size():
		for cmd in COMMANDS[group]:
			s.link.room.actions.append(op(group,cmd))
	for i in 16:
		for origin in 4:s.link.room.actions.append("respawn_at_%d_%d"%[i,origin])


func op(group:int,cmd:String) -> String:
	return "city%d_"%group+cmd


func hour() -> float:
	return fmod(7.+s.community.clock/90.,24.)


func time_label() -> String:
	var minute:=floori(hour()*60.)
	var text:="%02d:%02d"%[minute/60,minute%60]
	if front.incoming>=0:text+="    공습 %s  %d"%[s.community.sites[front.incoming][0],ceili(front.countdown)]
	if front.blackout>0:text+="    정전"
	if flashlight:text+="    조명"
	return text


func advance(delta:float,elapsed:float) -> void:
	front.advance(delta,elapsed)
	stops.advance(delta)
	residents.advance(delta)
	if not s.link.client():food.tick(elapsed)
	work.update(delta,food.plots)
	if s.link.room.online():_lamps()
	raid.update_scene(delta,hour(),front.blackout>0,flashlight and s.hero.health.is_alive())
	if s.panel.active() and s.panel._view=="city":
		_wait-=delta
		if _wait<=0:
			_wait=.45
			show_report(false)


func perform(id:int,action:String) -> String:
	var group:=action.substr(4,1).to_int()
	var cmd:=action.substr(6)
	if group<0 or group>=COMMANDS.size() or not cmd in COMMANDS[group] or op(group,cmd)!=action:return ""
	var m:Dictionary=s.link.guests.get(id,{})
	if id!=1 and m.is_empty():return ""
	var actor=s.hero if id==1 else m.actor
	var stock=s.storage if id==1 else m.stock
	var slot:int=1 if id==1 else m.owner
	if stock.life.dead or actor.driving or not actor.health.is_alive():return "도보 상태에서 가능"
	if restricted(actor) and group!=3:return "동행 상태부터 해제"
	s.link.changed()
	match group:
		0:return estate.act(cmd,actor,stock.life)
		1:return residents.act(cmd,slot,actor,stock.life)
		2:return food.act(cmd,slot,actor,stock.life)
		3:return partners.act(cmd,id)
		4:
			if cmd=="collect":return stops.take(actor,stock.life)
			var car=s.scene.drive if id==1 else s.link.vehicles[id]
			return car.service(cmd,stock.life)
		5:return front.act(cmd,slot,actor,stock.life)
		6:return work.make(cmd,s.current if id==1 else m.interior.inside,actor,stock)
	return ""


func choose(action:String) -> void:
	if action.begins_with("tab"):
		page=action.right(1).to_int()
		result=""
		s.panel._scroll.scroll_vertical=0
	elif action.begins_with("route"):
		var i:=action.substr(5).to_int()
		s.panel.close()
		s.scene.select(-1)
		s.scene._trace(stops.STOPS[i][1])
		s.note(stops.STOPS[i][0]+"   "+s.scene.city.summary)
		return
	elif action=="front_route":
		s.panel.close()
		s.scene.select(front.incoming if front.incoming>=0 else front.site)
		return
	elif s.link.client():
		s.link.room.action(action)
		return
	else:
		result=perform(1,action)
		s._sync()
	show_report()


func open() -> void:
	result=""
	if restricted(s.hero):page=3
	elif s.hero.driving or stops.nearest(s.hero)>=0:page=4
	elif not estate.choices(estate.focus(s.hero)).is_empty():page=0
	elif s.family.near(s.link.owner,s.hero):page=3
	elif not residents.choices(s.link.owner,s.hero).is_empty():page=1
	elif is_instance_valid(s.current):page=2
	elif s.link.room.online():page=3
	show_report()


func show_report(force:=true) -> void:
	var ui=s.panel
	var slot:int=s.link.owner
	var peer:int=s.link.room.multiplayer.get_unique_id() if s.link.client() else 1
	var hero=s.hero
	var life:Dictionary=s.storage.life
	var text:=""
	var opts:={}
	var routes:={}
	match page:
		0:
			var focus:=estate.focus(hero)
			opts=estate.choices(focus)
			text="닫힌 문 안쪽에서 잠그거나 가구로 막을 수 있다. 창을 깨면 걸어서 통과할 수 있다."
			if focus.has("door"):text=focus.door.d.title+"   "+estate.status(focus.door.d.id)+"\n"+text
			if opts.is_empty():text+="\n가까운 문, 창문 또는 가벽으로 이동"
		1:
			text=residents.report(slot,hero)
			opts=residents.choices(slot,hero)
		2:
			text=food.report(slot,hero,life)
			opts=food.choices(slot,hero,life)
			opts.merge(work.options(s.current,hero))
		3:
			text=partners.report(peer)
			opts=partners.choices(peer)
		4:
			text=s.scene.drive.info()
			opts={"fuel":"급유 · 부품 1","repair":"수리 · 부품 2"} if s.scene.drive._owned else {"vehicle":"차종 변경"}
			var near:=stops.nearest(hero)
			if near>=0:
				text+="\n"+stops.STOPS[near][0]
				if stops.refill(near)>0:text+="    보급까지 %d초"%stops.refill(near)
				else:opts.collect="보급품 받기"
			for i in stops.STOPS.size():
				var place:Array=stops.STOPS[i]
				routes["route%d"%i]=place[0]+" · "+stops.NAMES[place[3]]
		5:
			text=front.report()
			opts=front.options(slot,hero)
			if front.incoming>=0 or front.occupation>0:routes.front_route="전선 길 찾기"
	var supply:="식량 %d    물 %d    붕대 %d    부품 %d"%[life.food,life.water,life.bandage,life.parts]
	var view:=[page,text,opts,routes,supply,result,hero.driving]
	if not force and view==_previous:return
	_previous=view
	ui._begin("city","현장")
	ui._note.text=TABS[page]
	var tabs=ui._grid(3,true)
	for i in TABS.size():
		var button=ui._button(tabs,TABS[i],ui._pick.bind("tab%d"%i))
		button.disabled=i==page
	ui._text(ui._body,supply,12,ui.DIM)
	ui._line(ui._body)
	ui._wrap(ui._text(ui._body,text,13,ui.INK))
	var grid=ui._grid(1 if page in [1,2,3] else 2,true)
	for k in opts:
		var button=ui._button(grid,opts[k],ui._pick.bind(op(6 if k in Workshop.OPS else page,k)))
		button.disabled=hero.driving
	if not routes.is_empty():
		ui._text(ui._body,"길 안내",12,ui.AMBER)
		grid=ui._grid(2,true)
		for k in routes:ui._button(grid,routes[k],ui._pick.bind(k))
	ui._wrap(ui._text(ui._foot,result if result else "F6  닫기",12,ui.AMBER if result else ui.DIM))


func death(peer:int,slot:int) -> void:
	partners.remove(peer)
	food.death(slot)
	front.offences.erase(slot)
	if peer==1:
		start=0
		flashlight=false


func snapshot() -> Dictionary:
	return {"works":s.book.alterations,"front":front.snapshot(),"stops":stops.used,"car":s.scene.drive.snapshot(),
		"food":food.snapshot(),"residents":residents.snapshot()}


static func valid(d:Variant) -> bool:
	return d is Dictionary and Estate.valid(d.get("works")) and Front.valid(d.get("front")) and Stops.valid(d.get("stops")) \
		and Drive.valid(d.get("car")) and Food.valid(d.get("food")) and Residents.valid(d.get("residents"))


func restore(d:Dictionary) -> void:
	partners.reset()
	raid.clear()
	flashlight=false
	start=0
	s.book.alterations=d.get("works",{})
	front.restore(d.get("front",{}))
	stops.used=d.get("stops",{})
	s.scene.drive.restore(d.get("car",{}))
	food.restore(d.get("food",{}))
	residents.restore(d.get("residents",{}))


func restricted(actor) -> bool:
	return actor.faint>0. or actor.carried_by!=0 or actor.passenger!=0 or actor.sleep_left>0.


func _lamps() -> void:
	for peer in s.link.room.avatars:
		var body=s.link.room.avatars[peer]
		if body==s.hero:continue
		var lit:bool=body.get_meta("torch",false) if s.link.client() else s.link.guests.get(peer,{}).get("torch",false)
		var lamp:SpotLight3D=body.get_node_or_null("HandLamp")
		if lit and not lamp:
			lamp=raid.Torch.instantiate()
			lamp.name="HandLamp"
			lamp.light_energy=7.5
			lamp.spot_range=17.
			lamp.spot_angle=30.
			lamp.rotation.x=-.2
			body.add_child(lamp)
		if lamp:
			lamp.position.y=body.height*.84
			lamp.visible=lit and not body.driving and body.health.is_alive()
