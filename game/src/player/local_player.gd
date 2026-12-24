extends Node
## 이 PC 앞에 앉은 사람의 키보드와 마우스를 인물의 의도로 바꾼다.
## 속도, 충돌, 자세는 정하지 않는다. 그 판정은 인물(character/character.gd)이 한다.

const Character := preload("res://src/character/character.gd")

## 커서가 인물과 이보다 가까우면 방향이 튀므로 보던 쪽을 유지한다 (m)
const MIN_LOOK_DISTANCE := 0.25

@export var character_path: NodePath
@export var camera_path: NodePath

## 지금 조종하는 인물
@onready var character: Character = get_node(character_path)
@onready var camera: Camera3D = get_node(camera_path)

var work_target := Vector3.INF


func _ready() -> void:
	# 같은 물리 틱 안에서 인물보다 먼저 의도를 채운다
	process_physics_priority = -10


func _physics_process(_delta: float) -> void:
	# 화면 오른쪽과 아래쪽을 지면 위의 방향으로 바꾼다. 카메라를 기울였어도 옆으로 눕히지는 않는다
	var screen_right := camera.global_basis.x
	var screen_down := screen_right.cross(Vector3.UP)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	character.move_direction = screen_right * input.x + screen_down * input.y
	character.look_direction = _look_direction()
	if work_target.is_finite() and input.is_zero_approx():
		character.look_direction = ((work_target - character.global_position) * Vector3(1, 0, 1)).normalized()
	work_target = Vector3.INF
	character.wants_run = Input.is_action_pressed("run")
	character.wants_crouch = Input.is_action_pressed("crouch")


## 인물에서 커서가 가리키는 지면까지의 방향. 정할 수 없으면 0이다
func _look_direction() -> Vector3:
	var mouse := get_viewport().get_mouse_position()
	var ground := Plane(Vector3.UP, character.global_position.y)
	var point: Variant = ground.intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
	if point == null:
		return Vector3.ZERO
	var direction: Vector3 = point - character.global_position
	direction.y = 0.0
	return direction.normalized() if direction.length() > MIN_LOOK_DISTANCE else Vector3.ZERO
