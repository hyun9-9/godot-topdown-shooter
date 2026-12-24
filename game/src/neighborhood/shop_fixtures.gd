extends Node3D
## 동네 상가 실내 셸 키트: 세탁소·약국·청과가 함께 쓰는 바닥, 벽, 계산대, 출구, 조명.
##
## 인스턴스 하나가 점포 한 칸(로컬 x -4.5~4.5, z -3.7~3.7, 바닥 윗면 y=0)을 만든다.
## 9m 간격으로 셋을 나란히 두면 통로(z 0.55~2.90)로 서로 이어진다.
## 가구는 하위 스크립트가 furnish()를 재정의해 채운다. 이름이 겹치지 않도록
## 내부 멤버에는 모두 _shell_ / SHELL_ 접두사를 붙였다.

const SHELL_NAMES: Array[String] = ["동네세탁", "보람약국", "한결청과"]
## 간판 색: 청록, 산호, 호박.
const SHELL_ACCENTS: Array[String] = ["35D0C3", "FF7D69", "FFB238"]
const SHELL_WALL := "3A4767"
const SHELL_CUT := "93A3C6"
const SHELL_DARK := "121B30"
const SHELL_CYAN := "4FE3FF"

const SHELL_WIDTH := 9.0
const SHELL_DEPTH := 7.4
const SHELL_BACK_H := 2.9
const SHELL_SIDE_H := 0.65
const SHELL_FRONT_H := 0.28
## 외곽의 낮은 벽을 타고 넘지 못하게, 보이지 않는 충돌만 이 높이까지 세운다.
const SHELL_BLOCK_H := 2.94
## 앞뒤 벽 안쪽 면의 z 좌표.
const SHELL_BACK_Z := -3.54
const SHELL_FRONT_Z := 3.6
## 옆 가게로 이어지는 통로의 z 범위.
const SHELL_AISLE_FROM := 0.55
const SHELL_AISLE_TO := 2.9

## lit 재질의 발광 세기.
const SHELL_GLOW := 1.5
## 계산대 조명 세기: 키트가 있을 때 / 털린 뒤.
const SHELL_KIT_ENERGY := 2.4
const SHELL_LOOTED_ENERGY := 0.9

## 재질과 메시는 방마다 캐시해 같은 색·치수끼리 공유한다.
var _shell_materials: Dictionary[String, StandardMaterial3D] = {}
## 키: 상자=크기, 원기둥=(반지름, 두께, -1), 구=(반지름, -1, -1).
var _shell_meshes: Dictionary[Vector3, PrimitiveMesh] = {}
var _shell_accent := "35D0C3"
var _shell_stocked := true
var _shell_kit: Node3D
var _shell_kit_light: OmniLight3D


## 점포 한 칸을 짓는다. index: 0 세탁소(북쪽), 1 약국, 2 청과(남쪽).
func build(index: int) -> void:
	var shop := clampi(index, 0, SHELL_NAMES.size() - 1)
	_shell_accent = SHELL_ACCENTS[shop]
	_shell_floor()
	_shell_back_wall(SHELL_NAMES[shop])
	_shell_sides(2 - shop)
	_shell_front()
	_shell_counter()
	_shell_repair_kit()
	# 조명은 둘뿐: 계산대로 이끄는 따뜻한 비상등, 통로와 출구를 채우는 차가운 빛.
	_shell_kit_light = _shell_lamp(Vector3(2.35, 2.1, -1.95), "FFC27A", SHELL_KIT_ENERGY, 5.5)
	_shell_lamp(Vector3(-1.3, 2.6, 0.9), "9CC8FF", 1.9, 7.5)
	set_stock(_shell_stocked)
	furnish()


## 하위 스크립트가 재정의해 가구를 놓는다.
func furnish() -> void:
	pass


## 계산대 위 수리 키트를 보이거나 숨긴다. 털린 뒤에는 계산대 조명도 어두워진다.
func set_stock(available: bool) -> void:
	_shell_stocked = available
	if _shell_kit != null:
		_shell_kit.visible = available
	if _shell_kit_light != null:
		_shell_kit_light.light_energy = SHELL_KIT_ENERGY if available else SHELL_LOOTED_ENERGY


