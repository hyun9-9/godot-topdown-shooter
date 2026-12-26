extends Node3D

## 원점이 offset만큼 옮겨졌다. 주인공과 visitors, 구역은 이미 새 좌표에 있다
signal shifted(offset: Vector3)

const Atlas := preload("res://src/korea/atlas.gd")
const Block := preload("res://src/korea/block.gd")
const GROUND_SIZE := 2048
const CELL_RADIUS := 166.0
const Relief := preload("res://src/baegun/relief.gd")
var relief: Relief

@onready var hero: CharacterBody3D = $Walker
@onready var camera: Camera3D = $Camera
var atlas := Atlas.new()
var origin := Vector2.ZERO
## 방장만 채운다. 참가자 ID → 자신을 뺀 인물. 넣고 빼거나 다른 곳에 세운 뒤 sync_visitors()를 부른다
var visitors: Dictionary = {}
var blocks := {}
var terrain := {}
var asphalt := ShaderMaterial.new()
var facade := ShaderMaterial.new()
var _last := Vector2.INF
var _goal_distance := 118.0
var _last_eye := Vector3.INF
var _last_focus := Vector3.INF
var _dry := Vector3.ZERO
var _refuge := {} # 참가자 ID → 물과 경계에서 되돌아갈 자리
var _tracked := {} # 참가자 ID → 마지막으로 구역을 고른 지도 좌표
var _near := {} # 주인공 둘레의 구역. 나머지는 멀리 있는 참가자의 것이다
var _pending: Array = []
var active := false
var inside_surface := &""


func _ready() -> void:
	asphalt.shader = preload("res://src/korea/road.gdshader")
	facade.shader = preload("res://src/korea/facade.gdshader")
	if relief:
		$Floor/Collision.disabled = true
		hero.floor_snap_length = 0.36
		hero.floor_max_angle = deg_to_rad(53.0)
		hero.floor_constant_speed = true
	$Walker.footstep.connect(_step)
	process_physics_priority = 4


func at() -> Vector2:
	return origin + Vector2(hero.position.x, hero.position.z)


func _where(p: Vector3) -> Vector2:
	return origin + Vector2(p.x, p.z)


func jump(request: Vector2, road_point := false) -> bool:
	if not request.is_finite():
		return false
	if relief and not relief.contains(request):
		return false
	var p := request if road_point else atlas.landing(request)
	if not p.is_finite() or (relief and not relief.contains(p)):
		return false
	var offset := _rebase(Atlas.corner(Atlas.key_of(p)))
	hero.position = Vector3(p.x-origin.x, 0.03 + (relief.altitude(p) if relief else 0.0), p.y-origin.y)
	hero.velocity = Vector3.ZERO
	hero.reset_impulses()
	hero.reset_physics_interpolation()
	_dry = hero.position
	active = true
	_last_eye = Vector3.INF
	_stream(true)
	$Camera.snap()
	$Steps.reset()
	if offset != Vector3.ZERO:
		shifted.emit(offset)
	return true


## 원점을 옮기고 옮긴 만큼을 돌려준다. 인물과 복귀점은 지도에서 있던 자리에 남고, 구역은 이어서 _stream이 맞춘다
func _rebase(corner: Vector2) -> Vector3:
	var offset := Vector3(corner.x-origin.x, 0, corner.y-origin.y)
	origin = corner
	for body: CharacterBody3D in [hero] + visitors.values():
		body.position -= offset
		body.reset_physics_interpolation()
	_dry -= offset
	for id: int in _refuge:
		_refuge[id] -= offset
	return offset


## visitors를 고치거나 참가자를 다른 곳에 세운 뒤 부른다. 둘레의 지면과 벽을 바로 만든다
func sync_visitors() -> void:
	for id: int in _refuge.keys():
		if not visitors.has(id):
			_refuge.erase(id)
	if active:
		_stream(true)


func _place(key: int) -> void:
	var patch := Block.new()
	var xy := Atlas.corner(key) - origin
	patch.position = Vector3(xy.x, 0, xy.y)
	if relief:
		patch.relief = relief
		patch.nw = Atlas.corner(key)
		var tile := (patch.nw/GROUND_SIZE).floor()
		var idx := int(tile.y)*Atlas.STRIDE+int(tile.x)
		if terrain.has(idx):
			relief.surface(patch,patch.nw,terrain[idx].node.material_override)
	var base := atlas.read(key)
	if relief: base=relief.addresses.augment(base,patch.nw-relief.START)
	patch.build(base, asphalt, facade)
	blocks[key] = patch
	add_child(patch)


