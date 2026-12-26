extends RefCounted
## 백운시의 응급처치, 업기와 공동 수면. 혼자이거나 방장일 때 판정하고 참가자는 snapshot()의 결과를 따라간다.
## 약품은 돕는 사람의 가방에서 쓰고, 상처는 다친 사람의 기록에서 낫는다.
const Sight := preload("res://src/patrol/sight.gd")
const Medicine := preload("res://src/neighborhood/medicine.gd")
## 방의 요청 목록에 그대로 더하는 이름. carry와 sleep은 같은 이름으로 되돌린다.
const OPS: Array[String] = ["sleep","carry","assist","treat","escort","stay"]

enum Need { BLEEDING=1, INFECTED=2, LAME=4, WEAK=8, ACHING=16, FRAIL=32 }
const SIGNS := {Need.BLEEDING:"출혈",Need.INFECTED:"감염",Need.LAME:"다리 부상",Need.WEAK:"중상",Need.ACHING:"통증",Need.FRAIL:"부축 필요"}
const CARE := {"bandage":"붕대","disinfectant":"소독약","splint":"부목","painkiller":"진통제","medkit":"구급상자"}
## 급한 순서와 쓸 물건. 피가 나는 동안에는 지혈만 한다.
const TRIAGE := [[Need.BLEEDING,["bandage","medkit"]],[Need.WEAK,["medkit"]],[Need.INFECTED,["disinfectant","medkit"]],
	[Need.LAME,["splint"]],[Need.ACHING,["painkiller"]]]
## 붕대로 돌아오는 체력. 가방에서 직접 감을 때(stock.gd)와 같다.
const DRESSING := 8.0

## 손이 닿는 수평 거리와 높이 차이 (m). 경사 30도인 계단에서 앞뒤로 선 사람도 닿는다.
const REACH := 1.9
const RISE := 1.15
## 내려놓을 자리를 찾는 방향 (도). 업은 사람의 옆, 뒤, 앞 순서이고 계단의 난간을 피하도록 촘촘히 본다.
const TURNS := [90,-90,180,0,135,-135,45,-45,157,-157,22,-22,112,-112,67,-67]

## 한 번 자는 시간(초)과 1초마다 풀리는 피로. 모두 자면 세계 시각이 FAST배로 흐른다.
const NIGHT := 60.0
const REST := 0.012
const FAST := 8.0
## 목마름이나 허기가 이만큼 심하면 자지 못한다.
const CRAVING := 0.95
## 곁에서 누가 공격받으면 함께 깨는 거리 (m). 총성과 폭발은 다른 인물이 듣는 거리와 같다.
const ALARM := 14.0
const GUNSHOT := 28.0
const BLAST := 38.0
## 공습 경보가 들리는 거리 (m). 떨어지기까지 5초뿐이라 경보가 울리면 바로 깨운다.
const SIREN := 145.0
var s
var _pace := 1.0
## 참가자가 받은 각 인물의 Need. 남의 소지품과 기록은 보내지 않는다.
var _needs := {}


## field와 link를 준비한 뒤에 부른다.
func setup(survival) -> void:
	s=survival
	s.field.bullets.fired.connect(func(at: Vector3,_way: Vector3,_who) -> void:_noise(at,GUNSHOT,"총성에 깼다."))
	s.field.guns.detonated.connect(func(at: Vector3) -> void:_noise(at,BLAST,"폭발음에 깼다."))


func advance(delta: float) -> void:
	_haul()
	if not s.link.client():_slumber(delta)


## 세계 시각에만 곱한다. 자는 사람의 허기와 치유는 _recover()가 같은 배수로 채운다.
func time_scale() -> float:
	return _pace


func report(peer: int) -> String:
	var people := _people()
	var body=people.get(peer)
	if body==null or not body.health.is_alive():return ""
	if body.faint>0.:return "의식을 되찾는 중"
	if body.carried_by:return "동료에게 업힘"
	if body.passenger:return "부상자를 업음   ·   달릴 수 없음"
	var living := 0
	var sleeping := 0
	for id: int in people:
		if not people[id].health.is_alive():continue
		living+=1
		if people[id].sleep_left>0.:sleeping+=1
	if body.sleep_left>0.:
		if _pace>1.:return "수면 %d초 남음   ·   시간 ×%d"%[ceili(body.sleep_left),roundi(_pace)]
		return "수면 %d/%d명   ·   모두 잠들면 시간이 빨라짐"%[sleeping,living]
	var lines := PackedStringArray()
	var near := _closest(peer,func(other: int) -> bool:return _need(other)!=0)
	if near:
		var need := _need(near)
		var signs := PackedStringArray()
		for bit: int in SIGNS:
			if (need&bit)!=0:signs.append(SIGNS[bit])
		lines.append("가까운 동료   "+", ".join(signs))
	elif people.size()>1:lines.append("손이 닿는 곳에 다친 동료가 없다.")
	if sleeping>0:lines.append("동료 %d명 수면 중"%sleeping)
	# 잘 수 없으면 choices()에서 빠지므로 까닭을 여기서 알린다.
	var why := _bed(peer)
	if why.is_empty():why=_unrest(peer)
	if why.is_empty():why="모두 잠들면 시간이 빨라진다." if people.size()>1 else "잠들면 시간이 빨라진다."
	lines.append(why)
	return "\n".join(lines)


