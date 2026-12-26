extends Node
## 백운시의 생존 인물과 세계 기록. 이동 방식이나 구역 교체가 소지품을 초기화하지 않는다.
const Stock := preload("res://src/baegun/stock.gd")
const Interior := preload("res://src/baegun/room.gd")
const Plain := preload("res://src/ui/plain_label.gd")
const GroundItems := preload("res://src/neighborhood/ground_items.gd")
const Slot := preload("res://src/baegun/save_slot.gd")
const Survivor := preload("res://src/baegun/survivor.gd")
const SAVE := "user://baegun-v1.dat"
var save_path := SAVE
var profile := Survivor.DEFAULT.duplicate()
var field := preload("res://src/baegun/garrison.gd").new()
var panel := preload("res://src/ui/field_panel.gd").new()
var status := Plain.new("",13)
var combat := preload("res://src/ui/combat_hud.gd").new()
var readout := preload("res://src/baegun/readout.gd").new()
var prompt := Plain.new("",13,Color("fedb8a"))
var toast := Plain.new("",15)
const Community := preload("res://src/baegun/community.gd")
const Session := preload("res://src/baegun/session.gd")
var community := Community.new()
var passage := preload("res://src/baegun/passage.gd").new()
var filings:=preload("res://src/baegun/filings.gd").new()
var brass := preload("res://src/baegun/casings.gd").new()
var effects := preload("res://src/baegun/impact_fx.gd").new()
var family := preload("res://src/baegun/relatives.gd").new()
var board := preload("res://src/baegun/bulletin.gd").new()
var link := Session.new()
const CityLife:=preload("res://src/baegun/city_life.gd")
var citylife:=CityLife.new()
var storage := Stock.new()
var scene
var walk
var hero
var book
const Ladder:=preload("res://src/baegun/ladder.gd")
var below_view:=preload("res://src/baegun/below_view.gd").new()
var current: Interior
var doors := []
var near_door := {}
var target := {}
var markers := {}
var _last := Vector2.INF
var _open := {}
var _storing := false
var _timer := 0.0
var _limiter:AudioEffectHardLimiter
var _open_amount:=0.
var _focus := false
var _old_distance := 24.
var _original := Vector2.INF


func setup(owner_layer) -> void:
	scene=owner_layer
	walk=scene.walk
	hero=walk.hero
	book=walk.relief.addresses
	process_physics_priority=8
	walk.add_child(field)
	walk.add_child(effects)
	brass.mixer=field.sound
	walk.add_child(brass)
	walk.add_child(filings)
	passage.setup(self)
	walk.shifted.connect(_shift_friends)
	field.link=link
	field.family=family
	field.setup(walk)
	field.bullets.fired.connect(func(at:Vector3,way:Vector3,actor):
		if not actor or not actor.has_method("is_seen") or actor.is_seen():
			effects.muzzle(at,way)
			brass.eject(at,way))
	field.bullets.struck.connect(func(at:Vector3,n:Vector3,kind:String,actor):
		if kind!="flesh":impact_at(at,n,impact_kind(kind,actor,at,n)))
	community.setup(scene.city.sites,randi())
	community.arrive(1,scene.origin_choice,scene.start_site)
	panel.faction=scene.origin_choice
	walk.add_child(family)
	link.setup(self)
	board.setup(self)
	citylife.setup(self)
	family.setup(self,community)
	field.message.connect(note)
	combat.character_path=NodePath("../"+str(hero.name))
	combat.camera_path=NodePath("../"+str(walk.camera.name))
	walk.add_child(combat)
	field.passed_by.connect(_near_miss)
	scene.add_child(readout)
	hero.health.recovery_rate=0
	hero.health.hurt.connect(_hurt)
	hero.health.died.connect(_died)
	for label in [prompt,status,toast]:
		scene.add_child(label)
	scene.add_child(panel)
	panel.layer=119
	panel.visibility_changed.connect(_lock)
	panel.selected.connect(choose)
	_sync()


