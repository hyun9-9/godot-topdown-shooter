extends SceneTree
## 화면 표시 검사: 평소 글자 없음, 도움말(F1), 위험 방향과 F7 조준선, 피격과 부상, 결과, R과 F6 뒤의 정리를 본다.
## 실행 (저장소 루트에서): godot --headless --path game --fixed-fps 60 --script res://tests/hud_test.gd
## 종료 코드: 통과 0, 실패 1

const AlertHud := preload("res://src/ui/alert_hud.gd")
const Character := preload("res://src/character/character.gd")
const CombatHud := preload("res://src/ui/combat_hud.gd")
const Guard := preload("res://src/patrol/guard.gd")
const GuardScene := preload("res://src/patrol/guard.tscn")
const Patrol := preload("res://src/patrol/patrol.gd")
const RouteStrip := preload("res://src/ui/route_strip.gd")

const OPEN := Vector3(0, 0, 3)
const BEHIND_VAN := Vector3(-6, 0, 5.98)
const DOOR := Vector3(0, 0, -12.6)

var _player: Character
var _patrol: Patrol
var _camera: Camera3D
var _alert: AlertHud
var _combat: CombatHud
var _strip: RouteStrip
var _failures := 0
var _errors := ErrorLog.new()


class ErrorLog extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			count += 1


func _initialize() -> void:
	OS.add_logger(_errors)
	await process_frame
	root.size = Vector2i(1600, 900)
	for scenario: Callable in [
		_nothing_is_written_by_default, _help_opens_on_request, _settings_notice_goes_away, _danger_points_at_the_guard,
		_hidden_guards_stay_secret, _aim_line_needs_f7, _hits_and_injury, _results_are_short, _warns_once,
	]:
		var before := _failures
		await _restart()
		await scenario.call()
		print("hud_test: %s %s" % ["ok  " if _failures == before else "FAIL", scenario.get_method()])
	print("hud_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d checks)" % _failures))
	quit(0 if _failures == 0 else 1)


## 스크립트 오류가 나면 기다리던 흐름이 끊기므로 바로 끝낸다
func _physics_process(_delta: float) -> bool:
	if _errors.count > 0:
		printerr("hud_test: FAIL: errors were logged, see above")
		quit(1)
	return false


func _nothing_is_written_by_default() -> void:
	_check(_texts().is_empty(), "no text at first, got %s" % [_texts()])
	_check(_is_clean(), "no marks at first")
	_check(_strip.is_visible_in_tree() and is_zero_approx(_strip.approach) and is_zero_approx(_strip.exposure), "empty route meters at the start")
	var door := _camera.unproject_position(DOOR) - _camera.unproject_position(_player.global_position)
	_check(absf(_strip.bearing.angle_to(door)) < 0.15, "the compass points to the door")
	_check(current_scene.map.entry_ring.is_visible_in_tree(), "the entry marker is on the ground")
	for guard in _patrol.guards:
		_check(guard.find_children("*", "Label3D", true, false).is_empty(), "nothing is written above %s" % guard.name)
	# 들키고 맞는 동안에도 글자는 나오지 않는다
	var guard := _post()
	_put(OPEN)
	for i in 240:
		await physics_frame
		_player.health.current = 60.0
		_check(_texts().is_empty(), "no text in a fight, got %s" % [_texts()])
	_check(_patrol.detected and guard.state == Guard.State.ALERT, "there was a fight")
	_key(KEY_F6)
	await _settle()
	_check(_texts().is_empty() and _is_clean(), "nothing in the training yard")
	_check(not _strip.is_visible_in_tree(), "no route in the training yard")


func _help_opens_on_request() -> void:
	_key(KEY_F1)
	await _settle()
	var texts := _texts()
	for text: String in ["도움말 닫기", "장비 선택", "103동 입구", "26 m"]:
		_check(text in texts, "the help tells %s, got %s" % [text, texts])
	_check(_find("ObjectiveHud", "Arrow").is_visible_in_tree(), "the help shows the way")
	_key(KEY_R)
	await _settle()
	_check(_find("Controls", "Help").visible, "R keeps the help open")
	_key(KEY_F1)
	await _settle()
	_check(_texts().is_empty(), "F1 closes everything, got %s" % [_texts()])