## 지금 할 수 있는 일만 담는다. 참가자의 목록은 안내일 뿐이고 방장이 act()에서 다시 판정한다.
func choices(peer: int) -> Dictionary:
	var people := _people()
	var body=people.get(peer)
	if body==null or not body.health.is_alive() or body.driving or body.faint>0.:return {}
	if body.carried_by:return {"carry":"등에서 내리기"}
	if body.passenger:return {"carry":"부상자 내려놓기"}
	if body.sleep_left>0.:return {"sleep":"일어나기"}
	var result := {}
	var slot:int=s.link.owner if peer==1 or s.link.client() else s.link.guests[peer].owner
	if s.family.near(slot,body):
		if s.family.following(slot):result.stay="가족에게 여기서 기다리기 요청"
		else:result.escort="가족과 함께 이동"
	var patient := _treatable(peer)
	if patient:result["assist"]="동료 응급처치   ·   %s"%CARE[_remedy(peer,patient)]
	if (_need(peer)&Need.FRAIL)==0 and _liftable(peer):result["carry"]="부상자 업기"
	var own := _remedy(peer,peer)
	if not own.is_empty():result["treat"]="내 상처 치료   ·   %s"%CARE[own]
	if _bed(peer).is_empty() and _unrest(peer).is_empty():result["sleep"]="함께 자기" if people.size()>1 else "잠자기"
	return result


func act(op: String, peer: int) -> String:
	if s.link.client() or not op in OPS:return ""
	var body=_people().get(peer)
	if body==null or not body.health.is_alive() or body.driving:return ""
	if body.faint>0.:return "의식을 되찾는 중이다."
	if body.sleep_left>0. and op!="sleep":return "먼저 일어나야 한다."
	if body.carried_by and op!="carry":return "먼저 등에서 내려야 한다."
	if body.passenger and op!="carry":return "먼저 부상자를 내려놓아야 한다."
	match op:
		"escort","stay":
			var slot:int=1 if peer==1 else s.link.guests[peer].owner
			return s.family.command(slot,body,op=="escort")
		"sleep":return _sleep(peer,body)
		"carry":return _carry(peer,body)
		"assist":
			var patient := _treatable(peer)
			if patient:return _give(peer,patient)
			var hurt := _closest(peer,func(other: int) -> bool:return _need(other)!=0)
			return "동료에게 맞는 약품이 없다." if hurt else "가까이에 다친 동료가 없다."
		"treat":
			if not _remedy(peer,peer).is_empty():return _give(peer,peer)
			return "상처에 맞는 약품이 없다." if _need(peer) else "치료할 상처가 없다."
	return ""


## 위치는 지도 원점과 무관한 공통 좌표로 보낸다. 내려선 자리를 참가자가 바로 맞추는 데 쓴다.
func snapshot() -> Dictionary:
	var people := _people()
	var rows := {}
	for id: int in people:
		var body=people[id]
		rows[id]=[body.sleep_left,body.carried_by,body.passenger,body.faint,body.position+s.link.room.wire_origin,_need(id)]
	return {"pace":_pace,"people":rows}


func receive(data: Dictionary) -> void:
	if not s.link.client():return
	var room=s.link.room
	var rows: Dictionary = data.get("people",{})
	_pace=data.get("pace",1.)
	for id: int in rows:
		var body=room.avatars.get(id)
		if body==null:continue
		var row: Array = rows[id]
		var landed: bool = body.carried_by!=0 and row[1]==0
		body.sleep_left=row[0]
		body.carried_by=row[1]
		body.passenger=row[2]
		body.faint=row[3]
		_needs[id]=row[5]
		if landed and body==s.hero:
			body.position=row[4]-room.wire_origin
			body.velocity=Vector3.ZERO
			body.reset_physics_interpolation()
			room._sent.clear()


