extends Node3D
## 나무 울타리. 널빤지, 가로대, 기둥이 모두 작은 칸(복셀)으로 나뉘어 있어서 총에 맞은 자리만 부서진다 (scripts/plank.gd).
## 받쳐 주는 순서는 땅 → 기둥 → 가로대 → 널빤지다. 받치던 것이 없어지면 거기 달려 있던 부분이 덩어리째 떨어진다.
##   - 널빤지 뒤의 가로대가 두 줄 다 끊기면 그 널빤지가 통째로 쓰러진다
##   - 기둥 밑동이 날아가면 기둥이 쓰러지고, 양쪽 기둥을 다 잃은 가로대와 거기 달린 널빤지가 따라 무너진다

const Part := preload("res://scripts/plank.gd")
## 가로대 높이 (m)
const RAILS: Array[float] = [0.32, 0.95]

@export var planks := 8
@export var plank_size := Vector3(0.27, 1.25, 0.05)
@export var gap := 0.03
@export var color := Color(0.56, 0.41, 0.26)
## 나무 속살 색. 튀어 나가는 작은 조각의 색이고, 부서진 자리 둘레는 겉 색과 이 색을 섞어 칠한다
@export var fresh_color := Color(0.74, 0.6, 0.42)
## 부서지는 칸 한 변의 크기 (m)
@export var voxel := 0.054

var _wood: StandardMaterial3D
var _voxel_wood: StandardMaterial3D
var _fresh_wood: StandardMaterial3D
var _plank_parts: Array[Node] = []
var _post_parts: Array[Node] = []
var _rail_parts: Array[Node] = []
var _blast_settle_queued := false


func _ready() -> void:
	add_to_group("props")
	set_meta(&"surface", &"wood")
	_wood = StandardMaterial3D.new()
	_wood.albedo_color = color
	_wood.roughness = 0.9
	_voxel_wood = StandardMaterial3D.new()                        # 칸마다 색을 따로 주는 재질
	_voxel_wood.vertex_color_use_as_albedo = true
	_voxel_wood.vertex_color_is_srgb = true
	_voxel_wood.roughness = 0.9
	_fresh_wood = StandardMaterial3D.new()
	_fresh_wood.albedo_color = fresh_color
	_fresh_wood.roughness = 0.9
	_build()


## 부서진 울타리를 다시 세운다 (F9)
func reset() -> void:
	for child in get_children():
		child.queue_free()
	_build()


## 칸이 하나라도 남아 있는 널빤지 수
func planks_standing() -> int:
	return _alive(_plank_parts).size()


## 널빤지 전체의 칸 수
func cells_total() -> int:
	var total := 0
	for i in planks:
		total += maxi(1, roundi(plank_size.x / voxel)) * maxi(1, roundi(_plank_height(i) / voxel))
	return total


## 널빤지에 아직 남아 있는 칸 수
func cells_left() -> int:
	return _count(_plank_parts)


## 뼈대(기둥과 가로대)에 아직 남아 있는 칸 수
func frame_cells_left() -> int:
	return _count(_post_parts) + _count(_rail_parts)


## 어느 부재가 부서진 뒤에 부른다. 받쳐 주던 것이 없어진 부분을 차례로 떨어뜨린다 (기둥 → 가로대 → 널빤지).
## velocity_at: 떨어지는 덩어리의 자리(월드)를 받아 처음 속도를 돌려준다. 돌려주는 값: 떨어진 덩어리 수
func settle(velocity_at: Callable, spin: float) -> int:
	var chunks := 0
	# 1) 기둥은 땅이 붙잡는다 (맨 아랫줄)
	for post in _alive(_post_parts):
		var held: PackedByteArray = post.new_mask()
		post.mark_cells_in(held, Vector2.ZERO, Vector2(post.size.x, 0.01))
		chunks += post.drop_unsupported(held, velocity_at, spin)
	# 2) 가로대는 기둥이 붙잡는다: 기둥과 겹치는 칸. 기둥의 그 높이에 칸이 남아 있어야 한다
	for rail in _alive(_rail_parts):
		var held: PackedByteArray = rail.new_mask()
		var rail_from := _corner(rail)
		for post in _alive(_post_parts):
			var post_from := _corner(post)
			if post.any_cell_in(Vector2(0.0, rail_from.y - post_from.y), Vector2(post.size.x, rail_from.y + rail.size.y - post_from.y)):
				rail.mark_cells_in(held, Vector2(post_from.x - rail_from.x, 0.0), Vector2(post_from.x + post.size.x - rail_from.x, rail.size.y))
		chunks += rail.drop_unsupported(held, velocity_at, spin)
	# 3) 널빤지는 가로대가 붙잡는다: 가로대 높이의 칸. 그 뒤에 가로대가 남아 있어야 한다
	var rails := _alive(_rail_parts)
	for plank in _alive(_plank_parts):
		var held: PackedByteArray = plank.new_mask()
		var plank_from := _corner(plank)
		var step: float = plank.size.x / plank.columns
		for rail in rails:
			var rail_from := _corner(rail)
			for column in plank.columns:
				var left: float = plank_from.x + column * step
				if rail.any_cell_in(Vector2(left - rail_from.x, 0.0), Vector2(left + step - rail_from.x, rail.size.y)):
					plank.mark_cells_in(held, Vector2(column * step, rail_from.y - plank_from.y), Vector2((column + 1) * step, rail_from.y + rail.size.y - plank_from.y))
		chunks += plank.drop_unsupported(held, velocity_at, spin)
	for parts in [_plank_parts, _post_parts, _rail_parts]:
		for part in parts.duplicate():
			part.refresh()
			if part.cells_left() <= 0:      # 칸이 다 없어진 부재는 사라진다. 목록에서도 뺀다
				parts.erase(part)
	return chunks


