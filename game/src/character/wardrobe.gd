extends RefCounted
## 캐릭터별 착장. 원본 몸과 장비는 각각 독립된 스킨 메시다.
## lab/scripts/character_assembly.gd의 바인드, 마스크와 슬롯 규칙을 게임용으로 이관했다.

const Pose := preload("res://src/character/soldier_pose.gd")
const Fit := preload("res://src/character/body_fit.gd")
const Layer := preload("res://src/character/character_layer.gdshader")
const Garment := preload("res://src/character/garment.gdshader")
const Catalog := preload("res://assets/character/catalog.tres")
const BASE := "res://assets/character/"
const SKIN_TONES := {
	"male": preload("res://assets/character/body/male_albedo.res"),
	"female": preload("res://assets/character/body/female_albedo.res"),
}
const Style := preload("res://src/character/civilian_style.gd")
const CIVILIAN := Style.CIVILIAN

signal changed

var items: Dictionary = Catalog.get_meta("items")
var slots: Array = Catalog.get_meta("slots")
var worn: Dictionary = {}
var parts: Dictionary = {}
var body: MeshInstance3D
var hair: MeshInstance3D
var _rig: Skeleton3D
var _design: Array[Transform3D]
var _sex := ""
var _build := ""
var _skins := {}
var _sole := PackedFloat32Array()
static var _layers := {}
static var _combined := {}
static var _sole_cache := {}


func _init(rig: Skeleton3D, sex := "male", build := "normal") -> void:
	_rig = rig
	Fit.prepare()
	_design = Pose.global_transforms(_rig)
	body = _part("Body")
	hair = _part("Hair")
	hair.material_override = _material(Style.HAIR_COLOR)
	for entry in slots:
		parts[entry.id] = _part(entry.id.to_pascal_case())
	worn = CIVILIAN.duplicate()
	set_body(sex, build)