# --- 가구 제작용 도우미 -------------------------------------------------------
# 재질은 방 안에서 공유하므로, 한 물체만 바꾸려면 duplicate()한 재질을 따로 입힌다.


## 상자. at은 상자의 중심이라 바닥에 놓으려면 at.y = size.y / 2로 둔다.
## solid면 같은 크기의 충돌을 가진 StaticBody3D를, 아니면 MeshInstance3D를 돌려준다.
func _box(at: Vector3, size: Vector3, hex: String, solid := false, lit := false) -> Node3D:
	var glow := SHELL_GLOW if lit else 0.0
	if not solid:
		return _shell_part(self, at, size, hex, glow)
	var body := _shell_blocker(at, size)
	_shell_part(body, Vector3.ZERO, size, hex, glow)
	return body


## 원판. at은 중심. face_front면 둥근 면이 카메라 쪽(+Z)을, 아니면 위쪽을 본다.
func _disc(at: Vector3, radius: float, depth: float, hex: String, face_front := true) -> MeshInstance3D:
	var key := Vector3(radius, depth, -1.0)
	if not _shell_meshes.has(key):
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = radius
		cylinder.bottom_radius = radius
		cylinder.height = depth
		cylinder.radial_segments = 16
		cylinder.rings = 1
		_shell_meshes[key] = cylinder
	var disc := _shell_mesh(_shell_meshes[key], hex)
	disc.position = at
	if face_front:
		disc.rotation.x = PI * 0.5
	add_child(disc)
	return disc


## 과일용 저폴리 구. at은 중심. 많이 쌓아도 가볍도록 그림자는 끈다.
func _fruit(at: Vector3, radius: float, hex: String) -> MeshInstance3D:
	var key := Vector3(radius, -1.0, -1.0)
	if not _shell_meshes.has(key):
		var sphere := SphereMesh.new()
		sphere.radius = radius
		sphere.height = radius * 2.0
		sphere.radial_segments = 10
		sphere.rings = 5
		_shell_meshes[key] = sphere
	var fruit := _shell_mesh(_shell_meshes[key], hex)
	fruit.position = at
	fruit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fruit)
	return fruit


# --- 셸 구성 ------------------------------------------------------------------


func _shell_floor() -> void:
	# 바닥에 간판 색을 아주 조금 섞어 가게마다 분위기를 다르게 한다.
	var tile := _shell_mix("4E5B78", _shell_accent, 0.08)
	_box(Vector3(0.0, -0.1, 0.0), Vector3(SHELL_WIDTH, 0.2, SHELL_DEPTH), tile, false)
	# 0.9m 타일 줄눈. 전부 메시 하나로 합친다.
	var seams: Array[PackedVector2Array] = []
	for i: int in range(-4, 5):
		seams.append(_shell_rect(i * 0.9 - 0.0125, SHELL_BACK_Z, i * 0.9 + 0.0125, SHELL_FRONT_Z))
	for i: int in range(-3, 4):
		seams.append(_shell_rect(-4.5, i * 0.9 - 0.0125, 4.5, i * 0.9 + 0.0125))
	_shell_paint(seams, 0.004, _shell_mix(tile, SHELL_DARK, 0.4))