func _stream(immediate: bool) -> void:
	var p := at()
	_last = p
	_near = atlas.nearby(p, CELL_RADIUS)
	var wanted := _near.duplicate()
	var tiles := {}
	_ground(p, tiles)
	_tracked.clear()
	for id: int in visitors:
		var q := _where(visitors[id].position)
		_tracked[id] = q
		_ground(q, tiles)
		wanted.merge(atlas.nearby(q, CELL_RADIUS))
	for key in terrain.keys():
		if not tiles.has(key):
			terrain[key].node.queue_free()
			terrain.erase(key)
	for key in blocks.keys():
		if not wanted.has(key):
			remove_child(blocks[key])
			blocks[key].queue_free()
			blocks.erase(key)
		else:
			var xy := Atlas.corner(key) - origin
			var dest:=Vector3(xy.x,0,xy.y)
			if blocks[key].position!=dest:
				blocks[key].position=dest
				blocks[key].reset_physics_interpolation()
	_pending.clear()
	for key in wanted:
		if not blocks.has(key):
			if immediate:
				_place(key)
			else:
				_pending.append(key)


## p 둘레의 지표 타일을 준비하고, 남겨 둘 타일을 wanted에 적는다
func _ground(p: Vector2, wanted: Dictionary) -> void:
	var extent := 560 if relief else 280
	for y in range(floori((p.y-extent)/GROUND_SIZE), floori((p.y+extent)/GROUND_SIZE)+1):
		for x in range(floori((p.x-extent)/GROUND_SIZE), floori((p.x+extent)/GROUND_SIZE)+1):
			var key := y * Atlas.STRIDE + x
			wanted[key] = true
			if not terrain.has(key):
				var raw := atlas.cell_bytes(key, "land")
				if raw.is_empty():
					raw.resize(1024*1024)
				var plane := PlaneMesh.new()
				plane.size = Vector2.ONE * GROUND_SIZE
				var tile := MeshInstance3D.new()
				tile.mesh = plane
				tile.visible = relief == null
				tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var mat := ShaderMaterial.new()
				mat.shader = preload("res://src/korea/ground.gdshader")
				var surface := Image.create_from_data(1024,1024,false,Image.FORMAT_R8,raw)
				mat.set_shader_parameter("classes", ImageTexture.create_from_image(surface))
				tile.material_override = mat
				add_child(tile)
				terrain[key] = {"node": tile, "raw":raw}
			var xy := (Vector2(x,y) + Vector2.ONE * 0.5) * GROUND_SIZE - origin
			terrain[key].node.position = Vector3(xy.x,0,xy.y)
			terrain[key].node.reset_physics_interpolation()


func land_at(p: Vector2) -> int:
	var cell := (p/GROUND_SIZE).floor()
	var key := int(cell.y)*Atlas.STRIDE + int(cell.x)
	if not terrain.has(key):
		return 0
	var uv := ((p - cell*GROUND_SIZE)*0.5).floor()
	return terrain[key].raw[int(uv.y)*1024+int(uv.x)]


func road_surface(point: Vector3) -> StringName:
	for patch in blocks.values():
		if absf(point.x - patch.position.x - 128) > 304 or absf(point.z - patch.position.z - 128) > 304:
			continue
		var road: StringName = patch.surface(point)
		if not road.is_empty():
			return road
	return &""


func _step(point: Vector3, radius: float) -> void:
	var mat := road_surface(point) if inside_surface.is_empty() else inside_surface
	if relief and inside_surface.is_empty() and relief.addresses.plot(at()-relief.START)>=0:mat=&"concrete"
	if mat.is_empty():
		match land_at(at()):
			2, 3, 6: mat = &"grass"
			7: mat = &"sand"
			4, 5: mat = &"concrete"
			_: mat = &"gravel"
	$Steps.play_step(point, radius, mat)


func zoom(factor: float) -> void:
	_goal_distance = clampf(_goal_distance*factor, 9.5, 142.0)


