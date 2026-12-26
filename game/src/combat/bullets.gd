extends Node3D
## 날아가는 총알과 명중 판정. 쏘는 쪽도 맞는 쪽도 가리지 않는다. 소리와 빛은 신호를 받은 쪽이 낸다.
##
## 총알은 발사 순간의 방향으로만 날고, 물리 틱마다 지난 위치에서 이번 위치까지를 훑어 가장 가까운 것에 맞는다.
## 끝난 총알은 비워 두었다가 다음 발사에 다시 쓴다. 날고 있는 총알의 수는 제한하지 않는다.

## 도착과 재시작 때 날고 있던 탄에 딸린 연출 기록도 버린다
signal cleared
signal fired(origin: Vector3, direction: Vector3, shooter: Node3D)
signal flew(from: Vector3, to: Vector3)
## flew와 같은 구간을 총알별로 구분해 먼저 알린다. victim은 구간 끝에서 맞은 충돌체(없으면 null), last는 이 총알의 마지막 구간인지다.
## 총알이 나는 동안 쏜 사람이 사라질 수 있어서 쏜 사람은 인스턴스 ID(없으면 0)로 넘긴다
signal swept(id: int, from: Vector3, to: Vector3, shooter_id: int, victim: Node3D, last: bool)
## victim은 맞은 충돌체다
signal struck(point: Vector3, normal: Vector3, kind: String, victim: Node3D)

const WORLD_LAYER := 1
const CHARACTER_LAYER := 2
const MAX_RANGE := 60.0
## 다시 쓰려고 남겨 두는 총알의 수. 모자라면 새로 만들고, 넘치면 버린다
const SPARE := 128
## 비운 총알의 값. 제외 목록(exclude)은 총알마다 하나씩 따로 갖는다
const BLANK := {"id": 0, "at": Vector3.ZERO, "direction": Vector3.ZERO, "speed": 0.0, "damage": 0.0, "left": 0.0,
		"shooter": null, "shooter_id": 0, "by_player": false, "harmless_to_players": false}

## 날고 있는 총알. id, at, direction, speed, damage, left(남은 거리), exclude, shooter, shooter_id, by_player, harmless_to_players.
## 끝난 총알의 딕셔너리는 다음 발사가 이어 쓰므로 다른 곳에 담아 두지 않는다
var flying: Array[Dictionary] = []

var _spare: Array[Dictionary] = []
var _last_id := 0
## 순찰병과 주민의 몸은 걷는 길을 막지 않으므로 플레이어 탄도에만 별도 검사한다.
var targets: Callable
var friendly_fire: Callable
## direction은 총알이 날아간 방향이다
signal npc_hit(shooter: Node3D, victim: Node3D, damage: float, direction: Vector3)
## 플레이어의 총알이 다른 플레이어의 체력을 실제로 깎았다. damage는 부위와 방어구까지 계산해 줄어든 체력이다.
## 총알이 나는 동안 쏜 사람이 나갔으면 shooter는 null이다
signal player_hit(shooter: Node3D, victim: Node3D, damage: float, direction: Vector3)


func _ready() -> void:
	# 물리 공간의 인물 위치는 틱이 끝날 때 갱신된다. 모두가 움직이기 전에 훑어야 화면에 보인 자세와 판정이 같다.
	process_physics_priority = -20


func _physics_process(delta: float) -> void:
	# 신호를 받은 쪽이 쏜 총알은 뒤에 붙어 이번 틱부터 난다. reset()하면 목록이 비어 여기서 끝난다
	var next := 0
	var retired := false
	while next < flying.size():
		if _advance(flying[next], delta):
			retired = true
		next += 1
	if not retired:
		return
	# 알릴 것을 모두 알린 다음, 남은 총알만 순서대로 앞으로 당긴다
	var kept := 0
	for bullet in flying:
		if bullet.left > 0.0:
			flying[kept] = bullet
			kept += 1
		else:
			_give_back(bullet)
	flying.resize(kept)


## 총알 하나를 한 틱만큼 옮기고 결과를 알린다
func _advance(bullet: Dictionary, delta: float) -> bool:
	var id: int = bullet.id
	var step := minf(bullet.speed * delta, bullet.left)
	var from: Vector3 = bullet.at
	var to: Vector3 = from + bullet.direction * step
	var hit := _contact(bullet, from, to)
	if hit.is_empty():
		bullet.left -= step
	else:
		to = hit.position
		bullet.left = 0.0
	bullet.at = to
	var last: bool = bullet.left <= 0.0
	swept.emit(id, from, to, bullet.shooter_id, hit.get("collider"), last)
	flew.emit(from, to)
	# 그사이 reset()됐으면 이 딕셔너리는 비었거나 이미 다른 총알이 쓰고 있다
	if not hit.is_empty() and bullet.id == id:
		_strike(bullet, hit)
	return last


