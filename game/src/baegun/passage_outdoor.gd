extends RefCounted
## 인물 둘레 48 m의 실외 격자. 건물과 물은 한 번만 새기고, 세워 둔 차와 주둔지 시설은 길을 찾을 때 다시 얹는다.
## 건물은 문이 열려 있어도 통째로 막는다. 드나드는 길은 passage.gd가 현관으로만 잇는다.
## 좌표는 백운시 북서 모서리 기준이다. 칸이 0.25 m라서 256 m 구역과 2 m 지표가 정확히 나누어떨어진다.
const Relief := preload("res://src/baegun/relief.gd")
const Atlas := preload("res://src/korea/atlas.gd")
const CELL := 0.25
const HALF := 24.0
const SPACING := 16.0
const CLEAR := 0.45
const KEEP := 6
const BUDGET := 1500 ## 격자를 새기는 데 한 틱에 쓰는 시간 (µs)
const REACH := 16 ## 막힌 자리에서 빈 칸을 찾는 범위 (칸)
enum {FRAME, WATER, ROADS, WALLS}


class Lot:
	var area := Rect2()
	var grid := AStarGrid2D.new()
	var tasks: Array = []
	var cursor := 0
	var wet := false
	var ready := false
	var missing: Array[int] = [] # 아직 불러오지 않은 구역
	var extra: Array[Vector2i] = [] # 차와 주둔지 시설이 막은 칸
	var mark := 0
	var used := 0.0


var _lots := {}


func reset() -> void:
	_lots.clear()


func tick(s, clock: float) -> void:
	var stop := Time.get_ticks_usec() + BUDGET
	for lot: Lot in _lots.values():
		if lot.ready:
			continue
		while lot.cursor < lot.tasks.size():
			_work(s, lot, lot.tasks[lot.cursor])
			lot.cursor += 1
			if Time.get_ticks_usec() >= stop:
				return
		lot.tasks.clear()
		lot.ready = true
	if _lots.size() > KEEP:
		var oldest := Vector2i.ZERO
		var age := INF
		for key: Vector2i in _lots:
			var lot: Lot = _lots[key]
			if lot.used < age:
				age = lot.used
				oldest = key
		if clock - age > 6.0:
			_lots.erase(oldest)


## ready가 거짓이면 격자를 새기는 중이다. 목표가 창 밖이면 그쪽 가장자리까지만 가고 reached는 거짓이다.
func path(s, from: Vector2, to: Vector2, clock: float) -> Dictionary:
	var points := PackedVector2Array()
	var lot := _lot(s, from)
	lot.used = clock
	if not lot.ready:
		return {"points": points, "ready": false, "reached": false}
	_overlay(s, lot)
	var area := lot.area.grow(-0.6)
	var inside := area.has_point(to)
	var end := to
	if not inside:
		var way := to - from
		var part := 1.0
		for axis in 2:
			if way[axis] > 0.0:
				part = minf(part, (area.end[axis] - from[axis]) / way[axis])
			elif way[axis] < 0.0:
				part = minf(part, (area.position[axis] - from[axis]) / way[axis])
		end = from + way * clampf(part, 0.0, 1.0)
	var grid := lot.grid
	var first := _free(grid, _cell(from))
	var last := _free(grid, _cell(end))
	if grid.is_point_solid(first) or grid.is_point_solid(last):
		return {"points": points, "ready": true, "reached": false}
	var ids := grid.get_id_path(first, last, true)
	if ids.is_empty():
		return {"points": points, "ready": true, "reached": false}
	var line := PackedVector2Array()
	for id in ids:
		line.append(_center(id))
	var eye := from
	if first != _cell(from):
		eye = line[0]
		points.append(eye)
	# 가까운 칸부터 성큼성큼 짚어 곧장 보이는 마지막 칸만 남긴다.
	var k := 0
	while k < line.size() - 1:
		var far := k + 1
		while far + 4 < line.size() and _sees(grid, eye, line[far + 4]):
			far += 4
		while far + 1 < line.size() and _sees(grid, eye, line[far + 1]):
			far += 1
		eye = line[far]
		points.append(eye)
		k = far
	var reached := inside and ids[ids.size() - 1] == last and _center(last).distance_to(to) < 1.2
	if reached and last == _cell(to):
		if points.is_empty() or k == 0:
			points.append(to)
		else:
			points[points.size() - 1] = to
	return {"points": points, "ready": true, "reached": reached}


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i((p / CELL).floor())


static func _center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2.ONE * 0.5) * CELL


func _sees(grid: AStarGrid2D, from: Vector2, to: Vector2) -> bool:
	var count := ceili(from.distance_to(to) / 0.15)
	for i in range(1, count + 1):
		var cell := _cell(from.lerp(to, float(i) / count))
		if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell):
			return false
	return true


