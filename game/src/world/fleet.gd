extends Node3D
## 운전자도 기존 조작 의도를 보낸다. 위치, 연료, 트렁크, 충돌 피해는 방장에서만 바꾼다.
const Region := preload("res://src/world/region.gd")
const Car := preload("res://src/world/road_car.gd")
const COUNT := 11
const FULL := 6500.0
const ANGLE := -PI/2
# 벽 옆에서 네 명이 연달아 내려도 차체 중앙으로 돌아오지 않게 문 옆과 모서리를 차례로 검사한다.
const EXITS := [
	Vector3(-1.68,0,0), Vector3(1.68,0,0), Vector3(0,0,2.78), Vector3(0,0,-2.78),
	Vector3(-1.68,0,1.32), Vector3(1.68,0,1.32), Vector3(-1.68,0,-1.32), Vector3(1.68,0,-1.32),
	Vector3(-1.12,0,2.78), Vector3(1.12,0,2.78), Vector3(-1.12,0,-2.78), Vector3(1.12,0,-2.78),
]
var field
var motors := {}
var drivers := {}
var riders:={} # 참가자 번호 → 동승한 차량 번호
var speeds := {}
var clock := 0.0
var _hull := BoxShape3D.new()
var _person := SphereShape3D.new()
var _sound: AudioStreamWAV
var _audio := {}

static func initial() -> Array:
	var rows := []
	for i in COUNT:
		var p := Vector2(51,43.32) if i==0 else Region.center(i-1)+Vector2(-25,3.1)
		rows.append({"p":p,"yaw":ANGLE,"fuel":FULL,"hp":100.0})
	return rows

static func road(p:Vector2) -> bool:
	return Rect2(43,38,240,8).has_point(p) or Region.DISTRICTS.has_point(p)

static func valid(rows:Variant) -> bool:
	if not rows is Array or rows.size()!=COUNT: return false
	for row in rows:
		if not row is Dictionary or not row.get("p") is Vector2 or not row.p.is_finite() or not road(row.p):
			return false
		for key in ["yaw","hp","fuel"]:
			if not row.get(key) is float or not is_finite(row[key]): return false
		if row.hp<0 or row.hp>100 or row.fuel<0 or row.fuel>FULL: return false
	return true

func setup(owner_field) -> void:
	field = owner_field
	_hull.size = Vector3(1.83,1.1,4.0)
	_person.radius = .38

func _world():
	return field.main.building.district

func _pos(row:Dictionary) -> Vector3:
	return Vector3(row.p.x,0,row.p.y)

func _body(id:int):
	return field.hero if id==1 and not field.shared.client() else field.main.room.avatars.get(id)

func driven(who) -> int:
	if who == null: return -1
	for i in drivers:
		if _body(drivers[i])==who: return i
	for key:int in riders:
		if _body(key)==who:return riders[key]
	return -1

func _engine() -> AudioStreamWAV:
	if _sound==null: _sound=make_engine()
	return _sound

static func make_engine() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(44100)
	# 4기통 연소의 반복, 배기 저음과 가벼운 흡기 소리. 양 끝은 같은 위상으로 잇는다.
	var rng := RandomNumberGenerator.new()
	rng.seed = 8101
	for n in 22050:
		var t := TAU * n / 22050.0
		var crank := 36*t+.11*sin(6*t)
		var pulse := .45*sin(crank)+.2*sin(2*crank+.45)+.105*sin(3*crank)+.052*sin(5*crank)
		var air := rng.randf_range(-.032,.032)*(.65+.3*sin(crank))
		data.encode_s16(n*2,int(18500*(pulse*(.94+.06*sin(t*9))+air)))
	var _sound:=AudioStreamWAV.new()
	_sound.format=AudioStreamWAV.FORMAT_16_BITS
	_sound.mix_rate=22050
	_sound.data=data
	_sound.loop_mode=AudioStreamWAV.LOOP_FORWARD
	_sound.loop_end=22050
	return _sound

func _free(who, p:Vector3, yaw:float, leaving:=false) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _person if leaving else _hull
	q.transform = Transform3D(Basis(Vector3.UP,yaw),p+Vector3.UP*.79)
	q.collision_mask = 3
	q.exclude=_ignored(who)
	return get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

func _ignored(who)->Array[RID]:
	var ignored:Array[RID]=[who.get_rid()]
	var car:=driven(who)
	if car>=0:
		for peer:int in riders:
			var occupant=_body(peer)
			if riders[peer]==car and is_instance_valid(occupant):ignored.append(occupant.get_rid())
		var driver=_body(drivers[car])
		if is_instance_valid(driver):ignored.append(driver.get_rid())
	return ignored

