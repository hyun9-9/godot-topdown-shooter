extends StaticBody3D
## 울타리를 이루는 나무 부재 하나 (널빤지, 가로대, 기둥). 작은 칸(복셀)으로 나뉘어 있어서 총에 맞은 자리만 부서진다.
## - 맞은 자리 둘레의 칸이 작은 조각으로 튀어 나가고 구멍이 남는다. 총알은 구멍으로 지나간다
## - 붙잡아 주던 것과 이어지지 않게 된 부분은 덩어리째 떨어진다. 무엇이 무엇을 붙잡는지는 scripts/fence.gd가 정한다
##   (땅 → 기둥 → 가로대 → 널빤지). 울타리 없이 혼자 쓰면 맨 아랫줄을 땅이 붙잡는다
## - 폭발은 닿는 범위만 부순다 (scripts/explosion.gd가 take_blast_within을 부른다)
## 멀쩡할 때는 상자 하나로 그리고, 처음 부서질 때 칸 단위로 바꾼다.

const Debris := preload("res://scripts/debris.gd")
const Sfx := preload("res://scripts/sfx.gd")
## 폭발 반경 중 나무가 부서지는 범위의 비율
const BLAST_BREAK := 0.55
## 폭발 범위의 가장자리에서 이 두께만큼은 확률로 부서진다 (m). 가장자리가 들쭉날쭉해진다
const BLAST_RAGGED := 0.12
## 폭발로 날아가는 덩어리 하나의 최대 크기 (칸)
const BLAST_PIECE := Vector2i(3, 4)
## 붙잡혀 있어도 이 칸 수가 안 되는 자투리는 떨어진다
const MIN_HELD := 3

var size := Vector3(0.27, 1.25, 0.05)
## 멀쩡한 겉면
var material: Material
## 칸 단위로 그릴 때 쓰는 재질 (칸마다 색을 준다)
var voxel_material: Material
## 튀어 나가는 작은 조각 (속살 색)
var chip_material: Material
var color := Color(0.56, 0.41, 0.26)
## 부서진 자리와 맞닿은 칸의 색 (속살이 드러난 느낌)
var edge_color := Color(0.67, 0.52, 0.36)
## 칸 한 변의 목표 크기 (m). 부재의 폭과 높이를 나눠떨어지게 조금 늘거나 준다
var voxel := 0.054
## 칸 수를 직접 정할 때 (가로, 세로). 0인 쪽은 voxel로 계산한다
var cells := Vector2i.ZERO
## 총알 한 발이 반드시 부수는 반지름 (m). 맞은 칸은 이 값과 상관없이 부서진다
var hole_inner := 0.055
## 이 반지름까지는 멀수록 낮은 확률로 부순다 (m). 구멍 가장자리가 들쭉날쭉해진다
var hole_outer := 0.105
## 이 부재가 속한 울타리 (scripts/fence.gd). 부서진 뒤 무엇이 떨어질지를 울타리가 정한다
var frame: Node

var columns := 0
var rows := 0

var _cell := Vector2.ZERO
## 칸마다 1(남아 있음) 또는 0. 번호는 줄 * columns + 칸, 줄 0이 맨 아래
var _filled := PackedByteArray()
var _left := 0
## 부서져서 모양과 충돌 범위를 다시 맞춰야 하는가
var _changed := false
var _box: MeshInstance3D
var _voxels: MultiMeshInstance3D
var _chip_mesh: BoxMesh
var _chip_shape: BoxShape3D


func _ready() -> void:
	columns = cells.x if cells.x > 0 else maxi(1, roundi(size.x / voxel))
	rows = cells.y if cells.y > 0 else maxi(1, roundi(size.y / voxel))
	_cell = Vector2(size.x / columns, size.y / rows)
	_filled.resize(columns * rows)
	_filled.fill(1)
	_left = columns * rows
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	_box = MeshInstance3D.new()
	_box.mesh = mesh
	add_child(_box)
	_rebuild_collision()


func cells_total() -> int:
	return columns * rows


func cells_left() -> int:
	return _left