func reset() -> void:
	for body in _people().values():
		if not is_instance_valid(body):continue
		if body.carried_by:_release(body)
		body.passenger=0
		body.sleep_left=0.
	_needs.clear()
	_pace=1.


func remove(peer: int) -> void:
	var people := _people()
	for id: int in people:
		var body=people[id]
		if not is_instance_valid(body):continue
		if body.carried_by and (id==peer or body.carried_by==peer):_release(body)
		if id==peer or body.passenger==peer:body.passenger=0
		if id==peer:body.sleep_left=0.
	_needs.erase(peer)
	_pace=1.


# ── 인물과 기록 ──


func _people() -> Dictionary:
	return s.link.room.avatars


## 참가자의 기기에는 자기 기록만 있다. 남의 것을 물으면 null이다.
func _stock(peer: int) -> Variant:
	if _people().get(peer)==s.hero:return s.storage
	return s.link.guests[peer].stock if s.link.guests.has(peer) else null


func _house(peer: int) -> Variant:
	if _people().get(peer)==s.hero:return s.current
	return s.link.guests[peer].interior.inside if s.link.guests.has(peer) else null


func _need(peer: int) -> int:
	if s.link.client():
		var heard: int = _needs.get(peer,0)
		return heard
	var body=_people().get(peer)
	var stock=_stock(peer)
	if body==null or stock==null or not body.health.is_alive():return 0
	var life: Dictionary = stock.life
	var medical: Dictionary = life.get("medical",{})
	var splinted: bool = medical.get("splint",0.)>0.
	var numbed: bool = medical.get("analgesia",0.)>0.
	var bits := 0
	if life.bleeding:bits|=Need.BLEEDING
	# 이보다 가벼운 감염은 저절로 낫는다.
	if medical.get("infection",0.)>=Medicine.LATENT:bits|=Need.INFECTED
	if not splinted and (body.fracture or body.limp>.5):bits|=Need.LAME
	if body.health.current<=60.:bits|=Need.WEAK
	if not numbed and body.pain>.3:bits|=Need.ACHING
	if body.health.current<=35. or body.limp>=.55 or body.fracture or body.faint>0.:bits|=Need.FRAIL
	return bits


## 벽 너머나 다른 층을 빼고 손이 닿는 가장 가까운 동료. 없으면 0이다.
func _closest(peer: int, fits: Callable) -> int:
	var people := _people()
	var me=people[peer]
	var space: PhysicsDirectSpaceState3D = me.get_world_3d().direct_space_state
	var best := REACH
	var found := 0
	for id: int in people:
		var other=people[id]
		if id==peer or other.driving or not other.health.is_alive():continue
		var gap: Vector3 = other.position-me.position
		var flat := Vector2(gap.x,gap.z).length()
		if flat>=best or absf(gap.y)>RISE or not fits.call(id):continue
		if not Sight.is_clear(space,me.position+Vector3.UP,other.position+Vector3.UP):continue
		best=flat
		found=id
	return found


func _tell(peer: int, text: String) -> void:
	if _people().get(peer)==s.hero:s.note(text)
	else:s.link.relay.publish(peer,text,true)


func _rustle(at: Vector3) -> void:
	s.field.sound.play(&"field/cloth",at)
	s.link.effect("hit",at,&"field/cloth")


# ── 응급처치 ──


## helper의 소지품으로 patient에게 지금 쓸 물건. 없으면 빈 문자열이다.
func _remedy(helper: int, patient: int) -> String:
	var stock=_stock(helper)
	if stock==null:return ""
	var need := _need(patient)
	for row: Array in TRIAGE:
		if (need&row[0])==0:continue
		for item: String in row[1]:
			var count: int = stock.life.bandage if item=="bandage" else stock.gear.bag.get(item,0)
			if count>0:return item
		if row[0]==Need.BLEEDING:return ""
	return ""


func _treatable(peer: int) -> int:
	return _closest(peer,func(other: int) -> bool:return not _remedy(peer,other).is_empty())


func _give(peer: int, patient: int) -> String:
	var item := _remedy(peer,patient)
	var body=_people()[patient]
	var bag=_stock(peer)
	var life: Dictionary = _stock(patient).life
	var result := ""
	if item=="bandage":
		var supplies: Dictionary = bag.life
		supplies.bandage-=1
		life.bleeding=false
		Medicine.Wounds.treat(life,item)
		body.health.current=minf(body.health.current+DRESSING,body.health.maximum)
		result="붕대 사용   지혈했다."
	else:
		result=Medicine.use(body,life,bag.gear,item)
	body.bleeding=life.bleeding
	_rustle(body.position)
	if patient!=peer:_tell(patient,"동료의 응급처치   ·   "+result)
	return result


