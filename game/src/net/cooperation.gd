extends RefCounted
## 책임 기기에서만 조작 권한, 거리, 소모와 경과 시간을 판정한다.
const Sight:=preload("res://src/patrol/sight.gd")
const Medicine:=preload("res://src/neighborhood/medicine.gd")
const ACTIONS:={KEY_N:"rest",KEY_B:"assist",KEY_V:"carry"}
const FAST:=8.0
var pace:=1.0

func participants(net)->Dictionary:
	return net.room.avatars if net.room.hosting() else {1:net.field.hero}

func info(net,id:int)->Dictionary:
	return net.game.building.district.life if id==1 else net.guests[id].life

## 지면 높이, 출구까지의 벽, 내려놓을 자리에 있는 장애물을 모두 검사한다.
func _lower(helper,patient)->bool:
	var space:PhysicsDirectSpaceState3D=helper.get_world_3d().direct_space_state
	var start:Vector3=helper.position
	var probe:=PhysicsShapeQueryParameters3D.new()
	probe.shape=patient.get_node("Shape").shape
	probe.collision_mask=3
	probe.exclude=[patient.get_rid()]
	for side:Vector3 in [Vector3.RIGHT,Vector3.LEFT,Vector3.BACK,Vector3.FORWARD]:
		var end:Vector3=start+helper.global_basis*side*.86
		var ray:=PhysicsRayQueryParameters3D.create(start+Vector3.UP*.82,end+Vector3.UP*.82,1)
		if not space.intersect_ray(ray).is_empty():continue
		ray.from=end+Vector3.UP*.37
		ray.to=end-Vector3.UP*.37
		var floor_hit:=space.intersect_ray(ray)
		if floor_hit.is_empty() or floor_hit.normal.y<.83:continue
		var spot:Vector3=floor_hit.position+Vector3.UP*.025
		probe.transform=Transform3D(Basis.IDENTITY,spot+patient.get_node("Shape").position)
		if not space.intersect_shape(probe,1).is_empty():continue
		patient.position=spot
		patient.velocity=Vector3.ZERO
		patient.reset_physics_interpolation()
		return true
	return false

func clear(net,id:int)->void:
	for peer:int in net.room.avatars:
		var body=net.room.avatars[peer]
		if peer==id:body.sleep_left=0.0
		if body.passenger==id or peer==id:
			body.passenger=0
		if body.carried_by==id or peer==id:
			body.carried_by=0

func act(net,who:int,op:String)->String:
	var actors:=participants(net)
	var actor=actors[who]
	if not actor.health.is_alive() or actor.driving or net.field.stopped(actor):return ""
	var life:=info(net,who)
	if op=="carry" and (actor.passenger or actor.carried_by):
		var carrier=actor if actor.passenger else actors.get(actor.carried_by)
		var patient_body=actor if actor.carried_by else actors.get(actor.passenger)
		if carrier and patient_body and not _lower(carrier,patient_body):return "내려놓을 자리가 좁다."
		clear(net,who)
		return "내렸다."
	if actor.passenger or actor.carried_by:return ""
	if op=="rest":
		if actor.sleep_left>0:
			actor.sleep_left=0
			return "잠에서 깼다."
		if life.bleeding or net.room.in_combat(who):return "위험을 벗어나 지혈하자."
		if not net.field.indoors(actor.position) or actor.velocity.length()>.15:return "실내에 멈춰서 쉬자."
		actor.sleep_left=60
		return "잠들었다.  N  일어나기"
	if actor.sleep_left>0:return ""
	var best:=1.87
	var found:=0
	for id:int in actors:
		var other=actors[id]
		if id==who or other.driving or other.carried_by or other.passenger or not other.health.is_alive():continue
		var distance:float=other.position.distance_to(actor.position)
		if distance>=best or absf(actor.position.y-other.position.y)>.65:continue
		if not Sight.is_clear(actor.get_world_3d().direct_space_state,actor.position+Vector3.UP,other.position+Vector3.UP):continue
		if op=="carry" and other.health.current>30 and other.limp<.60 and other.faint<=0:continue
		if op=="assist" and not info(net,id).bleeding and other.health.current>=100:continue
		found=id
		best=distance
	if not found:return "가까운 부상자 없음"
	var patient=actors[found]
	var target:=info(net,found)
	if op=="carry":
		actor.passenger=found
		patient.carried_by=who
		patient.sleep_left=0
		return "부상자를 업었다.  V  내려놓기"
	var kit=net.game.building.district.kit if who==1 else net.guests[who].kit
	if target.bleeding and life.bandage>0:
		target.bleeding=false
		patient.bleeding=false
		life.bandage-=1
		Medicine.Wounds.treat(target,"bandage")
		return "동료의 출혈을 멈췄다."
	return Medicine.use(patient,target,kit,"medkit")

func step(net,delta:float)->void:
	if net.client():return
	var actors:=participants(net)
	var asleep:=0
	var world=net.game.building.district
	for id:int in actors:
		var body=actors[id]
		if body.passenger and (not actors.has(body.passenger) or actors[body.passenger].carried_by!=id):
			body.passenger=0
		if body.carried_by:
			var helper=actors.get(body.carried_by)
			if not helper or helper.passenger!=id or not helper.health.is_alive() or not body.health.is_alive() or helper.driving:
				clear_if_online(net,id)
			else:
				body.position=helper.position
				body.rotation.y=helper.rotation.y
		if body.sleep_left<=0:continue
		if not body.health.is_alive() or net.room.in_combat(id) or info(net,id).bleeding or body.move_direction.length()>.1 or not net.field.indoors(body.position) or world.raid_level()>0:
			body.sleep_left=0
		else:asleep+=1
	pace=FAST if asleep==actors.size() and asleep>0 else 1.0
	for id:int in actors:
		var body=actors[id]
		if body.sleep_left<=0:continue
		var amount:=minf(body.sleep_left,delta*pace)
		var life:=info(net,id)
		life.fatigue=maxf(0,life.fatigue-amount*.012)
		body.sleep_left-=amount
		if body.sleep_left<=0:body.restore_stamina()

func clear_if_online(net,id:int)->void:
	if net.room.online():clear(net,id)

func packet(net)->Dictionary:
	var data:={}
	for id:int in net.room.avatars:
		var actor=net.room.avatars[id]
		data[id]=[actor.sleep_left,actor.carried_by,actor.passenger,actor.faint]
	return data

func apply(net,data:Dictionary)->void:
	for id:int in data:
		var actor=net.room.avatars.get(id)
		if actor:
			actor.sleep_left=data[id][0]
			actor.carried_by=data[id][1]
			actor.passenger=data[id][2]
			actor.faint=data[id][3]
