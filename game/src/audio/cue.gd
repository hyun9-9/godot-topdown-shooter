extends RefCounted


## 본편이 가진 믹서로만 보낸다. 단독 물리 테스트에는 믹서가 없어도 된다.
static func play(source: Node, event: StringName, at: Variant = null, gain := 0.0) -> void:
	if not source.is_inside_tree():
		return
	var mixer := source.get_tree().get_first_node_in_group(&"district_audio")
	if mixer != null:
		mixer.play(event, at, gain)
