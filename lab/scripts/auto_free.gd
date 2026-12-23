extends Node
## 일정 시간이 지나면 스스로 사라지는 일회용 노드 (탄피, 피격 파편).

@export var free_after := 2.5


func _ready() -> void:
	get_tree().create_timer(free_after).timeout.connect(queue_free)