func _free(grid: AStarGrid2D, wanted: Vector2i) -> Vector2i:
	var cell := wanted.clamp(grid.region.position, grid.region.end - Vector2i.ONE)
	for reach in REACH:
		var best := cell
		var gap := INF
		for x in range(-reach, reach + 1):
			for z in range(-reach, reach + 1):
				if maxi(absi(x), absi(z)) != reach:
					continue
				var other := cell + Vector2i(x, z)
				if not grid.is_in_boundsv(other) or grid.is_point_solid(other):
					continue
				var distance := Vector2(x, z).length_squared()
				if distance < gap:
					gap = distance
					best = other
		if gap < INF:
			return best
	return cell


func _lot(s, at: Vector2) -> Lot:
	var key := Vector2i((at / SPACING).round())
	var lot: Lot = _lots.get(key)
	if lot != null and lot.ready:
		for block in lot.missing:
			if s.walk.blocks.has(block):
				lot = null
				break
	if lot == null:
		lot = Lot.new()
		lot.area = Rect2(Vector2(key) * SPACING - Vector2.ONE * HALF, Vector2.ONE * HALF * 2.0)
		_prepare(s, lot)
		_lots[key] = lot
	return lot


# 구역 노드는 새기는 도중에 사라질 수 있다. 외곽선과 도로 기록만 먼저 뽑아 둔다.
func _prepare(s, lot: Lot) -> void:
	lot.tasks.append([FRAME])
	var low := Vector2i((lot.area.position / 2.0).floor())
	var high := Vector2i((lot.area.end / 2.0).floor())
	for row in range(low.y, high.y):
		lot.tasks.append([WATER, low.x, high.x, row])
	for corner: Vector2 in [lot.area.position, lot.area.end, Vector2(lot.area.position.x, lot.area.end.y), Vector2(lot.area.end.x, lot.area.position.y)]:
		var block := Atlas.key_of(Relief.START + corner)
		if not s.walk.blocks.has(block) and not lot.missing.has(block):
			lot.missing.append(block)
	var walls: Array = []
	for patch in s.walk.blocks.values():
		var corner: Vector2 = patch.nw - Relief.START
		if not lot.area.intersects(Rect2(corner, Vector2.ONE * Atlas.SIZE).grow(Atlas.MARGIN + 6.0)):
			continue
		lot.tasks.append([ROADS, corner, patch.source.roads])
		for ring in patch.streets.footprints:
			if lot.area.grow(5.).has_point(corner+ring[0]):walls.append([WALLS,corner,ring])
		var box := Rect2(lot.area.position - corner, lot.area.size).grow(CLEAR + CELL)
		var from := Vector2i((box.position / patch.BUCKET).floor())
		var to := Vector2i((box.end / patch.BUCKET).floor())
		for x in range(from.x, to.x + 1):
			for z in range(from.y, to.y + 1):
				var cell := Vector2i(x, z)
				for house: Dictionary in patch._buckets.get(cell, []):
					var bounds: Rect2 = house.bounds
					# 여러 칸에 걸친 건물은 겹치기 시작하는 칸에서 한 번만 넣는다.
					if box.intersects(bounds) and cell == Vector2i((box.position.max(bounds.position) / patch.BUCKET).floor()):
						walls.append([WALLS, corner, house.rings[0]])
	lot.tasks.append_array(walls)


func _work(s, lot: Lot, task: Array) -> void:
	match task[0]:
		FRAME:
			lot.grid.region = Rect2i(_cell(lot.area.position), Vector2i.ONE * roundi(HALF * 2.0 / CELL))
			lot.grid.cell_size = Vector2.ONE * CELL
			lot.grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
			lot.grid.update()
		WATER:
			var row: int = task[3]
			for x in range(task[1], task[2]):
				if _water(s.walk, Relief.START + Vector2(x * 2 + 1, row * 2 + 1)):
					lot.wet = true
					lot.grid.fill_solid_region(Rect2i(x * 8, row * 8, 8, 8))
		ROADS:
			# 물 위로 난 다리를 다시 연다. 건물은 이 뒤에 새긴다.
			if lot.wet:
				_open_roads(lot, task[1], task[2])
		WALLS:
			# 건물마다 감긴 방향이 다르다. 원본을 건드리지 않고 한 방향으로 맞춘 뒤 넓힌다.
			var outline: PackedVector2Array = task[2].duplicate()
			if Geometry2D.is_polygon_clockwise(outline):
				outline.reverse()
			for ring: PackedVector2Array in Geometry2D.offset_polygon(outline, CLEAR):
				_fill(lot.grid, task[1], ring, true)


func _water(walk, at: Vector2) -> bool:
	var tile: Vector2 = (at / walk.GROUND_SIZE).floor()
	if not walk.terrain.has(int(tile.y) * Atlas.STRIDE + int(tile.x)):
		return false
	return walk.land_at(at) in [0, 8]


