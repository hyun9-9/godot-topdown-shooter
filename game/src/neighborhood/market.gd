extends Node3D
## 세 가게의 진열대 앞. 재고는 세계에, 손을 뻗는 시간과 안내는 이 장면에 둔다.
const Cue := preload("res://src/audio/cue.gd")
const District := preload("res://src/neighborhood/district.gd")
const Arcade := preload("res://src/neighborhood/arcade.gd")
const STALLS := [
	{"name": "세탁소", "at": Vector3(-14.42, 0, -7.6), "item": "water", "tone": "71dce4"},
	{"name": "약국", "at": Vector3(-14.42, 0, 0.28), "item": "bandage", "tone": "f07655"},
	{"name": "한결청과", "at": Vector3(-14.42, 0, 6.32), "item": "food", "tone": "ffb452"},
]
const Rig := preload("res://src/character/civilian_model.tscn")
const REACH := 1.65
const SEARCH_TIME := 1.6
const RESTOCK := 300.0
var arcade := Arcade.new()
var _bodies: Array[Node3D] = []
var district: District
var displays: Array[Node3D] = []
var searching := -1
var remaining := 0.0


## 기존 상가에 붙는 진열대도 차량과 같은 보행·탄도 지도에 포함한다.
static func obstacles(parent: Node) -> void:
	for i in STALLS.size():
		var marker := Marker3D.new()
		marker.name = "Shelf%d" % i
		marker.position = STALLS[i].at + Vector3.UP * 0.26
		marker.set_meta("size", Vector3(0.62, 0.52, 0.87))
		marker.set_meta("kind", "shelf")
		parent.add_child(marker)


func _ready() -> void:
	for i in STALLS.size():
		var stand := Node3D.new()
		add_child(stand)
		stand.position = STALLS[i].at
		_box(stand, Vector3(0, 0.2, 0), Vector3(0.59, 0.40, 0.84), "303f49")
		for y in [0.055, 0.37]:
			_box(stand, Vector3(0, y, 0), Vector3(0.62, 0.055, 0.87), "879898")
		_box(stand, Vector3(0.30, 0.24, 0), Vector3(0.028, 0.14, 0.32), "e6dfbe")
		var stock := Node3D.new()
		stand.add_child(stock)
		displays.append(stock)
		_box(stock, Vector3(0, 0.47, 0), Vector3(0.58, 0.13, 0.8), STALLS[i].tone, true)
		if i == 1:
			_box(stock, Vector3(0, 0.64, 0), Vector3(0.46, 0.24, 0.55), "ecdac0")
			for shape in [Vector3(0.33, 0.025, 0.105), Vector3(0.11, 0.025, 0.33)]:
				_box(stock, Vector3(0, 0.77, 0), shape, "db4932", true)
		else:
			for j in 6:
				var at := Vector3((j % 2 - 0.5) * 0.245, 0.64, (floori(j / 2.0) - 1) * 0.24)
				_box(stock, at, Vector3(0.165, 0.24, 0.165), "a7d5e9" if i == 0 else "c37331")
				_box(stock, at + Vector3.UP * 0.13, Vector3(0.12, 0.035, 0.12), "4c8bbe" if i == 0 else "e8d09d")
		var lamp := OmniLight3D.new()
		stock.add_child(lamp)
		lamp.position = Vector3(0.35, 1.02, 0)
		lamp.omni_range = 1.9
		lamp.light_energy = 1.35
		lamp.light_color = Color(STALLS[i].tone)
	add_child(arcade)
	arcade.build(district, get_parent())
	reset_world(district)


func reset_world(world: District) -> void:
	district = world
	arcade._district = world
	searching = -1
	arcade.searching = -1
	for door in arcade.doors:
		door.set_open(false)
	for figure in _bodies:
		figure.queue_free()
	_bodies.clear()
	_remains_models(self, 0)
	_remains_models(arcade, District.ARCADE)
	refresh()
	arcade._refresh()


func indoors(at: Vector3) -> bool:
	return arcade.contains(arcade.to_local(at))


