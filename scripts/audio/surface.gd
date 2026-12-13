extends RefCounted
## 재질 알아내기. 물체(또는 그 부모) 노드의 메타데이터 "surface"에 재질 이름이 적혀 있으면 그것을, 없으면 콘크리트를 돌려준다.
## 재질 이름은 소리 팩의 폴더와 같다: concrete, metal, wood, grass, sand, gravel.
## 씬에서는 노드의 메타데이터에 surface = &"wood"처럼 적어 둔다.

const DEFAULT := &"concrete"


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
