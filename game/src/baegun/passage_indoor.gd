extends RefCounted
## 건물 하나의 실내 길. 출발층과 도착층만 NavMesh로 굽고, 층 사이는 계단의 실제 치수로 잇는다.
## 좌표는 room.gd와 같다. 현관 중심이 원점이고 +Z가 바깥이다. 구역 노드가 사라져도 구운 층을 다시 쓴다.
const Interior := preload("res://src/baegun/room.gd")
const Stair := preload("res://src/baegun/stair.gd")
const Relief := preload("res://src/baegun/relief.gd")
## 몸의 반지름은 셀의 정수배다. 이진수로 나누어떨어지는 값이라 굽는 동안 반올림되지 않는다.
const BODY := 0.328125
const FINE := 0.109375
const COARSE := 0.1640625
const TALL := 0.0625
const WIDE := 3600.0 ## 이보다 넓은 건물은 성긴 셀로 굽는다 (m²)
const INNER := 0.62 ## 현관 안쪽에서 문을 향해 서는 거리
const OUTER := 0.85
const LAND := 0.5 ## 계단 양 끝에서 발을 디디는 거리
const LANE := 0.62 ## 계단을 돌아가는 통로의 중심. Stair.clear_space가 1.24 m를 비워 둔다
const HEADROOM := 3.6 ## 1층 계단 밑에서 머리가 닿는 구간의 길이
enum {WAIT, BLOCKED, REACHED}


class Storey:
	const QUEUED := 0
	const BAKING := 1
	const READY := 2
	const EMPTY := 3
	var state := QUEUED
	var mark := 0
	var mesh: NavigationMesh
	var done := {}
	var map := RID()
	var region := RID()
	var synced := false

	func publish(cell: float, tall: float) -> void:
		if mesh.get_polygon_count() == 0:
			state = EMPTY
			return
		map = NavigationServer3D.map_create()
		NavigationServer3D.map_set_cell_size(map, cell)
		NavigationServer3D.map_set_cell_height(map, tall)
		NavigationServer3D.map_set_active(map, true)
		region = NavigationServer3D.region_create()
		NavigationServer3D.region_set_map(region, map)
		NavigationServer3D.region_set_navigation_mesh(region, mesh)
		state = READY

	# 지도는 다음 물리 틱에 동기화된다. 그전에는 길을 묻지 않는다.
	func usable() -> bool:
		if state != READY:return false
		# 첫 동기화에 빈 지도만 도착할 수 있다. 이 층의 구역이 조회되는 시점부터 사용한다.
		if not synced and NavigationServer3D.map_get_iteration_id(map) > 0:
			synced = NavigationServer3D.map_get_closest_point_owner(map,Vector3.ZERO)==region
		return synced

	func release() -> void:
		if region.is_valid():
			NavigationServer3D.free_rid(region)
			region=RID()
		if map.is_valid():
			NavigationServer3D.free_rid(map)
			map=RID()
		state=EMPTY


func dispose() -> void:
	for storey: Storey in levels.values():storey.release()
	levels.clear()


var id := ""
var used := 0.0
var hall: Stair
var door := Vector2.ZERO # 현관 중심. 백운시 북서 모서리 기준 (m)
var levels := {} # 층 → Storey. 옥상은 hall.count다
var _turn := Basis.IDENTITY
var _relief: Relief
var _gap := 0.6
var _cell := FINE
var _outline := PackedVector2Array()
var _slab := PackedVector3Array() # 계단 구멍을 뺀 위층 바닥
var _line := PackedVector3Array()
var _patch: Node3D
var _house := {}


func setup(patch: Node3D, house: Dictionary) -> void:
	var entry: Dictionary = house.entry
	id = entry.id
	_relief = patch.relief
	door = patch.nw - Relief.START + entry.at
	_turn = Basis(Vector3.UP, atan2(entry.out.x, entry.out.y))
	_gap = clampf(entry.width * 0.5 - 0.25, 0.15, 0.7)
	var probe := Interior.new()
	_outline = probe.layout(patch, house)
	hall = probe.hall
	_cell = COARSE if probe.dims.get_area() > WIDE else FINE
	probe.free()
	attach(patch, house)