func impact_at(at:Vector3,n:Vector3,kind:StringName)->void:
	effects.strike(at,n,kind)
	filings.spark(at,n,kind)


func impact_kind(kind:String,actor,point:Vector3,n:Vector3)->StringName:
	if kind=="concrete" and is_instance_valid(actor):
		var material:StringName=actor.get_meta(&"impact_sound",&"concrete")
		if material==&"concrete" and n.y>.92 and (actor.name=="Ground" or actor.has_meta("floor_slab")):
			return preload("res://src/audio/surface.gd").at(walk.get_world_3d().direct_space_state,point)
		return material
	return StringName(kind)


func _shift_friends(offset:Vector3) -> void:
	if not offset.is_zero_approx():
		effects.shift(offset)
		brass.shift(offset)
		filings.shift(offset)
		family.shift(offset)


func _lock() -> void:
	var blocked: bool=panel.active() or scene.city.visible or scene.chart.visible
	walk.get_node("LocalPlayer").ui_blocked=blocked
	scene._help.visible=not blocked
	if blocked:
		hero.cancel_jump_input()
		field.response.clear_view()
		field.primary=false
		field.trigger=false
		field.stomp=false


func _sync() -> void:
	hero.armor=storage.gear.protection()
	hero.held_weapon=storage.gear.weapon
	storage.gear.apply_to(hero.get_node("Model").wardrobe)
	field.held.equip(storage.gear.weapon)
	hero.bleeding=storage.life.bleeding


func _screen(way:Vector3) -> Vector2:
	var projected:Vector3=walk.camera.global_basis.inverse()*way
	return Vector2(projected.x,-projected.y)


func _near_miss(point:Vector3,distance:float) -> void:
	var way:Vector3=(point-hero.position)*Vector3(1,0,1)
	if not way.is_zero_approx():combat.show_near_miss(_screen(way),1.-distance/field.PASS_DISTANCE)


func _hurt(amount: float, direction: Vector3) -> void:
	if amount>0.:
		combat.show_hit(_screen(-direction))
		hero.recoil(direction,amount)
		walk.camera.jolt(direction,clampf(amount*.022,.14,.86))
	if link.client():
		panel.close()
		return
	if amount>0.0:
		storage.life.bleeding=true
		hero.bleeding=true
		Stock.Medicine.Wounds.hit(storage.life,hero.wound_part(),amount)
		field.threat=5.
		panel.close()
		if hero.health.is_alive():note("B   붕대" if storage.life.bandage>0 else "출혈   ·   붕대 없음")


func absolute() -> Vector3:
	return Vector3(walk.at().x,hero.position.y,walk.at().y)


func _died(_direction: Vector3) -> void:
	_timer=0.
	scene.guide=false
	if link.client():
		panel.close()
		field.trigger=false
		return
	if storage.life.dead:return
	panel.close()
	scene.drive.stop()
	if not link.room.hosting():field.guns.clear()
	field.trigger=false
	storage.die(absolute())
	community.death(1)
	citylife.death(1,1)
	link.changed()
	board.result=""
	_refresh_drops()
	field.held.equip("fist")
	field.primary=false
	field.stomp=false


func renew(origin:=-1) -> void:
	field.response.reset()
	if link.client():return
	if origin<0:origin=community.campaign.players[0].origin
	storage.district.rebirth()
	community.arrive(1,origin,citylife.start)
	panel.faction=origin
	if link.room.hosting():link.room.factions[1]=origin
	link.changed()
	hero.revive()
	combat.reset()
	_sync()
	field.threat=0
	_last=Vector2.INF
	leave()
	if not scene._spawn(scene.access(citylife.start)):scene._spawn(scene.access(0))
	citylife.start=0
	walk.camera.set_view(-174.5,-47,24)
	scene.select(-1)
	scene._walk()
	note("새 생존자   ·   유품은 사망 지점에 남음")


func note(text: String) -> void:
	toast.text=text
	_timer=2.6


