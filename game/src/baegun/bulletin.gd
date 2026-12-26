extends RefCounted
## 정보와 명령은 현장 패널에서 열고, 전도에는 점령 색과 가족이 있는 거점만 표시한다.
const Campaign := preload("res://src/neighborhood/campaign.gd")
const NAMES := ["시민", "군인", "정치"]
var s
var result := ""
var following:=0
var _last_view := []
var _time := 0.0


func setup(survival) -> void:
	s=survival


func here() -> Vector2:
	return s.walk.at()-s.scene.ORIGIN


func markers() -> void:
	var city=s.scene.city
	city.claims=s.community.flags()
	var war=s.citylife.front
	city.alarm=war.alarm_point if war.incoming>=0 or war.occupation>0 else Vector2.INF
	city.routes.clear()
	for route in war._routes.values():
		if route.has("pos"):city.routes.append(route.pos)
	var kin=s.community.kin
	var id:int=kin.current(s.link.owner)
	city.haven=s.community.site(kin.records[id].zone) if id and kin.records[id].alive else -1
	city.queue_redraw()


func update(delta:float) -> void:
	_time-=delta
	if _time>0:return
	_time=.45
	if s.scene.city.visible:markers()
	if s.panel.active():
		match s.panel._view:
			"lan":s.link.menu()
			"neighbors":show_report(false)


func family_id() -> int:
	return s.community.kin.current(s.link.owner)


func family_note(id:int) -> String:
	if not id:return "연락이 닿는 가족이 없다."
	var rec:Dictionary=s.community.kin.records[id]
	if not rec.alive:return "가족 사망   ·   "+rec.note
	var place:String=s.scene.city.sites[s.community.site(rec.zone)][0]
	var meters:=here().distance_to(s.family.position_in_city(id))
	var distance: String=("%d m"%roundi(meters)) if meters<1000 else ("%.1f km"%(meters*.001))
	var caption: String="식량 %d    건강 %d    신뢰 %d"%[rec.food,rec.health,rec.trust]
	return "%s    %s\n%s\n%s"%[place,distance,caption,rec.note]


func show_report(force:=true) -> void:
	var ui=s.panel
	var social=s.community
	var owner:int=s.link.owner
	var id:=family_id()
	var person:Dictionary=social.kin.records.get(id,{})
	var alive:bool=person.get("alive",false)
	var near:bool=alive and s.family.near(owner,s.hero)
	var member:Dictionary=social.campaign.players[owner-1]
	var report:String=social.report(owner,here())
	var options:Dictionary=social.choices(owner,here())
	var origin:int=member.origin
	var count:int=ceili(180.-fmod(social.clock,180.))
	var food:int=s.storage.life.food
	var state:=[family_note(id),near,origin,report,options,food,s.storage.life.water,s.storage.life.bandage,s.storage.life.parts,ceili(count/10.),result]
	if not force and state==_last_view:return
	_last_view=state
	ui._begin("neighbors","가족과 세력")
	ui._note.add_theme_color_override("font_color",ui.AMBER)
	ui._note.text=NAMES[origin]+" 출신"
	ui._text(ui._body,"가족 소식",12,ui.AMBER)
	ui._wrap(ui._text(ui._body,state[0],14,ui.INK if alive else ui.DIM))
	if alive:
		var row=ui._grid(2,true)
		ui._button(row,"길 찾기",ui._pick.bind("home_route"))
		var feed=ui._button(row,"식량 나누기" if near else "가까이에서 지원",ui._pick.bind("family"))
		feed.disabled=not near or food<1
	ui._line(ui._body)
	ui._text(ui._body,"식량 %d     물 %d     붕대 %d     부품 %d"%[food,s.storage.life.water,s.storage.life.bandage,s.storage.life.parts],12,ui.DIM)
	ui._text(ui._body,"세력   ·   다음 정세 변화 %d초 이내"%(ceili(count/10.)*10),12,ui.AMBER)
	if member.org<0 and not s.link.room.online():
		var roles=ui._grid(3,true)
		for j in 3:
			var button=ui._button(roles,NAMES[j],ui._pick.bind("role_"+str(j)))
			button.disabled=j==origin
	ui._wrap(ui._text(ui._body,report,13,ui.INK))
	var grid=ui._grid(2,true)
	for cmd in options:
		var order=ui._button(grid,options[cmd],ui._pick.bind("region_"+cmd))
		var bill:Dictionary=Campaign.COSTS.get(cmd,{})
		if cmd=="found":bill=Campaign.ORIGINS[origin].cost if member.org<0 else Campaign.COSTS.elect
		if not bill.is_empty():order.tooltip_text=social.campaign._bill(bill)
	ui._wrap(ui._text(ui._foot,result if not result.is_empty() else "명령 위에 마우스를 올리면 필요한 물자가 표시됩니다.",12,ui.AMBER if result else ui.DIM))


func choose(op:String) -> void:
	if op=="home_route":
		var id:=family_id()
		if id and s.community.kin.records[id].alive:
			s.panel.close()
			s.scene.select(s.community.site(s.community.kin.records[id].zone))
			following=id
			s.note(family_note(id).get_slice("\n",0))
		return
	if s.link.client():
		s.link.room.action(op)
		return
	if op.begins_with("role_"):
		if s.link.room.online() or s.community.campaign.players[0].org>=0:return
		var origin:=clampi(op.right(1).to_int(),0,2)
		s.community.campaign.register(1,origin)
		s.panel.faction=origin
		result=NAMES[origin]+" 출신"
	elif op=="family":
		result=help_family(1,s.hero,s.storage.life)
	else:
		result=s.citylife.front.order(1,here(),op.trim_prefix("region_"),s.storage.life)
	s.link.changed()
	if s.panel.active() and s.panel._view=="neighbors":show_report()
	else:s.note(result)


func help_family(owner:int,actor,life:Dictionary) -> String:
	if not s.family.near(owner,actor):return "가족에게 가까이 다가가기"
	var previous:int=life.food
	var text:String=s.community.kin.support(owner,life)
	if life.food<previous:s.field.sound.play(&"field/kit",actor.position)
	return text