## 구역을 다시 불러오면 노드와 건물 기록이 새것으로 바뀐다.
func attach(patch: Node3D, house: Dictionary) -> void:
	_patch = patch
	_house = house


func present() -> bool:
	return is_instance_valid(_patch) and _patch.is_inside_tree()


func from_city(at: Vector3) -> Vector3:
	return _turn.transposed() * (at - Vector3(door.x, 0.0, door.y))


func to_city(p: Vector3) -> Vector3:
	return _turn * p + Vector3(door.x, 0.0, door.y)


## base는 지금 지도 원점의 백운시 좌표다. 큰 좌표를 거치지 않아 발의 위치가 떨리지 않는다.
func to_local(world: Vector3, base: Vector2) -> Vector3:
	return _turn.transposed() * Vector3(world.x - (door.x - base.x), world.y, world.z - (door.y - base.y))


func gate(outside: bool) -> Vector3:
	var p := Vector2(0.0, OUTER if outside else -INNER)
	return to_city(Vector3(p.x, _terrain(p), p.y))


## 문턱을 곧장 지날 수 있는 자리인지. 건너는 도중에 목표가 바뀌어도 되돌아가지 않는다.
func doorway(local: Vector3) -> bool:
	return absf(local.x) <= _gap and absf(local.z) <= 1.0 and absf(local.y - _terrain(Vector2(local.x, local.z))) < 1.2


func _terrain(p: Vector2) -> float:
	var at := _turn * Vector3(p.x, 0.0, p.y)
	return _relief.altitude(Relief.START + door + Vector2(at.x, at.z))


func _floor(level: int, p: Vector2) -> float:
	if level<0:return hall.below.bottom
	return hall.y0 + level * Stair.RISE if level > 0 else _terrain(p)


func _progress(p: Vector2) -> float:
	return clampf((p.x - hall.foot.x) * hall.direction / Stair.RUN, 0.0, 1.0)


## 발밑의 실제 높이. y는 지금 발의 높이이며, 겹친 층과 계단 가운데 디딜 수 있는 면을 고른다.
func height(p: Vector2, y: float) -> float:
	if hall.below.on_flight(hall,p,y):
		if hall.box.has_point(p):return hall.below.bottom+_progress(p)*Stair.RISE
		return hall.below.bottom
	if hall.count <= 1:
		return _terrain(p)
	var climb := (y + 0.45 - hall.y0) / Stair.RISE
	if hall.box.has_point(p):
		var part := _progress(p)
		var flight := mini(floori(climb - part), hall.count - 1)
		if flight < 0:
			return _terrain(p)
		var ramp := hall.y0 + (flight + part) * Stair.RISE
		return maxf(ramp, _terrain(p)) if flight == 0 else ramp
	return _floor(clampi(floori(climb), 0, hall.count), p)


## x는 층, y는 계단 위인지(1). 계단은 아래층 번호로 부른다.
func spot(local: Vector3) -> Vector2i:
	var p := Vector2(local.x, local.z)
	if hall.below.on_flight(hall,p,local.y):
		return Vector2i(-1,int(hall.box.has_point(p)))
	if hall.count <= 1:return Vector2i.ZERO
	if hall.box.has_point(p):
		var flight := floori((local.y + 0.45 - hall.y0) / Stair.RISE - _progress(p))
		return Vector2i(mini(flight, hall.count - 1), 1) if flight >= 0 else Vector2i.ZERO
	return Vector2i(clampi(roundi((local.y - hall.y0) / Stair.RISE), 0, hall.count), 0)


# level층에서 올라가기 시작하는 자리
func _toe(level: int) -> Vector3:
	var p := Vector2(hall.foot.x - hall.direction * LAND, hall.foot.y)
	return Vector3(p.x, _floor(level, p), p.y)


