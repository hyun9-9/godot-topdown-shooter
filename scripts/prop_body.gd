extends RigidBody3D
## 총에 맞거나 몸으로 밀면 움직이는 소품 (드럼통, 방호벽).
## 총알은 weapon.gd가 take_bullet()으로 알려 주고, 몸으로 미는 힘은 player.gd가 준다.
## explosive를 켠 소품(빨간 드럼통)은 몇 발 맞거나 폭발에 휘말리면 터진다.

const Sfx := preload("res://scripts/sfx.gd")
const Explosion := preload("res://scripts/explosion.gd")
const Surface := preload("res://scripts/audio/surface.gd")

## 총알 한 발이 주는 충격 (kg·m/s). 가벼운 물건은 작게, 무거운 물건은 크게
@export var bullet_impulse := 8.0
## 맞았을 때 낼 낱개 소리 파일. 비워 두면 재질(메타데이터 surface)에 맞는 피격음이 난다
@export_file("*.wav") var hit_sound := ""
@export var hit_volume_db := -6.0

@export_group("Explosive")
## 켜면 터지는 소품이 된다
@export var explosive := false
## 이만큼 총에 맞으면 터진다
@export var hits_to_explode := 3
@export var blast_radius := 3.6
@export var blast_force := 150.0

## 터져서 사라진 상태 (F9로 되돌아온다)
var exploded := false

var _start: Transform3D
var _hits := 0
var _fuse := -1.0
var _layer := 1
var _mask := 1


func _ready() -> void:
	_start = global_transform
	_layer = collision_layer
	_mask = collision_mask
	add_to_group("props")
	set_physics_process(false)


func take_bullet(position: Vector3, direction: Vector3) -> void:
	if exploded:
		return
	apply_impulse(direction * bullet_impulse, position - global_position)
	if hit_sound != "":
		Sfx.play_at(self, hit_sound, position, hit_volume_db)
	else:
		Sfx.play_surface(self, &"impact", Surface.of(self), position)
	if explosive:
		_hits += 1
		if _hits >= hits_to_explode:
			_arm(0.05)


## 폭발에 휘말렸다: 날아가고, 터지는 소품이면 조금 뒤에 따라 터진다 (연쇄 폭발)
func take_blast(_center: Vector3, direction: Vector3, speed: float) -> void:
	if exploded:
		return
	linear_velocity += direction * speed
	angular_velocity += Vector3(randf_range(-3, 3), randf_range(-3, 3), randf_range(-3, 3))
	if explosive:
		_arm(randf_range(0.12, 0.22))


func _arm(delay: float) -> void:
	if _fuse < 0.0:
		_fuse = delay
		set_physics_process(true)


func _physics_process(delta: float) -> void:
	_fuse -= delta
	if _fuse > 0.0:
		return
	set_physics_process(false)
	_fuse = -1.0
	exploded = true
	var at := global_position
	# 지우지 않고 숨겨 둔다 (F9로 되돌릴 수 있게)
	visible = false
	freeze = true
	collision_layer = 0
	collision_mask = 0
	Explosion.spawn(get_parent(), at, blast_radius, blast_force)
	Sfx.play(self, &"destruction/metal", at)


## 처음 자리로 되돌린다 (F9)
func reset() -> void:
	exploded = false
	_hits = 0
	_fuse = -1.0
	set_physics_process(false)
	visible = true
	freeze = false
	collision_layer = _layer
	collision_mask = _mask
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _start)
	global_transform = _start