func _shell_back_wall(title: String) -> void:
	_box(Vector3(0.0, SHELL_BACK_H * 0.5, -3.62), Vector3(SHELL_WIDTH, SHELL_BACK_H, 0.16), SHELL_WALL, true)
	# 아래쪽 징두리판, 간판 색 띠, 위에서 또렷이 보이는 밝은 벽 윗면.
	_box(Vector3(0.0, 0.5, -3.53), Vector3(SHELL_WIDTH, 1.0, 0.02), "52607F")
	_box(Vector3(0.0, 1.7, -3.525), Vector3(SHELL_WIDTH, 0.16, 0.03), _shell_accent)
	_box(Vector3(0.0, SHELL_BACK_H, -3.62), Vector3(SHELL_WIDTH, 0.03, 0.14), SHELL_CUT)

	# 간판은 내려다보는 카메라에서 읽히도록 위로 25도 젖힌다.
	var board := Node3D.new()
	board.position = Vector3(0.0, 2.3, -3.33)
	board.rotation_degrees.x = -25.0
	add_child(board)
	_shell_part(board, Vector3.ZERO, Vector3(3.3, 0.66, 0.1), SHELL_DARK)
	_shell_part(board, Vector3(0.0, 0.3, 0.055), Vector3(3.3, 0.05, 0.03), _shell_accent, SHELL_GLOW)
	_shell_part(board, Vector3(0.0, -0.3, 0.055), Vector3(3.3, 0.05, 0.03), _shell_accent, SHELL_GLOW)
	_shell_label(board, title, Vector3(0.0, 0.0, 0.06), 0.46, _shell_accent)

	# 정전에도 켜져 있는 축전지 비상등. 계산대 바로 위에 달아 시선을 끈다.
	_box(Vector3(2.65, 2.34, -3.47), Vector3(0.58, 0.2, 0.14), "D5DCE8")
	for offset: float in [-0.15, 0.15]:
		var bulb := _disc(Vector3(2.65 + offset, 2.34, -3.39), 0.075, 0.06, "FFE0A0")
		bulb.material_override = _shell_material("FFE0A0", SHELL_GLOW)


func _shell_sides(shop: int) -> void:
	if shop == 0:
		_shell_side(-4.5, -SHELL_DEPTH * 0.5, SHELL_DEPTH * 0.5, true)
	else:
		_shell_side(-4.5, SHELL_BACK_Z, SHELL_AISLE_FROM, false)
		_shell_side(-4.5, SHELL_AISLE_TO, SHELL_FRONT_Z, false)
		# 통로 양끝 기둥과 바닥 금속 띠로 옆 가게로 가는 길을 알린다(충돌 없음).
		_box(Vector3(-4.5, 0.36, SHELL_AISLE_FROM - 0.025), Vector3(0.19, 0.72, 0.06), _shell_accent)
		_box(Vector3(-4.5, 0.36, SHELL_AISLE_TO + 0.025), Vector3(0.19, 0.72, 0.06), _shell_accent)
		preload("res://src/audio/surface.gd").finish(self,Vector3(-4.5,0.014,1.725),Vector2(0.16,2.35),&"metal")
		_box(Vector3(-4.5, 0.004, 1.725), Vector3(0.16, 0.012, 2.35), SHELL_CUT)
	if shop == SHELL_NAMES.size() - 1:
		_shell_side(4.5, -SHELL_DEPTH * 0.5, SHELL_DEPTH * 0.5, true)


## 낮은 옆벽 한 토막. 외곽 벽은 충돌만 SHELL_BLOCK_H까지 높인다.
func _shell_side(x: float, from_z: float, to_z: float, outer: bool) -> void:
	var length := to_z - from_z
	var middle := (from_z + to_z) * 0.5
	_box(Vector3(x, SHELL_SIDE_H * 0.5, middle), Vector3(0.15, SHELL_SIDE_H, length), SHELL_WALL, not outer)
	_box(Vector3(x, SHELL_SIDE_H, middle), Vector3(0.11, 0.024, length - 0.04), SHELL_CUT)
	if outer:
		_shell_blocker(Vector3(x, SHELL_BLOCK_H * 0.5, middle), Vector3(0.15, SHELL_BLOCK_H, length))


func _shell_front() -> void:
	# 통과 폭 1.9m를 남겨 양쪽 벽만 세운다. 물리 문은 Arcade에서 연다.
	for run in [Vector2(-4.5, 1.51), Vector2(3.41, 4.5)]:
		var x: float = (run.x + run.y) * 0.5
		var width: float = run.y - run.x
		_shell_blocker(Vector3(x, SHELL_BLOCK_H * 0.5, 3.62), Vector3(width, SHELL_BLOCK_H, 0.16))
		_box(Vector3(x, SHELL_FRONT_H * 0.5, 3.62), Vector3(width, SHELL_FRONT_H, 0.16), SHELL_WALL)
		_box(Vector3(x, SHELL_FRONT_H, 3.62), Vector3(width, 0.025, 0.17), _shell_accent)
	_box(Vector3(2.46, 0.008, 3.22), Vector3(1.85, 0.013, 0.7), SHELL_DARK)
	_box(Vector3(2.46, 0.017, 2.88), Vector3(1.85, 0.011, 0.055), SHELL_CYAN, false, true)