func nearby(actor) -> Dictionary:
	var car := driven(actor)
	if car>=0: return {"id":"park","index":car,"title":"하차"}
	if actor.position.x<38.0 or actor.position.y>.65: return {}
	var rows:Array = _world().cars
	for i in motors:
		if drivers.has(i) and (absf(speeds.get(i,0.0))>1.0 or riders.values().count(i)>=3):continue
		var row:Dictionary=rows[i]
		var rel:Vector3=Basis(Vector3.UP,-row.yaw)*(actor.position-_pos(row))
		var key:="trunk_%d"%i
		if not drivers.has(i) and rel.z>1.9 and rel.z<3.5 and absf(rel.x)<1.36 and field.remaining(key):
			return {"id":"trunk","index":i,"title":"트렁크 수색"}
		if absf(rel.z)<1.74 and absf(rel.x)<2.18:
			if drivers.has(i) and row.fuel>0 and row.hp>0:return {"id":"ride","index":i,"title":"동승"}
			return {"id":"drive","index":i,"title":"부품으로 정비" if row.fuel<=0 or row.hp<=0 else "차량 탑승"}
	return {}

func interact(actor,gear,life:Dictionary,source:Dictionary) -> String:
	if source!=nearby(actor): return ""
	var i:int=source.index
	var world = _world()
	var row:Dictionary=world.cars[i]
	if source.id=="park":
		if absf(speeds.get(i,0.0))>1.0: return "멈춘 뒤 하차"
		return "" if park(actor) else "문 옆 공간이 좁다."
	if source.id=="trunk":
		var key:="trunk_%d"%i
		if not world.caches.has(key):
			world.caches[key]={"bag":{"pack":1,"disinfectant":1,"painkiller":1}}
			life.water+=2
			life.parts+=1
		field.cue(&"field/latch",actor.position)
		return gear.recover(world.caches[key])
	if field.guns.reloads.has(actor): return "장전 중"
	if actor.passenger or actor.incapacity():return "먼저 부상자를 내려놓자."
	var id:int=1 if actor==field.hero else field.main.room.avatars.find_key(actor)
	if source.id=="ride":
		riders[id]=i
		_seat(actor,row)
		return "동승 중     E   하차"
	if row.hp<=0 or row.fuel<=0:
		if life.parts<1: return "정비 부품 1개 필요"
		life.parts-=1
		row.hp=100.0
		row.fuel=FULL
		field.cue(&"field/tools",actor.position)
		return "정비 완료"
	drivers[i]=id
	speeds[i]=0.0
	motors[i].collision(false)
	_seat(actor,row)
	return "W S   전진·후진     A D   핸들     E   하차"

func _seat(actor,row:Dictionary)->void:
	actor.driving=true
	actor.velocity=Vector3.ZERO
	actor.position=_pos(row)
	actor.rotation.y=row.yaw
	actor.get_node("Model").hide()
	field.cue(&"field/latch",actor.position)

func park(actor,force:=false) -> bool:
	var i:=driven(actor)
	if i<0: return false
	var row:Dictionary=_world().cars[i]
	var side:=Vector3.INF
	for v:Vector3 in EXITS:
		var to:=_pos(row)+Basis(Vector3.UP,row.yaw)*v
		if not road(Vector2(to.x,to.z)): continue
		var blocked:=false
		for body in field.main.room.avatars.values():
			if body!=actor and not body.driving and body.position.distance_to(to)<.72:blocked=true
		if blocked:continue
		var ray:=PhysicsRayQueryParameters3D.create(_pos(row)+Vector3.UP,to+Vector3.UP,3,_ignored(actor))
		if _free(actor,to,0,true) and get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			side=to
			break
	if not side.is_finite() and not force: return false
	if side.is_finite(): actor.position=side
	actor.velocity=Vector3.ZERO
	actor.driving=false
	actor.get_node("Model").show()
	if _body(drivers[i])==actor:
		drivers.erase(i)
		speeds.erase(i)
		for peer:int in riders.keys():
			if riders[peer]!=i:continue
			riders.erase(peer)
			var next=_body(peer)
			if not is_instance_valid(next):continue
			drivers[i]=peer
			speeds[i]=0.0
			if next==field.hero:field.say("운전석으로 이동했다.")
			break
		if not drivers.has(i) and motors.has(i): motors[i].collision(true)
	else:
		riders.erase(1 if actor==field.hero else field.main.room.avatars.find_key(actor))
	if not force: field.cue(&"field/latch",actor.position)
	return true

func park_all() -> void:
	for id in riders.keys():
		var passenger=_body(id)
		if is_instance_valid(passenger):park(passenger,true)
	riders.clear()
	for i in drivers.keys():
		var who=_body(drivers[i])
		if is_instance_valid(who): park(who,true)
	drivers.clear()
	speeds.clear()

