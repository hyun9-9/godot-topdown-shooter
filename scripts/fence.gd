extends Node3D
## 나무 울타리. 양 끝 기둥과 가로대는 남고, 널빤지는 총에 맞은 것만 한 장씩 부서진다 (scripts/plank.gd).

const Plank := preload("res://scripts/plank.gd")

@export var planks := 8
@export var plank_size := Vector3(0.27, 1.25, 0.05)
@export var gap := 0.03
@export var color := Color(0.56, 0.41, 0.26)

var _wood: StandardMaterial3D


func _ready() -> void:
	add_to_group("props")
	_wood = StandardMaterial3D.new()
	_wood.albedo_color = color
	_wood.roughness = 0.9
	_build()


## 부서진 널빤지를 다시 세운다 (F9)
func reset() -> void:
	for child in get_children():
		child.queue_free()
	_build()


func planks_standing() -> int:
	var count := 0
	for child in get_children():
		if child.get_script() == Plank and not child.is_queued_for_deletion():
			count += 1
	return count


func _build() -> void:
	var width := planks * (plank_size.x + gap) - gap
	for i in planks:
		var plank := StaticBody3D.new()
		plank.set_script(Plank)
		plank.size = Vector3(plank_size.x, plank_size.y * (1.0 - 0.05 * ((i * 7) % 3)), plank_size.z)     # 높이를 조금씩 다르게
		plank.material = _wood
		plank.position = Vector3(-width * 0.5 + plank_size.x * 0.5 + i * (plank_size.x + gap), plank.size.y * 0.5, 0.0)
		add_child(plank)
	for side in [-1.0, 1.0]:                                       # 기둥: 부서지지 않는다
		var post := StaticBody3D.new()
		post.set_script(Plank)
		post.size = Vector3(0.1, plank_size.y + 0.08, 0.1)
		post.material = _wood
		post.position = Vector3(side * (width * 0.5 + 0.06), post.size.y * 0.5, 0.07)
		add_child(post)
		post.set_script(null)                                       # 모양만 빌려 쓰고 부서지는 기능은 뺀다
	for height in [0.32, 0.95]:                                    # 가로대: 모양만 있다
		var rail := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width + 0.1, 0.07, 0.04)
		mesh.material = _wood
		rail.mesh = mesh
		rail.position = Vector3(0.0, height, 0.05)
		add_child(rail)