# level층 계단을 다 올라 level+1층에 닿는 자리
func _head(level: int) -> Vector3:
	var p:=Vector2(hall.foot.x + hall.direction * (Stair.RUN + LAND),hall.foot.y)
	return Vector3(p.x,_floor(level+1,p),p.y)


## from에서 to까지의 실내 길. ready가 거짓이면 아직 굽는 중이고, points에는 먼저 걸어도 되는 만큼만 담는다.
func route(from: Vector3, to: Vector3, side: float) -> Dictionary:
	_line = PackedVector3Array()
	var a := spot(from)
	var b := spot(to)
	if a.y == 1 and a == b:
		_line.append(to)
		return _result(REACHED)
	var last := b.x + (1 if b.y == 1 and a.x > b.x else 0)
	var here := from
	var level := a.x
	var landed := a.y == 1
	if landed:
		if last > level:
			here = _head(level)
			level += 1
		else:
			here = _toe(level)
		_line.append(here)
	while level != last:
		var up := last > level
		var start := _toe(level) if up else _head(level - 1)
		if landed:
			_round(level, up, side)
		else:
			var found := _cross(level, here, start)
			if found != REACHED:
				return _result(found)
		here = _head(level) if up else _toe(level - 1)
		_line.append(start)
		_line.append(here)
		level += 1 if up else -1
		landed = true
	if b.y == 0:
		return _result(_cross(level, here, to))
	var low := last == b.x
	var entry := _toe(b.x) if low else _head(b.x)
	if not landed:
		var found := _cross(level, here, entry)
		if found != REACHED:
			return _result(found)
	elif here.distance_to(entry) > 0.1:
		_round(level, low, side)
	_line.append(entry)
	_line.append(to)
	return _result(REACHED)


func _result(found: int) -> Dictionary:
	return {"points": _line, "ready": found != WAIT, "reached": found == REACHED}


# 가구가 없는 계단 둘레를 돌아 다음 계단으로 간다. 지나가기만 하는 층은 굽지 않는다.
func _round(level: int, to_toe: bool, side: float) -> void:
	var y := hall.y0 + level * Stair.RISE
	var z := hall.foot.y + side * (Stair.HALF + LANE)
	var far := Vector3(hall.foot.x + hall.direction * (Stair.RUN + LANE), y, z)
	var near := Vector3(hall.foot.x - hall.direction * LANE, y, z)
	_line.append(far if to_toe else near)
	_line.append(near if to_toe else far)


func _cross(level: int, from: Vector3, to: Vector3) -> int:
	var storey := want(level)
	if storey.state == Storey.EMPTY:
		return BLOCKED
	if not storey.usable():
		return WAIT
	var path := NavigationServer3D.map_get_path(storey.map, from, to, true)
	if path.is_empty():
		return WAIT
	for p in path:
		var at := Vector3(p.x, _floor(level, Vector2(p.x, p.z)), p.z)
		if _line.is_empty() or _line[_line.size() - 1].distance_to(at) > 0.04:
			_line.append(at)
	var end := path[path.size() - 1]
	# 벽과 가구 곁의 목표는 몸이 들어가는 가장 가까운 자리까지 가면 닿은 것으로 본다.
	return REACHED if Vector2(end.x - to.x, end.z - to.z).length() < 0.7 else BLOCKED


## 층을 쓰겠다고 알린다. 없으면 굽기 차례에 넣는다.
func want(level: int) -> Storey:
	var storey: Storey = levels.get(level)
	if storey == null:
		storey = Storey.new()
		storey.mark = _signature(level)
		levels[level] = storey
	return storey


# 가벽 철거와 문을 막은 가구만 층의 배치를 바꾼다.
func _signature(level: int) -> int:
	var row: Dictionary = _relief.addresses.alterations.get(id, {})
	var bits: Array = [row.get("board", -1) if level == 0 else -1]
	var walls: Dictionary = row.get("walls", {})
	var prefix := "%d:" % level
	for key: String in walls:
		if key.begins_with(prefix):
			bits.append(key)
	return hash(bits)