func _settings_notice_goes_away() -> void:
	_key(KEY_F9)
	await _settle()
	_check(_texts().size() == 1, "F9 answers with one line, got %s" % [_texts()])
	await _ticks(120)
	await process_frame
	_check(_texts().is_empty(), "the line goes away")
	_key(KEY_F9)
	_key(KEY_R)
	_check(_texts().is_empty(), "R clears the line")


func _danger_points_at_the_guard() -> void:
	var guard := _post()
	_put(OPEN)
	await _ticks(6)
	_check(_strip.approach > 0.0 and _strip.approach < 1.0, "the entrance gets closer")
	_check(_kind() == Patrol.Threat.WATCHED, "being watched shows first, got %d" % _kind())
	if _kind() >= 0:
		var seen := _camera.unproject_position(guard.global_position) - _camera.unproject_position(_player.global_position)
		_check(absf(_alert.threats[0].toward.angle_to(seen)) < 0.25, "points at the guard on screen")
		var amount: float = _alert.threats[0].amount
		_check(is_equal_approx(amount, _strip.exposure), "the eye meter tracks the visible threat")
		await _ticks(12)
		_check(_alert.threats[0].amount > amount, "grows with the danger")
	await _wait_kind(Patrol.Threat.ALERT)
	await _wait_kind(Patrol.Threat.AIMING)
	_check(is_equal_approx(_strip.exposure, 1.0), "the meter stays full when aiming starts")
	_key(KEY_R)
	_check(_is_clean(), "R clears the danger at once")
	_check(_strip.visible and is_zero_approx(_strip.exposure) and is_zero_approx(_strip.approach), "R resets the compass")
	guard = _post()
	_put(OPEN)
	await _wait_kind(Patrol.Threat.ALERT)
	_key(KEY_F6)
	await _settle()
	_check(_is_clean(), "F6 clears the danger")


func _hidden_guards_stay_secret() -> void:
	var guard := _post()
	_put(OPEN)
	await _wait_kind(Patrol.Threat.ALERT)
	_put(BEHIND_VAN)
	await _ticks(3)
	_check(not guard.is_seen() and guard.state != Guard.State.PATROL, "an alerted guard is behind the van")
	for i in 60:
		await physics_frame
		_check(guard.is_seen() or _kind() < 0, "no direction for a hidden guard")
		_check(guard.is_seen() or is_zero_approx(_strip.exposure), "a hidden guard cannot fill the eye meter")


func _aim_line_needs_f7() -> void:
	var guard := _post()
	var line: Node3D = guard.get_node("AimLine")
	_put(OPEN)
	await _wait_kind(Patrol.Threat.AIMING)
	await _ticks(2)
	_check(not line.visible, "no aim line in the game")
	_key(KEY_F7)
	await _ticks(2)
	_check(line.visible, "F7 shows the aim line")
	_key(KEY_F7)
	_check(not line.visible, "F7 hides it again")


func _hits_and_injury() -> void:
	_player.take_hit(20.0, Vector3.LEFT, _player.global_position + Vector3.UP * 1.2)
	await process_frame
	_check(_combat._hits.size() == 1 and _find("CombatHud", "Edge").visible, "a hit shows its direction")
	_check(_find("CombatHud", "Health").visible, "the injury shows")
	var bar := _find("CombatHud", "Health").get_global_rect()
	_check(absf(bar.get_center().x - root.size.x * 0.5) < 1.0 and bar.end.y >= root.size.y - 24, "health is centered at the bottom")
	_check(_combat._trail > _combat.health_part, "the lost part lingers briefly")
	_check(_texts().is_empty(), "without words or numbers")
	await _ticks(90)
	await process_frame
	_check(_combat._hits.is_empty() and not _find("CombatHud", "Edge").visible, "the hit fades")
	_check(_find("CombatHud", "Health").visible, "the injury stays until it heals")
	_check(is_equal_approx(_combat._trail, _combat.health_part), "the lost part fades")
	for code: Key in [KEY_R, KEY_F6]:
		_player.take_hit(20.0, Vector3.LEFT, _player.global_position + Vector3.UP * 1.2)
		await process_frame
		_key(code)
		_check(_is_clean(), "%s clears the hit" % OS.get_keycode_string(code))