## 이 칸이 남아 있는가 (칸, 줄. 줄 0이 맨 아래)
func has_cell(column: int, row: int) -> bool:
	return column >= 0 and column < columns and row >= 0 and row < rows and _filled[row * columns + column] == 1


## 칸마다 0이 든 표 (붙잡힌 칸을 표시할 때 쓴다)
func new_mask() -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(columns * rows)
	return mask


## 부재의 왼쪽 아래를 원점으로 한 직사각형(m)에 걸치는 남은 칸이 있는가
func any_cell_in(from: Vector2, to: Vector2) -> bool:
	var span := _cell_span(from, to)
	for row in range(span.position.y, span.end.y):
		for column in range(span.position.x, span.end.x):
			if _filled[row * columns + column] == 1:
				return true
	return false


## 그 직사각형에 걸치는 남은 칸을 mask에 표시한다
func mark_cells_in(mask: PackedByteArray, from: Vector2, to: Vector2) -> void:
	var span := _cell_span(from, to)
	for row in range(span.position.y, span.end.y):
		for column in range(span.position.x, span.end.x):
			if _filled[row * columns + column] == 1:
				mask[row * columns + column] = 1


## 총에 맞았다: 맞은 자리 둘레가 부서져 총알이 가던 쪽으로 튄다
func take_bullet(position: Vector3, direction: Vector3) -> void:
	var local := to_local(position)
	var hit := Vector2(local.x + size.x * 0.5, local.y + size.y * 0.5)
	var broken: Array[Vector2i] = []
	var nearest := Vector2i(-1, -1)
	var nearest_d := _cell.length()                 # 맞은 자리에서 칸 하나의 대각선 안에 있는 칸만 "맞은 칸"으로 본다
	for row in rows:
		for column in columns:
			if _filled[row * columns + column] == 0:
				continue
			var d := Vector2((column + 0.5) * _cell.x, (row + 0.5) * _cell.y).distance_to(hit)
			if d <= hole_inner or (d < hole_outer and randf() < 1.0 - (d - hole_inner) / (hole_outer - hole_inner)):
				broken.append(Vector2i(column, row))
			if d < nearest_d:
				nearest_d = d
				nearest = Vector2i(column, row)
	if nearest.x >= 0 and not broken.has(nearest):  # 총알이 닿았으면 가장 가까운 칸 하나는 반드시 부서진다
		broken.append(nearest)
	if broken.is_empty():
		return
	for cell in broken:
		_filled[cell.y * columns + cell.x] = 0
		_spawn_piece([Rect2i(cell, Vector2i.ONE)],
			direction * randf_range(1.0, 3.2) + Vector3(randf_range(-0.8, 0.8), randf_range(0.3, 1.6), randf_range(-0.8, 0.8)), 12.0, true)
	_left -= broken.size()
	_changed = true
	Sfx.play_surface(self, &"impact", &"wood", position)
	var push := direction * 1.2
	var fall := func(_at: Vector3) -> Vector3:
		return push + Vector3(randf_range(-0.4, 0.4), randf_range(0.0, 0.6), randf_range(-0.4, 0.4))
	if _settle(fall, 2.5) > 0:
		Sfx.play(self, &"destruction/wood", position)


## 폭발에 휘말렸다: 중심에서 반경의 BLAST_BREAK 안쪽에 있는 칸만 부서져 날아간다
func take_blast_within(center: Vector3, radius: float) -> void:
	var reach := radius * BLAST_BREAK
	var sure := reach - minf(BLAST_RAGGED, reach * 0.3)
	var blown := new_mask()
	var count := 0
	for row in rows:
		for column in columns:
			var index := row * columns + column
			if _filled[index] == 0:
				continue
			var d := to_global(_cell_center(column + 0.5, row + 0.5)).distance_to(center)
			if d <= sure or (d < reach and randf() < 1.0 - (d - sure) / (reach - sure)):
				blown[index] = 1
				_filled[index] = 0
				count += 1
	if count == 0:
		return
	_left -= count
	_changed = true
	for rect in _rects(blown, BLAST_PIECE.x, BLAST_PIECE.y):
		_spawn_piece([rect], blast_velocity(to_global(_rect_center(rect)), center, radius), 9.0, rect.size.x * rect.size.y <= 2)
	Sfx.play(self, &"destruction/wood", global_position)
	if frame != null:
		frame.settle_after_blast(center, radius)      # 한 폭발에 여러 부재가 부서지므로 울타리가 한 번에 정리한다
	else:
		_settle(func(at: Vector3) -> Vector3: return blast_velocity(at, center, radius) * 0.6, 5.0)


