extends "res://src/combat/gunfire.gd"
## 실제 군 시설과 무관한 백운시 주둔지. 개별 병사의 목격·사격·수색은 주차장과 같다.
## 추격·수색·복귀하는 걸음만 survival의 passage에 물어 건물과 계단까지 이어 간다.
signal message(text: String)
const Addr := preload("res://src/baegun/addresses.gd")
const Fixtures := preload("res://src/baegun/fixtures.gd")
const GuardScene := preload("res://src/patrol/guard.tscn")
# 부대가 맡은 둘레(m). 부대를 거두는 거리(142, 135)보다 짧아야 추격하던 병사가 눈앞에서 사라지지 않는다.
const LEASH := 95.0
var link
var citylife
var family
var outposts := {}
var guns := preload("res://src/combat/ordnance.gd").new()
var held := preload("res://src/character/held.gd").new()
var fists := preload("res://src/combat/unarmed.gd").new()
var guards: Array[Node3D] = []
var walk
var hero
var camera
var camp: Fixtures
var gate: Fixtures
var number := -1
var archive := {}
var _base := Vector2.INF
var threat := 0.0
var trigger := false
var primary := false
var stomp := false
var sound := preload("res://src/audio/audio_manager.gd").new()
const ImpactResponse := preload("res://src/baegun/impact_response.gd")
var response: ImpactResponse


func setup(w) -> void:
	walk=w
	hero=w.hero
	camera=w.camera
	bullets=Bullets.new()
	add_child(bullets)
	response=ImpactResponse.new()
	add_child(response)
	bullets.cleared.connect(response.reset)
	bullets.player_hit.connect(_player_hit)
	add_child(guns)
	add_child(sound)
	get_viewport().set_meta("local_mixer",sound)
	get_viewport().set_meta("fullscreen_controls",true)
	guns.setup_solo(self)
	hero.get_node("Model").add_child(held)
	_shot_fx.rigid_casings=false
	_show_shots()
	configure_listener(hero)
	hero.footstep.connect(_heard)
	hero.disturbance.connect(_heard)
	passed_by.connect(func(p, gap): camera.jolt(hero.position-p,.13*(1.7-gap)))
	bullets.fired.connect(func(_p,_dir,actor):
		if actor==hero or (is_instance_valid(actor) and actor.get("target")==hero):threat=4.
		if link and link.room.hosting():link.mark_fight(actor))


func _heard(point:Vector3,radius:float) -> void:
	if not link.client():
		for guard in soldiers():
			if guard.target==hero:guard.hear_step(point,radius)


func _building_walls(shapes: Array[CollisionShape3D]) -> void:
	for row in Addr.POSTS:
		var pos := Vector3(row[0],0,row[1])
		var hx: float=row[2]*.5
		var hz: float=row[3]*.5
		# 길찾기 격자의 고정 벽만 표시하고 실물 벽과 문은 지도에 맡긴다.
		var ghost := CollisionShape3D.new()
		ghost.shape=BoxShape3D.new()
		ghost.shape.size=Vector3(hx*2,2,hz*2)
		ghost.disabled=true
		ghost.position=pos
		camp.add_child(ghost)
		shapes.append(ghost)