func _visible(actor, p: Vector3, fixture=null) -> bool:
	var start: Vector3=actor.global_position+Vector3.UP*1.22
	var end := p.move_toward(start,.18)
	var ray := PhysicsRayQueryParameters3D.create(start,end,1)
	var hit: Dictionary=hero.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():return true
	return fixture!=null and hit.position.distance_to(p)<.85 and hit.collider==fixture


func scan() -> void:
	var here: Vector2=walk.at()
	doors.clear()
	_last=here
	for patch in walk.blocks.values():
		var p: Vector2=here-patch.nw
		for b in patch.entries:
			var d: Dictionary=b.entry
			if not b.bounds.grow(18).has_point(p):continue
			doors.append({"patch":patch,"b":b,"d":d})
	_refresh_drops()


func _refresh_drops() -> void:
	# 같은 자리에서 연달아 버린 물건은 보관함을 합치지 않고 표시만 모은다.
	var piles := {}
	var here := absolute()
	for key in storage.drops:
		var p: Vector3 = storage.drops[key].point
		if here.distance_squared_to(p) > 55.0 * 55.0:
			continue
		var inv: Dictionary = storage.shelves[key]
		if inv.bag.is_empty() and inv.supplies.is_empty():
			continue
		var pile: Dictionary = piles.get_or_add(p, {})
		pile.merge(inv.bag)
		pile.merge(inv.supplies)
	for point in markers.keys():
		if not is_instance_valid(markers[point]):
			markers.erase(point)
		elif not piles.has(point):
			markers[point].hide()
			markers[point].queue_free()
			markers.erase(point)
	for point: Vector3 in piles:
		var marker: GroundItems = markers.get(point)
		if marker == null:
			marker = GroundItems.new()
			walk.add_child(marker)
			markers[point] = marker
		marker.position = point - Vector3(walk.origin.x, 0, walk.origin.y)
		marker.show_items(piles[point], markers)
		_settle_items(marker, point)
		marker.reset_physics_interpolation()
	_update_drop_visibility()


func _settle_items(marker: GroundItems, at: Vector3) -> void:
	var terrain = walk.relief
	var center := Vector2(at.x, at.z)
	# 계단과 위층의 물건은 저장된 높이에 둔다.
	if absf(terrain.altitude(center) - at.y) > 0.12:
		return
	for part: MeshInstance3D in marker.pieces.values():
		var pt: Vector2 = center + Vector2(part.position.x, part.position.z)
		var dist := 0.25
		var dx := Vector2(dist, 0)
		var dz := Vector2(0, dist)
		var normal := Vector3(terrain.altitude(pt-dx) - terrain.altitude(pt+dx), 2.0*dist,
				terrain.altitude(pt-dz) - terrain.altitude(pt+dz)).normalized()
		var lift := 0.0
		var local := marker.position + part.position
		for patch in walk.blocks.values():
			if absf(local.x - patch.position.x - 128) < 160 and absf(local.z - patch.position.z - 128) < 160:
				lift = maxf(lift, patch.pavement_lift(local, part.mesh.get_aabb().get_longest_axis_size() * 0.5))
		part.position.y = terrain.altitude(pt) - at.y + lift + 0.008
		part.basis = Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, part.get_meta("yaw"))


func _update_drop_visibility() -> void:
	for marker: GroundItems in markers.values():
		marker.visible = absf(marker.position.y - hero.position.y) < 1.5