func _shell_counter() -> void:
	# 충돌은 상판 높이까지 꽉 찬 상자 하나, 겉모습은 걸레받이·몸통·나무 상판으로 나눈다.
	_shell_blocker(Vector3(2.65, 0.425, -2.9), Vector3(1.45, 0.85, 0.88))
	_box(Vector3(2.65, 0.05, -2.9), Vector3(1.33, 0.1, 0.76), SHELL_DARK)
	_box(Vector3(2.65, 0.445, -2.9), Vector3(1.41, 0.69, 0.84), "2B3757")
	_box(Vector3(2.65, 0.82, -2.9), Vector3(1.45, 0.06, 0.88), "8A6244")
	# 앞면: 간판 색 판을 셋으로 나누고, 상판 밑에 따뜻한 빛줄을 넣는다.
	_box(Vector3(2.65, 0.43, -2.478), Vector3(1.17, 0.4, 0.024), _shell_accent)
	for offset: float in [-0.195, 0.195]:
		_box(Vector3(2.65 + offset, 0.43, -2.475), Vector3(0.03, 0.4, 0.03), "2B3757")
	_box(Vector3(2.65, 0.765, -2.475), Vector3(1.41, 0.03, 0.03), "FFD58A", false, true)
	# 정전으로 꺼진 계산기와 호출 벨
	_box(Vector3(3.08, 0.91, -3.04), Vector3(0.36, 0.12, 0.3), "1D2740")
	var screen := _box(Vector3(3.08, 1.06, -3.1), Vector3(0.32, 0.22, 0.04), SHELL_DARK)
	screen.rotation_degrees.x = -20.0
	_disc(Vector3(2.95, 0.87, -2.62), 0.055, 0.04, "E9C46A", false)


## 노란 수리 공구함. 통째로 _shell_kit에 묶어 set_stock()이 한 번에 숨긴다.
func _shell_repair_kit() -> void:
	_shell_kit = Node3D.new()
	_shell_kit.name = "RepairKit"
	_shell_kit.position = Vector3(2.4, 0.85, -2.86)
	_shell_kit.rotation_degrees.y = 14.0
	add_child(_shell_kit)
	# 고무 받침, 몸통, 뚜껑, 손잡이
	_shell_part(_shell_kit, Vector3(0.0, 0.012, 0.0), Vector3(0.52, 0.024, 0.29), SHELL_DARK)
	_shell_part(_shell_kit, Vector3(0.0, 0.117, 0.0), Vector3(0.5, 0.186, 0.27), "FFC21F", 0.6)
	_shell_part(_shell_kit, Vector3(0.0, 0.235, 0.0), Vector3(0.53, 0.05, 0.3), "FFD95C", 0.6)
	_shell_part(_shell_kit, Vector3(0.0, 0.335, 0.0), Vector3(0.28, 0.035, 0.05), SHELL_DARK)
	for side: float in [-1.0, 1.0]:
		_shell_part(_shell_kit, Vector3(side * 0.12, 0.29, 0.0), Vector3(0.03, 0.06, 0.04), SHELL_DARK)
		_shell_part(_shell_kit, Vector3(side * 0.15, 0.2, 0.15), Vector3(0.06, 0.08, 0.02), "E6ECF5")
	# 상자 앞에 놓인 렌치
	_shell_part(_shell_kit, Vector3(-0.02, 0.012, 0.22), Vector3(0.22, 0.024, 0.035), "C9D3E4")
	_shell_part(_shell_kit, Vector3(0.11, 0.014, 0.22), Vector3(0.07, 0.028, 0.085), "C9D3E4")
	# 주울 수 있는 물건임을 알리는 빛 고리
	var torus := TorusMesh.new()
	torus.inner_radius = 0.33
	torus.outer_radius = 0.37
	torus.rings = 24
	torus.ring_segments = 4
	var halo := _shell_mesh(torus, "FFE08A", SHELL_GLOW)
	halo.position.y = 0.01
	_shell_kit.add_child(halo)


