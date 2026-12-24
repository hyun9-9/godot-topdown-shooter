extends Node3D
## 103동의 한 층. 단면 렌더링과 세계의 벽 충돌을 분리한다.

const ROOF := 6
const TEAL := "36716c"
const INK := "263440"
const BRASS := "c78b45"
const PLASTER := "cac3ad"
const SAFETY := "df9b46"
var connected := false
const Surface:=preload("res://src/audio/surface.gd")
const IndoorView := preload("res://src/neighborhood/indoor_view.gd")
var view: IndoorView
var room_visible := true
var _paints := {}
var door: StaticBody3D
var _door_slab: MeshInstance3D
var _door_ghost: StandardMaterial3D
var _number: Label3D
var beacon: OmniLight3D
var _hall: OmniLight3D
var _inside: OmniLight3D
var _stairs_light: OmniLight3D
var _signal: MeshInstance3D
var _parcel: Array[Node3D] = []


func _paint(tone: String, lit: bool) -> StandardMaterial3D:
	var key := tone + str(lit)
	if not _paints.has(key):
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color(tone)
		paint.roughness = 0.84
		if lit:
			paint.emission_enabled = true
			paint.emission = Color(tone)
			paint.emission_energy_multiplier = 1.35
		_paints[key] = paint
	return _paints[key]


func _box(at: Vector3, size: Vector3, color: String, solid := false, lit := false) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _paint(color, lit)
	var item := MeshInstance3D.new()
	item.mesh = mesh
	if not solid:
		item.position = at
		add_child(item)
		return item
	var surface := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	var hit := CollisionShape3D.new()
	hit.shape = shape
	surface.add_child(hit)
	surface.add_child(item)
	surface.position = at
	add_child(surface)
	return surface


## 카메라를 향한 벽은 단면으로 그린다. 총알과 눈높이 시야에는 벽의 전체 높이를 적용한다.
func _wall(at: Vector3, size: Vector3, tint: String) -> void:
	var wall := _box(at, size, tint, true)
	wall.set_meta("mark_surface", wall.get_child(1))
	var shape := wall.get_child(0) as CollisionShape3D
	shape.shape.size.y = 2.85
	shape.position.y = 1.425 - at.y


func _sign(at: Vector3, text: String, scale_px: float, tint: String) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.outline_size = 0
	label.pixel_size = scale_px
	label.modulate = Color(tint)
	label.position = at
	add_child(label)
	return label