func deploy(index: int) -> void:
	var center: Vector2=walk.relief.START+Addr.center(index)
	var local: Vector2=center-walk.origin
	var at := Vector3(local.x,walk.relief.altitude(center),local.y)
	camp=Fixtures.new()
	add_child(camp)
	camp.position=at
	var shade: String=["596751","616955","525e68"][index]
	camp.piece(Vector3(0,-.018,0),Vector3(57,.06,45),["605e54","575951","5a5a5e"][index])
	# 지형을 따라 정문에서 도로 쪽으로 내는 진입로.
	var reach: float=Addr.BASES[index][6]-Addr.BASES[index][2]-22
	for step in ceili(reach):
		var center_z := 22.0+step+.5
		var y: float=walk.relief.altitude(center+Vector2(0,center_z))-at.y
		camp.detail(0,y+.011,center_z,7.6,.08,1.0,"555550")
		for side in [-1,1]:
			camp.detail(3.58*side,y+.06,center_z,.12,.02,1.01,"b59046")
	for n in 10:camp.detail(0,.06,17-n*2.6,.095,.013,1.32,"ddd5b1")
	for k in 3:
		camp.detail(6.4+k*3.2,.061,2.9,.072,.012,5.5,"b6b29f")
	for i in 3:
		var x: float=Addr.POSTS[i][0]
		var z: float=Addr.POSTS[i][1]+.5*Addr.POSTS[i][3]
		camp.detail(x,.061,z+.65,3.6,.018,1.27,"81847a")
		for j in [-1,1]:camp.detail(x+j*1.5,.074,z+.63,.1,.014,1.23,"d0a753")
	for j in range(-24,26,4):
		camp.detail(j,1.09,-22,.47,2.29,.49,"8f907e")
	gate=Fixtures.new()
	camp.add_child(gate)
	gate.detail(0,3.72,22,9.65,.16,1.08,"38463c")
	# 서로 다른 부대 색의 초소 지붕과 신호등.
	for side in [-1,1]:
		camp.detail(4.18*side,2.24,22.36,.28,.59,.14,"363f38")
		camp.detail(4.18*side,2.37,22.45,.18,.18,.06,"c43f2d")
		camp.detail(4.18*side,2.10,22.45,.18,.18,.06,"436a51")
		camp.detail(side*16,1.91,22,24,.09,.46,shade)
	for s in [-1,1]:
		camp.piece(Vector3(28*s,.93,0),Vector3(.32,1.90,44),shade,true)
		camp.piece(Vector3(16*s,.93,22),Vector3(24,1.90,.32),shade,true)
		camp.piece(Vector3(4.2*s,1.54,22),Vector3(.62,3.08,.64),"bab5a2",true)
		for i in range(-21,22,3):
			camp.detail(28*s,1.05,i,.45,2.25,.4,"bcb7a4")
		for i in range(5,28,3):
			camp.detail(i*s,1.02,22,.42,2.1,.45,"bcb7a4")
		for i in range(4):
			var x: float=s*(6+i*2.4)
			camp.piece(Vector3(x,.52,15),Vector3(2.36,1.02,.58),"bdb7a6",true)
			for j in 3:
				camp.detail(x-.75+j*.75,.83,15.31,.36,.24,.055,"dba347")
		for i in 4:
			camp.detail(s*(1.6+i),.063,20,.23,.017,1.8,"ede2ba")
	camp.piece(Vector3(0,.95,-22),Vector3(56,1.9,.32),shade,true)
	gate.detail(0,3.12,22,9.15,.94,.54,shade)
	var title := Label3D.new()
	title.text=Addr.BASES[index][0]
	title.position=Vector3(0,3.1,22.295)
	title.font_size=64
	title.pixel_size=.011
	gate.add_child(title)
	gate.finish()
	# 위에서 보이는 출입 통제선, 야적장과 위장색 컨테이너
	for i in 12:camp.detail(-2.75+i*.5,.067,23,.5,.016,.35,"e3ac47" if i%2 else "333d3d")
	for i in 2:
		var z := 4+i*5
		camp.piece(Vector3(-19,1.32,z),Vector3(7,2.64,3.12),"5d6c4d" if i==0 else "774739",true)
		for j in 19:camp.detail(-22.35+j*.37,2.65,z,.085,.066,3.06,"393f39")
		for j in 4:
			var x := -11+i*1.6
			camp.piece(Vector3(x,.59,-2+j*1.5),Vector3(1.36,1.16,1.35),"856549",true)
			for k in [-1,1]:camp.detail(x+k*.46,1.19,-2+j*1.5,.079,.055,1.32,"41423d")
	preload("res://src/baegun/yard.gd").build(camp,index)
	camp.finish()
	var boxes: Array[CollisionShape3D]=[]
	for piece in camp.get_children():
		if piece is CollisionShape3D:boxes.append(piece)
	_building_walls(boxes)
	patrol=Patrol.new()
	patrol.orders=Patrol.Orders.ATTACK
	var tracks := [
		[Vector2(0,17)],
		[Vector2(-19,12),Vector2(-8,12),Vector2(-7,1),Vector2(-7,12)],
		[Vector2(19,-4),Vector2(3,-4),Vector2(3,10),Vector2(3,-4)]]
	for i in tracks.size():
		var path := []
		for pos in tracks[i]:
			path.append({"at":pos,"looks":[180.,80.,-70.],"hold":1.25})
		if i==0:
			patrol._indoor_route=path
			patrol.walkways.build(Rect2(local-Vector2(30,24),Vector2(60,57)),boxes,at)
			patrol.setup(bullets,[])
			add_child(patrol)
			patrol.guards[0].route_origin=at
			patrol.guards[0].reset()
		else:
			var troop=GuardScene.instantiate()
			troop.route_origin=at
			troop.route=path
			troop.head_start=0.
			patrol.add_guard(troop)
		var guard=patrol.guards[i]
		guard.observer=hero
		guard.get_node("SearchLight").light_energy=.45
		_brief(guard)
		guards.append(guard)
		var uid := "unit%d-%d"%[index,i]
		guard.set_meta("identity",uid)
		guard.set_meta("base",index)
		if archive.has(uid):
			var record: Dictionary=archive[uid]
			guard.trauma.restore(record.health)
			if guard.trauma.down():
				guard.position=at+record.offset
				guard._collapse()
	number=index
	patrol.watch(null)
	_connect_patrol()


