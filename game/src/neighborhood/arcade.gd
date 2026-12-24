extends Node3D
## 기존 가게 입면 바로 뒤에 상가 세 곳을 잇는다. 출입해도 인물과 카메라의 좌표계를 바꾸지 않는다.
## 서쪽을 보는 사람 기준 오른쪽이 북쪽 세탁소다. 시신은 이 노드의 로컬 좌표로만 저장한다.
const Cue := preload("res://src/audio/cue.gd")
const District := preload("res://src/neighborhood/district.gd")
const View := preload("res://src/neighborhood/indoor_view.gd")
var view: View
const ROOMS := [
	preload("res://src/neighborhood/laundry.gd"),
	preload("res://src/neighborhood/pharmacy.gd"),
	preload("res://src/neighborhood/produce.gd")
]
const WIDTH := 9.0
const COUNTER := Vector3(2.65, 0, -2.9)
const Door := preload("res://src/neighborhood/street_door.gd")
const DOOR := Vector3(2.46, 0, 3.62)
const DURATION := 1.35
const SCALE := 7.4 / 9.0
var _district: District
var _rooms: Array[Node3D] = []
var _fronts: Array[Node3D] = []
var doors: Array[Door] = []
var searching := -1
var remaining := 0.0


static func center(index: int) -> Vector3:
	return Vector3((1 - index) * WIDTH, 0, 0)


func build(world: District, lot: Node3D) -> void:
	_district = world
	position = Vector3(-15.10 - DOOR.z * SCALE, 0.026, 0)
	rotation.y = PI / 2
	scale = Vector3.ONE * SCALE
	for i in ROOMS.size():
		var room: Node3D = ROOMS[i].new()
		room.position = center(i)
		add_child(room)
		room.build(i)
		_rooms.append(room)
		var gate := Door.new()
		add_child(gate)
		gate.position = center(i) + DOOR
		gate.build(1.90, ["65d7cd", "ff765d", "ffbe5a"][i])
		doors.append(gate)
		_fronts.append(lot.get_node("Courtyard/Visuals/Shop%d" % (2 - i)))
	_refresh()
	reveal(Vector3.ZERO)


func _refresh() -> void:
	for i in _rooms.size():
		_rooms[i].set_stock(_district.parts_due[i] <= _district.clock)


func contains(at: Vector3) -> bool:
	return absf(at.x) <= 13.5 and at.z < DOOR.z and at.z > -3.7


func reveal(point: Vector3) -> void:
	var local := to_local(point)
	var inside := contains(local)
	for i in doors.size():
		var door := doors[i]
		var cut := inside or (door.opened and local.distance_to(center(i) + DOOR) < 9.0)
		_fronts[i].visible = not cut
		_rooms[i].visible = cut
		door.visible = cut
		door.set_cutaway(inside)


func near_door(at: Vector3) -> int:
	for i in doors.size():
		if at.distance_to(center(i) + DOOR) < 1.96:
			return i
	return -1


func toggle(at: Vector3, index: int) -> String:
	if doors[index].opened and absf(at.z - DOOR.z) < 0.60:
		return "문에서 한 걸음 떨어지자."
	doors[index].set_open(not doors[index].opened)
	Cue.play(self,&"door/open" if doors[index].opened else &"door/close",doors[index].global_position)
	return ""


func _counter(at: Vector3) -> int:
	var index := clampi(1 - roundi(at.x / WIDTH), 0, 2)
	return index if at.distance_to(center(index) + COUNTER) < 1.52 else -1


func prompt(at: Vector3) -> String:
	if searching != -1:
		return ""
	var index := _counter(at)
	if index >= 0:
		return "E   수리 부품" if _district.parts_due[index] <= _district.clock else "빈 공구함"
	return ""


func start(at: Vector3) -> void:
	var index := _counter(at)
	if searching >= 0 or index < 0 or _district.parts_due[index] > _district.clock:
		return
	searching = index
	remaining = DURATION


func tick(delta: float, at: Vector3, interrupted: bool) -> String:
	_refresh()
	if searching < 0:
		return ""
	if interrupted or _counter(at) != searching:
		searching = -1
		return "작업 중단"
	remaining -= delta
	if remaining > 0.0:
		return ""
	var index := searching
	searching = -1
	var result := _district.salvage(index)
	_refresh()
	return result


func exposed() -> bool:
	for gate in doors:
		if gate.visible:
			return true
	return false


func observe(actor: CharacterBody3D) -> void:
	if view == null:
		view = View.new(Rect2(-21.3, -11.2, 6.4, 22.4))
		for room in _rooms:
			for prop in room.get_children():
				if prop is Node3D and not prop is Light3D:
					view.shade(prop, prop.position.y <= 0.07 or absf(prop.position.z) > 3.51)
	var flags := 0
	for i in doors.size():
		flags |= int(doors[i].opened) << i
	view.observe(actor, flags)
