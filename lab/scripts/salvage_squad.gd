extends Node3D
## 선택 화면에서 Player만 떼어 갈 때에는 실행되지 않는다. 플레이용 월드의 공통 노드다.
const Enemy := preload("res://scripts/salvage_enemy.gd")
const Display := preload("res://scripts/salvage_display.gd")
const CELL := 0.4
# 착장별 남녀 한 쌍. 모델, 시작 위치(x,z), 순찰 끝점까지의 거리.
const ROSTER := [
	[preload("res://assets/character/salvage/cap_male.scn"), Vector2(-2.75, -4.1), Vector2(1.2, -0.4)],
	[preload("res://assets/character/salvage/cap_female.scn"), Vector2(4.65, 1.25), Vector2(1.5, -0.25)],
	[preload("res://assets/character/salvage/hood_male.scn"), Vector2(2.65, -4.15), Vector2(1.55, -0.35)],
	[preload("res://assets/character/salvage/hood_female.scn"), Vector2(-4.85, 2.1), Vector2(-1.7, -0.45)],
	[preload("res://assets/character/salvage/shell_male.scn"), Vector2(-5.45, -2.0), Vector2(0.15, -1.6)],
	[preload("res://assets/character/salvage/shell_female.scn"), Vector2(3.05, 3.6), Vector2(0.25, 1.05)],
]

var members: Array[Enemy] = []
var health := 100
var remaining := ROSTER.size()
var practice := false
var invulnerable := 0.0
var regroup := 0.0
var suspended := false
var _grid := AStarGrid2D.new()
var _spawn: Vector3
@onready var _player: CharacterBody3D = $"../Player"
@onready var _hud := $"../HUD"


func _ready() -> void:
	_spawn = _player.global_position
	_build_grid()
	for i in ROSTER.size():
		var row: Array = ROSTER[i]
		var enemy := Enemy.new()
		enemy.setup(row[0], row[1], row[2], i, _player, waypoint)
		enemy.touched.connect(_contact)
		members.append(enemy)
		add_child(enemy)
	var display := Display.new()
	display.squad = self
	_hud.add_child(display)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		set_practice(not practice)
		get_viewport().set_input_as_handled()


func set_practice(enabled: bool) -> void:
	if practice != enabled:
		practice = enabled
		reset()


func reset() -> void:
	health = 100
	invulnerable = 0.0
	regroup = 0.0
	remaining = 0 if practice else members.size()
	for member in members:
		member.reset()
		if practice:
			member.hide()
			member.collision_layer = 0
			member.collision_mask = 0


func _contact(damage: int) -> void:
	if invulnerable <= 0.0 and not suspended and not practice:
		health = maxi(0, health - damage)
		invulnerable = 0.72


func _editing() -> bool:
	if _hud.tuning.visible:
		return true
	for panel in get_tree().get_nodes_in_group("outfit_panel"):
		if panel.is_open():
			return true
	return false


func _physics_process(delta: float) -> void:
	suspended = _editing()
	if practice or suspended:
		return
	invulnerable = maxf(0.0, invulnerable - delta)
	regroup = maxf(0.0, regroup - delta)
	remaining = 0
	for member in members:
		member.tick(delta)
		if member.hp > 0:
			remaining += 1
	if health <= 0:
		_player.reset_to(_spawn)
		_player.get_node("Weapon").reset()
		reset()
		regroup = 2.0


## 현재 맵의 고정 상자, 벽, 과녁을 한 번만 반영한다. 움직이는 물체와 다른
## 캐릭터는 물리 충돌로 처리한다. 바닥과 이동 가능한 표면은 길을 막지 않는다.
func _build_grid() -> void:
	_grid.region = Rect2i(-75, -75, 151, 151)
	_grid.cell_size = Vector2.ONE * CELL
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for folder in [$"../Obstacles", $"../Targets"]:
		for shape in folder.find_children("*", "CollisionShape3D", true, false):
			if not shape.shape is BoxShape3D:
				continue
			var size: Vector3 = shape.shape.size
			var bounds: AABB = shape.global_transform * AABB(-size / 2.0, size)
			bounds = bounds.grow(0.36)
			var start := Vector2i((Vector2(bounds.position.x, bounds.position.z) / CELL).ceil())
			var end := Vector2i((Vector2(bounds.end.x, bounds.end.z) / CELL).floor())
			_grid.fill_solid_region(Rect2i(start, end - start + Vector2i.ONE))


## 물리 충돌로 벽에 붙으면 가장 가까운 격자점은 벽 안일 수 있다.
func _walkable(at: Vector3) -> Vector2i:
	var point := Vector2(at.x, at.z) / CELL
	var cell := Vector2i(point.round())
	if not _grid.is_in_boundsv(cell) or not _grid.is_point_solid(cell):
		return cell
	var best := cell
	var distance := INF
	for x in range(-1, 2):
		for z in range(-1, 2):
			var candidate := cell + Vector2i(x, z)
			var d := point.distance_squared_to(Vector2(candidate))
			if d < distance and _grid.is_in_boundsv(candidate) and not _grid.is_point_solid(candidate):
				best = candidate
				distance = d
	return best


func waypoint(from: Vector3, to: Vector3) -> Vector3:
	if from.distance_to(to) < 0.8:
		return to
	var start := _walkable(from)
	var end := _walkable(to)
	if not _grid.is_in_boundsv(start) or not _grid.is_in_boundsv(end):
		return to
	var path := _grid.get_id_path(start, end, true)
	if path.size() <= 2:
		return to
	var next := path[1]
	if path[2] - next == next - path[0] or (Vector2(next) * CELL - Vector2(from.x, from.z)).length() < 0.21:
		next = path[2]
	return Vector3(next.x * CELL, 0, next.y * CELL)