# ── 업기와 내리기 ──


func _liftable(peer: int) -> int:
	var people := _people()
	return _closest(peer,func(other: int) -> bool:
		return (_need(other)&Need.FRAIL)!=0 and not people[other].carried_by and not people[other].passenger)


func _carry(peer: int, body) -> String:
	var people := _people()
	if body.carried_by:
		var helper=people.get(body.carried_by)
		if helper!=null and not _lower(helper,body):return "내려설 자리가 없다."
		_unlink(body)
		_rustle(body.position)
		return "등에서 내렸다."
	if body.passenger:
		var patient=people.get(body.passenger)
		if patient!=null:
			if not _lower(body,patient):return "내려놓을 자리가 없다."
			_unlink(patient)
		body.passenger=0
		_rustle(body.position)
		return "부상자를 내려놓았다."
	if (_need(peer)&Need.FRAIL)!=0:return "내 부상이 심해 업을 수 없다."
	var found := _liftable(peer)
	if not found:return "가까이에 업을 부상자가 없다."
	var lifted=people[found]
	lifted.sleep_left=0.
	lifted.carried_by=peer
	lifted.position=body.position
	body.passenger=found
	_rustle(body.position)
	_tell(found,"동료에게 업혔다   ·   스스로 내릴 수 있다")
	return "부상자를 업었다."


## 업힌 사람을 업은 사람의 자리에 맞춘다. 계단과 문턱에서 따로 걸리거나 밀리지 않는다.
func _haul() -> void:
	var people := _people()
	var following: bool = s.link.client()
	for id: int in people:
		var body=people[id]
		if not following and body.passenger and (not people.has(body.passenger) or people[body.passenger].carried_by!=id):body.passenger=0
		if not body.carried_by:continue
		var helper=people.get(body.carried_by)
		if following:
			if helper==null:continue
		elif helper==null or helper.passenger!=id or helper.driving or helper.faint>0. or not helper.health.is_alive() or body.driving or not body.health.is_alive():
			_release(body)
			continue
		body.position=helper.position
		body.rotation.y=helper.rotation.y
		body.velocity=Vector3.ZERO
		if not following:continue
		# 방이 지난 위치로 되돌리거나 늦춰 재생하면 업은 사람과 떨어져 보인다.
		if body==s.hero:s.link.room._sent.clear()
		elif s.link.room._tracks.has(id):s.link.room._tracks[id].clear()


## 벽, 바닥, 몸이 들어갈 틈을 차례로 확인하고 patient를 helper 곁에 세운다. 맞는 자리가 없으면 옮기지 않는다.
func _lower(helper, patient) -> bool:
	var space: PhysicsDirectSpaceState3D = helper.get_world_3d().direct_space_state
	var shape: CollisionShape3D = patient.get_node("Shape")
	var capsule: CapsuleShape3D = shape.shape
	var probe := PhysicsShapeQueryParameters3D.new()
	probe.shape=capsule
	probe.collision_mask=3
	probe.exclude=[patient.get_rid()]
	var base: Vector3 = helper.position
	var ahead: Vector3 = -helper.global_basis.z
	for distance: float in [.86,.7]:
		for turn: int in TURNS:
			var end := base+ahead.rotated(Vector3.UP,deg_to_rad(turn))*distance
			var ray := PhysicsRayQueryParameters3D.create(base+Vector3.UP*.82,end+Vector3.UP*.82,1)
			if not space.intersect_ray(ray).is_empty():continue
			# 계단에서는 한 걸음에 0.5m쯤 오르내린다. 이보다 깊으면 뚫린 계단실이나 낭떠러지다.
			ray.from=end+Vector3.UP*.6
			ray.to=end+Vector3.DOWN*.6
			var ground := space.intersect_ray(ray)
			if ground.is_empty() or ground.normal.y<.8:continue
			# 경사면에서는 둥근 발끝이 파묻히지 않을 만큼 더 띄운다.
			var lift: float = capsule.radius*(1./ground.normal.y-1.)+.03
			var spot: Vector3 = ground.position+Vector3.UP*lift
			probe.transform=Transform3D(Basis.IDENTITY,spot+shape.position)
			if not space.intersect_shape(probe,1).is_empty():continue
			patient.position=spot
			patient.reset_physics_interpolation()
			return true
	return false


func _unlink(patient) -> void:
	var helper=_people().get(patient.carried_by)
	if is_instance_valid(helper):helper.passenger=0
	patient.carried_by=0
	patient.velocity=Vector3.ZERO


