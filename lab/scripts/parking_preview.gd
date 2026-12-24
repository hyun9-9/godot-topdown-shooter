extends Node3D
## 주차장 리소스 확인용 카메라. 캐릭터 선택 화면과 기본 게임에는 연결하지 않는다.

const OVERVIEW := Vector3(0, 1, -0.6)
const ANGLE := Vector3(-50, 26, 0)
const Trooper := preload("res://assets/patrol/trooper.tscn")
const SearchLight := preload("res://assets/patrol/search_light.tscn")
const ShotFX := preload("res://assets/combat/shot_fx.gd")
const Motion := preload("res://scripts/salvage_motion.gd")
const CREW := ["cap_male", "cap_female", "hood_male", "hood_female", "shell_male", "shell_female"]
var samples := Node3D.new()
var _fx: ShotFX
var crew := Node3D.new()
var crew_angle := 0.0
var crew_view := 0
var focus := OVERVIEW
var distance := 18.0
@onready var camera: Camera3D = $Camera


func _ready() -> void:
	samples.name = "Samples"
	add_child(samples)
	crew.name = "Crew"
	add_child(crew)
	preset(1)


func preset(index: int) -> void:
	if _fx:
		_fx.reset()
	samples.visible = index == 6
	samples.process_mode = Node.PROCESS_MODE_INHERIT if index == 6 else Node.PROCESS_MODE_DISABLED
	var compare := crew.visible and index in [7, 8] and crew_view != 0
	crew.visible = index in [7, 8]
	if crew.visible:
		_show_crew(index)
		# 같은 각도와 확대율로 7과 8을 오가며 두께를 비교한다.
		if compare:
			return
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL if index == 1 else Camera3D.PROJECTION_PERSPECTIVE
	camera.rotation_degrees = Vector3(-55, 16, 0) if index == 1 else ANGLE
	camera.size = 60.0
	distance = 57.0 if index == 1 else 18.0
	match index:
		1: focus = OVERVIEW
		2: focus = $Courtyard/Start.position + Vector3.UP * 0.9
		3: focus = Vector3(-11, 0.9, 8)
		4: focus = $Courtyard/Door103.position + Vector3(0, 0.9, 2.8)
		5: focus = Vector3(11, 0.9, 2)
		6:
			if samples.get_child_count() == 0:
				_fx = ShotFX.new()
				add_child(_fx)
				for i in 4:
					var unit := Trooper.instantiate()
					samples.add_child(unit)
					unit.position = Vector3((i - 1.5) * 1.46, 0, 1)
					unit.rotation_degrees.y = 125.0 if i % 2 == 0 else 240.0
					unit.set_motion(1.35 if i % 2 else 0.0, i >= 2)
					if i == 2:
						unit.add_child(SearchLight.instantiate())
			focus = Vector3(0, 0.83, 1)
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.rotation_degrees = Vector3(-21, 0, 0)
			camera.size = 3.78
			distance = 8.0
		7, 8:
			focus = Vector3(0, 0.85, 1)
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.rotation_degrees = Vector3(-14, 0, 0)
			camera.size = 3.95
			distance = 8.0
	_place()


func _show_crew(index: int) -> void:
	if crew_view == index:
		return
	crew_view = index
	for item in crew.get_children():
		item.free()
	var folder := "salvage_light" if index == 7 else "salvage"
	for i in CREW.size():
		var model: Skeleton3D = load("res://assets/character/%s/%s.scn" % [folder, CREW[i]]).instantiate()
		crew.add_child(model)
		Motion.new(model).reset(0.0)
		model.position.x = (i - 2.5) * 1.1
		model.position.z = 1.0
		model.rotation_degrees.y = crew_angle


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_8:
			preset(event.keycode - KEY_1 + 1)
		elif samples.visible and event.keycode == KEY_SPACE:
			# 세 번째 병사의 정지 조준 자세로 발사 표현만 확인한다.
			var soldier := samples.get_child(2)
			_fx.fire(soldier.muzzle_position(), soldier.muzzle_direction(), true)
			soldier.kick()
		elif crew.visible and event.keycode in [KEY_Q, KEY_E]:
			crew_angle = wrapf(crew_angle + (45.0 if event.keycode == KEY_E else -45.0), 0.0, 360.0)
			for model in crew.get_children():
				model.rotation_degrees.y = crew_angle
		elif event.keycode == KEY_F1:
			$Guide.visible = not $Guide.visible
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index not in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return
		var zoom := 0.89 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.89
		if camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
			camera.size = clampf(camera.size * zoom, 1.75, 84)
		else:
			distance = clampf(distance * zoom, 6, 36)
		_place()


func _process(delta: float) -> void:
	var direction := Vector2(
		int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)),
		int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	if direction.is_zero_approx():
		return
	var right := camera.global_basis.x
	focus += (right * direction.x + right.cross(Vector3.UP) * direction.y).normalized() * delta * 8.0
	focus = focus.clamp(Vector3(-19, 0, -17), Vector3(19, 1, 17))
	_place()


func _place() -> void:
	camera.global_position = focus + camera.global_basis.z * distance