## 폭발 쪽에서 반경을 알려 주지 않을 때 (기본 반경 4m로 본다). 이 함수가 있어야 폭발이 이 부재를 벽으로 보지 않는다
func take_blast(center: Vector3, _direction: Vector3, _speed: float) -> void:
	take_blast_within(center, 4.0)


## 폭발 중심에서 멀어지는 쪽으로, 가까울수록 빠르게
static func blast_velocity(at: Vector3, center: Vector3, radius: float) -> Vector3:
	var offset := at - center
	var near := clampf(1.0 - offset.length() / radius, 0.0, 1.0)
	return (offset.normalized() + Vector3.UP * 0.5).normalized() * lerpf(3.0, 9.0, near) \
		+ Vector3(randf_range(-0.8, 0.8), randf_range(0.0, 1.5), randf_range(-0.8, 0.8))


## held에 표시된 칸(밖에서 붙잡아 주는 칸)과 이어지지 않은 부분을 덩어리째 떨어뜨린다.
## velocity_at: 덩어리의 자리(월드)를 받아 처음 속도를 돌려준다. 돌려주는 값: 떨어진 덩어리 수 (2칸 이하 자투리는 세지 않는다)
func drop_unsupported(held: PackedByteArray, velocity_at: Callable, spin: float) -> int:
	var chunks := 0
	for group in _loose_groups(held):
		if group.size() > 2:
			chunks += 1
		var rects := _take_group(group)
		_spawn_piece(rects, velocity_at.call(to_global(_rect_center(rects[0]))), spin, group.size() <= 2)
	return chunks


## 부서진 뒤: 모양과 충돌 범위를 남은 칸에 맞추고, 기대어 굳어 있던 조각을 다시 풀어 준다
func refresh() -> void:
	if not _changed:
		return
	_changed = false
	_wake_resting_pieces()
	if _left <= 0:
		queue_free()
		return
	_show_cells()
	_rebuild_collision()


## 부서진 뒤 떨어질 것을 떨어뜨린다. 울타리에 속해 있으면 울타리가 전체를 보고 정하고, 혼자면 맨 아랫줄을 땅이 붙잡는다
func _settle(velocity_at: Callable, spin: float) -> int:
	if frame != null:
		return frame.settle(velocity_at, spin)
	var held := new_mask()
	mark_cells_in(held, Vector2.ZERO, Vector2(size.x, 0.01))
	var chunks := drop_unsupported(held, velocity_at, spin)
	refresh()
	return chunks


## 직사각형(m)에 걸치는 칸의 범위 (칸과 줄의 처음, 그리고 개수)
func _cell_span(from: Vector2, to: Vector2) -> Rect2i:
	var first := Vector2i(clampi(floori((from.x + 0.0005) / _cell.x), 0, columns), clampi(floori((from.y + 0.0005) / _cell.y), 0, rows))
	var last := Vector2i(clampi(ceili((to.x - 0.0005) / _cell.x), 0, columns), clampi(ceili((to.y - 0.0005) / _cell.y), 0, rows))
	return Rect2i(first, (last - first).max(Vector2i.ZERO))


## 칸 좌표(칸, 줄. 소수 가능)를 부재 기준 위치로
func _cell_center(column: float, row: float) -> Vector3:
	return Vector3(-size.x * 0.5 + column * _cell.x, -size.y * 0.5 + row * _cell.y, 0.0)