## 업은 사람이 쓰러지거나 떠났을 때. 옆에 자리가 없으면 업은 사람이 서 있던 곳에 남긴다.
func _release(patient) -> void:
	var helper=_people().get(patient.carried_by)
	if not s.link.client() and is_instance_valid(helper) and helper.is_inside_tree() and patient.is_inside_tree() and patient.health.is_alive():
		_lower(helper,patient)
	_unlink(patient)


# ── 공동 수면 ──


func _sleep(peer: int, body) -> String:
	if body.sleep_left>0.:
		body.sleep_left=0.
		_pace=1.
		return "잠에서 깼다."
	var why := _bed(peer)
	if why.is_empty() and body.velocity.length()>.15:why="멈춰 서야 잘 수 있다."
	if why.is_empty():why=_unrest(peer)
	if not why.is_empty():return why
	body.sleep_left=NIGHT
	return "잠들었다   ·   움직이면 일어난다"


## 누울 수 없는 자리면 그 까닭을, 괜찮으면 빈 문자열을 돌려준다.
func _bed(peer: int) -> String:
	var house=_house(peer)
	if not is_instance_valid(house) or not house.is_inside_tree() or house.is_roof():return "건물 안에서만 잘 수 있다."
	var at: Vector3 = house.to_local(_people()[peer].position)
	var flat := Vector2(at.x,at.z)
	if not house.inside(flat):return "건물 안에서만 잘 수 있다."
	if house.hall.count>1 and house.hall.box.grow(.3).has_point(flat):return "계단에서는 잘 수 없다."
	return ""


## 잠들지 못하는 까닭. 자는 동안 생기면 같은 까닭으로 깬다.
func _unrest(peer: int) -> String:
	var people := _people()
	var stock=_stock(peer)
	if stock==null:return "지금은 잘 수 없다."
	var at: Vector3 = people[peer].position
	var war=s.citylife.front
	if war.incoming>=0 and at.distance_to(war.local(war.alarm_point))<SIREN:return "공습 경보가 울려 잘 수 없다."
	for id: int in people:
		if _danger(id) and people[id].position.distance_to(at)<ALARM:return "위험이 가까워 잘 수 없다."
	var life: Dictionary = stock.life
	if life.bleeding:return "지혈하기 전에는 잘 수 없다."
	if life.thirst>=CRAVING:return "목이 말라 잘 수 없다."
	if life.hunger>=CRAVING:return "배가 고파 잘 수 없다."
	if life.get("medical",{}).get("infection",0.)>=Medicine.SEVERE:return "열이 심해 잘 수 없다."
	return ""


## 혼자일 때는 방의 전투 표시가 없으므로 주인공의 교전 시간도 본다.
func _danger(peer: int) -> bool:
	return s.link.room.in_combat(peer) or (_people()[peer]==s.hero and s.field.threat>0.)


## 다시 태어나기를 기다리는 사람은 빼고, 살아 있는 사람이 모두 자야 시간이 빨라진다.
func _slumber(delta: float) -> void:
	var people := _people()
	var living := 0
	var asleep: Array[int] = []
	for id: int in people:
		var body=people[id]
		if not body.health.is_alive():continue
		living+=1
		if body.sleep_left<=0.:continue
		var why := _unrest(id)
		if why.is_empty():asleep.append(id)
		else:_wake(id,"잠에서 깼다   ·   "+why)
	var pace := FAST if living>0 and asleep.size()==living else 1.
	_pace=pace
	for id in asleep:_recover(id,delta,pace)


## 평소 속도의 허기와 상처는 stock.tick()이 이미 처리한다. 여기서는 빨라져 더 흐른 시간만 보탠다.
func _recover(peer: int, delta: float, pace: float) -> void:
	var body=_people()[peer]
	var stock=_stock(peer)
	var life: Dictionary = stock.life
	var span := minf(body.sleep_left,delta*pace)
	var extra := span-delta
	life.fatigue=maxf(0.,life.fatigue-span*REST)
	if extra>0.:
		var loss: float = stock.district.needs(extra,false,false,1.)
		Medicine.tick(body,life,extra)
		body.rest_injury(extra)
		if loss>0.:body.health.apply(loss,Vector3.ZERO,false)
	if not body.health.is_alive():return
	body.sleep_left-=span
	if body.sleep_left<=0.:
		body.restore_stamina()
		_wake(peer,"개운하게 일어났다.")


func _wake(peer: int, text: String) -> void:
	_people()[peer].sleep_left=0.
	_pace=1.
	_tell(peer,text)


func _noise(at: Vector3, radius: float, text: String) -> void:
	if s.link.client():return
	var people := _people()
	for id: int in people:
		if people[id].sleep_left>0. and people[id].position.distance_to(at)<radius:_wake(id,text)
