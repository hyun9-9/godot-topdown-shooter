extends RefCounted


## 별도 월드의 위치음은 그 뷰포트의 청자에게만 보낸다.
static func mixer_for(source: Node) -> Node:
	var view := source.get_viewport()
	if view.has_meta("local_mixer"):return view.get_meta("local_mixer")
	return source.get_tree().get_first_node_in_group(&"district_audio")


## 단독 물리 테스트에는 믹서가 없어도 된다.
static func play(source: Node, event: StringName, at: Variant = null, gain := 0.0) -> void:
	if not source.is_inside_tree():
		return
	var mixer := mixer_for(source)
	if mixer != null:
		mixer.play(event, at, gain)