func _door_and_room() -> void:
	# 장거리 이동으로 방이 든 구역이 먼저 해제돼도 이전 층의 소리·조명은 남기지 않는다.
	if _focus and not is_instance_valid(current):
		leave()
	var p: Vector2=walk.at()
	if p.distance_to(_last)>6 or _original!=walk.origin:
		_original=walk.origin
		scan()
	var result := locate(hero,p,doors)
	near_door=result.door
	var selected: Dictionary=result.house
	if is_instance_valid(current) and (selected.is_empty() or current.entry.id!=selected.d.id or not current.is_inside_tree()):
		leave()
	if selected.is_empty() or hero.driving:return
	if not is_instance_valid(current):
		current=Interior.new()
		selected.patch.add_child(current)
		current.setup(selected.patch,selected.b)
		book.occupied=selected.d.id
		walk._last_eye=Vector3.INF
		walk.facade.set_shader_parameter("occupied",selected.b.tint)
		_old_distance=walk._goal_distance
		walk._goal_distance=minf(_old_distance,15.5)
		_focus=true
		_open_amount=.32
		walk.facade.set_shader_parameter("openness",_open_amount)
	var loc := current.to_local(hero.global_position)
	var pos := Vector2(loc.x,loc.z)
	current.level(current.hall.location(pos,loc.y))
	below_view.update(self)
	walk.inside_surface=current.floor_kind if current.inside(pos) and not current.is_roof() else &""


func leave() -> void:
	below_view.clear(walk.camera)
	if is_instance_valid(current):
		if current.get_parent():current.get_parent().remove_child(current)
		current.queue_free()
	current=null
	book.occupied=""
	walk.inside_surface=&""
	walk.facade.set_shader_parameter("occupied",Vector2(-2,-2))
	if _focus:walk._goal_distance=_old_distance
	_focus=false
	walk._last_eye=Vector3.INF


func _nearby() -> void:
	target=find_item(hero,current,near_door)
	if is_instance_valid(current) and current.fittings and not current.is_roof():
		refresh_tags(current.fittings)


## 3D 가구의 손잡이 표식만 갱신한다. 조사하기 전에는 전리품을 만들지 않는다.
func refresh_tags(visible_furniture) -> void:
	for key in visible_furniture.tags:
		var item:Dictionary=visible_furniture.tags[key]
		var state:int=link.relay.tags.get(key,0) if link.client() else storage.tag(key)
		if item.get("seen",0)==state:continue
		item.seen=state
		var colors:=[Color("e6ad4b"),Color("514c41"),Color("8cd3bb")]
		visible_furniture.batch.set_instance_color(item.marker,colors[state])


func city_at(actor) -> Vector2:
	return walk.origin+Vector2(actor.position.x,actor.position.z)


func find_item(actor,indoor,door:Dictionary) -> Dictionary:
	var result := {}
	var best := 2.15
	var options := []
	if is_instance_valid(indoor):
		for item in indoor.fittings.holders:
			var at: Vector3=indoor.to_global(item.pos)
			if actor.position.distance_squared_to(at)<5:
				options.append({"id":item.id,"kind":item.kind,"point":at,"height":item.high,"role":"lobby" if item.get("shared",false) else indoor.entry.role})
	for unit in field.units():
		if unit.number<0:continue
		for item in unit.camp.holders:
			var pos: Vector3=unit.camp.to_global(item.pos)
			options.append({"id":item.id,"kind":item.kind,"point":pos,"height":item.high})
	for g in field.soldiers():
		if g.trauma.down() and g.trauma.dead():
			options.append({"id":g.get_meta("identity"),"kind":"guard","point":g.position,"height":.35})
	for key in storage.drops:
		var drop: Dictionary=storage.drops[key]
		var point: Vector3=drop.point-Vector3(walk.origin.x,0,walk.origin.y)
		if point.distance_squared_to(actor.position)>5:continue
		var inv: Dictionary=storage.shelves[key]
		if not inv.bag.is_empty() or not inv.supplies.is_empty():
			options.append({"id":key,"kind":drop.kind,"point":point,"height":.31})
	for item in options:
		var p: Vector3=item.point
		var dist: float=actor.position.distance_to(p)
		if dist<best and _visible(actor,p+Vector3.UP*item.height,indoor.fittings if is_instance_valid(indoor) else null):
			best=dist
			result=item
	if not door.is_empty() and not result.is_empty():
		var d: float=city_at(actor).distance_to(door.patch.nw+door.d.at)
		if d<best and d<1.48:result={}
	return result


