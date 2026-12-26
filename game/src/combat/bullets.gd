extends Node3D
## 날아가는 총알과 명중 판정. 쏘는 쪽도 맞는 쪽도 가리지 않는다. 소리와 빛은 신호를 받은 쪽이 낸다.
##
## 총알은 발사 순간의 방향으로만 날고, 물리 틱마다 지난 위치에서 이번 위치까지를 훑어 가장 가까운 것에 맞는다.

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

## 날고 있는 총알. id, at, direction, speed, damage, left(남은 거리), exclude, shooter, shooter_id
var flying: Array[Dictionary] = []

var _last_id := 0
## 순찰병과 주민의 몸은 걷는 길을 막지 않으므로 플레이어 탄도에만 별도 검사한다.
var targets: Callable
var friendly_fire: Callable
signal npc_hit(shooter: Node3D, victim: Node3D, damage: float)


func _ready() -> void:
	# 물리 공간의 인물 위치는 틱이 끝날 때 갱신된다. 모두가 움직이기 전에 훑어야 화면에 보인 자세와 판정이 같다.
	process_physics_priority = -20


func _physics_process(delta: float) -> void:
	var still_flying: Array[Dictionary] = []
	for bullet in flying:
		var step := minf(bullet.speed * delta, bullet.left)
		var from: Vector3 = bullet.at
		var to: Vector3 = from + bullet.direction * step
		var hit := _contact(bullet, from, to)
		var end: Vector3 = to if hit.is_empty() else hit.position
		var last: bool = not hit.is_empty() or bullet.left - step <= 0.0
		swept.emit(bullet.id, from, end, bullet.shooter_id, hit.get("collider"), last)
		flew.emit(from, end)
		if not hit.is_empty():
			_strike(bullet, hit)
			continue
		bullet.at = to
		bullet.left -= step
		if bullet.left > 0.0:
			still_flying.append(bullet)
	flying = still_flying


## shooter는 충돌체이면 자기 총알에 맞지 않는다. breech는 쏘는 사람의 몸통 축, muzzle은 총구다. 둘 사이에 벽이나 사람이 있으면 총알은 거기서 멈춘다.
func fire(shooter: Node3D, breech: Vector3, muzzle: Vector3, direction: Vector3, speed: float, damage: float) -> void:
	var exclude: Array[RID] = []
	if shooter is CollisionObject3D:
		exclude.append(shooter.get_rid())
	_last_id += 1
	var bullet := {"id": _last_id, "at": muzzle, "direction": direction.normalized(), "speed": speed, "damage": damage,
			"left": MAX_RANGE, "exclude": exclude, "shooter": shooter,
			"shooter_id": shooter.get_instance_id() if shooter != null else 0}
	# 발사자가 접속을 끊더라도 발사 당시의 방 규칙을 유지한다.
	if friendly_fire.is_valid() and is_instance_valid(shooter) and shooter.is_in_group(&"characters"):
		bullet.harmless_to_players = not friendly_fire.call()
	fired.emit(muzzle, bullet.direction, shooter)
	var blocked := _contact(bullet, breech, muzzle)
	if blocked.is_empty():
		flying.append(bullet)
	else:
		_strike(bullet, blocked)


func reset() -> void:
	flying.clear()
	cleared.emit()


func _contact(bullet: Dictionary, a: Vector3, b: Vector3) -> Dictionary:
	var hit := _sweep(a, b, bullet.exclude)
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


func _sweep(from: Vector3, to: Vector3, exclude: Array[RID]) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_LAYER | CHARACTER_LAYER, exclude)
	# 틱 사이에 인물이 총알 위로 걸어 들어온 경우
	query.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(query)


func _strike(bullet: Dictionary, hit: Dictionary) -> void:
	var normal: Vector3 = hit.normal if not hit.normal.is_zero_approx() else -bullet.direction
	var victim: Node3D = hit.collider
	var kind := "flesh" if hit.has("npc") or victim.has_method("take_hit") else str(victim.get_meta("surface", "concrete"))
	if bullet.get("harmless_to_players",false) and victim.is_in_group(&"characters"):
		return
	struck.emit(hit.position, normal, kind, victim)
	if hit.has("npc"):
		npc_hit.emit(bullet.shooter, victim, bullet.damage)
	elif victim.has_method("take_hit"):
		victim.take_hit(bullet.damage, bullet.direction, hit.position)