## 배치가 바뀐 층을 버리고 다시 굽는다. 하나라도 바뀌었으면 참이다.
func refresh() -> bool:
	var changed := false
	for level: int in levels.keys():
		var storey: Storey = levels[level]
		if storey.mark != _signature(level):
			storey.release()
			levels.erase(level)
			want(level)
			changed = true
	return changed


const NONE := -2 # -1은 지하 1층이다.
func queued() -> int:
	for level: int in levels:
		var storey: Storey = levels[level]
		if storey.state == Storey.QUEUED:
			return level
	return NONE


## 끝난 굽기를 지도에 올리고, 아직 굽는 층의 수를 돌려준다.
func collect() -> int:
	var busy := 0
	for storey: Storey in levels.values():
		if storey.state != Storey.BAKING:
			continue
		if storey.done.has("ok"):
			storey.publish(_cell, TALL)
		else:
			busy += 1
	return busy


## 한 층의 바닥과 가구 자리를 모아 작업 스레드에서 굽는다. live는 이미 그 층을 보이는 실내, stand는 격리된 작업대다.
func start(level: int, live: Node3D, stand: Node3D) -> void:
	var storey := want(level)
	var source := NavigationMeshSourceGeometryData3D.new()
	_lay_floor(level, source)
	if live:
		_obstruct(live.fittings, live.fittings.transform, level, source)
	else:
		var room := Interior.new()
		room.collision_only = true
		room.layout(_patch, _house)
		stand.global_transform = _patch.global_transform
		stand.add_child(room)
		room.level(level)
		_obstruct(room.fittings, room.fittings.transform, level, source)
		stand.remove_child(room)
		room.queue_free()
	if not source.has_data():
		storey.state = Storey.EMPTY
		return
	var mesh := NavigationMesh.new()
	mesh.cell_size = _cell
	mesh.cell_height = TALL
	mesh.agent_radius = BODY
	mesh.agent_height = 1.75
	mesh.agent_max_climb = 0.25
	mesh.agent_max_slope = 45.0
	mesh.region_min_size = 2.0
	mesh.edge_max_error = 1.0
	storey.mesh = mesh
	storey.state = Storey.BAKING
	# 굽는 동안 이 건물을 버려도 콜백은 사전 하나만 건드린다.
	var done := storey.done
	NavigationServer3D.bake_from_source_geometry_data_async(mesh, source, func() -> void: done["ok"] = true)


# 바닥은 외곽선과 중정, 계단 구멍에서 끝난다. 굽는 쪽이 가장자리를 몸의 반지름만큼 깎으므로 벽을 따로 넣지 않는다.
func _lay_floor(level: int, source: NavigationMeshSourceGeometryData3D) -> void:
	var faces := PackedVector3Array()
	var lift := 0.0
	if level<0:
		var a:=hall.below.area
		var p:=Vector3(a.position.x,0,a.position.y)
		var x:=Vector3.RIGHT*a.size.x
		var z:=Vector3.BACK*a.size.y
		faces=PackedVector3Array([p,p+x,p+z,p+x,p+x+z,p+z])
		lift=hall.below.bottom
	elif level > 0:
		if _slab.is_empty():
			_slab = hall.upper_mesh(_outline, _house.roof).get_faces()
		faces = _slab
		lift = hall.y0 + level * Stair.RISE
	else:
		faces = _ground_faces()
	var both := PackedVector3Array()
	for i in range(0, faces.size() - 2, 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		if absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) < 0.0002:
			continue
		# 외곽선이 감긴 방향은 건물마다 다르다. 양면을 넣어 어느 쪽이든 위를 보는 면이 남게 한다.
		both.append_array(PackedVector3Array([a, b, c, a, c, b]))
	if not both.is_empty():
		source.add_faces(both, Transform3D(Basis.IDENTITY, Vector3.UP * lift))
	if level in [0,-1] and not hall.below.kind.is_empty():
		_hole(source,hall.box,lift if level<0 else hall.below.lip)
		if hall.below.ladder.is_finite():_hole(source,hall.below.opening,hall.below.lip if level==0 else lift)
	elif level == 0 and hall.count > 1:
		var x0 := hall.foot.x
		var x1 := x0 + hall.direction * HEADROOM
		var z0 := hall.foot.y - Stair.HALF - 0.05
		var z1 := hall.foot.y + Stair.HALF + 0.05
		var low := PackedVector3Array([Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)])
		source.add_projected_obstruction(low, hall.y0 - 2.0, 5.0, false)