func toggle() -> void:
	var why:=operate_door(hero,near_door)
	if not why.is_empty():note(why)
	_door_and_room()


func operate_door(actor,door:Dictionary) -> String:
	if door.is_empty():return ""
	var d: Dictionary=door.d
	var at: Vector2=door.patch.nw+d.at
	var banned:=citylife.estate.status(d.id)
	if banned:return banned+"   ·   F6"
	var close: bool=book.opened.has(d.id)
	if close:
		if citylife.estate.occupied(door.patch,d,false):return "문에서 한 걸음 물러나기"
		book.opened.erase(d.id)
	else:
		book.opened[d.id]=true
	field.sound.play(&"door/close" if close else &"door/open",actor.position)
	door.patch.refresh_doors()
	actor.disturbance.emit(actor.position,5.)
	link.door_changed(d.id,not close,actor.position)
	return ""


func act(detail: bool) -> void:
	if hero.driving or storage.life.dead:return
	_door_and_room()
	_nearby()
	if target.is_empty():
		if not detail and Ladder.attach(hero,current):return
		if not near_door.is_empty():toggle()
		return
	field.sound.play(&"field/latch",hero.position)
	hero.disturbance.emit(hero.position,4.)
	if detail:
		_open=target
		_storing=false
		_show_shelf()
	else:
		note(storage.transfer(target.id,target.kind,"all",false,target.get("role","")))
		_refresh_drops()


func _show_shelf() -> void:
	var data := storage.inventory(_open.id,_open.kind,_open.get("role",""))
	panel.open_shelf(storage.gear,Stock.LABEL[_open.kind],data,storage.spare(),_storing)


func choose(id: String) -> void:
	if not panel.active():return
	if panel._view=="lan":
		link.connect_room(id)
		return
	if storage.life.dead:return
	if panel._view=="city":
		citylife.choose(id)
		return
	if panel._view=="neighbors":
		board.choose(id)
		return
	if link.client():
		if panel._view=="shelf":
			if id=="switch":
				_storing=not _storing
				_show_shelf()
			else:link.room.action(("shelf_put_" if _storing else "shelf_")+id)
		else:link.room.action("use_"+id)
		return
	if panel._view=="shelf":
		if _open.is_empty() or hero.position.distance_to(_open.point)>2.45:
			panel.close()
			return
		if id=="switch":_storing=not _storing
		else:
			note(storage.transfer(_open.id,_open.kind,id,_storing))
			field.sound.play(&"field/kit",hero.position)
		_show_shelf()
		_refresh_drops()
	else:
		_use(id)
		panel.open_bag(storage.gear,storage.life,hero)


func _use(id: String) -> void:
	if id in Stock.Kit.GUNS and field.guns.reloads.has(hero):return
	note(storage.use(hero,id,absolute()))
	field.sound.play(&"field/cloth",hero.position)
	_sync()
	if id.begins_with("drop_"):_refresh_drops()


