extends Node
## 넓은 지도를 달리는 개인 차량. 사람마다 한 대이고, 차도에서 처음 꺼낸 뒤에는 세워 둔 곳에서만 다시 탄다.
## 위치, 연료, 내구도는 방장과 솔로가 정한다. 참가자는 display_vehicle과 sync_parked로 받은 값을 그리기만 한다.
## 세워 둔 차체는 모든 기기에서 사람과 탄, 다른 차를 막는다. 운전 중인 두 차 사이의 충돌은 방장이 계산한다.
signal switched
signal impacted(at:Vector3, normal:Vector3, force:float, first, second)
const Car := preload("res://src/world/road_car.gd")
const Fleet := preload("res://src/world/fleet.gd")
const Route := preload("res://src/baegun/route.gd")
const Relief := preload("res://src/baegun/relief.gd")
const Atlas := preload("res://src/korea/atlas.gd")
const Cue := preload("res://src/audio/cue.gd")
const FULL := 18000.0 ## 가득 채운 연료로 달리는 거리 (m)
const HULL := Vector2(.92,2.09) ## 차체 너비와 길이의 절반 (m)
const REACH := 1.4 ## 차체에서 이만큼 안에 서야 타거나 정비한다 (m)
const LEVEL := 1.7 ## 차가 선 면과 높이가 이보다 다르면 손이 닿지 않는다. 차 지붕(1.5)과 위층(3.2) 사이 (m)
const PARTS := {"fuel":1,"repair":2} ## 정비에 드는 부품 수
const MODELS := ["", "car", "sedan"]
const NAMES := ["다목적차", "해치백", "세단"]
var model := 0
var route := Route.new()
var speed := 0.0
var notice := ""
var requested := false
var fuel := FULL
var hp := 100.0
var _owned := false # 처음 꺼낸 뒤인지
var _riding := false # 차체가 운전자에게 붙어 있는지
var _spot := Vector2.ZERO # 차의 위치. 백운시 북서 모서리 기준 (m)
var _placed := Vector2.INF # 세워 둔 차를 놓을 때의 원점. 달라지면 다시 놓는다
var _recalled := false # 기록을 불러온 직후인지. 차 안에 선 주인을 한 번 문 옆에 내려 준다
var _time := 0.0
var _yaw := 0.0
var _car := Car.new()
var _body_mesh:MultiMeshInstance3D
var _cutout:=ShaderMaterial.new()
var _engine := AudioStreamPlayer.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _person := PhysicsShapeQueryParameters3D.new()
var _cached := Vector2.INF
var _roads := []
var _loaded := false
@onready var walk := get_parent()
var driver:CharacterBody3D
var mirror:=false
var _gas:=0
var _steer:=0
var _braking:=false
var _expiry:=0.
@onready var hero: CharacterBody3D = driver if driver else walk.hero


func controls(op:String) -> void:
	_expiry=.42
	_braking=op=="brake"
	var index:=op.right(1).to_int()
	_gas=floori(index/3.0)-1
	_steer=index%3-1


func display_vehicle(state:Array) -> void:
	if state.is_empty():
		if _riding:stop()
		return
	speed=state[0]
	_yaw=state[1]
	_spot=_here()
	var p:Vector2=walk.origin+Vector2(hero.position.x,hero.position.z)
	var facing:=_pose(p,_yaw).basis
	if hero.driving and _riding:
		_car.global_basis=facing
	else:
		_board(facing)
		if not driver:
			if not _loaded:_loaded=route.load_graph(FileAccess.get_file_as_bytes(Relief.DIR+"drive.bwg"))
			if not _engine.stream:_engine.stream=Fleet.make_engine()
			_engine.play()
			switched.emit()
	_car.display(speed,true,.1)
	_engine.volume_db=-22+absf(speed)*.26
	_engine.pitch_scale=.85+absf(speed)*.055