func _open_roads(lot: Lot, corner: Vector2, roads: Array) -> void:
	for road: Dictionary in roads:
		var half: float = road.size_m * 0.5
		var pts: PackedVector2Array = road.pts
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var b := pts[i]
			if not lot.area.intersects(Rect2(corner + a, Vector2.ZERO).expand(corner + b).grow(half)):
				continue
			var side := a.direction_to(b).orthogonal() * half
			_fill(lot.grid, corner, PackedVector2Array([a - side, a + side, b + side, b - side]), false)


# 칸의 중심이 다각형 안에 드는 구간을 가로줄마다 채운다. ring은 구역 안 좌표다.
func _fill(grid: AStarGrid2D, corner: Vector2, ring: PackedVector2Array, solid: bool) -> void:
	var shift := Vector2i((corner / CELL).round())
	var low := INF
	var high := -INF
	for p in ring:
		low = minf(low, p.y)
		high = maxf(high, p.y)
	var first := maxi(floori(low / CELL), grid.region.position.y - shift.y)
	var last := mini(floori(high / CELL), grid.region.end.y - 1 - shift.y)
	for j in range(first, last + 1):
		var z := (j + 0.5) * CELL
		var cuts := PackedFloat32Array()
		for k in ring.size():
			var a := ring[k - 1]
			var b := ring[k]
			if (a.y > z) != (b.y > z):
				cuts.append(a.x + (b.x - a.x) * (z - a.y) / (b.y - a.y))
		cuts.sort()
		for k in range(0, cuts.size() - 1, 2):
			var x0 := ceili(cuts[k] / CELL - 0.5)
			var x1 := floori(cuts[k + 1] / CELL - 0.5)
			if x1 >= x0:
				grid.fill_solid_region(Rect2i(x0 + shift.x, j + shift.y, x1 - x0 + 1, 1), solid)


# 차는 언제든 옮겨지고 주둔지는 가까이 가야 세워진다. 자리가 바뀐 때만 막은 칸을 풀고 다시 얹는다.
func _overlay(s, lot: Lot) -> void:
	var base: Vector2 = s.walk.origin - Relief.START
	var boxes: Array = []
	for drive in [s.scene.drive] + s.link.vehicles.values():
		if is_instance_valid(drive) and drive._car.is_inside_tree() and drive._car._solid.collision_layer != 0:
			_box(boxes, lot, drive._car.global_transform, Vector2(drive.HULL.x, drive.HULL.y), base)
	for unit in s.field.units():
		if unit.number < 0 or not is_instance_valid(unit.camp):
			continue
		for piece in unit.camp.get_children():
			if not piece is CollisionShape3D or piece.disabled or not piece.shape is BoxShape3D:
				continue
			var size: Vector3 = piece.shape.size
			var pose: Transform3D = piece.global_transform
			var lift: float = pose.origin.y - s.walk.relief.altitude(s.walk.origin + Vector2(pose.origin.x, pose.origin.z))
			if lift + size.y * 0.5 > 0.16 and lift - size.y * 0.5 < 1.8:
				_box(boxes, lot, pose, Vector2(size.x, size.z) * 0.5, base)
	var mark := hash(boxes)
	if mark == lot.mark:
		return
	lot.mark = mark
	for cell in lot.extra:
		lot.grid.set_point_solid(cell, false)
	lot.extra.clear()
	for box: Array in boxes:
		_stamp(lot, box[0], box[1], box[2])


func _box(boxes: Array, lot: Lot, pose: Transform3D, half: Vector2, base: Vector2) -> void:
	var center := base + Vector2(pose.origin.x, pose.origin.z)
	if not lot.area.grow(half.length() + CLEAR).has_point(center):
		return
	var axis := Vector2(pose.basis.x.x, pose.basis.x.z).normalized()
	boxes.append([center.snappedf(0.02), axis.snappedf(0.002), half])


func _stamp(lot: Lot, center: Vector2, axis: Vector2, half: Vector2) -> void:
	var across := axis.orthogonal()
	var span := Vector2(absf(axis.x) * half.x + absf(across.x) * half.y, absf(axis.y) * half.x + absf(across.y) * half.y) + Vector2.ONE * CLEAR
	var low := _cell(center - span)
	var high := _cell(center + span)
	for x in range(low.x, high.x + 1):
		for z in range(low.y, high.y + 1):
			var cell := Vector2i(x, z)
			if not lot.grid.is_in_boundsv(cell) or lot.grid.is_point_solid(cell):
				continue
			var gap := _center(cell) - center
			var out := Vector2(maxf(absf(gap.dot(axis)) - half.x, 0.0), maxf(absf(gap.dot(across)) - half.y, 0.0))
			if out.length() < CLEAR:
				lot.grid.set_point_solid(cell, true)
				lot.extra.append(cell)