func _physics_process(delta: float) -> void:
	if not walk.active:return
	_timer=maxf(0,_timer-delta)
	var map_visible: bool=scene.chart.visible or scene.city.visible
	var running:=not map_visible or link.room.online()
	if _focus and _open_amount<1.:
		_open_amount=move_toward(_open_amount,1.,delta*5.6)
		walk.facade.set_shader_parameter("openness",_open_amount)
	field.process_mode=Node.PROCESS_MODE_INHERIT if running else Node.PROCESS_MODE_DISABLED
	if running:
		citylife.partners.advance(delta)
		var elapsed:float=delta*citylife.partners.time_scale()
		if not hero.driving and not storage.life.dead:
			_door_and_room()
			_update_drop_visibility()
			_nearby()
		if link.client():
			# 세력과 가족 수치는 방장이 갱신하고, 산책 애니메이션만 다음 동기화까지 이어 간다.
			community.clock+=elapsed
		else:
			var old_wave:int=community.campaign.waves
			community.tick(elapsed)
			if community.campaign.waves!=old_wave:
				link.changed()
				note("정세 변화    F5  가족과 세력")
			storage.tick(hero,delta,walk.inside_surface.is_empty() and not hero.driving)
		if not link.client():passage.tick(delta)
		family.advance(delta)
		citylife.advance(delta,elapsed)
		field.advance(delta,storage.gear,map_visible or panel.active() or storage.life.dead or citylife.restricted(hero))
		link.advance(delta)
		if not link.client():
			field.held.loading=field.guns.reloads.has(hero)
			for id in link.guests:
				link.hands[id].loading=field.guns.reloads.has(link.guests[id].actor)
		brass.step(delta)
	board.update(delta)
	var display := get_viewport().get_visible_rect().size
	combat.visible=not map_visible
	readout.update_readout(self,not map_visible and not panel.active(),display)
	status.visible=not map_visible and not storage.life.dead
	prompt.visible=not map_visible and not panel.active()
	toast.visible=_timer>0
	status.position=Vector2(18,display.y-65)
	status.text=citylife.time_label()
	if storage.life.bleeding:status.text+="    출혈"+("   B" if storage.life.bandage>0 else "")
	if field.threat>0:status.text+="     교전"
	if hero.sleep_left>0:status.text+="    수면 ×%d"%int(citylife.partners.time_scale())
	if hero.passenger or hero.carried_by:status.text+="    구조 중   F6"
	if storage.life.thirst>.65:status.text+="   갈증"
	if storage.life.hunger>.65:status.text+="   허기"
	if storage.life.fatigue>.65:status.text+="   피로"
	if storage.life.warmth<.3:status.text+="   추위"
	if link.room.online():status.text+="     %s %d/4"%["방장" if link.room.hosting() else "LAN",link.room.avatars.size()]
	prompt.text=""
	prompt.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if storage.life.dead:
		prompt.text="사망     ·     ←   "+community.sites[citylife.start][0]+"   →\nEnter   재시작      1   시민      2   군인      3   정치"
	elif not hero.driving:
		var close_family:bool=family.near(link.owner,hero)
		if hero.climb:
			prompt.text="비상 사다리    W 오르기   S 내려가기"
		elif not target.is_empty():
			prompt.text="◇  "+Stock.LABEL[target.kind]+"    E 챙기기   F 살펴보기"
		elif not near_door.is_empty():
			var state:=citylife.estate.status(near_door.d.id)
			prompt.text="▯  "+near_door.d.title+"    "+(state+"   F6" if state else ("E  문 닫기" if book.opened.has(near_door.d.id) else "E  문 열기"))
		elif citylife.stops.nearest(hero)>=0:prompt.text="보급함    F6  교통"
		elif close_family:
			prompt.text="가족     G  식량     F6  "+("대기" if family.following(link.owner) else "동행")
		elif is_instance_valid(current):
			var h=current.hall
			var pt:=current.to_local(hero.position)
			var here:=Vector2(pt.x,pt.z)
			if h.below.near_ladder(pt):prompt.text="↕  비상 사다리    E "+("올라가기" if current.active<0 else "내려가기")
			elif h.below.kind and current.active<=0 and h.box.grow(1.9).has_point(here):
				prompt.text="↑  지상 1층" if current.active<0 else "↓  지하 1층  ·  "+h.below.NAMES[h.below.kind]
			elif current.is_roof():prompt.text="옥상    F6 생활"
		elif field.near_post(hero):
			prompt.text="군 통제구역"
	for label in [prompt,toast]:
		label.reset_size()
		label.position=Vector2((display.x-label.size.x)*.5,display.y-(102 if label==prompt else 140))


func rest(actor,life:Dictionary) -> String:
	life.fatigue=maxf(0,life.fatigue-.38)
	life.thirst=minf(1.,life.thirst+.09)
	life.hunger=minf(1.,life.hunger+.06)
	actor.rest_injury(40.)
	actor.restore_stamina()
	return "휴식   ·   피로 감소"