func _rect_center(rect: Rect2i) -> Vector3:
	return _cell_center(rect.position.x + rect.size.x * 0.5, rect.position.y + rect.size.y * 0.5)


## 떨어져야 할 부분을 덩어리별로 찾는다 (덩어리마다 칸 번호 배열).
## 붙잡힌 칸(held)과 이어지지 않은 부분, 그리고 이어져 있어도 MIN_HELD칸이 안 되는 자투리
func _loose_groups(held: PackedByteArray) -> Array[PackedInt32Array]:
	var seen := new_mask()
	var groups: Array[PackedInt32Array] = []
	for index in columns * rows:
		if _filled[index] == 0 or seen[index] == 1:
			continue
		seen[index] = 1
		var group := PackedInt32Array([index])
		_flood(group, seen)
		var kept := false
		if group.size() >= MIN_HELD:
			for cell in group:
				if held[cell] == 1:
					kept = true
					break
		if not kept:
			groups.append(group)
	return groups


## queue에 든 칸에서 시작해 이웃한 남은 칸으로 번져 간다. 지나간 칸은 seen에 표시하고 queue에 쌓는다
func _flood(queue: PackedInt32Array, seen: PackedByteArray) -> void:
	var total := columns * rows
	var at := 0
	while at < queue.size():
		var index := queue[at]
		at += 1
		var column := index % columns
		if index >= columns and _filled[index - columns] == 1 and seen[index - columns] == 0:
			seen[index - columns] = 1
			queue.append(index - columns)
		if index + columns < total and _filled[index + columns] == 1 and seen[index + columns] == 0:
			seen[index + columns] = 1
			queue.append(index + columns)
		if column > 0 and _filled[index - 1] == 1 and seen[index - 1] == 0:
			seen[index - 1] = 1
			queue.append(index - 1)
		if column < columns - 1 and _filled[index + 1] == 1 and seen[index + 1] == 0:
			seen[index + 1] = 1
			queue.append(index + 1)


## 덩어리의 칸을 부재에서 떼어 내고, 그 모양을 직사각형 몇 개로 나눠 돌려준다
func _take_group(group: PackedInt32Array) -> Array[Rect2i]:
	var mask := new_mask()
	for index in group:
		mask[index] = 1
		_filled[index] = 0
	_left -= group.size()
	_changed = true
	return _rects(mask)


## 표시된 칸들을 되도록 큰 직사각형으로 나눈다 (mask는 비워진다)
func _rects(mask: PackedByteArray, max_width := 9999, max_height := 9999) -> Array[Rect2i]:
	var found: Array[Rect2i] = []
	for row in rows:
		for column in columns:
			if mask[row * columns + column] == 0:
				continue
			var width := 1
			while column + width < columns and width < max_width and mask[row * columns + column + width] == 1:
				width += 1
			var height := 1
			while row + height < rows and height < max_height and _row_set(mask, column, row + height, width):
				height += 1
			for y in height:
				for x in width:
					mask[(row + y) * columns + column + x] = 0
			found.append(Rect2i(column, row, width, height))
	return found


func _row_set(mask: PackedByteArray, column: int, row: int, width: int) -> bool:
	for x in width:
		if mask[row * columns + column + x] == 0:
			return false
	return true