func _remains_models(parent: Node3D, level: int) -> void:
	for body in district.bodies:
		if body.level != level:
			continue
		var figure := Rig.instantiate()
		parent.add_child(figure)
		_bodies.append(figure)
		figure.visible = level != District.ARCADE
		if level == District.ARCADE:
			figure.scale = Vector3.ONE / Arcade.SCALE
		figure.position = body.pos
		figure.set_appearance(body.sex, body.build)
		for slot in figure.wardrobe.worn.keys():
			if not body.worn.has(slot):
				figure.wardrobe.take_off(slot)
		for item in body.worn.values():
			figure.wardrobe.wear(item)
		figure.fall(Vector3.LEFT, 0.0)
		figure.animate(Vector3.ZERO, false, 0.0, 2.0)


func _box(parent: Node3D, at: Vector3, size: Vector3, tone: String, lit := false) -> void:
	var cube := BoxMesh.new()
	cube.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(tone)
	if lit:
		material.emission_enabled = true
		material.emission = Color(tone)
	cube.material = material
	var item := MeshInstance3D.new()
	item.mesh = cube
	parent.add_child(item)
	item.position = at


func refresh() -> void:
	for i in STALLS.size():
		displays[i].visible = district.stocks[i] <= district.clock


func nearby(at: Vector3) -> int:
	for i in STALLS.size():
		if STALLS[i].at.distance_to(at) < REACH:
			return i
	return -1


func remains(at: Vector3) -> Dictionary:
	var level := District.ARCADE if indoors(at) else 0
	var local := arcade.to_local(at) if indoors(at) else at
	for body in district.bodies:
		if body.level == level and body.pos.distance_to(local) < 1.4 and district.has_loot(body):
			return body
	return {}


func prompt(at: Vector3) -> String:
	if searching >= 0:
		return ""
	if not remains(at).is_empty():
		return "E   남은 소지품 확인"
	var local := arcade.to_local(at)
	var gate := arcade.near_door(local)
	if _prefer_door(at, gate):
		return "E   문 닫기" if arcade.doors[gate].opened else "E   %s 문 열기" % STALLS[gate].name
	if indoors(at):
		return arcade.prompt(local)
	var index := nearby(at)
	if index == -1:
		return ""
	var stall: Dictionary = STALLS[index]
	if not displays[index].visible:
		return stall.name + "    비어 있음"
	return "E   %s  ·  %s" % [stall.name, District.ITEMS[stall.item]]


func start(at: Vector3) -> String:
	var body := remains(at)
	if not body.is_empty():
		if District.has_loot(body):
			Cue.play(self,&"items/search",at)
		return district.recover(body)
	var local := arcade.to_local(at)
	var gate := arcade.near_door(local)
	if _prefer_door(at, gate):
		return arcade.toggle(local, gate)
	if indoors(at):
		arcade.start(local)
		return ""
	var index := nearby(at)
	if index < 0 or district.stocks[index] > district.clock or searching >= 0:
		return ""
	searching = index
	remaining = SEARCH_TIME
	return ""


func tick(delta: float, at: Vector3, interrupted: bool) -> String:
	refresh()
	arcade.reveal(at)
	if searching < 0:
		return arcade.tick(delta, arcade.to_local(at), interrupted)
	if interrupted or nearby(at) != searching:
		searching = -1
		return "수색 중단"
	remaining -= delta
	if remaining > 0.0:
		return ""
	var id := searching
	searching = -1
	if district.stocks[id] > district.clock:
		return ""
	var item: String = STALLS[id].item
	district.life[item] += 2
	district.stocks[id] = district.clock + RESTOCK
	refresh()
	return "%s   +2" % District.ITEMS[item]


func _prefer_door(at: Vector3, gate: int) -> bool:
	if gate < 0:
		return false
	var shelf := nearby(at)
	var door_at: Vector3 = arcade.doors[gate].global_position
	return (
		indoors(at)
		or shelf < 0
		or absf(door_at.z - at.z) < 0.53
		or at.distance_to(door_at) < at.distance_to(STALLS[shelf].at)
	)