func key(code: Key) -> bool:
	if panel.active():return true
	if storage.life.dead and code in [KEY_LEFT,KEY_RIGHT]:
		citylife.start=posmod(citylife.start+(1 if code==KEY_RIGHT else -1),16)
		return true
	if not storage.life.dead and citylife.restricted(hero) and code in [KEY_V,KEY_B,KEY_N,KEY_E,KEY_F,KEY_X,KEY_R,KEY_H,KEY_G,KEY_F5,KEY_I]:
		note("F6   동행")
		return true
	if hero.climb and code not in [KEY_T,KEY_ESCAPE]:return true
	if code==KEY_E and link.client() and target.is_empty() and near_door.is_empty() and not scene.city.visible and not scene.chart.visible:
		Ladder.attach(hero,current)
	if link.key(code):return true
	if storage.life.dead:
		if code==KEY_ENTER:renew()
		elif code in [KEY_1,KEY_2,KEY_3]:renew(code-KEY_1)
		elif code==KEY_L:load_game()
		elif code in [KEY_O,KEY_ESCAPE]:return false
		return true
	if scene.city.visible or scene.chart.visible:return false
	match code:
		KEY_SPACE:
			if not walk.get_node("LocalPlayer").ui_blocked:
				hero.request_jump()
		KEY_F1:scene.toggle_guide()
		KEY_F6:citylife.open()
		KEY_T:citylife.flashlight=not citylife.flashlight
		KEY_F5:
			board.result=""
			board.show_report()
		KEY_G:board.choose("family")
		KEY_E,KEY_F:act(code==KEY_F)
		KEY_I:
			if not hero.driving:panel.open_bag(storage.gear,storage.life,hero)
		KEY_B:
			if not hero.driving:_use("bandage")
		KEY_R:
			if not hero.driving:note(field.guns.reload(hero,storage.gear))
		KEY_H:
			if not hero.driving:field.guns.toss(hero,storage.gear)
		KEY_X:
			if not hero.driving:field.stomp=true
		KEY_N:
			if not walk.inside_surface.is_empty() and field.threat<=0 and not storage.life.bleeding:
				note(rest(hero,storage.life))
		KEY_K:save_game()
		KEY_L:load_game()
		KEY_V:
			if is_instance_valid(current) or field.threat>0:note("안전한 차도에서 운전")
			else:return false
		KEY_O,KEY_ESCAPE,KEY_M,KEY_TAB:
			if field.threat>0:
				note("교전 중")
				return true
			return false
		_:return false
	return true


func save_game(path:String="", closing:=false) -> bool:
	if path.is_empty():path=save_path
	if link.client() or link.waiting:return false
	if not closing and ((storage.life.dead and path==save_path) or (not storage.life.dead and (field.threat>0 or not field.guns.live.is_empty()))):
		note("안전해진 뒤 저장")
		return false
	field.remember()
	link.remember()
	var state := {"format":3,"survivor":profile,"companions":family.snapshot(),"citylife":citylife.snapshot(),"society":community.snapshot(),"visitors":link.records,"at":absolute(),"doors":book.opened,"shelves":storage.shelves,"drops":storage.drops,
		"guards":field.archive,"kit":storage.gear.snapshot(),"life":storage.life,"people":storage.district.people,
		"clock":storage.district.clock,"health":hero.health.current,"limp":hero.limp,"limp_side":hero.limp_side,
		"pain":hero.pain,"stamina":hero.stamina,"exhausted":hero.exhausted,"recovery_wait":hero.recovery_wait()}
	var ok:=Slot.write(path,state,walk.relief,scene.city.sites)
	note("백운시 저장" if ok else "저장 실패 · 기존 기록 유지")
	return ok