## 폭발은 한 번에 여러 부재를 부순다. 다 부서진 뒤(이 프레임 끝)에 한 번만 정리한다
func settle_after_blast(center: Vector3, radius: float) -> void:
	if _blast_settle_queued:
		return
	_blast_settle_queued = true
	_settle_blast.call_deferred(center, radius)


func _settle_blast(center: Vector3, radius: float) -> void:
	_blast_settle_queued = false
	settle(func(at: Vector3) -> Vector3: return Part.blast_velocity(at, center, radius) * 0.6, 5.0)


## 아직 칸이 남아 있는 부재만 (정리하는 도중에는 칸이 0인 부재가 목록에 잠깐 남아 있다)
func _alive(parts: Array[Node]) -> Array[Node]:
	var alive: Array[Node] = []
	for part in parts:
		if part.cells_left() > 0:
			alive.append(part)
	return alive


func _count(parts: Array[Node]) -> int:
	var left := 0
	for part in _alive(parts):
		left += part.cells_left()
	return left


## 부재의 왼쪽 아래 구석 (울타리 기준 x, y)
func _corner(part: Node3D) -> Vector2:
	return Vector2(part.position.x - part.size.x * 0.5, part.position.y - part.size.y * 0.5)


## 널빤지 높이를 조금씩 다르게 한다
func _plank_height(i: int) -> float:
	return plank_size.y * (1.0 - 0.05 * ((i * 7) % 3))


func _build() -> void:
	_plank_parts.clear()
	_post_parts.clear()
	_rail_parts.clear()
	var width := planks * (plank_size.x + gap) - gap
	for i in planks:                                                # 널빤지: 얇아서 한 발에 주먹만 한 구멍이 난다
		var box := Vector3(plank_size.x, _plank_height(i), plank_size.z)
		_plank_parts.append(_add_part(box, Vector3(-width * 0.5 + plank_size.x * 0.5 + i * (plank_size.x + gap), box.y * 0.5, 0.0), 0.055, 0.105, Vector2i.ZERO))
	for side in [-1.0, 1.0]:                                       # 기둥: 굵어서 한 발에 한 칸쯤 떨어진다
		var box := Vector3(0.1, plank_size.y + 0.08, 0.1)
		_post_parts.append(_add_part(box, Vector3(side * (width * 0.5 + 0.06), box.y * 0.5, 0.07), 0.0, 0.05, Vector2i.ZERO))
	for height in RAILS:                                           # 가로대: 세로로 두 칸. 같은 자리를 두세 발 맞으면 끊긴다
		_rail_parts.append(_add_part(Vector3(width + 0.1, 0.07, 0.04), Vector3(0.0, height, 0.05), 0.0, 0.04, Vector2i(0, 2)))


func _add_part(box: Vector3, at: Vector3, hole_inner: float, hole_outer: float, cells: Vector2i) -> Node:
	var part := StaticBody3D.new()
	part.set_script(Part)
	part.size = box
	part.material = _wood
	part.voxel_material = _voxel_wood
	part.chip_material = _fresh_wood
	part.color = color
	part.edge_color = color.lerp(fresh_color, 0.6)
	part.voxel = voxel
	part.cells = cells
	part.hole_inner = hole_inner
	part.hole_outer = hole_outer
	part.frame = self
	part.position = at
	add_child(part)
	return part