func _part(label: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.custom_aabb = AABB(Vector3(-1, -0.25, -1.2), Vector3(2, 2.3, 2.4))
	_rig.add_child(part)
	part.skeleton = NodePath("..")
	return part


func _bind(part: MeshInstance3D, mesh: ArrayMesh) -> void:
	var names: PackedStringArray = mesh.get_meta("bones")
	var key := ",".join(names)
	if not _skins.has(key):
		var skin := Skin.new()
		for short_name in names:
			var full := Pose.PREFIX + short_name
			var bone := _rig.find_bone(full)
			if bone < 0:
				push_error("Missing bone " + full)
				return
			skin.add_named_bind(full, _design[bone].affine_inverse())
		_skins[key] = skin
	part.skin = _skins[key]
	part.mesh = mesh


func _material(color: Color, albedo := "", roughness := 0.85, item := "") -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Layer if item.is_empty() else Garment
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("roughness", roughness)
	if not albedo.is_empty():
		mat.set_shader_parameter("albedo_tex", load(albedo))
	return mat


func set_body(sex: String, build: String) -> void:
	var new_sex := sex != _sex
	_sex = sex
	_build = build
	var base := BASE + "body/" + sex
	var original := load(base + ".res") as ArrayMesh
	_bind(body, Fit.fit(original, build, "body"))
	if new_sex:
		body.material_override = _material(Color("c89a7a"))
		body.material_override.set_shader_parameter("use_albedo_tex", true)
		body.material_override.set_shader_parameter("albedo_tex", SKIN_TONES[sex])
		_bind(hair, Style.hair(original, sex))
	_dress(worn, true, new_sex)


func choices(slot: String) -> Array[String]:
	var result: Array[String] = []
	for id in items:
		if items[id].slot == slot:
			result.append(id)
	return result


func available(slot: String) -> bool:
	for entry in slots:
		if entry.id == slot:
			return not entry.has("requires") or worn.has(entry.requires)
	return false


func wear(id: String) -> bool:
	if not items.has(id):
		return false
	var slot: String = items[id].slot
	if not available(slot):
		return false
	var next := worn.duplicate()
	next[slot] = id
	_dress(next)
	return true


func take_off(slot: String) -> bool:
	if not worn.has(slot):
		return false
	var next := worn.duplicate()
	next.erase(slot)
	for entry in slots:
		if entry.get("requires") == slot:
			next.erase(entry.id)
	_dress(next)
	return true


func wear_set(id: String) -> bool:
	var next := Style.outfit(id)
	if next.is_empty():
		for item in items:
			if items[item].set == id:
				next[items[item].slot] = item
	if next.is_empty():
		return false
	_dress(next)
	return true


func _dress(next: Dictionary, refresh := false, new_sex := false) -> void:
	for slot in parts:
		var part: MeshInstance3D = parts[slot]
		if not next.has(slot):
			part.mesh = null
			part.material_override = null
			continue
		var id: String = next[slot]
		var item: Dictionary = items[id]
		var dir := BASE + "clothing/" + id + "/"
		var shirt := id == "basic_shirt"
		if refresh or worn.get(slot) != id or (shirt and next.get("bottom") != worn.get("bottom")):
			var original := load(dir + item.mesh[_sex]) as ArrayMesh
			_bind(part, Fit.fit(original, _build, slot, shirt and next.get("bottom") == "cargo_trousers"))
		if new_sex or worn.get(slot) != id:
			var color := Color(Style.TINT.get(id, item.get("default_tint", "#ffffff")))
			part.material_override = _material(color, dir + item.albedo, item.roughness, id)
		if shirt:
			part.material_override.set_shader_parameter("ease", Style.shirt_ease(next.has("belt")))
	if new_sex or worn != next:
		body.material_override.set_shader_parameter("mask_a", _mask(next))
	_sole = _measure_sole(parts.shoes.mesh if next.has("shoes") else body.mesh)
	worn = next
	hair.visible = not worn.has("head")
	changed.emit()


## 피부 가림은 체형과 무관하다. 같은 착장의 인물끼리 공유하고 최근 조합만 보관한다.
func _mask(outfit: Dictionary) -> Texture2D:
	if outfit.is_empty():
		return null
	var ids := outfit.values()
	ids.sort()
	var key := _sex + ":" + ",".join(ids)
	if _combined.has(key):
		return _combined[key]
	var mask: Image
	var white: Image
	for id in ids:
		var path: String = BASE + "clothing/" + id + "/" + items[id].mask[_sex]
		if not _layers.has(path):
			_layers[path] = load(path).get_image()
		var layer: Image = _layers[path]
		if white == null:
			mask = Image.create_empty(layer.get_width(), layer.get_height(), false, Image.FORMAT_L8)
			white = Image.create_empty(layer.get_width(), layer.get_height(), false, Image.FORMAT_L8)
			white.fill(Color.WHITE)
		mask.blit_rect_mask(white, layer, Rect2i(Vector2i.ZERO, layer.get_size()), Vector2i.ZERO)
	if _combined.size() >= 32:
		_combined.erase(_combined.keys()[0])
	_combined[key] = ImageTexture.create_from_image(mask)
	return _combined[key]


## 뒤꿈치부터 앞코까지 실제 밑창의 지지점을 발목 기준으로 잰다.
## 발목을 회전해도 신발 높이에 따라 발이 땅속으로 들어가지 않게 한다.
func _measure_sole(mesh: ArrayMesh) -> PackedFloat32Array:
	var key := mesh.resource_path if not mesh.resource_path.is_empty() else _sex
	if _sole_cache.has(key):
		return _sole_cache[key]
	var foot := _rig.find_bone(Pose.PREFIX + "LeftFoot")
	var basis := _rig.get_bone_global_rest(foot).basis * Pose.BONE_SCALE.LeftUpLeg
	var ankle := Transform3D(basis, Vector3.ZERO) * _design[foot].affine_inverse()
	var points := PackedVector2Array()
	for vertex: Vector3 in mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if vertex.y < 0.2:
			var p: Vector3 = ankle * Vector3(absf(vertex.x), vertex.y, vertex.z)
			points.append(Vector2(p.y, p.z))
	var table := PackedFloat32Array()
	for step in range(-32, 13):
		var down := -Vector2.from_angle(step * 0.025)
		var height := 0.0
		for p in points:
			height = maxf(height, p.dot(down))
		table.append(height)
	_sole_cache[key] = table
	return table


func ankle_height(pitch: float) -> float:
	var t := clampf(pitch / 0.025 + 32.0, 0.0, _sole.size() - 1.0)
	var i := mini(int(t), _sole.size() - 2)
	return lerpf(_sole[i], _sole[i + 1], t - i)
