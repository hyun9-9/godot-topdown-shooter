extends RigidBody3D
## 바닥에 떨어져 남는 물건 (탄피, 빈 탄창). 사라지지 않고 쌓인다.
## 같은 종류가 max_count를 넘으면 가장 오래된 것부터 치우고, 멈출 때쯤이면 그 자리에 고정해 물리 계산을 끈다.
## F9 리셋 때는 weapon.gd가 "debris" 그룹을 한꺼번에 치운다.

const Sfx := preload("res://scripts/sfx.gd")

## 같은 종류끼리 묶는 이름 (이 묶음 안에서 개수를 센다)
@export var kind := "casing"
## 이 개수를 넘으면 가장 오래된 것을 치운다
@export var max_count := 300
## 떨어지고 이 시간이 지나면 그 자리에 고정한다 (초)
@export var settle_time := 3.0
## 처음 바닥에 닿을 때 낼 소리 이벤트 (비우면 조용하다). 예: 탄피는 "combat/casing"
@export var land_sound: StringName = &""


func _ready() -> void:
	add_to_group("debris")
	add_to_group("debris_" + kind)
	# 씬 트리 순서 = 생긴 순서. 이미 치우기로 한 것은 세지 않는다
	var same := get_tree().get_nodes_in_group("debris_" + kind).filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())
	for i in same.size() - max_count:
		same[i].queue_free()
	get_tree().create_timer(settle_time).timeout.connect(_settle)
	if land_sound != &"":
		contact_monitor = true
		max_contacts_reported = 1
		body_entered.connect(_on_land, CONNECT_ONE_SHOT)


func _on_land(_body: Node) -> void:
	Sfx.play(self, land_sound, global_position)
	set_deferred("contact_monitor", false)


func _settle() -> void:
	freeze = true


## 폭발에 휘말리면 다시 풀려나 날아가고, 잠시 뒤 다시 고정된다
func take_blast(_center: Vector3, direction: Vector3, speed: float) -> void:
	freeze = false
	linear_velocity += direction * speed
	angular_velocity += Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	get_tree().create_timer(settle_time).timeout.connect(_settle)


## 받치고 있던 것이 없어졌을 때 (울타리가 더 부서졌을 때): 고정을 풀어 다시 떨어지게 하고, 잠시 뒤 다시 고정한다
func wake() -> void:
	if freeze:
		freeze = false
		get_tree().create_timer(settle_time).timeout.connect(_settle)
