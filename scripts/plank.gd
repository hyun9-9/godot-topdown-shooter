extends StaticBody3D
## 울타리의 널빤지 한 장. 총에 맞으면 조각으로 부서져 날아가고, 조각은 바닥에 남는다.
## scripts/fence.gd가 만들어 세운다.

const Debris := preload("res://scripts/debris.gd")
const Sfx := preload("res://scripts/sfx.gd")

var size := Vector3(0.27, 1.25, 0.05)
var material: Material
## 부서질 때 나뉘는 조각 수 (세로로 자른다)
var pieces := 3


func _ready() -> void:
	_add_box(self, size)


func _add_box(body: Node3D, box: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = box
	mesh.material = material
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	body.add_child(visual)
	var shape := BoxShape3D.new()
	shape.size = box
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)


func take_bullet(position: Vector3, direction: Vector3) -> void:
	var world := get_parent().get_parent()
	var piece_height := size.y / pieces
	for i in pieces:
		var piece := RigidBody3D.new()
		piece.set_script(Debris)
		piece.set("kind", "wood")
		piece.set("max_count", 150)
		piece.set("settle_time", 4.0)
		piece.collision_layer = 4
		piece.collision_mask = 1
		piece.mass = 0.5
		_add_box(piece, Vector3(size.x, piece_height * 0.96, size.z))
		world.add_child(piece)
		piece.global_transform = global_transform.translated_local(Vector3(0.0, -size.y * 0.5 + piece_height * (i + 0.5), 0.0))
		# 맞은 높이에 가까운 조각일수록 세게 날아간다
		var near := 1.0 - clampf(absf(piece.global_position.y - position.y) / size.y, 0.0, 1.0)
		piece.linear_velocity = direction * (1.5 + 3.5 * near) + Vector3(randf_range(-0.8, 0.8), randf_range(0.5, 2.0), randf_range(-0.8, 0.8))
		piece.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
	Sfx.play(self, &"destruction/wood", position)
	queue_free()


## 폭발에 휘말리면 총에 맞은 것처럼 부서져 날아간다
func take_blast(_center: Vector3, direction: Vector3, _speed: float) -> void:
	take_bullet(global_position, direction)
