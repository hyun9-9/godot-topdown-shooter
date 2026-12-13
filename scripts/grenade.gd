extends RigidBody3D
## 수류탄. 던진 뒤 fuse 초가 지나면 터진다. 다른 폭발에 휘말리면 바로 따라 터진다.

const Explosion := preload("res://scripts/explosion.gd")
const Sfx := preload("res://scripts/sfx.gd")

## 손을 떠난 뒤 터질 때까지의 시간 (초)
@export var fuse := 1.6
@export var blast_radius := 4.0
@export var blast_force := 170.0
@export_file("*.wav") var bounce_sound := "res://assets/audio/grenade_bounce.wav"
@export var bounce_volume_db := -8.0

var _left := 0.0
var _exploded := false


func _ready() -> void:
	_left = fuse
	add_to_group("debris")
	contact_monitor = true
	max_contacts_reported = 2
	body_entered.connect(_on_bounce)


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		explode()


func _on_bounce(_body: Node) -> void:
	# 한 번 땅에 닿으면 멀리 굴러가지 않게 한다
	linear_damp = 3.0
	if linear_velocity.length() > 1.0:
		Sfx.play_at(self, bounce_sound, global_position, bounce_volume_db)


func take_blast(_center: Vector3, _direction: Vector3, _speed: float) -> void:
	_left = minf(_left, 0.1)


func explode() -> void:
	if _exploded:
		return
	_exploded = true
	Explosion.spawn(get_parent(), global_position, blast_radius, blast_force)
	queue_free()
