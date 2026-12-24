extends Node3D
## 주차장과 실내에서 같은 탄도 결과를 소리, 빛, 탄흔과 스침 방향으로 옮긴다.

## 총알이 듣는 인물을 맞히지 않고 곁을 지나갔다. point는 가장 가까웠던 지점, distance는 귀까지의 거리다
signal passed_by(point: Vector3, distance: float)

## 총알이 스치는 소리가 들리는 거리 (m)
const Surface := preload("res://src/audio/surface.gd")
const PASS_DISTANCE := 1.6
## 정수리에서 귀까지, 쓰러졌을 때 바닥에서 귀까지의 높이 (m)
const EAR_BELOW_TOP := 0.15
const EAR_WHEN_DOWN := 0.25
const ShotFX := preload("res://assets/combat/shot_fx.gd")
const Bullets := preload("res://src/combat/bullets.gd")
const ImpactMarks := preload("res://src/combat/impact_marks.gd")
const Character := preload("res://src/character/character.gd")
const Patrol := preload("res://src/patrol/patrol.gd")

var shove_team: Patrol
var shove := preload("res://src/combat/shove.gd").new()
var bullets: Bullets
var patrol: Patrol
## 총알 자국. 도착해도 남고 clear_shots에서 지운다
var impact_marks := ImpactMarks.new()
var _shot_fx := ShotFX.new()
var _actor: Node3D
var _listener: AudioListener3D
## 총알 ID별로 아직 듣는 인물 앞에 있는지. 지나갔거나 처음부터 상관없으면 false다
var _incoming := {}


func _physics_process(delta: float) -> void:
	_place_listener()
	if is_instance_valid(_actor):
		shove.tick(delta,_actor as Character,shove_team if is_instance_valid(shove_team) else patrol)
		if not shove.busy():
			shove_team = null


## 이 인물의 귀로 듣는다. null이면 다시 카메라 자리에서 듣는다
func configure_listener(actor: Node3D) -> void:
	_actor = actor
	_incoming.clear()
	if actor == null:
		if _listener != null:
			_listener.free()
			_listener = null
		return
	if _listener == null:
		# 청자 노드는 트리에 들어오기만 해도 카메라를 대신하므로 필요할 때 만든다
		_listener = AudioListener3D.new()
		_listener.name = "Listener"
		_listener.top_level = true
		_listener.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
		add_child(_listener)
	_listener.make_current()
	_place_listener()


## 듣는 인물의 귀 위치. configure_listener로 인물을 정한 뒤에만 부른다
func ear_position() -> Vector3:
	var who := _actor as Character
	var up := 1.6
	if who != null:
		up = EAR_WHEN_DOWN if who.state == Character.State.DOWN else who.height - EAR_BELOW_TOP
	return _actor.global_position + Vector3.UP * up


func _can_hear() -> bool:
	return is_instance_valid(_actor) and _actor.is_inside_tree()


## 인물이 어디를 보든 화면의 오른쪽에서 난 소리는 오른쪽에서 들리게 한다
func _place_listener() -> void:
	if _listener == null or not _can_hear():
		return
	_listener.global_position = ear_position()
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var right := (camera.global_basis.x * Vector3(1, 0, 1)).normalized()
	if not right.is_zero_approx():
		_listener.global_basis = Basis(right, Vector3.UP, right.cross(Vector3.UP))


## 총알마다 인물 앞에서 옆을 지나 뒤로 넘어가는 순간을 한 번만 찾는다. 앞에서 막히거나 인물에게 맞은 총알은 넘어가지 못한다.
## 앞뒤는 수평으로 잰다. 내려오는 총알이 머리 옆을 지난 다음 몸에 맞아도 스친 것으로 세지 않는다
func _follow_bullet(id: int, from: Vector3, to: Vector3, shooter_id: int, victim: Node3D, last: bool) -> void:
	var line := (to - from) * Vector3(1, 0, 1)
	if _can_hear() and not line.is_zero_approx():
		var ear := ear_position()
		if not _incoming.has(id):
			_incoming[id] = shooter_id != _actor.get_instance_id() and (ear - from).dot(line) > 0.0
		if _incoming[id] and victim != _actor and (ear - to).dot(line) <= 0.0:
			_incoming[id] = false
			var point := from.lerp(to, clampf((ear - from).dot(line) / line.length_squared(), 0.0, 1.0))
			var distance := point.distance_to(ear)
			if distance <= PASS_DISTANCE:
				_shot_fx.pass_by(point, 1.0 - distance / PASS_DISTANCE)
				passed_by.emit(point, distance)
	if last:
		_incoming.erase(id)


## 날고 있는 총알과 총격 효과, 자국을 치운다
func clear_shots() -> void:
	shove.cancel()
	bullets.reset()
	_shot_fx.reset()
	impact_marks.reset()
	_place_listener()


## 판정은 bullets가 끝냈다. 여기서는 그 결과를 소리와 빛으로 옮기기만 한다
func _show_shots() -> void:
	_shot_fx.name = "ShotFX"
	add_child(_shot_fx)
	impact_marks.name = "ImpactMarks"
	add_child(impact_marks)
	bullets.fired.connect(func(origin: Vector3, direction: Vector3, shooter: Node3D) -> void:
		_shot_fx.fire(origin, direction, shooter == null or not shooter.has_method("is_seen") or shooter.is_seen()))
	bullets.swept.connect(_follow_bullet)
	bullets.cleared.connect(func() -> void: _incoming.clear())
	bullets.flew.connect(_shot_fx.streak)
	bullets.struck.connect(_impact)
	bullets.struck.connect(impact_marks.add_mark)


## 얇은 마감은 소리만 바꾼다. 총탄과 엄폐 판정은 맞은 물체를 그대로 쓴다.
func _impact(point:Vector3,normal:Vector3,kind:String,victim:Node3D)->void:
	var handled:=false
	if kind=="concrete" and victim!=null:
		var material:StringName=victim.get_meta(&"impact_sound",&"concrete")
		if normal.y>0.92 and material==&"concrete" and (victim.name=="Ground" or victim.has_meta("floor_slab")):
			material=Surface.at(get_world_3d().direct_space_state,point)
		var mixer:=get_tree().get_first_node_in_group(&"district_audio")
		if material!=&"concrete" and mixer!=null:
			handled=mixer.play_surface(&"impact",material,point,-3.0)>0
	_shot_fx.impact(point,normal,kind,not handled)


func _connect_patrol() -> void:
	patrol.reloading.connect(_shot_fx.reload_at)
	patrol.warned.connect(_shot_fx.raise_rifle)
