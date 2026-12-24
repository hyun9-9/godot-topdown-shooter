extends SceneTree
## 연습장에서 외형을 바꿔도 조종 중인 인물과 다른 인물의 상태가 보존되는지 검사한다.
## godot --headless --path game --fixed-fps 60 --script res://tests/appearance_test.gd

const Character := preload("res://src/character/character.gd")
const MODEL := preload("res://src/character/civilian_model.tscn")
const BUILDS := ["normal", "muscular", "chubby", "heavy", "slim"]

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene")) != OK:
		printerr("appearance_test: could not load the training yard")
		quit(1)
		return
	await scene_changed
	var actor: Character = current_scene.get_node("Characters/Civilian01")
	var model: Node3D = actor.get_node("Model")
	var controls: CanvasLayer = current_scene.get_node("Controls")
	var camera := root.get_camera_3d()
	var capsule: CapsuleShape3D = actor.get_node("Shape").shape
	var original_id := actor.character_id
	var other: Node3D = MODEL.instantiate()
	root.add_child(other)
	await process_frame
	if not model.has_method("set_appearance"):
		printerr("appearance_test: missing set_appearance")
		quit(1)
		return
	var original := _geometry(other)
	var untouched := original
	var seen := {}
	# 실제 키 경로로 두 바퀴를 돌며 기본 외형 복귀와 다른 인스턴스의 메시 보존도 확인한다.
	for sex in ["male", "female"]:
		for build in BUILDS:
			var description := "%s/%s" % [sex, build]
			var signature := _geometry(model)
			_check(not signature.is_empty(), description + " has visible geometry")
			_check(not seen.has(signature), description + " has a distinct shape")
			seen[signature] = description
			_check(_geometry(other) == untouched, description + " does not modify another model")
			other.set_appearance(sex, build)
			untouched = _geometry(other)
			_check(signature == untouched, description + " matches direct selection")
			_key(KEY_F3)
			await process_frame
		_key(KEY_F2)
		await process_frame
	_check(_geometry(model) == original, "switching twice returns to the original model")
	_key(KEY_F3, true)
	_check(_geometry(model) == original, "key repeat does not switch builds")

	Input.action_press("move_forward")
	Input.action_press("crouch")
	for tick in 20:
		await physics_frame
	_check(actor.crouched and actor.velocity.length() > 0.5, "moving while crouched")
	var pose := actor.global_transform
	var speed := actor.velocity
	var height := capsule.height
	var help: Control = controls.get_node("Help")
	_check(not help.is_visible_in_tree(), "the help is closed at first")
	_key(KEY_F2)
	_key(KEY_F1)
	_check(help.is_visible_in_tree(), "F1 opens the help")
	_key(KEY_F3)
	_check(seen.get(_geometry(model)) == "female/muscular", "switching works with the help closed and open")
	_check(actor.global_transform == pose and actor.velocity == speed, "movement is preserved")
	_check(actor.character_id == original_id and camera.target == actor, "identity and camera are preserved")
	_check(actor.get_node("Shape").shape == capsule and is_equal_approx(capsule.height, height),
			"collision shape and crouch height are preserved")
	_key(KEY_F1)
	_check(not help.is_visible_in_tree(), "F1 closes the help")
	Input.action_release("move_forward")
	Input.action_release("crouch")
	await process_frame
	print("appearance_test: %s (%d distinct shapes)" % ["PASS" if not _failures else "FAIL", seen.size()])
	quit(0 if not _failures else 1)


func _key(code: Key, echo := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		event.echo = pressed and echo
		root.push_input(event)


## 이름이나 리소스 ID 대신 실제 메시의 정점 위치를 비교한다.
func _geometry(model: Node) -> Array[int]:
	var signature: Array[int] = []
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree() and part.mesh != null:
			for surface in part.mesh.get_surface_count():
				signature.append(hash(part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]))
	return signature


func _check(passed: bool, description: String) -> void:
	if not passed:
		_failures += 1
		printerr("appearance_test: FAIL ", description)
