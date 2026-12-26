extends Node3D
## 물품의 시각 표현만 담당한다. 수량, 소유권, E 키 판정은 각 지역의 기존 보관함이 관리한다.
const MODELS: MeshLibrary = preload("res://assets/items/ground.res")
const LIMIT := 6
var pieces := {}
var _footprints := {}
var _contents := {}


func show_items(bag: Dictionary, nearby: Dictionary = {}) -> void:
	if bag == _contents:
		return
	_contents = bag.duplicate()
	var ids := []
	for id: String in bag:
		if bag[id] > 0:
			ids.append(id)
	ids.sort()
	# 유품이 많으면 앞의 여섯 종류와 나머지를 나타내는 상자만 둔다.
	if ids.size() > LIMIT:
		ids.resize(LIMIT)
		ids.append("parcel")
	for id in pieces.keys():
		if not ids.has(id):
			var old: MeshInstance3D = pieces[id]
			old.hide()
			old.queue_free()
			pieces.erase(id)
			_footprints.erase(id)
	for id: String in ids:
		if pieces.has(id):
			continue
		var key := MODELS.find_item_by_name(id)
		if key < 0:
			key = MODELS.find_item_by_name("parcel")
		var part := MeshInstance3D.new()
		part.mesh = MODELS.get_item_mesh(key)
		part.name = part.mesh.resource_name
		_place(id, part, nearby)
		part.set_meta("yaw", part.rotation.y)
		part.visibility_range_end = 34.0
		part.visibility_range_end_margin = 2.0
		add_child(part)
		pieces[id] = part


# 가까운 다른 묶음은 수량과 줍기 판정을 섞지 않고, 빈자리를 고를 때만 참고한다.
func _neighbors(nearby: Dictionary) -> Array[Rect2]:
	var occupied: Array[Rect2] = []
	for marker in nearby.values():
		if not is_instance_valid(marker) or marker == self:
			continue
		var delta: Vector3 = marker.position - position
		if absf(delta.y) > 0.4 or delta.length_squared() > 9.0:
			continue
		for rect: Rect2 in marker._footprints.values():
			occupied.append(Rect2(rect.position + Vector2(delta.x, delta.z), rect.size))
	return occupied


static func _fits(rect: Rect2, others: Array) -> bool:
	for other: Rect2 in others:
		if rect.intersects(other):
			return false
	return true


# 새 물건만 놓는다. 일부만 주웠을 때 나머지 물건을 재배치하지 않는다.
func _place(id: String, part: MeshInstance3D, nearby: Dictionary) -> void:
	var bounds := part.mesh.get_aabb()
	var neighbors := _neighbors(nearby)
	var own := _footprints.values()
	var step := 0
	while true:
		var angle := TAU * ((step - 1) % LIMIT) / LIMIT
		var radius := 0.0 if step == 0 else 0.46 + floorf((step - 1.0) / LIMIT) * 0.09
		var offset := Vector2(sin(angle), cos(angle)) * radius
		var yaw := -0.23 if step == 0 else wrapf(angle, -PI/2, PI/2)
		var box := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO) * bounds
		var rect := Rect2(offset + Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))
		# 이웃이 빽빽해도 자기 묶음과 너무 멀어지지 않는다.
		if _fits(rect.grow(0.02), own) and (radius >= 0.8 or _fits(rect.grow(0.05), neighbors)):
			_footprints[id] = rect
			part.position = Vector3(offset.x, 0.008, offset.y)
			part.rotation.y = yaw
			return
		step += 1