## 떨어져 나간 조각 하나를 만든다. rects는 조각의 모양(칸 단위 직사각형들). 바닥에 남는다 (scripts/debris.gd)
func _spawn_piece(rects: Array[Rect2i], velocity: Vector3, spin: float, chip: bool) -> void:
	var count := 0
	var middle := Vector3.ZERO
	for rect in rects:
		var area := rect.size.x * rect.size.y
		count += area
		middle += _rect_center(rect) * area
	middle /= count
	var piece := RigidBody3D.new()
	piece.set_script(Debris)
	piece.set("kind", "wood_chip" if chip else "wood")
	piece.set("max_count", 240 if chip else 150)
	piece.set("settle_time", 3.0 if chip else 4.0)
	piece.collision_layer = 4
	piece.collision_mask = 1
	piece.mass = 0.05 * count
	for rect in rects:
		var box := Vector3(rect.size.x * _cell.x, rect.size.y * _cell.y, size.z) * (0.9 if chip else 0.98)
		var visual := MeshInstance3D.new()
		var collider := CollisionShape3D.new()
		if chip and rect.size == Vector2i.ONE:
			if _chip_mesh == null:
				_chip_mesh = BoxMesh.new()
				_chip_mesh.size = box
				_chip_mesh.material = chip_material
				_chip_shape = BoxShape3D.new()
				_chip_shape.size = box
			visual.mesh = _chip_mesh
			collider.shape = _chip_shape
		else:
			var mesh := BoxMesh.new()
			mesh.size = box
			mesh.material = chip_material if chip else material
			visual.mesh = mesh
			var shape := BoxShape3D.new()
			shape.size = box
			collider.shape = shape
		visual.position = _rect_center(rect) - middle
		collider.position = visual.position
		piece.add_child(visual)
		piece.add_child(collider)
	get_parent().get_parent().add_child(piece)
	piece.global_transform = global_transform.translated_local(middle)
	piece.linear_velocity = velocity
	piece.angular_velocity = Vector3(randf_range(-spin, spin), randf_range(-spin, spin), randf_range(-spin, spin))


func _show_cells() -> void:
	if _voxels == null:
		_box.queue_free()
		_box = null
		var mesh := BoxMesh.new()
		mesh.size = Vector3(_cell.x + 0.0006, _cell.y + 0.0006, size.z)   # 칸 사이로 빛이 새지 않게 아주 조금 겹친다
		mesh.material = voxel_material
		var grid := MultiMesh.new()
		grid.transform_format = MultiMesh.TRANSFORM_3D
		grid.use_colors = true
		grid.mesh = mesh
		grid.instance_count = columns * rows
		_voxels = MultiMeshInstance3D.new()
		_voxels.multimesh = grid
		add_child(_voxels)
	var shown := 0
	for row in rows:
		for column in columns:
			if _filled[row * columns + column] == 0:
				continue
			_voxels.multimesh.set_instance_transform(shown, Transform3D(Basis.IDENTITY, _cell_center(column + 0.5, row + 0.5)))
			_voxels.multimesh.set_instance_color(shown, edge_color if _is_broken_edge(column, row) else color)
			shown += 1
	_voxels.multimesh.visible_instance_count = shown


## 부서진 자리와 맞닿은 칸인가 (부재의 원래 가장자리는 아니다)
func _is_broken_edge(column: int, row: int) -> bool:
	return (column > 0 and _filled[row * columns + column - 1] == 0) or (column < columns - 1 and _filled[row * columns + column + 1] == 0) \
		or (row > 0 and _filled[(row - 1) * columns + column] == 0) or (row < rows - 1 and _filled[(row + 1) * columns + column] == 0)


## 남은 칸을 직사각형 몇 개로 묶어 충돌 모양으로 쓴다. 구멍에는 충돌 모양이 없어서 총알과 몸이 지나간다
func _rebuild_collision() -> void:
	for owner_id in get_shape_owners():
		remove_shape_owner(owner_id)
	for rect in _rects(_filled.duplicate()):
		var shape := BoxShape3D.new()
		shape.size = Vector3(rect.size.x * _cell.x, rect.size.y * _cell.y, size.z)
		var owner_id := create_shape_owner(self)
		shape_owner_set_transform(owner_id, Transform3D(Basis.IDENTITY, _rect_center(rect)))
		shape_owner_add_shape(owner_id, shape)


## 이 부재에 기대거나 얹혀서 굳어 있던 조각은 받침이 없어졌을 수 있으니 다시 떨어지게 한다
func _wake_resting_pieces() -> void:
	var near := maxf(size.x, size.y)
	for group in ["debris_wood", "debris_wood_chip"]:
		for piece in get_tree().get_nodes_in_group(group):
			if piece.freeze and piece.global_position.y > 0.12 and piece.global_position.distance_to(global_position) < near:
				piece.wake()
