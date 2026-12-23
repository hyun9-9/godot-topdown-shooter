extends Node3D
## 2단계 무기: 히트스캔 사격, 탄약과 재장전, 트레이서·총구 화염·연기·탄피.
## Player의 자식으로 붙고, 조준점은 Player.aim_point를 쓴다.

const PlayerScript := preload("res://scripts/player.gd")
const CasingScene := preload("res://scenes/casing.tscn")
const ImpactScene := preload("res://scenes/impact.tscn")
const MagazineScene := preload("res://scenes/magazine.tscn")
const Sfx := preload("res://scripts/sfx.gd")
const Surface := preload("res://scripts/audio/surface.gd")
## 총소리. 파일이 아직 가져오기(import) 전이면 소리 없이 넘어간다

## 히트스캔이 맞을 수 있는 물리 레이어 (1 = 월드와 과녁)
## 한 발 쏠 때마다 발생 (반동 애니메이션 등에서 사용)
signal fired
## 재장전을 시작할 때 발생. duration = 걸리는 시간(초)
signal reload_started(duration: float)

const HIT_MASK := 1
## 0.1초 = 물리 6프레임인데 부동소수점 오차로 7프레임이 되는 것을 막는 여유값
const COOLDOWN_EPSILON := 0.0001

@export_group("Ammo")
@export var magazine_size := 20
@export var reserve_ammo := 120
@export var reload_time := 1.6

@export_group("Fire")
## 발사 간격 (초). 0.1 = 분당 600발
@export var fire_interval := 0.1
@export var max_range := 60.0

@export_group("Effects")
@export var tracer_time := 0.05
@export var flash_time := 0.04
@export var smoke_time := 0.12
## 재장전을 시작하고 빈 탄창이 떨어지기까지의 시간 (재장전 시간에 대한 비율)
@export_range(0.0, 1.0) var magazine_drop_at := 0.22
## 재장전의 이 지점(0~1)에서 새 탄창을 끼우는 소리가 난다 (끝나는 순간에는 장전 손잡이 소리)
@export_range(0.0, 1.0) var magazine_in_at := 0.68
## 총소리와 재장전 소리의 기본 음량에 더하는 값 (dB)
@export_range(-40.0, 12.0) var shot_volume_db := 0.0
@export_range(-40.0, 12.0) var reload_volume_db := 0.0

var ammo := 0
var is_reloading := false
## true인 동안에는 쏘지도 재장전하지도 않는다 (수류탄을 던지는 동안)
var hold_fire := false
## 쏜 횟수와 과녁에 맞힌 횟수 (HUD의 Range 표시용)
var shots_fired := 0
var shots_hit := 0
## 마지막 탄이 맞은 위치와 대상 (테스트와 디버그용)
var last_hit_position := Vector3.ZERO
var last_hit_collider: Object = null

var _cooldown := 0.0
var _reload_left := 0.0
var _since_shot := 999.0
var _tracer_mesh: BoxMesh
var _initial_reserve := 0

@onready var player: PlayerScript = get_parent()
@onready var muzzle: Marker3D = $Muzzle
@onready var flash: Node3D = $Muzzle/Flash
@onready var smoke: CPUParticles3D = $Muzzle/Smoke
@onready var eject: Marker3D = $Eject


func _ready() -> void:
	_initial_reserve = reserve_ammo
	ammo = magazine_size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.9, 0.55)
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.03, 0.03, 1.0)
	_tracer_mesh.material = mat


func _physics_process(delta: float) -> void:
	# 총구 높이는 자세(서기/앉기)를 따라간다. 조준 평면과 같은 높이여야 커서 위치에 맞는다.
	position.y = player.current_aim_height
	# 상체가 먼저 도는 만큼 총구도 같이 돈다
	rotation.y = player.aim_twist
	_cooldown = maxf(_cooldown - delta, 0.0)
	_since_shot += delta
	flash.visible = _since_shot < flash_time
	smoke.emitting = _since_shot < smoke_time

	if is_reloading:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_finish_reload()
		return
	if hold_fire:
		return

	if Input.is_action_just_pressed("reload"):
		start_reload()
	elif Input.is_action_pressed("fire") and _cooldown <= COOLDOWN_EPSILON and not player.is_vaulting and not _mouse_over_ui():
		if ammo > 0:
			_fire()
		elif reserve_ammo > 0:
			start_reload()
		elif Input.is_action_just_pressed("fire"):
			# 탄창도 예비탄도 비었다: 딸깍 소리만 난다
			Sfx.play(self, &"combat/empty", muzzle.global_position)


## 마지막으로 쏜 뒤 지난 시간(초). 한 번도 쏘지 않았으면 아주 큰 값
func time_since_shot() -> float:
	return _since_shot


## 탄약과 명중 기록을 처음 상태로 되돌린다 (F9)
func reset() -> void:
	ammo = magazine_size
	reserve_ammo = _initial_reserve
	is_reloading = false
	shots_fired = 0
	shots_hit = 0
	get_tree().call_group("debris", "queue_free")      # 바닥에 쌓인 탄피와 탄창, 부서진 조각
	get_tree().call_group("props", "reset")            # 드럼통, 방호벽, 울타리를 처음 자리로