func _drive(i:int,delta:float,pulse:bool) -> void:
	var who=_body(drivers[i])
	if not is_instance_valid(who):
		drivers.erase(i)
		return
	if not who.health.is_alive():
		park(who,true)
		return
	var row:Dictionary=_world().cars[i]
	var intent:Vector3=who.move_direction
	var speed:float=speeds[i]
	var gas:float=-intent.z if row.hp>0 and row.fuel>0 else 0.0
	var desired:=gas*(17.5 if gas>0 else 5.5)
	speed=move_toward(speed,desired,delta*(12 if gas*speed<0 else 6.5))
	var yaw:=wrapf(float(row.yaw)-intent.x*clampf(speed*.25,-1,1)*delta*1.72,-PI,PI)
	var heading:=Vector3.FORWARD.rotated(Vector3.UP,yaw)
	var to:=_pos(row)+heading*speed*delta
	var p:=Vector2(to.x,to.z)
	if absf(speed)>.001 and (not road(p) or not _free(who,to,yaw)):
		if absf(speed)>4:
			var impulse:=absf(speed)
			row.hp=maxf(0.0,row.hp-impulse*2.5)
			field.cue(&"field/tools",who.position,1.0)
			if impulse>9.0:
				who.health.apply(impulse*.62,heading)
				for peer:int in riders:
					if riders[peer]==i and is_instance_valid(_body(peer)):_body(peer).health.apply(impulse*.62,heading)
			if who==field.hero: field.main._camera.jolt(heading,minf(.55,impulse*.035))
			who.disturbance.emit(who.position,26.0)
		speed=0.0
	else:
		row.yaw=yaw
		row.p=p
		row.fuel=maxf(0.0,row.fuel-absf(speed)*delta)
		who.position=to
		who.rotation.y=yaw
	speeds[i]=speed
	if pulse:
		var radius:=9.0+absf(speed)
		who.disturbance.emit(who.position,radius)
		for squad in field.watch.squads:
			if squad.visible: squad._on_footstep(who.position,radius)

func update(actors:Array,delta:float) -> void:
	clock+=delta
	var pulse:=clock>.45
	if pulse: clock=0.0
	if not field.shared.client():
		for i in drivers.keys(): _drive(i,delta,pulse)
		for id:int in riders.keys():
			var seat:int=riders[id]
			var rider=_body(id)
			if not is_instance_valid(rider) or not drivers.has(seat):
				riders.erase(id)
				continue
			if not rider.health.is_alive():
				park(rider,true)
				continue
			rider.position=_pos(_world().cars[seat])
			rider.rotation.y=_world().cars[seat].yaw
	var rows:Array=_world().cars
	for i in rows.size():
		var row:Dictionary=rows[i]
		var pos:=_pos(row)
		var close:=false
		for at:Vector3 in actors:
			if at.distance_squared_to(pos)<48*48: close=true
		if not close:
			if motors.has(i):
				motors[i].queue_free()
				motors.erase(i)
				_audio.erase(i)
			continue
		if not motors.has(i):
			var vehicle:=Car.new()
			add_child(vehicle)
			vehicle.build(i)
			motors[i]=vehicle
			var motor:=AudioStreamPlayer3D.new()
			vehicle.add_child(motor)
			motor.unit_size=4
			motor.max_distance=38
			_audio[i]=motor
		var model=motors[i]
		var running:=drivers.has(i)
		var speed:float=speeds.get(i,0.0)
		model.position=pos
		model.rotation.y=row.yaw
		model.collision(not running)
		model.display(speed,running,delta)
		var motor:AudioStreamPlayer3D=_audio[i]
		if running:
			if not motor.playing:
				motor.stream=_engine()
				motor.play()
			motor.pitch_scale=.86+absf(speed)*.067
			motor.volume_db=-13.0+absf(speed)*.25
			var who=_body(drivers[i])
			if is_instance_valid(who): who.get_node("Model").hide()
		elif motor.playing: motor.stop()

func dashboard() -> String:
	var i:=driven(field.hero)
	if i<0: return ""
	var row:Dictionary=_world().cars[i]
	return ("동승   " if _body(drivers[i])!=field.hero else "")+"%d km/h    %d m    정비 %d%%" % [roundi(absf(speeds.get(i,0.0))*3.6), int(row.fuel),int(row.hp)]

func packet() -> PackedFloat32Array:
	var packet_rows:=PackedFloat32Array()
	for car:Dictionary in _world().cars:
		packet_rows.append_array(PackedFloat32Array([car.p.x,car.p.y,car.yaw,car.fuel,car.hp]))
	return packet_rows

func receive(data:PackedFloat32Array, seats:Dictionary, velocity:Dictionary, passengers:Dictionary={}) -> void:
	if data.size()!=COUNT*5: return
	var rows := []
	for j in range(0,data.size(),5):
		rows.append({"p":Vector2(data[j],data[j+1]),"yaw":data[j+2],"fuel":data[j+3],"hp":data[j+4]})
	for id in field.main.room.avatars:
		var actor=field.main.room.avatars[id]
		var inside:=seats.values().has(id) or passengers.has(id)
		if actor.driving and not inside: actor.get_node("Model").show()
		actor.driving=inside
		if inside:actor.get_node("Model").hide()
	_world().cars=rows
	drivers=seats
	riders=passengers
	speeds=velocity
