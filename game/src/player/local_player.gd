extends Node
## 이 PC 앞에 앉은 사람의 키보드와 마우스를 인물의 의도로 바꾼다.
## 속도, 충돌, 자세는 정하지 않는다. 그 판정은 인물(character/character.gd)이 한다.
##
## 평소에는 가는 쪽을 보고 마우스는 무시한다. 조준하는 동안에만 커서를 본다.

const Character := preload("res://src/character/character.gd")

## 커서가 인물과 이보다 가까우면 방향이 튀므로 보던 쪽을 유지한다 (m)
const MIN_LOOK_DISTANCE := 0.25
## 대각선에서 한 키만 뗐을 때 몸을 돌리기 전에 기다리는 시간 (s). 두 키를 함께 떼도 손가락은 조금 어긋난다
const RELEASE_GRACE := 0.08
## 몸의 앞과 가려던 방향의 내적이 이보다 크면 다 돌아선 것으로 본다
const SETTLED_DOT := 0.9999

@export var character_path: NodePath
@export var camera_path: NodePath

## 지금 조종하는 인물
@onready var character: Character = get_node(character_path)
@onready var camera: Camera3D = get_node(camera_path)

var ui_blocked := false
var work_target := Vector3.INF
var breathing := preload("res://src/audio/breath_audio.gd").new()

## 몸을 돌리기로 정한 이동 방향. 짧게 눌렀다 떼도 여기까지는 마저 돌고, 다 돌면 0으로 비운다
var _heading := Vector3.ZERO
## 지난 틱의 이동 입력 (화면 기준)
var _last_input := Vector2.ZERO
## 대각선에서 한 키를 뗀 뒤 더 기다릴 시간 (s)
var _grace_left := 0.0


func _ready() -> void:
	# 같은 물리 틱 안에서 인물보다 먼저 의도를 채운다
	process_physics_priority = -10
	breathing.subject = character
	add_child(breathing)


func _physics_process(delta: float) -> void:
	# 화면 오른쪽과 아래쪽을 지면 위의 방향으로 바꾼다. 카메라를 기울였어도 옆으로 눕히지는 않는다
	if ui_blocked:
		character.move_direction = Vector3.ZERO
		character.look_direction = Vector3.ZERO
		character.wants_aim = false
		character.wants_run = false
		character.wants_sprint = false
		return
	var screen_right := camera.global_basis.x
	var screen_down := screen_right.cross(Vector3.UP)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if character.driving or character.climb:
		character.move_direction = Vector3(input.x, 0, input.y)
		character.look_direction = Vector3.ZERO
		character.wants_aim = false
		character.wants_run = false
		character.wants_sprint = false
		character.wants_crouch = false
		return
	character.move_direction = screen_right * input.x + screen_down * input.y
	character.wants_run = Input.is_action_pressed("run")
	character.wants_sprint = Input.is_action_pressed("sprint")
	character.wants_aim = Input.is_action_pressed("aim")
	character.wants_crouch = Input.is_action_pressed("crouch")
	character.look_direction = _facing(input, delta)
	work_target = Vector3.INF


## 바라볼 방향. 멈춰서 하는 일, 조준, 이동 순으로 우선하고 0이면 보던 쪽을 유지한다
func _facing(input: Vector2, delta: float) -> Vector3:
	if character.state == Character.State.DOWN:
		_heading = Vector3.ZERO
		_last_input = Vector2.ZERO
		_grace_left = 0.0
		return Vector3.ZERO
	var left_diagonal := _just_left_diagonal(input, delta)
	var idle := input.is_zero_approx()
	if idle and work_target.is_finite():
		_heading = Vector3.ZERO
		return ((work_target - character.global_position) * Vector3(1, 0, 1)).normalized()
	if character.wants_aim:
		_heading = Vector3.ZERO
		return _look_direction()
	if idle:
		# 다 돌았으면 잊는다. 그래야 멈춰 있는 동안 밖에서 돌려놓은 방향을 되돌리지 않는다
		if (-character.global_basis.z).dot(_heading) > SETTLED_DOT:
			_heading = Vector3.ZERO
		return _heading
	var travel := (character.move_direction * Vector3(1, 0, 1)).normalized()
	if _heading.is_zero_approx() or (not left_diagonal and not _slides_against(travel)):
		_heading = travel
	return _heading


## 대각선에서 한 키만 뗀 직후인지. 그 사이 나머지 키도 떼면 대각선을 본 채로 멈춘다
func _just_left_diagonal(input: Vector2, delta: float) -> bool:
	_grace_left = maxf(_grace_left - delta, 0.0)
	if input != _last_input:
		var was_diagonal := not is_zero_approx(_last_input.x * _last_input.y)
		var released_one := was_diagonal and is_zero_approx(input.x * input.y) and input.dot(_last_input) > 0.0
		_grace_left = RELEASE_GRACE if released_one else 0.0
		_last_input = input
	return _grace_left > 0.0


## 빠르게 달리다 반대로 꺾어 아직 옛 방향으로 밀려가는 중인지. 이때 몸부터 돌리면 뒤로 미끄러져 보인다.
## 옆을 볼 때쯤 멈추도록, 직각으로 도는 동안 없앨 수 있는 속도까지 줄기를 기다린다
func _slides_against(travel: Vector3) -> bool:
	var quarter_turn := PI * 0.5 / maxf(0.01, character.turn_speed)
	return -character.velocity.dot(travel) > character.deceleration * quarter_turn


## 인물에서 커서가 가리키는 지면까지의 방향. 정할 수 없으면 0이다
func _look_direction() -> Vector3:
	var view := get_viewport()
	# 독립 3D 뷰포트는 입력을 직접 받지 않으며 창 전체에 늘려 표시한다.
	var mouse := view.get_mouse_position()
	if view.has_meta("fullscreen_controls"):
		var window := get_tree().root
		mouse=window.get_mouse_position()*view.get_visible_rect().size/window.get_visible_rect().size
	var ground := Plane(Vector3.UP, character.global_position.y)
	var point: Variant = ground.intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
	if point == null:
		return Vector3.ZERO
	var direction: Vector3 = point - character.global_position
	direction.y = 0.0
	return direction.normalized() if direction.length() > MIN_LOOK_DISTANCE else Vector3.ZERO