func load_game(path: String="", allow_backup:=false) -> bool:
	if path.is_empty():path=save_path
	if link.busy():
		note("방을 닫은 뒤 불러오기")
		return false
	if field.threat>0 and not storage.life.dead:
		note("교전 중")
		return false
	var slot:=Slot.read(path,walk.relief,scene.city.sites)
	var backup:=false
	if slot.is_empty() and (path==save_path or allow_backup):
		slot=Slot.read(path+".bak",walk.relief,scene.city.sites)
		backup=not slot.is_empty()
	if slot.is_empty():
		note("저장 기록 손상 · 현재 상태 유지" if FileAccess.file_exists(path) else "저장 기록 없음")
		return false
	var data:Dictionary=slot.data
	scene.drive.stop()
	leave()
	field.reset_posts()
	passage.reset()
	effects.clear()
	brass.clear()
	filings.clear()
	field.clear_shots()
	field.guns.clear()
	field.threat=0
	field.archive=data.guards
	storage=slot.stock
	profile=data.get("survivor",Survivor.DEFAULT).duplicate()
	Survivor.skin(hero,profile)
	community=slot.community
	link.records=data.get("visitors",{})
	link.release_visitors()
	link.owner=1
	panel.faction=community.campaign.players[0].origin
	board.result=""
	family.setup(self,community)
	family.restore(data.get("companions",{}))
	book.opened=data.doors
	citylife.restore(data.citylife if data.format==3 else {})
	hero.revive()
	if not data.life.dead:hero.health.current=data.health
	hero.limp=data.limp
	hero.limp_side=data.limp_side
	hero.load_stamina(data)
	walk.jump(Vector2(data.at.x,data.at.z),true)
	hero.position.y=data.at.y+.02
	hero.reset_physics_interpolation()
	walk._dry=hero.position
	for patch in walk.blocks.values():patch.refresh_doors()
	scan()
	_door_and_room()
	_sync()
	# 0 HP를 선택 대기 상태로 복구한다. _died는 이미 처리된 인물의 유품을 또 만들지 않는다.
	if data.life.dead:hero.health.apply(hero.health.maximum,Vector3.ZERO,false)
	combat.reset()
	walk.camera.snap()
	scene.select(-1)
	scene._walk()
	note("이전 백업 복구 · K로 다시 저장" if backup else "백운시 불러옴")
	return true


func locate(actor, p: Vector2, candidates: Array) -> Dictionary:
	var best := 1.93
	var closest := {}
	var selected := {}
	for rec in candidates:
		if not is_instance_valid(rec.patch) or not rec.patch.is_inside_tree():continue
		var at: Vector2=rec.patch.nw+rec.d.at
		var gap := p.distance_to(at)
		var local: Vector2=p-rec.patch.nw
		var within: bool=rec.b.bounds.has_point(local) and Geometry2D.is_point_in_polygon(local,rec.b.rings[0])
		if within:
			for i in range(1,rec.b.rings.size()):
				if Geometry2D.is_point_in_polygon(local,rec.b.rings[i]):within=false
		if gap<best and absf(actor.position.y-walk.relief.altitude(at))<1.8:
			var spot := Vector3(at.x-walk.origin.x,walk.relief.altitude(at)+1.1,at.y-walk.origin.y)
			if _visible(actor,spot):
				best=gap
				closest=rec
		var pane:bool=rec.d.has("window") and local.distance_squared_to(rec.d.window)<7.84 and book.alterations.get(rec.d.id,{}).has("glass")
		if within or (pane and selected.is_empty()) or (gap<2.9 and book.opened.has(rec.d.id) and selected.is_empty()):
			selected=rec
			if within:break
	return {"house":selected,"door":closest}


# 근거리의 포탄·잔향·파편이 동시에 섞일 때만 최대치를 낮춘다. 사용자 버스 음량은 바꾸지 않는다.
func _enter_tree() -> void:
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0,i) is AudioEffectHardLimiter:return
	_limiter=AudioEffectHardLimiter.new()
	_limiter.ceiling_db=-1.6
	_limiter.release=.14
	AudioServer.add_bus_effect(0,_limiter)


func _exit_tree() -> void:
	passage.reset()
	if not _limiter:return
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0,i)==_limiter:
			AudioServer.remove_bus_effect(0,i)
			break