## shooter는 충돌체이면 자기 총알에 맞지 않는다. breech는 쏘는 사람의 몸통 축, muzzle은 총구다. 둘 사이에 벽이나 사람이 있으면 총알은 거기서 멈춘다.
func fire(shooter: Node3D, breech: Vector3, muzzle: Vector3, direction: Vector3, speed: float, damage: float) -> void:
	_last_id += 1
	var bullet := _take()
	bullet.id = _last_id
	bullet.at = muzzle
	bullet.direction = direction.normalized()
	bullet.speed = speed
	bullet.damage = damage
	bullet.left = MAX_RANGE
	if shooter != null:
		bullet.shooter = shooter
		bullet.shooter_id = shooter.get_instance_id()
		bullet.by_player = shooter.is_in_group(&"characters")
		if shooter is CollisionObject3D:
			bullet.exclude.append(shooter.get_rid())
			bullet.ray.exclude = bullet.exclude
	# 발사자가 접속을 끊더라도 발사 당시의 방 규칙을 유지한다.
	bullet.harmless_to_players = bullet.by_player and friendly_fire.is_valid() and not friendly_fire.call()
	fired.emit(muzzle, bullet.direction, shooter)
	var blocked := _contact(bullet, breech, muzzle)
	if blocked.is_empty():
		flying.append(bullet)
	else:
		_strike(bullet, blocked)
		_give_back(bullet)


func reset() -> void:
	for bullet in flying:
		_give_back(bullet)
	flying.clear()
	cleared.emit()


func _take() -> Dictionary:
	if not _spare.is_empty():
		return _spare.pop_back()
	var bullet := BLANK.duplicate()
	var exclude: Array[RID] = []
	bullet.exclude = exclude
	# 한 발의 비행 중에는 발사자도 충돌 층도 바뀌지 않는다.
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = WORLD_LAYER | CHARACTER_LAYER
	ray.hit_from_inside = true
	bullet.ray = ray
	return bullet


## 쏜 사람, 방 규칙, 제외 목록이 다음 총알에 남지 않게 비워서 둔다. 총알마다 한 번만 부른다
func _give_back(bullet: Dictionary) -> void:
	bullet.merge(BLANK, true)
	bullet.exclude.clear()
	bullet.ray.exclude = bullet.exclude
	if _spare.size() < SPARE:
		_spare.append(bullet)


func _contact(bullet: Dictionary, a: Vector3, b: Vector3) -> Dictionary:
	var ray: PhysicsRayQueryParameters3D = bullet.ray
	ray.from = a
	ray.to = b
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not targets.is_valid() or not is_instance_valid(bullet.shooter) or not bullet.shooter.is_in_group(&"characters"):
		return hit
	var end: Vector3 = hit.get("position", b)
	for person: Node3D in targets.call():
		if not is_instance_valid(person) or person.trauma.dead():
			continue
		var base := person.global_position
		var top := base + Vector3.UP * 1.51
		var foot := base + Vector3.UP * 0.27
		if person.trauma.down():
			top = foot + person.global_basis * person.trauma.fall_direction * 1.34
		elif person.has_method("duck_amount"):
			top.y -= person.duck_amount() * 0.54
		var pair := Geometry3D.get_closest_points_between_segments(a, end, foot, top)
		if pair[0].distance_squared_to(pair[1]) < 0.265 * 0.265:
			# 표적 중심보다 엄폐물이 먼저인 경우에는 엄폐물이 가린다.
			if not hit.is_empty() and pair[0].is_equal_approx(end):
				continue
			end = pair[0]
			hit = {"position": end, "collider": person, "normal": -bullet.direction, "npc": true}
	return hit


func _strike(bullet: Dictionary, hit: Dictionary) -> void:
	var direction: Vector3 = bullet.direction
	var normal: Vector3 = hit.normal if not hit.normal.is_zero_approx() else -direction
	var victim: Node3D = hit.collider
	var kind := "flesh" if hit.has("npc") or victim.has_method("take_hit") else str(victim.get_meta("surface", "concrete"))
	var pvp: bool = bullet.by_player and victim.is_in_group(&"characters")
	if pvp and bullet.harmless_to_players:
		return
	# struck을 받은 쪽이 reset()하면 딕셔너리가 비므로 피해에 쓸 값을 먼저 꺼내 둔다
	var damage: float = bullet.damage
	var shooter: Node3D = bullet.shooter if is_instance_valid(bullet.shooter) else null
	struck.emit(hit.position, normal, kind, victim)
	if hit.has("npc"):
		npc_hit.emit(shooter, victim, damage, direction)
	elif victim.has_method("take_hit"):
		var before: float = victim.health.current if pvp else 0.0
		victim.take_hit(damage, direction, hit.position)
		if pvp and victim.health.current < before:
			player_hit.emit(shooter, victim, before - victim.health.current, direction)