func _results_are_short() -> void:
	_player.take_hit(500.0, Vector3.FORWARD, _player.global_position + Vector3.UP)
	await _settle()
	_check(_texts() == ["쓰러짐", "R  다시 시도"], "tells the end, got %s" % [_texts()])
	_check(_kind() < 0 and not _find("CombatHud", "Health").visible, "nothing else for the dead")
	_check(not _strip.visible and not current_scene.map.entry_ring.visible, "a downed player gets no directions")
	_key(KEY_R)
	_check(_strip.visible and current_scene.map.entry_ring.visible, "R brings back the route")
	_check(_texts().is_empty() and _is_clean(), "R clears the end")
	for detected: bool in [false, true]:
		_key(KEY_R)
		_patrol.detected = detected
		_put(DOOR)
		await _settle()
		_check(current_scene.arrived, "arrives")
		_check(not _strip.visible and not current_scene.map.entry_ring.visible, "the route ends at the door")
		_check(_texts() == ["E   공동현관 열기"], "only the door prompt")
	_key(KEY_F6)
	_check(_texts().is_empty(), "F6 clears the result")


func _warns_once() -> void:
	var guard := _post()
	var origins: Array[Vector3] = []
	guard.warned.connect(func(origin: Vector3) -> void: origins.append(origin))
	_put(OPEN)
	await _wait_state(guard, Guard.State.ALERT)
	_check(origins.size() == 1 and origins[0].distance_to(guard.eye()) < 0.1, "one warning from the guard, got %s" % [origins])
	_put(BEHIND_VAN)
	await _wait_state(guard, Guard.State.SEARCH)
	_player.health.reset()
	_put(OPEN)
	await _wait_state(guard, Guard.State.ALERT)
	_check(origins.size() == 1, "finding the player again does not repeat it, got %d" % origins.size())


func _restart() -> void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	_player = current_scene.get_node("LocalPlayer").character
	_patrol = current_scene.map.patrol
	# 정지한 표적을 겨누는 기존 전투 검사는 적대 순찰로 진행한다.
	_patrol.orders = Patrol.Orders.ATTACK
	_camera = current_scene.get_node("QuarterCamera")
	_alert = current_scene.get_node("AlertHud")
	_combat = current_scene.get_node("CombatHud")
	_strip = current_scene.get_node("ObjectiveHud/RouteStrip")
	current_scene.get_node("LocalPlayer").set_physics_process(false)
	await _ticks(5)


## 원래 순찰을 치우고 중앙 통로에서 남쪽을 보는 초소 하나만 세운다
func _post() -> Guard:
	for guard in _patrol.guards:
		guard.free()
	_patrol.guards.clear()
	var guard: Guard = GuardScene.instantiate()
	guard.route = [{"at": Vector2(0, -3), "looks": [180.0]}]
	guard.target = _player
	_patrol.add_guard(guard)
	return guard


func _put(at: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	_player.move_direction = Vector3.ZERO
	_player.reset_physics_interpolation()
	_camera.snap()


## 화면에 보이는 모든 글자
func _texts() -> Array:
	return current_scene.find_children("*", "Label", true, false).filter(func(label: Label) -> bool:
		return label.is_visible_in_tree() and not label.text.is_empty()).map(func(label: Label) -> String: return label.text)


## 위험, 피격, 부상 표시가 하나도 없는지
func _is_clean() -> bool:
	return _alert.threats.is_empty() and not _alert.get_node("Marks").visible and _combat._hits.is_empty() \
			and not _find("CombatHud", "Edge").visible and not _find("CombatHud", "Health").visible


## 지금 표시하는 위험의 종류. 없으면 -1
func _kind() -> int:
	return -1 if _alert.threats.is_empty() else _alert.threats[0].kind


func _wait_kind(kind: Patrol.Threat) -> void:
	var left := 300
	while _kind() != kind and left > 0:
		await physics_frame
		left -= 1
	_check(left > 0, "shows %s" % Patrol.Threat.find_key(kind))


func _wait_state(guard: Guard, state: Guard.State) -> void:
	var left := 300
	while guard.state != state and left > 0:
		await physics_frame
		left -= 1
	_check(left > 0, "reaches %s" % Guard.State.find_key(state))


func _find(layer: String, part: String) -> Control:
	return current_scene.get_node(layer).find_child(part, true, false)


func _settle() -> void:
	await _ticks(3)
	await process_frame


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		root.push_input(event)


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		printerr("hud_test: FAIL: " + what)