func remember() -> void:
	for unit in outposts.values():unit.remember()
	for guard in guards:
		var uid: String=guard.get_meta("identity")
		archive[uid]={"health":guard.trauma.snapshot(),"offset":guard.position-camp.position}


func withdraw() -> void:
	if number<0:return
	remember()
	patrol.watch(null)
	remove_child(patrol)
	patrol.queue_free()
	patrol=null
	remove_child(camp)
	camp.queue_free()
	guards.clear()
	number=-1


func units() -> Array:
	return [self]+outposts.values()


func soldiers() -> Array[Node3D]:
	var result:Array[Node3D]=guards.duplicate()
	for wing in outposts.values():result.append_array(wing.guards)
	return result


func players() -> Array:
	return link.room.avatars.values() if link else [hero]


func pvp() -> bool:
	return link and link.room.online() and link.room.pvp


func targets(melee:=false) -> Array[Node3D]:
	var result:=soldiers()
	if family and (not link.room.online() or link.room.family_damage):
		result.append_array(family.actors)
	if citylife:result.append_array(citylife.residents.actors)
	if melee and pvp():result.append_array(players())
	return result


func strike(victim, amount: float, fatal: bool, attacker=null, kind:="shot", direction:=Vector3.ZERO) -> bool:
	if not attacker:attacker=hero
	var person: bool = victim.has_method("take_hit")
	if not person and victim.trauma.dead():return false
	var low: bool = not person and victim.trauma.down()
	var kin_id: int = family.identity(victim)
	if kin_id and link.room.online() and not link.room.family_damage:return false
	if direction.is_zero_approx():
		direction=attacker.global_position.direction_to(victim.global_position)
	if person:
		if not pvp():return false
		var hp: float = victim.health.current
		victim.take_hit(amount if amount>0 else 19.,direction,victim.position+Vector3.UP)
		if hp<=victim.health.current:return false
	elif victim in citylife.residents.actors:
		citylife.residents.hit(victim,attacker,amount,fatal)
		link.changed()
	elif kin_id:
		victim.assaulted(attacker,true,amount,fatal)
		link.record_hit(kin_id,attacker,victim)
	else:
		if victim.get_meta("base",100)<100:citylife.front.retaliate(attacker)
		victim.assaulted(attacker,true,amount,fatal)
		remember()
	if attacker==hero or victim==hero:threat=5.
	if link.room.hosting():link.mark_fight(attacker)
	var strength:float={"fist":.22,"knife":.28,"pipe":.48,"stomp":.56}.get(kind,clampf(amount*.005,.12,.55))
	if not person and not low:
		var meters:float={"fist":.14,"knife":.12,"pipe":.30,"blast":minf(.45,amount*.004)}.get(kind,strength*.40)
		response.push(victim,direction,meters)
	_confirm(attacker,victim,direction,strength,kind not in ["shot","blast"])
	return true


func _player_hit(shooter: Node3D, victim: Node3D, damage: float, direction: Vector3) -> void:
	if is_instance_valid(shooter) and shooter.is_in_group(&"characters"):
		_confirm(shooter,victim,direction,clampf(damage*.005,.12,.55),false)