func _select(index:int) -> void:
	if index==model:return
	model=index
	if is_node_ready():
		_car.coachwork(MODELS[model])
		_cutout.set_shader_parameter("factory_colors",model==0)


## 첫 출발 전에는 선택만 기록한다. 차종이 없던 예전 저장은 기본 다목적차로 연다.
func snapshot() -> Dictionary:
	if not _owned:return {} if model==0 else {"choice":model}
	return {"p":_spot,"yaw":_yaw,"fuel":fuel,"hp":hp,"model":model}


static func valid(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	var index:Variant=data.get("choice",data.get("model",0))
	if not index is int or index<0 or index>=MODELS.size():return false
	if data.has("choice"):return data.size()==1
	if not data.get("p") is Vector2 or not data.p.is_finite():
		return false
	# 모서리에서 반올림된 자기 기록까지 받도록 1 m 여유를 둔다
	if not Rect2(Vector2.ZERO,Vector2.ONE*Relief.SIZE).grow(1.0).has_point(data.p):
		return false
	for key in ["yaw","fuel","hp"]:
		var n: Variant = data.get(key)
		if not (n is float or n is int) or not is_finite(n):
			return false
	return data.fuel>=0 and data.fuel<=FULL and data.hp>=0 and data.hp<=100


## 기록한 자리에 세워 둔 상태로 되돌린다. 인물의 위치는 부르는 쪽이 정한다
func restore(data: Dictionary) -> void:
	if is_node_ready():
		stop()
	# 부르는 쪽이 인물을 옮긴 뒤, 다음 틱의 _update_solid가 겹친 사람을 보고 다시 켠다
	_block(false)
	_recalled = true
	_read(data if valid(data) else {})
	if is_node_ready():
		_settle()


## 방장이 보낸 기록을 화면에만 반영한다. 운전 여부와 인물 위치는 display_vehicle과 스냅숏이 정한다
func sync_parked(data: Dictionary) -> void:
	if not valid(data):
		return
	_read(data)
	_settle()


## 부품으로 급유("fuel")하거나 수리("repair")하고 결과 문구를 돌려준다. 방장과 솔로에서만 판정한다
func service(op: String, life: Dictionary) -> String:
	if op=="vehicle" and not mirror:
		if _owned:return "이미 출발한 차량은 교체할 수 없다."
		_select((model+1)%MODELS.size())
		return NAMES[model]+" 선택"
	if mirror or not PARTS.has(op):
		return ""
	if not _owned:
		return "정비할 차가 없다."
	if not _riding and not _near():
		return "차 옆에서 정비   ·   "+_distance()
	if absf(speed)>1.0:
		return "멈춘 뒤 정비"
	if op=="fuel" and fuel>=FULL*.99:
		return "연료가 가득하다."
	if op=="repair" and hp>=100.0:
		return "수리할 곳이 없다."
	var cost: int = PARTS[op]
	if life.get("parts",0)<cost:
		return "정비 부품 %d개 필요"%cost
	life.parts -= cost
	if op=="fuel":
		fuel = FULL
	else:
		hp = 100.0
	notice = ""
	return "급유 완료" if op=="fuel" else "수리 완료"


func info() -> String:
	if not _owned:
		return NAMES[model]+"   ·   첫 탑승 전 변경 가능   ·   차도에서 V"
	var text := str(NAMES[model])+"   ·   연료 %d%%    내구도 %d%%"%[ceili(fuel/FULL*100.0),ceili(hp)]
	return text if _riding else text+"    차까지 "+_distance()


func _ready() -> void:
	process_physics_priority = 3
	var body := BoxShape3D.new()
	body.size = Vector3(1.92,1.55,4.23)
	_query.shape = body
	_query.collision_mask = Relief.WALLS
	var person := SphereShape3D.new()
	person.radius = .38
	_person.shape = person
	_person.collision_mask = 3
	_car.build(1)
	if model!=0:_car.coachwork(MODELS[model])
	_cutout.shader=preload("res://src/baegun/parked.gdshader")
	_cutout.set_shader_parameter("factory_colors",model==0)
	for child in _car.get_children():
		if child is MultiMeshInstance3D:
			_body_mesh=child
			break
	# 충돌은 차를 세운 뒤 _update_solid가 켠다
	_car.collision(false)
	_car.hide()
	add_child(_car)
	add_child(_engine)
	walk.shifted.connect(_settle.unbind(1))
	_settle()


func _signal_user(text: String) -> void:
	notice = text
	_time = 2.5


func _read(data: Dictionary) -> void:
	_owned = data.has("p")
	_select(data.get("model",data.get("choice",0)))
	_placed = Vector2.INF
	_spot = data.get("p",Vector2.ZERO)
	_yaw = data.get("yaw",0.0)
	fuel = data.get("fuel",FULL)
	hp = data.get("hp",100.0)


# 도시 모서리 기준의 인물 위치. 260 km 전국 좌표를 거치지 않아 몇 mm까지 맞는다.
func _here() -> Vector2:
	var base: Vector2 = walk.origin-Relief.START
	return base+Vector2(hero.position.x,hero.position.z)


func _distance() -> String:
	var gap := _here().distance_to(_spot)
	return "%.1f km"%(gap*.001) if gap>=1000.0 else "%d m"%roundi(gap)


# 위층과 옥상, 벽 너머에서는 가까워도 손이 닿지 않는다. 높이는 차가 선 비탈을 기준으로 잰다.
func _near() -> bool:
	var gap := (_here()-_spot).rotated(_yaw).abs()-HULL
	if gap.max(Vector2.ZERO).length()>=REACH:
		return false
	var at := _car.global_transform.affine_inverse()*hero.global_position
	if absf(at.y)>LEVEL:
		return false
	var chest := hero.global_position+Vector3.UP
	var ray := PhysicsRayQueryParameters3D.create(chest,chest,1,[_car._solid.get_rid()])
	var space := hero.get_world_3d().direct_space_state
	# 가장 가까운 차체 면이나 차의 중심 중 한 곳만 보여도 된다. 가는 기둥 하나가 탑승을 막지 않는다.
	for part: Vector2 in [HULL,Vector2.ZERO]:
		ray.to = _car.global_transform*Vector3(clampf(at.x,-part.x,part.x),1.0,clampf(at.z,-part.y,part.y))
		if space.intersect_ray(ray).is_empty():
			return true
	return false


# 세워 둔 차는 도시 좌표에 묶어 둔다. 인물이 멀어지거나 원점이 옮겨져도 제자리이고, 지면이 없는 구역에서는 숨긴다.
func _settle() -> void:
	if _riding:
		return
	if _owned and _placed!=walk.origin:
		_placed = walk.origin
		var base: Vector2 = walk.origin-Relief.START
		var pose := _pose(Relief.START+_spot,_yaw)
		pose.origin.x = _spot.x-base.x
		pose.origin.z = _spot.y-base.y
		_car.transform = pose
		_car.reset_physics_interpolation()
	_car.visible = _owned and walk.blocks.has(Atlas.key_of(Relief.START+_spot))


# 세워 둔 차만 막는다. 차체에 파묻힌 사람이 있으면 비켜설 때까지 열어 두어 내리거나 불러온 자리에서 갇히지 않는다.
# 켤 때와 끌 때의 기준을 달리해, 차에 기대거나 밀며 걷는 사람 때문에 깜박이지 않는다.
func _update_solid() -> void:
	if _riding:
		return
	if _recalled:
		_recalled = false
		if _owned and not mirror and _inside(hero,.28):
			_step_out()
	var limit := .2 if _car._solid.collision_layer!=0 else .28
	var solid: bool = _car.visible
	for body in [hero,walk.hero]+walk.visitors.values():
		solid = solid and not _inside(body,limit)
	_block(solid)


# 산 사람의 몸 축이 차체에서 limit 안쪽인지. 몸의 반지름이 0.3 m라서 기대선 사람의 축은 0.3 m쯤 떨어져 있다.
func _inside(body, limit: float) -> bool:
	if not is_instance_valid(body) or body.driving or not body.health.is_alive():
		return false
	var to_car := _car.global_transform.affine_inverse()
	for high: float in [.3,body.height*.5,body.height-.3]:
		var p: Vector3 = to_car*(body.global_position+Vector3.UP*high)-Vector3.UP*.75
		var gap := (p.abs()-Vector3(HULL.x,.74,HULL.y)).max(Vector3.ZERO)
		if gap.length()<limit:
			return true
	return false


# 사람과 탄은 collision()의 레이어로, 달리는 차는 _query가 보는 WALLS로 막는다.
func _block(on: bool) -> void:
	var hull: StaticBody3D = _car._solid
	if (hull.collision_layer!=0)==on:
		return
	# collision()은 레이어가 정확히 1일 때만 끈다
	hull.collision_layer &= ~Relief.WALLS
	_car.collision(on)
	if on:
		hull.collision_layer |= Relief.WALLS
		hull.force_update_transform()


# 가장 가까운 차도 선분. 고속 이동 중에도 매번 주변 9개 셀 전체를 탐색하지 않는다.
func _lane(point: Vector2) -> Vector2:
	if point.distance_squared_to(_cached)>12*12:
		_cached = point
		_roads.clear()
		for patch in walk.blocks.values():
			for road in patch.source.roads:
				if road.type>7 or road.size_m<2.1 or road.flags&32:
					continue
				var pts: PackedVector2Array = road.pts
				var width: float = road.size_m*.5
				var base: Vector2 = patch.nw
				for j in range(1,pts.size()):
					var a := base+pts[j-1]
					var b := base+pts[j]
					if Rect2(a,Vector2.ZERO).expand(b).grow(16+width).has_point(point):
						_roads.append([a,b,width])
	var best := INF
	var direction := Vector2.ZERO
	var bank: bool = walk.land_at(point) in [0,8]
	for row in _roads:
		var near := Geometry2D.get_closest_point_to_segment(point,row[0],row[1])
		var dist := point.distance_to(near)
		if dist<best and dist<row[2]+(.12 if bank else .65):
			best = dist
			# 막다른 주차로라면 긴 쪽을 바라보고 출발한다.
			direction = row[0].direction_to(row[1])
			if near.distance_to(row[1]) < near.distance_to(row[0]):
				direction = -direction
	return direction


func _pose(at: Vector2, yaw: float) -> Transform3D:
	var here := Vector3(at.x-walk.origin.x,walk.relief.altitude(at)+.035,at.y-walk.origin.y)
	var pose := Basis(Vector3.UP,yaw)
	var x := Vector2(pose.x.x,pose.x.z)
	var z := Vector2(pose.z.x,pose.z.z)*1.5
	pose.x.y = (walk.relief.altitude(at+x)-walk.relief.altitude(at-x))*.5
	pose.z.y = (walk.relief.altitude(at+z)-walk.relief.altitude(at-z))/3
	pose.y = pose.z.cross(pose.x).normalized()
	return Transform3D(pose.orthonormalized(),here)


# 벽과 세워 둔 남의 차를 함께 본다
func _walled(pose: Transform3D) -> bool:
	var space := hero.get_world_3d().direct_space_state
	var skip: Array[RID] = [_car._solid.get_rid()]
	_query.exclude = skip
	_query.transform = pose.translated(Vector3.UP*.8)
	if space.intersect_shape(_query,1).is_empty():
		return false
	if not _riding:
		return true
	# 재접속이나 옛 저장으로 이미 겹친 차는 빠져나올 때까지 막지 않는다. 벽은 그대로 막는다.
	var goal := _query.transform
	_query.transform = Transform3D(_car.global_basis,hero.global_position+Vector3.UP*.8)
	for hit: Dictionary in space.intersect_shape(_query):
		if hit.collider.get_parent() is Car:
			skip.append(hit.rid)
	_query.exclude = skip
	_query.transform = goal
	return not space.intersect_shape(_query,1).is_empty()


# 두 차의 길이와 폭 방향으로 각각 투영한다. 중심이 가까워도 옆 차선이거나 고도가 다르면 통과한다.
# 가장 가까운 분리축을 돌려준다. 축의 길이는 겹친 깊이다.
static func _overlap(a:Transform3D,b:Transform3D) -> Vector2:
	var gap:=b.origin-a.origin
	var span:=Vector2(gap.x,gap.z)
	if absf(gap.y)>1.55 or span.length_squared()>22.:return Vector2.ZERO
	var right:=Vector2(a.basis.x.x,a.basis.x.z).normalized()
	var side:=Vector2(b.basis.x.x,b.basis.x.z).normalized()
	var depth:=INF
	var normal:=Vector2.ZERO
	for axis:Vector2 in [right,right.orthogonal(),side,side.orthogonal()]:
		var extent:=HULL.x*(absf(axis.dot(right))+absf(axis.dot(side)))+HULL.y*(absf(axis.cross(right))+absf(axis.cross(side)))
		var offset:=axis.dot(span)
		var penetration:=extent-absf(offset)
		if penetration<=0.:return Vector2.ZERO
		if penetration<depth:
			depth=penetration
			normal=axis if offset>=0. else -axis
	return normal*depth


func _traffic(pose:Transform3D) -> bool:
	for other in get_tree().get_nodes_in_group(&"baegun_driving"):
		if other==self or other.walk!=walk or other.is_queued_for_deletion():continue
		var theirs:Transform3D=other._car.global_transform
		var overlap:=_overlap(pose,theirs)
		if overlap==Vector2.ZERO:continue
		if not _riding:return true
		# 예전 기록이나 원점 보정으로 이미 겹쳤다면 빠져나가는 움직임만 허용한다.
		var current:=_overlap(_car.global_transform,theirs)
		if current.length_squared()>overlap.length_squared():continue
		var normal:=Vector3(overlap.x,0.,overlap.y).normalized()
		var relative:Vector3=theirs.basis.z*other.speed-pose.basis.z*speed
		var closing:=relative.dot(normal)
		# 다른 차량의 옆면을 따라 미끄러질 때 진행 속도 전체를 피해로 바꾸지 않는다.
		if closing>0.:
			_crash(closing*.5,other,normal)
			if closing>=1.:other.speed=0.
		return true
	return false


func _clear(pose: Transform3D) -> bool:
	return pose.basis.y.y>=.875 and not _walled(pose) and not _traffic(pose)


func _passable(at: Vector2, pose: Transform3D) -> bool:
	return walk.relief.contains(at) and _lane(at)!=Vector2.ZERO and _clear(pose)


# 벽에 바짝 붙여 세운 차는 좌표 반올림만으로도 끼일 수 있다. 첫 움직임이 막히지 않게 조금 떼어 놓는다.
func _free_spot() -> Vector2:
	var base: Vector2 = walk.origin-Relief.START
	for gap: float in [0.0,.05,.15,.4,1.0]:
		for i in 8:
			var pos := _spot-base+Vector2.from_angle(i*PI*.25)*gap
			var at: Vector2 = walk.origin+pos
			if _passable(at,_pose(at,_yaw)):
				return pos
	return _spot-base


# 달리는 동안에는 차체를 인물에 붙인다. 원점 이동과 방장의 위치 보정을 같은 순간에 따라간다.
func _board(facing: Basis) -> void:
	_block(false)
	_owned = true
	_riding = true
	if not mirror:add_to_group(&"baegun_driving")
	hero.driving = true
	hero.velocity = Vector3.ZERO
	hero.get_node("Model").hide()
	_car.reparent(hero,false)
	_car.position = Vector3.ZERO
	_car.global_basis = facing
	_car.show()
	_car.reset_physics_interpolation()
	_engine.stream_paused = false


func _start() -> void:
	_cached = Vector2.INF
	var pos := Vector2(hero.position.x,hero.position.z)
	if _owned:
		if not _near():
			_signal_user("세워 둔 차에서 V   ·   "+_distance())
			return
		pos = _free_spot()
	var at: Vector2 = walk.origin+pos
	if not _owned:
		var dir := _lane(at)
		if dir == Vector2.ZERO:
			_signal_user("차도에서 V를 눌러 운전")
			return
		_yaw = atan2(-dir.x,-dir.y)
		if not _clear(_pose(at,_yaw)):
			_signal_user("넓은 차도에서 출발")
			return
	if not _loaded and not driver:
		_loaded = route.load_graph(FileAccess.get_file_as_bytes(Relief.DIR+"drive.bwg"))
	if not _loaded and not driver:
		_signal_user("차량 경로 파일 오류")
		return
	var pose := _pose(at,_yaw)
	hero.position = Vector3(pos.x,pose.origin.y,pos.y)
	hero.reset_physics_interpolation()
	_board(pose.basis)
	_spot = _here()
	if not _engine.stream:
		_engine.stream = Fleet.make_engine()
	_engine.volume_db = -22
	if not driver:
		_engine.play()
		walk._goal_distance = maxf(32,walk._goal_distance)
	notice = ""
	switched.emit()


## 달리던 자리에 차를 세우고 옆에 내린다. 이미 세워 둔 차는 건드리지 않는다
func stop() -> void:
	requested = false
	notice = ""
	_cached = Vector2.INF
	if not _riding:
		return
	hero.driving = false
	hero.get_node("Model").show()
	speed = 0.0
	_engine.stop()
	_riding = false
	if is_in_group(&"baegun_driving"):remove_from_group(&"baegun_driving")
	_placed = Vector2.INF
	_car.reparent(self,false)
	_car.display(0,false,0)
	_settle()
	if not mirror:
		_step_out()
	switched.emit()


# 문 옆부터 차 둘레를 돌며 벽, 물, 다른 사람과 차가 없는 자리를 찾는다.
# 모두 막혔으면 차 자리에서 걸어 나온다. 나올 때까지 _update_solid가 차체를 열어 둔다.
func _step_out() -> void:
	# 지도에서 출발지를 바꾼 뒤라면 인물은 이미 다른 곳에 있다
	if not hero.is_inside_tree() or _here().distance_to(_spot)>3.0:
		return
	var space := hero.get_world_3d().direct_space_state
	var from := _car.position+Vector3.UP
	for side: Vector3 in Fleet.EXITS:
		var to := _car.transform*side
		to.y = walk.relief.altitude(walk.origin+Vector2(to.x,to.z))+.04
		_person.transform = Transform3D(Basis.IDENTITY,to+Vector3.UP*.8)
		var ray := PhysicsRayQueryParameters3D.create(from,to+Vector3.UP,1)
		if walk._footing(to) and space.intersect_ray(ray).is_empty() and space.intersect_shape(_person,1).is_empty():
			hero.position = to
			break
	hero.velocity = Vector3.ZERO
	hero.reset_physics_interpolation()


# 주차하며 살짝 닿은 정도는 넘어간다. 차도 끝에서 멈추는 것도 충돌이 아니다.
func _dent(force:float) -> void:
	hp = maxf(0.0,hp-force*2.5)
	_signal_user("충돌   ·   내구도 %d%%"%ceili(hp))


func _crash(force:float, other=null, normal:=Vector3.ZERO) -> void:
	if force<4.0:return
	_dent(force)
	var point:=hero.global_position
	if other:
		other._dent(force)
		point=point.lerp(other.hero.global_position,.5)
	else:
		normal=-_car.global_basis.z*signf(speed)
	var second=other.hero if other else null
	crash_fx(point,normal,force,hero==walk.hero,second==walk.hero)
	impacted.emit(point,normal,force,hero,second)


func crash_fx(at:Vector3,normal:Vector3,force:float,first:bool,second:bool) -> void:
	# 얕은 접촉은 철판 타격, 세게 부딪힐 때만 찌그러지는 금속음. 차 두 대가 닿아도 한 번만 낸다.
	var event:=&"destruction/metal" if force>=8. else &"surface/metal/impact"
	Cue.play(self,event,at,clampf((force-12.)*.6,-5.,0.))
	if first or second:
		walk.camera.jolt(normal if first else -normal,minf(.55,force*.035))


func _warning() -> String:
	if hp<=0.0:
		return "고장   ·   내려서 부품 %d개로 수리"%PARTS.repair
	if fuel<=0.0:
		return "연료 없음   ·   내려서 부품 %d개로 급유"%PARTS.fuel
	return "연료 부족" if fuel<FULL*.1 else ""


# 운전자 소유권과 무관하게 이 화면의 캐릭터만 기준으로 삼는다.
func _process(_delta:float) -> void:
	var local=walk.hero
	var cut:bool=not _riding and _car.visible and not local.driving and local.health.is_alive() and local.position.distance_squared_to(_car.position)<49.
	if cut:
		_cutout.set_shader_parameter("feet",local.global_position)
		_cutout.set_shader_parameter("height",local.height)
	if cut!=(_body_mesh.material_override!=null):
		_body_mesh.material_override=_cutout if cut else null


func _physics_process(delta: float) -> void:
	_settle()
	_update_solid()
	if mirror or not is_instance_valid(hero):
		return
	_time -= delta
	if _time<=0:
		notice = ""
	if not driver and walk.get_node("LocalPlayer").ui_blocked:
		speed = 0.0
		_car.display(0,false,0)
		_engine.stream_paused = true
		return
	if requested:
		requested = false
		if not hero.driving:
			_start()
		elif absf(speed)>1.0:
			_signal_user("멈춘 뒤 V로 도보 전환")
		else:
			stop()
	if not hero.driving:
		if _riding:
			stop() # 되살아나며 운전 상태만 지워진 경우
		return
	var gas := Input.get_axis("move_back","move_forward")
	var steer := Input.get_axis("move_right","move_left")
	var brake := Input.is_action_pressed("run")
	if driver:
		_expiry-=delta
		gas=_gas
		steer=_steer
		brake=_braking or _expiry<0.
	# 연료가 떨어지거나 고장 나면 관성으로 굴러가다 멈춘다.
	var stalled := fuel<=0.0 or hp<=0.0
	if stalled:
		gas = 0.0
	if notice.is_empty():
		notice = _warning()
	var target := 0.0 if brake else gas*(22.0 if gas>0 else 7.0)
	var force := 13.0 if brake or speed*gas<0 else (3.6 if gas==0 else 5.4)
	speed = move_toward(speed,target,delta*force)
	var rotation := steer*signf(speed)*minf(absf(speed)*.38,1.9/(1.0+absf(speed)*.043))
	var yaw := _yaw+rotation*delta
	var offset := -Vector2(sin(yaw),cos(yaw))*speed*delta
	# 보행자 본체의 정밀한 로컬 좌표에서 적분한다. 전역 260 km 좌표로 매 틱 반올림하지 않는다.
	var pos := Vector2(hero.position.x,hero.position.z)+offset
	var at: Vector2 = walk.origin+pos
	var pose := _pose(at,yaw)
	if _passable(at,pose):
		_yaw = yaw
		hero.position = Vector3(pos.x,pose.origin.y,pos.y)
		_car.global_basis = pose.basis
		_car.position = Vector3.ZERO
		_spot = _here()
		fuel = maxf(0.0,fuel-absf(speed)*delta)
	else:
		if _walled(pose):
			_crash(absf(speed))
		speed = 0.0
	_car.display(speed,true,delta)
	_engine.stream_paused = stalled
	_engine.pitch_scale = .85+absf(speed)*.055
	_engine.volume_db = -22+absf(speed)*.26