func _lamp(at: Vector3, color: String, amount: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(color)
	lamp.omni_range = reach
	lamp.light_energy = amount
	lamp.position = at
	lamp.shadow_enabled = not connected
	add_child(lamp)
	return lamp


func build(level: int, opened: bool, empty: bool) -> void:
	var outside := level == ROOF
	if connected:
		_exterior(level)
		if level == 1:
			# 공동현관 안쪽의 금속 흙털이판.
			Surface.finish(self,Vector3(0,0.064,3.74),Vector2(2.02,1.22),&"metal")
			_box(Vector3(0,0.061,3.74),Vector3(2.02,0.014,1.22),"343e44")
			for row in 13:
				_box(Vector3(0,0.072,3.2+0.09*row),Vector3(1.96,0.01,0.037),"778189")
			# 외부 보도블록을 가리는 얇은 실내 마감. 보행면은 문턱과 수평이다.
			_box(Vector3(0, 0.041, 2.22), Vector3(13.82, 0.018, 4.47), "687379")
			for i in range(-6, 7):
				_box(Vector3(i, 0.051, 2.22), Vector3(0.016, 0.002, 4.46), "495459")
			for i in range(0, 5):
				_box(Vector3(0, 0.051, i), Vector3(13.82, 0.002, 0.014), "495459")
		# 계단 폭만큼 슬래브를 비우고 복도와 세대 바닥을 따로 깐다.
		_box(Vector3(0, -0.10, 2.2), Vector3(14, 0.20, 4.6), "546770", true).set_meta("floor_slab",true)
		_box(Vector3(3, -0.10, -2.30), Vector3(8, 0.20, 4.40), "48666a" if outside else "656d72", true).set_meta("floor_slab",true)
		for i in range(-6, 7):
			_box(Vector3(i, 0.002, 2.2), Vector3(0.013, 0.002, 4.6), "43555d")
		for i in range(0, 5):
			_box(Vector3(0, 0.003, i), Vector3(14, 0.002, 0.012), "43555d")
	else:
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color("162535" if outside else "09121d")
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color("b8d4ff")
		env.ambient_light_energy = 0.56 if outside else 0.28
		var sky := WorldEnvironment.new()
		sky.environment = env
		add_child(sky)
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = Vector3(-42, -30, 0)
		sun.light_energy = 0.75 if outside else 0.24
		sun.light_color = Color("afcbff")
		sun.shadow_enabled = true
		add_child(sun)
		_box(Vector3(0, -0.16, 0), Vector3(14, 0.32, 9), "48666a" if outside else "656d72", true)
		for i in range(-6, 7):
			_box(Vector3(i, 0.001, 0), Vector3(0.013, 0.002, 9), "516068")
		for i in range(-4, 5):
			_box(Vector3(0, 0.002, i), Vector3(14, 0.002, 0.012), "516068")
	for side: int in [-1, 1]:
		_wall(Vector3(side * 6.95, 0.32, 0), Vector3(0.14, 0.64, 9), "8a9186")
		_box(Vector3(side * 6.95, 0.66, 0), Vector3(0.15, 0.035, 9), INK)
	if connected and level == 1:
		for side in [-1, 1]:
			_wall(Vector3(side * 4.0, 0.2, 4.45), Vector3(6.0, 0.4, 0.14), INK)
			_box(Vector3(side * 4.0, 0.41, 4.45), Vector3(6.0, 0.05, 0.15), SAFETY)
	else:
		_wall(Vector3(0, 0.18, 4.45), Vector3(14, 0.36, 0.12), INK)
		_box(Vector3(0, 0.19, 4.38), Vector3(13.9, 0.06, 0.03), SAFETY)
	var wall := 0.86 if outside else 3.0
	_box(Vector3(0, wall / 2, -4.45), Vector3(14, wall, 0.12), PLASTER, true)
	_box(Vector3(0, 0.39, -4.37), Vector3(14, 0.78, 0.05), TEAL)
	_box(Vector3(0, 0.83, -4.36), Vector3(14, 0.05, 0.05), TEAL)
	if connected:
		_sign(
			Vector3(-3.95, 0.53 if outside else 2.53, -4.31), "%02d" % level if level < ROOF else "RF", 0.011, INK
		)
		_stairs_light = _lamp(Vector3(-4.2, 2.9, 0.2), "ffd799", 1.4, 5.6)
		if level == 1:
			_box(Vector3(-2.45, 0.75, -1.66), Vector3(2.94, 1.5, 2.94), "344a51")
			_box(Vector3(-2.60, 1.2, -0.24), Vector3(2.86, 2.4, 0.22), TEAL, true)
			_sign(Vector3(-2.65, 1.66, -0.11), "103", 0.006, "eccd92")
		if outside:
			_box(Vector3(-5.37, -0.10, -2.27), Vector3(2.90, 0.20, 4.34), "43535b")
			_box(Vector3(-5.42, 0.5, -0.19), Vector3(2.90, 1.0, 0.18), INK, true)
			_wall(Vector3(-0.92, 0.4, -2.29), Vector3(0.16, 0.8, 4.38), TEAL)
	else:
		_stairs(level)
	_beacon()
	if outside:
		_rooftop()
		return
	_wall(Vector3(-0.85, 0.62, -2), Vector3(0.14, 1.24, 4.8), PLASTER)
	_box(Vector3(-0.85, 1.26, -2), Vector3(0.16, 0.04, 4.8), TEAL)
	for x: float in [0.5, 5.05]:
		var width := 2.7 if x < 2 else 3.9
		_wall(Vector3(x, 0.41, 0.36), Vector3(width, 0.82, 0.16), TEAL)
		_box(Vector3(x, 0.85, 0.36), Vector3(width, 0.06, 0.20), PLASTER)
	_box(Vector3(2.475, 0.01, 0.55), Vector3(1.23, 0.015, 0.62), "926445")
	door = _box(Vector3(2.475, 1.04, 0.36), Vector3(1.25, 2.08, 0.12), "805638", true) as StaticBody3D
	door.set_meta("mark_anchor", true)
	door.set_meta("impact_sound",&"wood")
	_door_slab = door.get_child(1)
	_door_ghost = _paint("805638", false).duplicate()
	_door_ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_door_ghost.albedo_color.a = 0.27
	_number = _sign(Vector3(2.475, 1.58, 0.44), "%d01" % level, 0.004, "fff2bf")
	_number.reparent(door)
	door.add_child(_box_detached(Vector3(0.43, -0.04, 0.105), Vector3(0.19, 0.045, 0.10), BRASS))
	move_door(opened)
	Surface.finish(self,Vector3(3,0.012,-2.03),Vector2(7.53,4.56),&"wood")
	_box(Vector3(3.0, 0.006, -2.03), Vector3(7.53, 0.01, 4.56), "996e4e")
	for i in 11:
		_box(Vector3(3, 0.012, -4.0 + i * 0.4), Vector3(7.47, 0.004, 0.012), "6d503d")
	_box(Vector3(0.38, 0.32, -2.58), Vector3(1.51, 0.64, 2.6), "74644d", true)
	_box(Vector3(0.38, 0.71, -2.58), Vector3(1.45, 0.15, 2.57), "d6c9aa")
	_box(Vector3(0.38, 0.81, -2.25), Vector3(1.45, 0.07, 1.72), "5a7880")
	_box(Vector3(0.38, 0.87, -3.45), Vector3(0.97, 0.17, 0.48), "ebe0c7")
	var table := _box(Vector3(3.48, 0.40, -2.68), Vector3(1.45, 0.80, 0.85), "654633", true)
	table.set_meta("impact_sound",&"wood")
	table.get_child(1).hide()
	for leg in [Vector3(-0.62, 0, -0.33), Vector3(0.62, 0, -0.33), Vector3(-0.62, 0, 0.33), Vector3(0.62, 0, 0.33)]:
		_box(table.position + leg, Vector3(0.085, 0.80, 0.085), "50322a")
	_box(Vector3(3.48, 0.716, -2.68), Vector3(1.40, 0.17, 0.80), "76513a")
	_box(Vector3(3.48, 0.84, -2.68), Vector3(1.55, 0.09, 0.92), "c09469")
	if level == 3:
		_box(Vector3(3.35, 0.90, -2.62), Vector3(0.42, 0.02, 0.31), "fff3d8", false, true).rotation.y = 0.26
	for i in 3:
		var x := 2.0 + i * 1.35
		_box(Vector3(x, 1.71, -4.29), Vector3(1.34, 1.43, 0.11), INK)
		_box(Vector3(x, 1.71, -4.21), Vector3(1.24, 1.31, 0.04), "345477", false, true)
		# 방마다 높이가 다르게 보이는 맞은편 단지
		for j in 3:
			var h := 0.16 + ((i * 5 + j * 7 + level) % 6) * 0.095
			var xx := x - 0.42 + j * 0.42
			_box(Vector3(xx, 1.06 + h / 2, -4.18), Vector3(0.415, h, 0.012), "233750")
			if j != 1:
				_box(Vector3(xx + 0.07, 0.98 + h, -4.167), Vector3(0.083, 0.065, 0.01), "d68e57", false, true)
		_box(Vector3(x, 1.98, -4.156), Vector3(1.25, 0.032, 0.032), INK)
		_box(Vector3(x, 1.71, -4.17), Vector3(0.035, 1.32, 0.035), INK)
	_box(Vector3(5.96, 0.55, -3.01), Vector3(1.22, 1.1, 1.96), "514e47", true)
	for i in 3:
		_box(Vector3(5.96, 0.2 + i * 0.35, -2.01), Vector3(1.13, 0.30, 0.055), "9f8664")
		_box(Vector3(5.96, 0.2 + i * 0.35, -1.97), Vector3(0.25, 0.04, 0.055), INK)
	if not empty:
		restock()
	_decorate(level)
	_inside = _lamp(Vector3(3.1, 2.8, -2.45), "ffc381", 1.2, 5.35)
	_hall = _lamp(Vector3(1.6, 3.05, 2.55), "b4dbff", 0.93, 6.4)
	_corridor(level)
	_home(level)
	if level == 1:
		_box(Vector3(0, 0.061, 3.97), Vector3(2.5, 0.015, 0.78), TEAL)
		for z in [3.77, 3.97, 4.17]:
			_box(Vector3(0, 0.074, z), Vector3(2.0, 0.013, 0.028), "b4cfba")


func _box_detached(at: Vector3, size: Vector3, tint: String) -> Node3D:
	var bit := _box(at, size, tint)
	remove_child(bit)
	return bit


func move_door(opened: bool) -> void:
	door.position = Vector3(1.84, 1.04, -0.26) if opened else Vector3(2.475, 1.04, 0.36)
	door.rotation.y = -PI / 2 if opened else 0.0


## 문짝 바로 뒤에 선 인물만 가리지 않게 렌더링을 바꾼다. 물리와 병사의 시야에는 영향이 없다.
func reveal_resident(at: Vector3) -> void:
	if connected and door != null:
		var pos := to_local(at)
		var within := pos.x > -0.8 and pos.z < 0.35
		room_visible = within
		if not is_zero_approx(door.rotation.y) and view != null:
			for x in [2.05, 2.48, 2.92]:
				if view.light_at(to_global(Vector3(x, 0, -0.02))) > 0.16:
					room_visible = true
					break
	if door == null:
		return
	var local := door.to_local(at)
	var fade := absf(local.x) < 0.89 and local.z < 0.0 and local.z > -1.36 and is_zero_approx(door.rotation.y)
	if fade != (_door_slab.material_override != null):
		_door_slab.material_override = _door_ghost if fade else null
		_number.visible = not fade


## 한 건물의 각 층은 같은 시야 텍스처를 공유한다. 문선과 외곽 단면은 길을 찾도록 남긴다.
func bind_view(mask: IndoorView) -> void:
	if view != null or door == null:
		return
	view = mask
	for prop in get_children():
		if not prop is Node3D or prop == door or prop is Light3D:
			continue
		var at: Vector3 = prop.position
		if absf(at.x) >= 6.86 or at.z <= -4.34 or at.z > 4.39 or at.y < -0.11:
			continue
		if at.x < -0.76 and at.z < 0.25:
			continue
		if absf(at.z - 0.36) < 0.18 and at.y > 0.06:
			continue
		view.shade(prop, at.y <= 0.08)


func _stairs(level: int) -> void:
	_box(Vector3(-3.93, 1.35, -4.15), Vector3(5.64, 2.7, 0.4), "305859", true)
	_sign(Vector3(-3.95, 2.15, -3.915), "%02d" % level if level < ROOF else "RF", 0.012, "f0e7ce")
	for side: int in [-1, 1]:
		var x: float = -3.91 + side * 1.20
		if (side < 0 and level == ROOF) or (side > 0 and level == 1):
			_box(Vector3(x, 0.61, -2.5), Vector3(1.96, 1.22, 2.54), INK, true)
			continue
		_box(Vector3(x, 0.27, -2.61), Vector3(2.0, 0.54, 2.51), "44505c", true)
		for i in 9:
			var step: int = i if side < 0 else 8 - i
			var h := 0.56 + step * 0.14
			_box(Vector3(x, h / 2, -1.45 - i * 0.28), Vector3(1.99, h, 0.28), "a0a49f")
			_box(Vector3(x, h, -1.34 - i * 0.28), Vector3(1.97, 0.022, 0.045), BRASS)
		for k in [-1.0, 1.0]:
			_box(Vector3(x + 0.3 * k, 0.014, -0.69), Vector3(0.09, 0.017, 0.73), SAFETY).rotation.y = (
				-0.86 * k * side
			)
	_box(Vector3(-3.9, 0.89, -2.6), Vector3(0.12, 1.78, 2.60), INK, true)
	_box(Vector3(-3.9, 1.81, -2.6), Vector3(0.15, 0.07, 2.65), BRASS)
	_stairs_light = _lamp(Vector3(-4.2, 3.4, 0.21), "ffd799", 1.12, 6.9)


## 현재 층 아래의 외벽은 남겨서 층고와 거리의 위치를 보여 준다. 보행과 시야는 실제 층의 충돌을 쓴다.
func _exterior(level: int) -> void:
	var depth := position.y
	var parapet := 2.56 if level == 1 else 0.55
	if depth > 0.0:
		_box(Vector3(0, -depth * 0.5, 4.42), Vector3(14.0, depth, 0.14), "646966")
		_box(Vector3(0, -depth * 0.5, 4.51), Vector3(3.2, depth, 0.04), "305659")
		_box(Vector3(0, 1.24 - depth, 4.56), Vector3(2.0, 2.48, 0.08), "152939")
		for side in [-1, 1]:
			_box(Vector3(side * 1.08, 1.29 - depth, 4.61), Vector3(0.14, 2.58, 0.16), "afb5ab")
		_box(Vector3(0, 2.62 - depth, 4.73), Vector3(3.16, 0.16, 0.69), "244051")
		_box(Vector3(0, 2.56 - depth, 5.08), Vector3(3.02, 0.04, 0.03), "fecc78", false, true)
	for side in [-1, 1]:
		var edge: float = 10.0 * side
		_box(Vector3(edge, (parapet - depth) * 0.5, 0), Vector3(6, depth + parapet, 9), "646966")
		_box(Vector3(edge, parapet + 0.04, 0), Vector3(6.04, 0.1, 9), "273237")
		for row in maxi(1, level - 1):
			var y := 1.42 - 3.20 * row if level == 1 else -1.76 - 3.20 * row
			for column in [10.0] if level == 1 else [4.65, 10.0]:
				var x: float = column * side
				_box(Vector3(x, y, 4.55), Vector3(3.5, 1.6, 0.1), "263840")
				for col in range(-2, 3):
					_box(Vector3(x + col * 0.84, y, 4.61), Vector3(0.06, 1.62, 0.05), "adb2a6")
				_box(Vector3(x, y - 0.82, 4.64), Vector3(3.68, 0.12, 0.22), "c4bba9")
			if level > 1:
				_box(Vector3(side * 6.5, y + 1.5, 4.54), Vector3(13.0, 0.1, 0.13), "a8a187")


func _rooftop() -> void:
	for i in 12:
		var h := 3.5 + (i * 7) % 8
		var tower := Vector3(-19 + i * 3.9, h * 0.5 - 7, -10 - (i % 3) * 3)
		if connected:
			tower.z -= 4.5
			h += 9
			tower.y -= 4.5
		_box(tower, Vector3(3.6, h, 4), "293d53")
		_box(tower + Vector3(0, h * 0.5, 0), Vector3(3.68, 0.28, 4.1), "35495e")
		for col in 3:
			for row in 3:
				var glow := (i * 13 + col * 3 + row * 5) % 7 < 2
				var center := tower + Vector3(-1.06 + col * 1.06, h * 0.5 - 1.0 - row * 1.39, 2.03)
				_box(center, Vector3(0.74, 0.76, 0.04), "c79358" if glow else "152435", false, glow)
	# 옥상 바닥의 방수 이음새와 무전기 안전선
	for i in range(-3, 4):
		_box(Vector3(i * 1.98, 0.009, 0), Vector3(0.016, 0.015, 8.78), "344f55")
	for i in range(-2, 3):
		_box(Vector3(0, 0.009, 1.98 * i), Vector3(13.82, 0.015, 0.016), "344f55")
	for i in 11:
		_box(Vector3(-1.14 + i * 0.229, 0.024, -1.69), Vector3(0.105, 0.014, 0.28), SAFETY).rotation.y = 0.65
	for side: int in [-1, 1]:
		_box(Vector3(side * 1.19, 0.024, -2.65), Vector3(0.075, 0.015, 1.70), SAFETY)
	for i in 4:
		_box(Vector3(4.6 + i * 0.42, 0.10, -1.99), Vector3(0.42, 0.20, 0.09), INK)
	_box(Vector3(2.43, 0.11, -3.72), Vector3(4.66, 0.22, 0.14), "9caea3")
	_box(Vector3(4.67, 0.11, -3.29), Vector3(0.12, 0.22, 0.87), "9caea3")
	for i in 3:
		_box(Vector3(4.6 + i * 0.75, 0.44, -2.87), Vector3(0.72, 0.88, 1.16), "758991", true)
		for j in 5:
			_box(Vector3(4.6 + i * 0.75, 0.27 + j * 0.10, -2.275), Vector3(0.62, 0.045, 0.025), INK)
	_box(Vector3(0, 0.89, -2.6), Vector3(0.86, 1.78, 0.7), TEAL, true)
	_box(Vector3(0, 1.28, -2.23), Vector3(0.72, 0.62, 0.11), INK)
	_box(Vector3(0, 1.4, -2.164), Vector3(0.57, 0.165, 0.04), "80cfa7", false, true)
	for j in 3:
		_box(Vector3(-0.2 + j * 0.20, 1.17, -2.143), Vector3(0.12, 0.06, 0.085), BRASS)
	_box(Vector3(0, 2.4, -2.6), Vector3(0.047, 1.24, 0.047), INK)
	_box(Vector3(0, 3.08, -2.6), Vector3(0.12, 0.16, 0.12), "fe593a", false, true)
	_lamp(Vector3(0, 1.8, -1.8), "ff975d", 0.72, 3.9)


## 꺼진 동에서도 층마다 침구와 생활 흔적, 게시물이 다르게 보인다.
func _decorate(level: int) -> void:
	var cloth: String = ["436e68", "a06147", "38597d", "897348", "7e4851"][level - 1]
	_box(Vector3(0.38, 0.856, -1.86), Vector3(1.47, 0.032, 0.91), cloth)
	_box(Vector3(0.38, 0.877, -2.19), Vector3(1.47, 0.018, 0.035), "ded1ae")
	_box(Vector3(3.24, 0.022, -2.5), Vector3(3.19, 0.012, 2.26), cloth)
	for side: float in [-1.0, 1.0]:
		_box(Vector3(3.24, 0.031, -2.5 + side * 1.02), Vector3(3.06, 0.006, 0.034), "cdb685")
		_box(Vector3(3.24 + side * 1.50, 0.031, -2.5), Vector3(0.034, 0.006, 2.04), "cdb685")
	_box(Vector3(3.5, 0.24, -3.42), Vector3(0.5, 0.48, 0.45), "684539", true)
	_box(Vector3(3.5, 0.71, -3.62), Vector3(0.5, 0.53, 0.065), "805b43")
	_box(Vector3(3.35, 0.95, -4.02), Vector3(4.74, 0.10, 0.48), "d4caaa")
	for side: float in [-1.0, 1.0]:
		for j in 5:
			_box(
				Vector3(3.35 + side * (1.93 - j * 0.091), 1.84, -4.00 + 0.08 * (j % 2)),
				Vector3(0.097, 1.72, 0.16),
				cloth
			)
	_box(Vector3(5.92, 1.91, -4.29), Vector3(1.25, 1.1, 0.095), "654631")
	_box(Vector3(5.92, 1.91, -4.22), Vector3(1.13, 0.99, 0.06), "a17d57")
	for j in level + 1:
		_box(Vector3(5.53 + j % 3 * 0.35, 2.11 - floori(j / 3.0) * 0.38, -4.16), Vector3(0.25, 0.33, 0.03), "efe2c0").rotation.z = (
			sin(j + level) * 0.125
		)
	_box(Vector3(1.49, 1.15, -3.97), Vector3(0.36, 0.32, 0.36), "a45d43")
	for j in 5:
		var a := j * TAU / 5.0
		var leaf := _box(
			Vector3(1.49 + 0.15 * sin(a), 1.42, -3.97 + 0.15 * cos(a)),
			Vector3(0.13, 0.46, 0.08),
			"497257" if j % 2 == 0 else "638350"
		)
		leaf.rotation = Vector3(0.63, a, 0)
	_box(Vector3(3.91, 0.965, -2.78), Vector3(0.13, 0.16, 0.13), "40656c")
	_box(Vector3(3.91, 1.05, -2.78), Vector3(0.10, 0.012, 0.10), "392f29")
	if level == 1:
		# 회의용 지도와 구역 표시
		_box(Vector3(3.25, 0.90, -2.6), Vector3(0.83, 0.016, 0.57), "e6d8ad")
		for i in 3:
			_box(Vector3(3.02 + i * 0.2, 0.916, -2.64), Vector3(0.13, 0.012, 0.38), "688583")
		_box(Vector3(3.25, 0.95, -2.55), Vector3(0.06, 0.07, 0.06), "af3d38")
	elif level != 3:
		for j in level - 1:
			_box(Vector3(3.12, 0.905 + j * 0.066, -2.58), Vector3(0.38, 0.062, 0.26), cloth if j % 2 == 0 else "d1b690").rotation.y = (
				0.035 * j
			)
	# 신발장과 우편함
	_box(Vector3(5.94, 0.52, 0.74), Vector3(1.42, 1.04, 0.47), "354c59", true)
	for row in 3:
		for col in 3:
			var center := Vector3(5.5 + col * 0.44, 0.22 + row * 0.31, 0.995)
			_box(center, Vector3(0.418, 0.29, 0.055), "72918e")
			_box(center + Vector3(0, 0.05, 0.036), Vector3(0.31, 0.033, 0.025), INK)
			if row == level % 3 and col == level % 2:
				_box(center + Vector3(0, -0.025, 0.075), Vector3(0.24, 0.153, 0.025), "e6dccc").rotation.x = -0.51
	_box(Vector3(-6.60, 0.4, 1.72), Vector3(0.34, 0.8, 0.35), "962f25", true)
	_box(Vector3(-6.60, 0.46, 1.907), Vector3(0.19, 0.25, 0.035), "f6dbb7")
	_box(Vector3(-6.60, 0.87, 1.72), Vector3(0.26, 0.14, 0.13), INK)


func _beacon() -> void:
	_box(Vector3(-1.56, 2.35, -3.83), Vector3(0.5, 0.33, 0.20), INK)
	_box(Vector3(-1.56, 2.35, -3.70), Vector3(0.34, 0.22, 0.12), "b93025", false, true)
	beacon = OmniLight3D.new()
	beacon.light_color = Color("ff4420")
	beacon.omni_range = 8.2
	beacon.light_energy = 0.0
	beacon.position = Vector3(-1.56, 2.38, -2.76)
	add_child(beacon)


func warn(seconds: float, blackout: bool) -> void:
	var pulse := 1.0 + cos(seconds * TAU)
	beacon.light_energy = (0.24 + pulse * 1.3) if seconds <= 25.0 else 0.0
	_stairs_light.light_energy = 0.35 if blackout else 1.12
	if _hall != null:
		_hall.light_energy = 0.18 if blackout else 0.93
		_inside.light_energy = 0.36 if blackout else 1.2
		_signal.visible = blackout and pulse > 0.51


func collect() -> void:
	for piece in _parcel:
		piece.queue_free()
	_parcel.clear()


func restock() -> void:
	if not _parcel.is_empty():
		return
	_parcel.append(_box(Vector3(5.92, 1.35, -2.73), Vector3(0.91, 0.5, 0.71), "c58c55"))
	_parcel.append(_box(Vector3(5.92, 1.61, -2.73), Vector3(0.12, 0.015, 0.71), "e7cc8d"))
	if view != null:
		for piece in _parcel:
			view.shade(piece)


## 기둥과 출입구 문선은 기존 충돌의 단면 밖으로 내밀지 않는다.
func _corridor(level: int) -> void:
	var band: String = ["345a57", "854d3a", "3c5373", "785f3c", "683a44"][level - 1]
	for x in [1.79, 3.16]:
		_box(Vector3(x, 1.09, 0.36), Vector3(0.12, 2.18, 0.22), INK)
		_box(Vector3(x, 0.19, 0.48), Vector3(0.135, 0.38, 0.05), "996849")
	_box(Vector3(2.475, 2.18, 0.36), Vector3(1.51, 0.11, 0.24), INK)
	_box(Vector3(2.475, 2.26, 0.39), Vector3(0.69, 0.06, 0.13), "b09260")
	_box(Vector3(2.475, 2.255, 0.47), Vector3(0.54, 0.055, 0.05), "ffc882", false, true)
	_signal = _box(Vector3(2.475, 2.255, 0.501), Vector3(0.55, 0.061, 0.024), "ff3312", false, true)
	for x in [0.5, 5.05]:
		var width := 2.64 if x < 2.0 else 3.82
		_box(Vector3(x, 0.13, 0.46), Vector3(width, 0.26, 0.04), INK)
		_box(Vector3(x, 0.65, 0.46), Vector3(width, 0.12, 0.035), band)
	for x in [-6.67, 6.67]:
		_box(Vector3(x, 0.715, 0.2), Vector3(0.35, 1.43, 0.43), TEAL)
		_box(Vector3(x, 1.44, 0.2), Vector3(0.4, 0.04, 0.47), PLASTER)
	for side in [-1, 1]:
		var x: float = side * 3.55
		_box(Vector3(x, 0.008, 3.98), Vector3(6.64, 0.008, 0.68), band)
		_box(Vector3(x, 0.017, 3.72), Vector3(6.6, 0.008, 0.03), "bfaf86")
		for j in 6:
			_box(Vector3(x - 2.75 + j * 1.1, 0.18, 4.39), Vector3(0.18, 0.36, 0.04), "516970")
	# 복도 벤치와 피난 짐. 앞을 가리는 물건은 낮게 두고 통로를 따라 걷게 한다.
	for x in [-5.14, 4.75]:
		_box(Vector3(x, 0.2, 3.98), Vector3(2.0, 0.40, 0.49), "493f38", true)
		for k in 3:
			_box(Vector3(x, 0.425, 3.8 + 0.17 * k), Vector3(2.07, 0.055, 0.14), "9e7350")
		for side in [-1, 1]:
			_box(Vector3(x + side * 0.885, 0.54, 4.17), Vector3(0.06, 0.38, 0.06), INK)
		_box(Vector3(x, 0.69, 4.17), Vector3(2.06, 0.17, 0.06), "81583c")
	# 복도 바닥의 빈 봉투, 신발과 현관 매트
	for i in 4:
		var at := Vector3(-2.04 + 0.31 * i, 0.011, 3.21 + 0.22 * sin(i * 2.5 + level))
		_box(at, Vector3(0.22, 0.009, 0.31), "c6c1ac" if i != 1 else band).rotation.y = sin(i + level)
	for i in 2:
		_box(Vector3(3.45 + i * 0.21, 0.065, 0.78), Vector3(0.157, 0.13, 0.34), "3b3033").rotation.y = 0.09 * i
	for i in 4:
		_box(Vector3(2.48, 0.023, 0.49 + 0.086 * i), Vector3(1.07, 0.009, 0.029), "cdab7b")
	# 배관은 계단에 바짝 붙인다.
	for i in 2:
		_box(Vector3(-6.5 + 0.18 * i, 1.38, -3.77), Vector3(0.13, 2.76, 0.13), "884439" if i == 0 else INK)
		_box(Vector3(-6.5 + 0.18 * i, 1.93, -3.77), Vector3(0.15, 0.075, 0.15), BRASS)
	_box(Vector3(-4.62, 2.63, -3.81), Vector3(3.81, 0.11, 0.12), "864439")
	if level == 1 and not connected:
		# 비어 있던 아래 계단 자리의 경비실 셔터
		_box(Vector3(-2.71, 1.12, -1.245), Vector3(1.87, 2.24, 0.065), "243c47")
		for i in 10:
			_box(Vector3(-2.71, 0.15 + i * 0.183, -1.20), Vector3(1.73, 0.162, 0.06), "546567")
		_box(Vector3(-2.71, 2.035, -1.19), Vector3(1.58, 0.19, 0.075), "5dbaa3", false, true)
		_box(Vector3(-2.71, 1.16, -1.145), Vector3(1.02, 0.52, 0.05), INK)
		_sign(Vector3(-2.71, 1.16, -1.106), "103", 0.007, "eccd92")
		for i in range(-3, 4):
			_box(Vector3(0.34 * i, 0.033, 3.58), Vector3(0.17, 0.02, 0.26), SAFETY).rotation.y = -0.64


func _cases(x: float, y: float, z: float, tint: String) -> void:
	_box(Vector3(x, y + 0.17, z), Vector3(0.74, 0.34, 0.44), tint)
	for side in [-1, 1]:
		_box(Vector3(x + side * 0.24, y + 0.18, z), Vector3(0.041, 0.366, 0.455), "382f2a")
	_box(Vector3(x, y + 0.25, z + 0.23), Vector3(0.19, 0.05, 0.05), BRASS)


func _home(level: int) -> void:
	# 복도 쪽 짐과 방의 주인을 구별할 수 있는 흔적
	_cases(-5.52, 0.456, 3.94, "607166")
	_cases(4.92, 0.456, 3.94, "a86a40")
	_box(Vector3(0.4, 0.64, -3.98), Vector3(1.54, 1.28, 0.105), "694932")
	_box(Vector3(0.43, 1.98, -4.26), Vector3(0.96, 0.79, 0.11), "5c4236")
	_box(Vector3(0.43, 1.98, -4.195), Vector3(0.86, 0.68, 0.04), "d7b782")
	_box(Vector3(0.43, 1.86, -4.16), Vector3(0.82, 0.34, 0.04), "50717a")
	_box(Vector3(0.6, 2.14, -4.16), Vector3(0.18, 0.18, 0.04), "b7653c")
	if level == 1:
		# 대피소 본부의 이동식 무전기와 서류
		_box(Vector3(2.94, 1.02, -2.96), Vector3(0.34, 0.28, 0.16), "364942")
		_box(Vector3(2.84, 1.34, -2.96), Vector3(0.018, 0.36, 0.018), INK)
		_box(Vector3(2.96, 1.05, -2.87), Vector3(0.21, 0.06, 0.02), "9ddd9b", false, true)
		for i in 3:
			_box(Vector3(2.18 + i * 0.24, 1.15, -4.03), Vector3(0.2, 0.3, 0.27), "996242" if i == 1 else TEAL)
	elif level == 2:
		# 빨래가 마르다 만 창가
		_box(Vector3(3.32, 2.2, -3.83), Vector3(3.94, 0.025, 0.025), INK)
		for i in 4:
			var x := 1.93 + 0.89 * i
			var cloth: String = ["855547", "b9976c", "748a96", "cdc0a8"][i]
			_box(Vector3(x, 1.87, -3.81), Vector3(0.68, 0.69 + 0.18 * (i % 2), 0.04), cloth)
			_box(Vector3(x - 0.17, 2.2, -3.8), Vector3(0.045, 0.16, 0.07), BRASS)
	elif level == 3:
		# 가족의 쪽지와 창가의 작은 장난감 차
		for i in 3:
			_box(Vector3(3.35, 0.915, -2.72 + i * 0.08), Vector3(0.25, 0.006, 0.017), "62463a").rotation.y = 0.26
		_box(Vector3(3.1, 1.12, -4.0), Vector3(0.66, 0.16, 0.26), "b83e29")
		_box(Vector3(3.23, 1.26, -4.0), Vector3(0.24, 0.18, 0.24), "e6aa42")
		for x in [2.92, 3.29]:
			_box(Vector3(x, 1.066, -3.89), Vector3(0.13, 0.13, 0.095), INK)
	elif level == 4:
		# 응급처치용 물품
		_box(Vector3(3.09, 1.06, -2.51), Vector3(0.66, 0.32, 0.45), "d7d7c8")
		_box(Vector3(3.09, 1.23, -2.51), Vector3(0.32, 0.014, 0.094), "ac423a")
		_box(Vector3(3.09, 1.235, -2.51), Vector3(0.094, 0.014, 0.31), "ac423a")
		for i in 6:
			_box(Vector3(2.2 + 0.205 * i, 1.16, -4.0), Vector3(0.15, 0.32, 0.13), "66887b")
			_box(Vector3(2.2 + 0.205 * i, 1.36, -4.0), Vector3(0.11, 0.08, 0.11), "bfcec0")
	else:
		for i in 4:
			_box(Vector3(3.33, 1.26 + 0.31 * i, -3.82), Vector3(3.55, 0.17, 0.09), "704836").rotation.z = (
				0.09 * (1 if i % 2 == 0 else -1)
			)
		_cases(0.46, 0.89, -1.8, "8a613d")
