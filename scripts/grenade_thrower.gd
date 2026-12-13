extends Node
## 수류탄 던지기 (G). 커서가 가리키는 곳에 떨어지도록 포물선으로 던진다.
## 던지는 동안에는 쏠 수 없고, 재장전·넘기·슬라이드 중에는 던지지 못한다.

const GrenadeScene := preload("res://scenes/grenade.tscn")
const Sfx := preload("res://scripts/sfx.gd")

## 던지기 시작 (동작 길이 초). character_anim.gd가 던지는 모션을 튼다
signal throw_started(duration: float)

## 가지고 시작하는 개수 (F9로 다시 찬다)
@export var count := 4
## 던지는 동작의 길이 (초)
@export var throw_time := 0.9
## 동작의 이 지점(0~1)에서 수류탄이 손을 떠난다
@export_range(0.05, 0.95) var release_at := 0.57
## 던질 수 있는 가장 가까운 거리와 먼 거리 (m)
@export var min_range := 2.5
@export var max_range := 14.0
## 손을 떠나는 자리 (몸 기준: 오른쪽, 위, 앞이 -Z)
@export var release_offset := Vector3(0.25, 1.3, -0.4)

## 남은 개수
var left := 0
var is_throwing := false
## 지금까지 던진 개수 (테스트용)
var thrown := 0
## 마지막으로 던진 수류탄 (테스트용)
var last_grenade: RigidBody3D

var _time := 0.0
var _released := false

@onready var player: CharacterBody3D = get_parent()
@onready var weapon: Node3D = get_parent().get_node("Weapon")


func _ready() -> void:
	left = count
	add_to_group("props")  # F9 리셋 때 weapon.gd가 "props" 그룹의 reset()을 부른다


func _physics_process(delta: float) -> void:
	if is_throwing:
		_time += delta
		if not _released and _time >= throw_time * release_at:
			_release()
		if _time >= throw_time:
			is_throwing = false
			weapon.hold_fire = false
	elif Input.is_action_just_pressed("grenade") and left <= 0:
		Sfx.play(self, &"ui/warning")  # 남은 수류탄이 없다
	elif Input.is_action_just_pressed("grenade") and can_throw():
		is_throwing = true
		_released = false
		_time = 0.0
		left -= 1
		weapon.hold_fire = true
		throw_started.emit(throw_time)


func can_throw() -> bool:
	return left > 0 and not is_throwing and not weapon.is_reloading and not player.is_vaulting and not player.is_sliding


func _release() -> void:
	_released = true
	# 넘기나 슬라이드로 넘어갔으면 던지지 않고 도로 넣는다
	if player.is_vaulting or player.is_sliding:
		left += 1
		return
	var start: Vector3 = player.global_transform * release_offset
	var target: Vector3 = player.aim_point
	target.y = maxf(player.global_position.y, minf(target.y, start.y))
	var flat := Vector3(target.x - player.global_position.x, 0.0, target.z - player.global_position.z)
	var direction := flat.normalized() if flat.length() > 0.1 else -player.global_basis.z
	target = Vector3(player.global_position.x, target.y, player.global_position.z) + direction * clampf(flat.length(), min_range, max_range)
	var to_target := target - start
	var distance := Vector2(to_target.x, to_target.z).length()
	# 멀수록 오래 날아간다 (가까우면 낮게, 멀면 높게)
	var flight := clampf(0.5 + distance * 0.06, 0.55, 1.4)
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	var grenade: RigidBody3D = GrenadeScene.instantiate()
	player.get_parent().add_child(grenade)
	grenade.global_position = start
	grenade.linear_velocity = Vector3(to_target.x / flight, to_target.y / flight + 0.5 * gravity * flight, to_target.z / flight)
	grenade.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
	last_grenade = grenade
	thrown += 1


## 개수를 처음으로 되돌린다 (F9)
func reset() -> void:
	left = count
	is_throwing = false
	weapon.hold_fire = false