func start_reload() -> void:
	if is_reloading or ammo >= magazine_size or reserve_ammo <= 0:
		return
	is_reloading = true
	_reload_left = reload_time
	reload_started.emit(reload_time)
	get_tree().create_timer(reload_time * magazine_drop_at).timeout.connect(_drop_magazine)
	get_tree().create_timer(reload_time * magazine_in_at).timeout.connect(func() -> void:
		if is_reloading:
			Sfx.play(self, &"weapon/mag_in", eject.global_position, reload_volume_db))


## 빈 탄창이 소총 아래로 떨어진다. 바닥에 남는다 (scripts/debris.gd)
func _drop_magazine() -> void:
	if not is_reloading:
		return
	var magazine: RigidBody3D = MagazineScene.instantiate()
	_world().add_child(magazine)
	magazine.global_transform = eject.global_transform.translated_local(Vector3(0.0, -0.1, 0.0))
	magazine.linear_velocity = player.velocity * 0.5 + Vector3(0.0, -0.6, 0.0)
	magazine.angular_velocity = Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	Sfx.play(self, &"weapon/mag_out", eject.global_position, reload_volume_db)


## 튜닝 패널 같은 UI 위에서 클릭할 때는 쏘지 않는다
func _mouse_over_ui() -> bool:
	return get_viewport().gui_get_hovered_control() != null


func _finish_reload() -> void:
	Sfx.play(self, &"weapon/charge", eject.global_position, reload_volume_db)
	var need := mini(magazine_size - ammo, reserve_ammo)
	ammo += need
	reserve_ammo -= need
	is_reloading = false


## 회전 지연은 수평각에만 적용하고, 높이는 커서 아래 표면까지의 실제 고저각을 사용한다.
func shot_direction() -> Vector3:
	var offset := player.aim_point - muzzle.global_position
	var horizontal := Vector3(offset.x, 0, offset.z)
	var forward := -global_basis.z
	if horizontal.length() < 0.3 or horizontal.normalized().dot(forward) < cos(deg_to_rad(15.0)):
		horizontal = forward * maxf(horizontal.length(), 0.001)
	return Vector3(horizontal.x, offset.y, horizontal.z).normalized()

func _fire() -> void:
	ammo -= 1
	shots_fired += 1
	_cooldown = fire_interval
	_since_shot = 0.0
	flash.visible = true

	var from := muzzle.global_position
	var dir := shot_direction()

	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [player.get_rid()]
	# 벽에 붙으면 총구가 벽을 뚫고 나가므로, 몸 중심 → 총구 구간을 먼저 검사한다
	var chest := Vector3(player.global_position.x, from.y, player.global_position.z)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, from, HIT_MASK, exclude))
	if hit.is_empty():
		hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * max_range, HIT_MASK, exclude))

	var end := from + dir * max_range
	last_hit_collider = null
	if not hit.is_empty():
		end = hit.position
		last_hit_collider = hit.collider
		_spawn_impact(hit.position, hit.normal)
		# 맞은 물체의 재질에 따른 피격음. 소품은 스스로 소리를 낸다 (prop_body.gd, plank.gd)
		if not hit.collider.has_method("take_bullet"):
			Sfx.play_surface(self, &"impact", Surface.of(hit.collider), hit.position)
		if hit.collider.has_method("take_hit"):
			hit.collider.take_hit(hit.position)
			shots_hit += 1
		elif hit.collider.has_method("take_bullet"):      # 소품: 맞은 방향으로 밀리거나 부서진다
			hit.collider.take_bullet(hit.position, dir)
	last_hit_position = end

	_spawn_tracer(from, end)
	_spawn_casing()
	Sfx.play(self, &"combat/shot", muzzle.global_position, shot_volume_db)
	fired.emit()


## 총구에서 맞은 지점까지 잠깐 보이는 밝은 선
func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 0.05:
		return
	var tracer := MeshInstance3D.new()
	tracer.mesh = _tracer_mesh
	tracer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world().add_child(tracer)
	tracer.look_at_from_position((from + to) * 0.5, to, Vector3.UP)
	tracer.scale = Vector3(1.0, 1.0, length)
	get_tree().create_timer(tracer_time).timeout.connect(tracer.queue_free)


func _spawn_impact(pos: Vector3, normal: Vector3) -> void:
	var impact: CPUParticles3D = ImpactScene.instantiate()
	_world().add_child(impact)
	impact.global_position = pos
	impact.direction = normal
	impact.emitting = true


## 탄피는 캐릭터 오른쪽 위로 튄다
func _spawn_casing() -> void:
	var casing: RigidBody3D = CasingScene.instantiate()
	_world().add_child(casing)
	casing.global_transform = eject.global_transform
	var right := player.global_basis.x
	casing.linear_velocity = (
		right * randf_range(2.0, 3.0)
		+ Vector3.UP * randf_range(1.5, 2.5)
		- player.global_basis.z * randf_range(-0.4, 0.4)
		+ player.velocity
	)
	casing.angular_velocity = Vector3(randf_range(-20, 20), randf_range(-20, 20), randf_range(-20, 20))


func _world() -> Node:
	return player.get_parent()