func _confirm(actor, victim, way: Vector3, strength: float, melee_hit: bool) -> void:
	# 폭발이나 오래 날아간 탄이 엄폐물 뒤에서 맞아도 공격자에게 위치를 알리지 않는다.
	if not link.s._visible(actor, victim.global_position + Vector3.UP * 0.86):
		return
	if actor==hero:
		response.show_hit(hero,victim,camera,way,strength,melee_hit)
	elif link.room.hosting():
		link.relay.confirm(actor,victim,way,strength,melee_hit)


func melee(hand,actor,style:String) -> void:
	if hand.request(actor,targets(true),style) and link.room.hosting():
		link.effect("swing",actor.position,[link.room.avatars.find_key(actor),style,hand._low])


func swing(hand,actor,delta:float) -> void:
	var contact=hand.tick(delta,actor,targets(true))
	if contact:
		var power:float={"pipe":51.0,"knife":63.0,"stomp":60.0}.get(hand.style,0.)
		if not strike(contact,power,hand.style=="knife",actor,hand.style):return
		var cue: StringName=&"melee/punch" if hand.style=="fist" else StringName("melee/"+hand.style)
		sound.play(cue,contact.global_position)
		link.effect("hit",contact.global_position,cue)


func reset_posts() -> void:
	for wing in outposts.values():
		wing.withdraw()
		wing.queue_free()
	outposts.clear()
	withdraw()


func near_post(actor) -> bool:
	for unit in units():
		if unit.number>=0 and unit.number<100 and actor.position.distance_to(unit.camp.position)<36:return true
	return false


# 지형과 같은 순간에 순찰 경로와 추격 기억도 옮긴다. 표적과 동작, 남은 탄약은 유지한다.
func shift_city(offset:Vector3) -> void:
	for unit in units():
		if unit.number<0:continue
		unit.camp.position-=offset
		unit.camp.reset_physics_interpolation()
		var shapes:Array[CollisionShape3D]=[]
		for item in unit.camp.get_children():
			if item is CollisionShape3D:shapes.append(item)
		var at:Vector3=unit.camp.position
		unit.patrol.walkways.build(Rect2(Vector2(at.x-30,at.z-24),Vector2(60,57)),shapes,at)
		for guard in unit.guards:guard.shift_origin(offset)
	for bullet in bullets.flying:bullet.at-=offset
	_shot_fx.reset()
	impact_marks.reset()
	_base=walk.origin


func _outlying(nearest:int) -> void:
	var wanted:={}
	if link.room.hosting():
		for actor in players():
			for i in Addr.BASES.size():
				var p:Vector2=walk.origin-walk.relief.START+Vector2(actor.position.x,actor.position.z)
				if p.distance_to(Addr.center(i))<142:wanted[i]=true
	if nearest>=0:wanted[nearest]=true
	var war=citylife.front
	if war.site>=0 and war.occupation>0:
		for actor in players():
			if actor.position.distance_to(war.local(war.alarm_point))<135.:
				wanted[100+war.site]=true
				break
	if number>=0 and not wanted.has(number):withdraw()
	if number<0 and nearest>=0 and not outposts.has(nearest):
		deploy(nearest)
		if link.client():
			patrol.set_physics_process(false)
			for troop in guards:
				troop.set_physics_process(false)
				troop._model.hide()
	wanted.erase(number)
	for i in outposts.keys():
		if not wanted.has(i):
			outposts[i].withdraw()
			outposts[i].queue_free()
			outposts.erase(i)
	for i in wanted:
		if outposts.has(i):continue
		var wing=get_script().new()
		# 멀리 있는 부대는 주둔지와 순찰대만 소유한다. 총탄과 음향은 세계 전체에서 공유한다.
		for unused in [wing.guns,wing.held,wing.sound,wing.impact_marks,wing._shot_fx]:unused.free()
		wing.link=link
		wing.walk=walk
		wing.hero=hero
		wing.bullets=bullets
		wing.archive=archive
		add_child(wing)
		wing.set_physics_process(false)
		wing._shot_fx=_shot_fx
		if i>=100:
			wing.raid_patrol(i,war.local(war.alarm_point),war._last_turn)
			if link.client():
				wing.patrol.set_physics_process(false)
				for troop in wing.guards:
					troop.set_physics_process(false)
					troop._model.hide()
		else:wing.deploy(i)
		outposts[i]=wing
	for wing in outposts.values():wing.visible=wing.number==nearest or wing.number>=100
	if number>=0:
		camp.visible=number==nearest
		patrol.visible=number==nearest