# --- 내부 도우미 --------------------------------------------------------------


## 그림자 없는 값싼 점광원.
func _shell_lamp(at: Vector3, hex: String, energy: float, reach: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = _shell_tone(hex)
	lamp.light_energy = energy
	lamp.light_specular = 0.25
	lamp.omni_range = reach
	lamp.shadow_enabled = false
	add_child(lamp)
	return lamp


## 보이지 않는 상자 충돌. at은 중심.
func _shell_blocker(at: Vector3, size: Vector3) -> StaticBody3D:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	var body := StaticBody3D.new()
	body.position = at
	body.add_child(collision)
	add_child(body)
	return body


## parent 아래에 충돌 없는 상자 메시를 붙인다.
func _shell_part(parent: Node3D, at: Vector3, size: Vector3, hex: String, glow := 0.0) -> MeshInstance3D:
	if not _shell_meshes.has(size):
		var box := BoxMesh.new()
		box.size = size
		_shell_meshes[size] = box
	var part := _shell_mesh(_shell_meshes[size], hex, glow)
	part.position = at
	parent.add_child(part)
	return part


## 캐시된 재질을 입힌 메시 노드. 부모에 붙이는 일은 호출한 쪽이 한다.
func _shell_mesh(mesh: Mesh, hex: String, glow := 0.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _shell_material(hex, glow)
	if glow > 0.0:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


func _shell_material(hex: String, glow := 0.0) -> StandardMaterial3D:
	var key := "%s/%.2f" % [hex.trim_prefix("#").to_lower(), glow]
	if not _shell_materials.has(key):
		var tone := _shell_tone(hex)
		var material := StandardMaterial3D.new()
		# 발광체는 바탕색을 낮춰 조명을 받아도 색이 하얗게 날아가지 않게 한다.
		material.albedo_color = tone.darkened(minf(glow, 1.0) * 0.5)
		material.roughness = 0.85
		if glow > 0.0:
			material.emission_enabled = true
			material.emission = tone
			material.emission_energy_multiplier = glow
		_shell_materials[key] = material
	return _shell_materials[key]


## 여섯 자리 hex를 색으로 바꾼다. 잘못된 값은 자홍색으로 드러난다.
func _shell_tone(hex: String) -> Color:
	return Color.from_string(hex, Color.MAGENTA)


func _shell_mix(hex: String, other: String, amount: float) -> String:
	return _shell_tone(hex).lerp(_shell_tone(other), amount).to_html(false)


## 글자판. em은 글자 한 칸의 높이(m), pitch는 x축 회전(도). 글꼴은 프로젝트 기본값을 따른다.
func _shell_label(parent: Node3D, text: String, at: Vector3, em: float, hex: String, pitch := 0.0) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 128
	label.pixel_size = em / 128.0
	label.outline_size = 16
	label.modulate = _shell_tone(hex)
	label.outline_modulate = _shell_tone(SHELL_DARK)
	label.position = at
	label.rotation_degrees.x = pitch
	parent.add_child(label)
	return label


## 위에서 봤을 때 시계 방향인 (x, z) 사각형. 그래야 앞면이 위를 향한다.
func _shell_rect(x0: float, z0: float, x1: float, z1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)])


## 바닥에 붙는 납작한 볼록 도형들을 메시 하나로 합쳐 그린다.
func _shell_paint(shapes: Array[PackedVector2Array], y: float, hex: String, glow := 0.0) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_normal(Vector3.UP)
	for shape: PackedVector2Array in shapes:
		for i: int in range(2, shape.size()):
			for point: Vector2 in [shape[0], shape[i - 1], shape[i]]:
				surface.add_vertex(Vector3(point.x, y, point.y))
	var paint := _shell_mesh(surface.commit(), hex, glow)
	paint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paint)
