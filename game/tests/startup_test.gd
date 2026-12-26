extends SceneTree
## 시작 스모크 테스트: project.godot에 적힌 시작 씬이 열리고 Main(Node3D)이 현재 씬이 되는지 본다.
## 실행 (저장소 루트에서): godot --headless --path game --script res://tests/startup_test.gd
## 종료 코드: 통과 0, 실패 1

## 씬 교체는 프레임 끝에 적용된다. 이만큼 기다려도 바뀌지 않으면 실패로 본다
const MAX_FRAMES := 10


func _initialize() -> void:
	var path: String = ProjectSettings.get_setting("application/run/main_scene", "")
	var error := change_scene_to_file(path)
	if error != OK:
		_fail("cannot change to startup scene '%s' (%s)" % [path, error_string(error)])
		return
	for _frame in MAX_FRAMES:
		await process_frame
		if current_scene != null:
			break
	if current_scene == null or not current_scene.is_inside_tree():
		_fail("startup scene '%s' did not become active" % path)
	elif current_scene.name != &"Main" or not (current_scene is Node3D):
		_fail("expected active root Main (Node3D), got %s (%s)" % [current_scene.name, current_scene.get_class()])
	else:
		if current_scene.world != null or not current_scene.menu.visible or current_scene.menu.state != "home":
			_fail("start at home without loading either world")
			return
		print("startup_test: PASS")
		quit(0)


## assert()는 실패해도 프로세스를 끝내지 않으므로, 직접 오류를 찍고 종료 코드를 정한다
func _fail(message: String) -> void:
	printerr("startup_test: FAIL: " + message)
	quit(1)