func _hole(source:NavigationMeshSourceGeometryData3D, rect:Rect2, y:float) -> void:
	var outline:=PackedVector3Array()
	for pt in [rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)]:
		outline.append(Vector3(pt.x,0,pt.y))
	source.add_projected_obstruction(outline,y-2.,5.,false)


# 1층은 room.gd의 바닥처럼 지형 격자를 따라 자른다.
func _ground_faces() -> PackedVector3Array:
	var pen := SurfaceTool.new()
	pen.begin(Mesh.PRIMITIVE_TRIANGLES)
	pen.set_normal(Vector3.UP)
	var roof: PackedInt32Array = _house.roof
	var pts: PackedVector2Array = _house.pts
	for j in range(0, roof.size() - 2, 3):
		var c := pts[roof[j + 2]]
		_relief.strip(pen, _patch.nw, [pts[roof[j]], pts[roof[j + 1]], c, c], 0.5, 0.0, 1.0, 0.0)
	var arrays := pen.commit_to_arrays()
	if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
		return PackedVector3Array()
	var faces: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var entry: Dictionary = _house.entry
	var frame := Transform3D(_turn, Vector3(entry.at.x, 0.0, entry.at.y))
	return frame.affine_inverse() * faces


func _obstruct(node: Node, pose: Transform3D, level: int, source: NavigationMeshSourceGeometryData3D) -> void:
	for child in node.get_children():
		if not child is Node3D:
			continue
		var at: Transform3D = pose * child.transform
		if not child is CollisionShape3D:
			_obstruct(child, at, level, source)
		elif child.shape and not child.disabled:
			_block(child.shape, at, level, source)


# 가구를 바닥에 비친 볼록한 자리로 바꾼다. 윗면이 남지 않아 책상 위로 올라가는 길이 생기지 않는다.
func _block(shape: Shape3D, at: Transform3D, level: int, source: NavigationMeshSourceGeometryData3D) -> void:
	var low := INF
	var high := -INF
	var flat := PackedVector2Array()
	for corner in _corners(shape):
		var p := at * corner
		low = minf(low, p.y)
		high = maxf(high, p.y)
		flat.append(Vector2(p.x, p.z))
	var hull := Geometry2D.convex_hull(flat)
	if hull.size() < 4:
		return
	hull.remove_at(hull.size() - 1)
	var center := Vector2.ZERO
	for p in hull:
		center += p / hull.size()
	var ground := _floor(level, center)
	if high < ground + 0.16 or low > ground + 1.75:
		return
	var ring := PackedVector3Array()
	for p in hull:
		ring.append(Vector3(p.x, 0.0, p.y))
	source.add_projected_obstruction(ring, ground - 0.8, 1.6, false)


static func _corners(shape: Shape3D) -> PackedVector3Array:
	var result := PackedVector3Array()
	if shape is CylinderShape3D:
		var drum := shape as CylinderShape3D
		for i in 12:
			var way := Vector2.from_angle(i * TAU / 12.0) * drum.radius * 1.035
			result.append(Vector3(way.x, -drum.height * 0.5, way.y))
			result.append(Vector3(way.x, drum.height * 0.5, way.y))
		return result
	var bounds := AABB()
	if shape is BoxShape3D:
		var size := (shape as BoxShape3D).size
		bounds = AABB(-size * 0.5, size)
	else:
		bounds = shape.get_debug_mesh().get_aabb()
	for i in 8:
		result.append(bounds.get_endpoint(i))
	return result