# 배치한 병사에게 실내외 길찾기를 맡긴다. 보고 듣고 쏘는 판단은 guard.gd가 그대로 한다.
func _brief(soldier:Node3D) -> void:
	soldier.navigator=_navigate
	# 계단과 비탈 위의 사람도 본다. 한 층(3.24 m)보다 낮아 위아래층은 제외하고, 벽과 바닥은 시선이 가린다.
	soldier.sight_height=2.9


# passage는 이번 틱에 설 자리를 돌려준다. 참가자 화면의 병사는 방장이 보낸 자리만 따른다.
func _navigate(who:Node3D,goal:Vector3,meters:float) -> Vector3:
	if link.client():return who.position
	var next:Vector3=link.s.passage.step(who,goal,meters)
	return next


# 닫힌 건물 안에 남은 병사는 복귀할 때만 안쪽에서 문을 연다. 잠기거나 막힌 문은 그대로 두고, 밖에서는 열지 않는다.
func _release(soldier:Node3D) -> void:
	soldier.stall=0.
	soldier.way_out=Vector3.INF
	var at:Vector2=walk.origin+Vector2(soldier.position.x,soldier.position.z)
	for patch in walk.blocks.values():
		var local:Vector2=at-patch.nw
		for house in patch.entries:
			if not house.bounds.has_point(local) or not Geometry2D.is_point_in_polygon(local,house.rings[0]):continue
			var d:Dictionary=house.entry
			if link.s.book.opened.has(d.id) or not link.s.citylife.estate.status(d.id).is_empty():return
			var ground:float=walk.relief.altitude(patch.nw+d.at)
			if local.distance_to(d.at)<2.2 and absf(soldier.position.y-ground)<1.2:
				link.s.book.opened[d.id]=true
				patch.refresh_doors()
				sound.play(&"door/open",soldier.position)
				link.door_changed(d.id,true,soldier.position)
			else:
				# 위층이나 안쪽 방에 있으면 먼저 현관 안쪽까지 걸어간다.
				var inside:Vector2=patch.nw+d.at-d.out*.9-walk.origin
				soldier.way_out=Vector3(inside.x,ground,inside.y)
			return


func _watch_all() -> void:
	var sight:=preload("res://src/patrol/sight.gd")
	for unit in units():
		if unit.number<0:continue
		var home:Vector3=unit.camp.position
		for soldier:Node3D in unit.guards:
			if soldier.trauma.down():continue
			var engaged:bool=soldier.state in [soldier.State.SUSPECT,soldier.State.ALERT,soldier.State.SEARCH]
			var best:=INF
			var focus=null
			var seen:=false
			var held:=false
			for actor in players():
				if not actor.health.is_alive() or not citylife.front.enemy(soldier,actor):continue
				# 둘레를 벗어난 사람은 더 쫓지 않고 떠난 자리로 복귀한다.
				if actor.position.distance_to(home)>LEASH:continue
				var d:float=actor.position.distance_to(soldier.position)
				if d>150:continue
				var visible_now:bool=sight.is_clear(soldier.get_world_3d().direct_space_state,soldier.eye(),actor.position+Vector3.UP*actor.height*.75)
				if visible_now and soldier.target==actor and soldier.state==soldier.State.ALERT:
					focus=actor
					seen=true
					break
				if not visible_now:d+=160.
				if soldier.target==actor:
					d-=.7
					held=engaged
				if d<best:
					focus=actor
					seen=visible_now
					best=d
			# 쫓거나 수색하는 동안에는 다른 사람이 보일 때만 대상을 바꾼다. 바꾸면 마지막 목격 지점을 잊는다.
			if held and not seen:focus=soldier.target
			if soldier.target!=focus:
				soldier.stand_down()
				soldier.target=focus
			if focus and soldier.state==soldier.State.ALERT and link.room.hosting():
				link.mark_fight(focus)


