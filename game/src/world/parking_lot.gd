extends "res://src/combat/gunfire.gd"
## 아파트 주차장. 배치와 화면은 assets/parking/courtyard.scn이 정하고, 여기서는 장애물 표식대로 충돌을 만든다.
##
## 누가 조종하는 인물인지는 모른다. 도착 판정도 위치를 넘겨받아 답하기만 한다.
## 소리를 들을 인물은 configure_listener로 받는다. 정하지 않으면 카메라 자리에서 듣고 스치는 소리는 나지 않는다.

## 103동 입구에 도착한 것으로 보는 수평 거리 (m)
const ARRIVAL_DISTANCE := 1.4
const RING_PADDING := 1.08
const WORLD_LAYER := 1
## 외곽 충돌 안쪽의 걸을 수 있는 땅 (X, Z)
const GROUNDS := Rect2(-18.6, -16.6, 37.2, 33.2)
## 총알이 맞으면 쇳소리가 나는 장애물 종류. 나머지는 콘크리트로 본다
const METAL := ["car", "bin"]
const Footsteps := preload("res://src/world/footsteps.gd")
const Crew := preload("res://src/salvage/crew.gd")
const EntryRing := preload("res://src/ui/entry_ring.gdshader")

@onready var start: Marker3D = $Courtyard/Start
@onready var door: Marker3D = $Courtyard/Door103
@onready var crew: Crew = $Crew
@onready var footsteps: Footsteps = $Footsteps

var entry_ring := MeshInstance3D.new()


func _ready() -> void:
	bullets = $Bullets
	patrol = $Patrol
	# 인물(0)과 카메라(10)가 움직인 다음에 듣는 자리를 맞춘다
	process_physics_priority = 11
	# 단일 메시와 따로 저장된 간판도 해당 입면을 따라 가려져야 한다.
	for sign in $Courtyard/Visuals.find_children("*", "Label3D", true, false):
		if sign.position.z < -12.5:
			sign.reparent($Courtyard/Visuals/Building103)
		elif sign.position.x < -12.5:
			var shop := clampi(1 - roundi(sign.position.z / 7.4), 0, 2)
			sign.reparent(get_node("Courtyard/Visuals/Shop%d" % shop))
	# 기존 배경의 가로수와 낮은 수풀은 실제 건물보다 뒤로 보낸다.
	$Courtyard/Visuals/NorthGrove.position.z -= 3.4
	$Courtyard/Visuals/WestGrove.position.x -= 3.0
	$Courtyard/Visuals/SouthGrove.hide()
	$Courtyard/Visuals/Barricade.hide()
	_clear_hedges($Courtyard/Visuals/Ground)
	_open_fronts($Courtyard/Obstacles)
	preload("res://src/neighborhood/market.gd").obstacles($Courtyard/Obstacles)
	for marker: Marker3D in $Courtyard/Obstacles.get_children():
		_add_body(marker)
	var boxes: Array[CollisionShape3D] = []
	boxes.assign($Courtyard/Obstacles.find_children("Shape", "CollisionShape3D", true, false))
	patrol.walkways.build(GROUNDS, boxes, start.global_position)
	var bystanders: Array[Node] = []
	bystanders.assign(crew.workers)
	patrol.setup(bullets, bystanders)
	crew.setup(patrol.walkways, GROUNDS, boxes)
	bullets.fired.connect(crew.hear_shot)
	preload("res://src/world/ground_finish.gd").build(self)
	_mark_door()
	_show_shots()
	_connect_patrol()


## 바닥에만 표시한다. 계단과 인물에 가리고 충돌과 그림자는 만들지 않는다.
func _mark_door() -> void:
	var paint := ShaderMaterial.new()
	paint.shader = EntryRing
	paint.set_shader_parameter("padding", RING_PADDING)
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * 2.0 * ARRIVAL_DISTANCE * RING_PADDING
	plane.material = paint
	entry_ring.name = "EntryRing"
	entry_ring.mesh = plane
	entry_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	entry_ring.position.y = 0.065
	door.add_child(entry_ring)


## 인물 위치에서 입구까지의 수평 벡터
func to_door(from: Vector3) -> Vector3:
	return (door.global_position - from) * Vector3(1, 0, 1)


func is_at_door(at: Vector3) -> bool:
	return to_door(at).length() <= ARRIVAL_DISTANCE


## 표식의 자식으로 붙이면 위치와 회전이 그대로 충돌 상자에 적용된다
func _add_body(marker: Marker3D) -> void:
	var box := BoxShape3D.new()
	box.size = marker.get_meta("size")
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = box
	var body := StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = WORLD_LAYER
	body.collision_mask = 0
	body.set_meta("surface", "metal" if marker.get_meta("kind") in METAL else "concrete")
	# 표식 대부분은 같은 이름의 메시와 짝을 이룬다. 분리수거함 세 개는 메시 하나를 쓴다.
	var visual_id: String = "Recycling" if marker.get_meta("kind") == "bin" else str(marker.name)
	var visual := get_node_or_null("Courtyard/Visuals/" + visual_id) as MeshInstance3D
	if visual != null:
		body.set_meta("mark_surface", visual)
	body.add_child(shape)
	marker.add_child(body)


## 외곽과 건물 전체를 막던 실험실 표식 대신 실제 건물 벽을 쓴다.
## 길찾기 지도에 필요한 거리 쪽 벽과 모서리는 여기서 남긴다.
func _open_fronts(obstacles: Node3D) -> void:
	for id in ["Building103", "Steps", "EndX-1", "EndZ-1", "EndZ1", "Shop0", "Shop1", "Shop2"]:
		obstacles.get_node(id).free()
	for side in [-1, 1]:
		_barrier(obstacles, Vector3(12.0 * side, 1.5, 17.25), Vector3(16.0,3,0.5))
		_barrier(obstacles, Vector3(7.0 * side, 1.6, -14.55), Vector3(12.0, 3.2, 0.14))
	_barrier(obstacles, Vector3(-19.25, 1.5, 14.05), Vector3(0.5, 3, 5.9))
	_barrier(obstacles, Vector3(-19.25, 1.5, -13.05), Vector3(0.5, 3, 3.9))
	# 103동 양옆의 화단 뒤 통로까지 닫는다.
	for side in [-1, 1]:
		_barrier(obstacles, Vector3(15.5 * side, 1.5, -16.6), Vector3(10, 3, 0.5))


func _barrier(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var marker := Marker3D.new()
	marker.position = at
	marker.set_meta("kind", "wall")
	marker.set_meta("size", size)
	parent.add_child(marker)


## 바닥에 합쳐진 외곽 조경만 들어낸다. 원본 리소스와 실험실 장면에는 영향을 주지 않는다.
func _clear_hedges(ground: MeshInstance3D) -> void:
	var source := ground.mesh
	var clean := ArrayMesh.new()
	for i in source.get_surface_count():
		var arrays := source.surface_get_arrays(i)
		if source.surface_get_array_index_len(i) == 0:
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices := PackedInt32Array()
			for j in range(0, points.size(), 3):
				var at := (points[j] + points[j + 1] + points[j + 2]) / 3.0
				if at.y > 0 and ((at.z > 17.0) or (absf(at.x) < 10 and at.z < -18) or (at.x < -18 and absf(at.z) < 13.3)):
					continue
				indices.append(j)
				indices.append(j + 1)
				indices.append(j + 2)
			if indices.is_empty():
				continue
			arrays[Mesh.ARRAY_INDEX] = indices
		clean.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		clean.surface_set_material(clean.get_surface_count() - 1, source.surface_get_material(i))
	ground.mesh = clean
