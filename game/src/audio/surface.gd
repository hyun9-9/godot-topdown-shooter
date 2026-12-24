extends RefCounted
## 재질 알아내기. 물체(또는 그 부모) 노드의 메타데이터 "surface"에 재질 이름이 적혀 있으면 그것을, 없으면 콘크리트를 돌려준다.
## 재질 이름은 소리 팩의 폴더와 같다: concrete, metal, wood, grass, sand, gravel.
## 씬에서는 노드의 메타데이터에 surface = &"wood"처럼 적어 둔다.

const DEFAULT := &"concrete"
const FINISH_LAYER := 1 << 15


## 이 물체의 재질
static func of(thing: Object) -> StringName:
	var node := thing as Node
	while node != null:
		if node.has_meta(&"surface"):
			return StringName(node.get_meta(&"surface"))
		node = node.get_parent()
	return DEFAULT


## from 자리 바로 아래에 있는 바닥의 재질 (body 자신은 빼고 찾는다)
static func under(body: CollisionObject3D, from: Vector3) -> StringName:
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 4.0, 1, [body.get_rid()])
	var hit := body.get_world_3d().direct_space_state.intersect_ray(query)
	return DEFAULT if hit.is_empty() else of(hit.collider)


## 발이 닿은 세계 좌표 point 밑 바닥의 재질. 발보다 0.22 m 위에서 0.52 m 아래까지만 훑는다.
## 바닥이 없거나 재질이 적혀 있지 않으면 콘크리트. 물리 프레임 안에서 부른다.
static func at(space: PhysicsDirectSpaceState3D, point: Vector3) -> StringName:
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 0.22, point + Vector3.DOWN * 0.52, 1 | FINISH_LAYER
	)
	query.collide_with_areas = true
	var hit := space.intersect_ray(query)
	return DEFAULT if hit.is_empty() else of(hit.collider)


## 아스팔트 위 배수구, 마루 같은 얇은 마감. 총탄, 시야, 보행 충돌과 별도의 면을 사용한다.
static func finish(parent: Node3D, center: Vector3, size: Vector2, kind: StringName) -> void:
	var plate := Area3D.new()
	plate.collision_layer = FINISH_LAYER
	plate.collision_mask = 0
	plate.monitoring = false
	plate.monitorable = false
	plate.position = center
	plate.set_meta(&"surface", kind)
	var hit := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, 0.028, size.y)
	hit.shape = shape
	plate.add_child(hit)
	parent.add_child(plate)