func advance(delta: float, gear, blocked: bool) -> void:
	if _base!=walk.origin:
		_base=walk.origin
		reset_posts()
		clear_shots()
	var nearest := -1
	for i in Addr.BASES.size():
		if walk.at().distance_to(walk.relief.START+Addr.center(i))<142:nearest=i
	_outlying(nearest)
	if nearest>=0:
		var active=self if number==nearest else outposts[nearest]
		var from:Vector3=hero.position+Vector3.UP-active.camp.position
		var ray:Vector3=camera.global_position-active.camp.position-from
		var point:Vector3=from+ray*((3.17-from.y)/maxf(.1,ray.y))
		active.gate.visible=absf(point.x)>5.2 or absf(point.z-22)>1.78
	if link.client():
		threat=.35 if link.room.in_combat(link.room.multiplayer.get_unique_id()) else 0.
		return
	response.advance(delta,self)
	_watch_all()
	for wing in outposts.values():
		if wing.number<100:continue
		for troop in wing.guards:
			# 경로를 벗어난 병사의 높이는 passage가 정한다. 지형에 맞추면 위층과 계단에서 떨어진다.
			if troop._strayed or troop.trauma.down():continue
			troop.position.y=walk.relief.altitude(walk.origin+Vector2(troop.position.x,troop.position.z))+.04
	guns.advance(delta)
	threat=maxf(0,threat-delta)
	for guard in soldiers():
		if guard.target==hero and guard.state==guard.State.ALERT and not guard.trauma.down():threat=3
		if guard.state==guard.State.RETURN and guard.stall>guard.STALL_TIME and not guard.trauma.down():_release(guard)
	if not blocked and hero.health.is_alive() and not hero.driving:
		if stomp:melee(fists,hero,"stomp")
		elif gear.weapon in gear.GUNS:
			if primary or (trigger and gear.weapon=="rifle"):guns.shoot(hero,gear,held)
		elif primary:melee(fists,hero,gear.weapon)
	swing(fists,hero,delta)
	primary=false
	stomp=false


# 외부군은 피격지의 열린 도로를 따라 진입한다. 전선이 사라질 때까지 부상 상태를 유지한다.
func raid_patrol(index:int,at:Vector3,turn:int) -> void:
	number=index
	camp=Fixtures.new()
	add_child(camp)
	camp.position=at
	patrol=Patrol.new()
	patrol.orders=Patrol.Orders.ATTACK
	var center:=Vector2(at.x,at.z)
	var empty:Array[CollisionShape3D]=[]
	patrol.walkways.build(Rect2(center-Vector2(30,24),Vector2(60,57)),empty,at)
	patrol.setup(bullets,[])
	var space:=get_world_3d().direct_space_state
	var longest:=0.
	var axis:=Vector2.DOWN
	for i in 16:
		var dir:=Vector2.RIGHT.rotated(i*TAU/16.)
		var span:=0.
		for j in range(1,21):
			var pos:=center+dir*j
			var h:float=walk.relief.altitude(walk.origin+pos)
			if absf(h-at.y)>1.15:break
			var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP,Vector3(pos.x,h+1.,pos.y),1)
			if not space.intersect_ray(ray).is_empty():break
			span=j
		if span>longest:
			longest=span
			axis=dir
	for i in 2:
		var path:=[{"at":axis*maxf(.6,longest-i*2.8),"looks":[180.,-40.],"hold":.48},
			{"at":axis*(.35+i*1.45),"looks":[80.,-70.],"hold":1.8}]
		if i==0:
			patrol._indoor_route=path
			add_child(patrol)
			patrol.guards[0].route_origin=at
			patrol.guards[0].reset()
		else:
			var other=GuardScene.instantiate()
			other.route_origin=at
			other.route=path
			other.head_start=0.
			patrol.add_guard(other)
		var troop=patrol.guards[i]
		_brief(troop)
		troop.follows_ground=true
		guards.append(troop)
		var uid:="raid%d-%d-%d"%[turn,index,i]
		troop.set_meta("identity",uid)
		troop.set_meta("base",index)
		troop.observer=hero
		if archive.has(uid):
			troop.trauma.restore(archive[uid].health)
			if troop.trauma.down():
				troop.position=at+archive[uid].offset
				troop._collapse()
	_connect_patrol()