func toggle_height() -> void:
	_goal_distance = 14.0 if _goal_distance > 30.0 else 112.0


## 설 수 있는 땅인지. 구역을 불러오지 않은 곳으로 순간이동했으면 떨어지기 전에 둘레부터 만든다
func _footing(p: Vector3) -> bool:
	var q := _where(p)
	if relief and not relief.contains(q):
		return false
	if not blocks.has(Atlas.key_of(q)):
		_stream(true)
	return land_at(q) not in [0,8] or not road_surface(p).is_empty()


## 물과 지도 경계는 수평 이동만 막는다. 공중에서 전진을 계속 눌러도 중력은 이어진다.
func _return_to_shore(body: CharacterBody3D, safe: Vector3) -> void:
	if absf(safe.y - body.position.y) < 1.0:
		safe.y = body.position.y
		body.velocity = Vector3.UP * body.velocity.y
	else:
		body.velocity = Vector3.ZERO
	body.position = safe


## 참가자의 발밑을 지키고, 구역을 다시 고를 만큼 움직인 사람이 있는지 돌려준다
func _in_cellar(guest:CharacterBody3D) -> bool:
	if not guest.has_meta("cellar"):return false
	var interior=guest.get_meta("cellar")
	if not is_instance_valid(interior) or not interior.is_inside_tree():return false
	var pt:Vector3=interior.to_local(guest.position)
	var plan=interior.hall.below
	return pt.y>=plan.bottom-.3 and plan.area.has_point(Vector2(pt.x,pt.z))


func _tend_visitors() -> bool:
	var roamed := false
	for id: int in visitors:
		var guest: CharacterBody3D = visitors[id]
		if not _footing(guest.position):
			_return_to_shore(guest, _refuge.get(id, _dry))
			guest.reset_physics_interpolation()
		var goal := guest.position
		var q := _where(goal)
		var ground := relief.altitude(q) if relief else 0.0
		if goal.y < ground - 2.0 and not _in_cellar(guest):
			goal.y = ground + 0.03
		if goal != guest.position:
			guest.position = goal
			guest.velocity = Vector3.ZERO
			guest.reset_physics_interpolation()
		_refuge[id] = goal
		roamed = roamed or q.distance_squared_to(_tracked.get(id, Vector2.INF)) > 16.0*16.0
	return roamed


func _physics_process(delta: float) -> void:
	if not active:
		return
	if not _pending.is_empty():
		_place(_pending.pop_front())
	if _footing(hero.position):
		_dry = hero.position
	else:
		_return_to_shore(hero, _dry)
		_dry = hero.position
	var roamed := _tend_visitors()
	if Vector2(hero.position.x,hero.position.z).length_squared() > 512 * 512:
		var offset := _rebase(Atlas.corner(Atlas.key_of(at())))
		$Camera.snap()
		_stream(true)
		shifted.emit(offset)
	elif roamed or at().distance_squared_to(_last) > 16.0*16.0:
		_stream(false)
	var turn := 0.0
	if not $LocalPlayer.ui_blocked:
		turn = float(Input.is_physical_key_pressed(KEY_C if relief else KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))
	var dist: float = lerpf($Camera.distance, _goal_distance, 1.0-exp(-12*delta))
	if turn or absf(dist-$Camera.distance) > 0.0001:
		$Camera.distance = dist
		$Camera.pitch = -lerpf(45, 65, smoothstep(10, 142, dist))
		$Camera.yaw += turn * delta * 90
		camera.rotation_degrees = Vector3($Camera.pitch, $Camera.yaw, 0)
	var eye := camera.global_position
	var focus:Vector3 = camera.view_anchor()
	if eye.distance_squared_to(_last_eye) > 0.04 or focus.distance_squared_to(_last_focus) > 0.0225:
		_last_eye = eye
		_last_focus = focus
		var ids := PackedVector2Array()
		for key in blocks:
			if _near.has(key):
				blocks[key].blocked_buildings(eye, focus + Vector3.UP*0.55, ids)
		if relief:
			relief.groves.canopy.set_shader_parameter("focus",focus+Vector3.UP*.9)
			facade.set_shader_parameter("cut_height",focus.y+0.55)
		facade.set_shader_parameter("cut_count", mini(ids.size(),12))
		ids.resize(12)
		facade.set_shader_parameter("cut_ids", ids)
