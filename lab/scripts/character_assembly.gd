extends Node
## 조립식 캐릭터: 캐릭터 정의(JSON)를 읽어 몸, 머리카락, 파츠(옷과 장비)를 뼈대에 붙인다.
## 부위(슬롯)마다 여러 파츠 중 하나를 입는다. 게임 중에도 wear(), take_off(), wear_set()으로 갈아입고,
## F2로 여는 창(scripts/outfit_panel.gd)에서 고른다. 고른 착장은 캐릭터별로 user://outfits.json에 기억한다.
## Player 아래에 둔다. 뼈대와 모션은 Tactical Soldier의 것을 그대로 쓰고 보이는 메시만 바꾼다.
## 메시는 "설계 자세"(tools/soldier_pose.gd)로 만들어져 있어서, 스킨의 바인드를 그 자세의 역변환으로 잡는다.
## 설계: 프로젝트 문서 캐릭터_조립_설계도.md

const SoldierPose := preload("res://tools/soldier_pose.gd")
const LAYER_SHADER := preload("res://shaders/character_layer.gdshader")
const Garment := preload("res://shaders/garment.gdshader")
const Fit := preload("res://scripts/body_fit.gd")
const Style := preload("res://scripts/civilian_style.gd")
const WeaponHands := preload("res://scripts/weapon_hands.gd")
const OutfitPanel := preload("res://scripts/outfit_panel.gd")
const SLATE_VISUAL := preload("res://assets/character/slate.res")
const BODY_DIR := "res://assets/character/body/"
const HAIR_DIR := "res://assets/character/hair/"
const CLOTHING_DIR := "res://assets/character/clothing/"
const SLOTS_PATH := CLOTHING_DIR + "slots.json"
## 캐릭터별로 고른 착장을 적어 두는 파일 (캐릭터 정의의 경로 -> 슬롯: 파츠)
const SAVE_PATH := "user://outfits.json"
const MASK_SLOTS: Array[StringName] = [&"mask_a", &"mask_b", &"mask_c", &"mask_d", &"mask_e", &"mask_f"]

## 캐릭터 정의 파일. 예: res://assets/character/presets/base_male.json
@export_file("*.json") var preset_path: String
@export var skeleton_path := NodePath("../Character/Model/Skeleton3D")
## 들고 있는 총의 정의 (assets/weapons/<이름>.json). 캐릭터 정의의 "weapon"으로 바꿀 수 있다.
## 두 손을 그 총의 잡는 자리에 붙인다 (scripts/weapon_hands.gd).
@export var weapon := "rifle"
## F2로 여는 착장 창을 붙일지
@export var show_outfit_panel := true

## 파츠를 입거나 벗은 뒤
signal outfit_changed

## 고른 착장을 기억했다가 다음에 그대로 입을지. 테스트에서는 끈다 (Assembly.remember = false).
static var remember := true
static var save_path := SAVE_PATH
static var _slots: Array = []

var preset: Dictionary
var build := "normal"
var civilian_style := false
var _base: ArrayMesh
var skeleton: Skeleton3D
var body: MeshInstance3D
var hair: MeshInstance3D
var hands: SkeletonModifier3D
## 입은 파츠: 슬롯 -> {"item", "order", "mesh": MeshInstance3D, "mask": Image}
var worn: Dictionary = {}
## 지금 몸에 걸린 마스크 (입은 파츠들의 마스크를 합친 것). 아무것도 안 입었으면 null
var body_mask: Texture2D
var _design: Array[Transform3D]
var _ready_done := false


func _ready() -> void:
	skeleton = get_node(skeleton_path) as Skeleton3D
	preset = read_preset(preset_path)
	if preset.is_empty():
		push_error("Character preset not readable: " + preset_path)
		return
	_design = SoldierPose.global_transforms(skeleton)
	for child in skeleton.get_children():
		if child is MeshInstance3D:
			child.visible = false          # Tactical Soldier의 모듈과 X Bot 메시
	_attach_hands(str(preset.get("weapon", weapon)))
	var sex := str(preset.get("body", "male"))
	_base = load(BODY_DIR + sex + ".res")
	body = _attach("Body", _base)
	if body == null:
		return
	var skin_material := layer_material(Color(str(preset.get("skin", "#c89a7a"))))
	skin_material.set_shader_parameter(&"use_albedo_tex", true)
	skin_material.set_shader_parameter(&"albedo_tex", load(BODY_DIR + sex + "_albedo.res"))
	body.material_override = skin_material
	var style := str(preset.get("hair", ""))
	if not style.is_empty():
		hair = _attach("Hair", load(HAIR_DIR + style + ".res"))
		if hair:
			hair.material_override = layer_material(Color(str(preset.get("hair_color", "#3a2a20"))), 0.7)
	_dress()
	if show_outfit_panel and not available_items().is_empty():
		var panel := OutfitPanel.new()
		panel.assembly = self
		add_child(panel)


## 처음 입을 파츠를 입힌다. 지난번에 고른 착장이 저장돼 있으면 그것을, 없으면 캐릭터 정의의 "clothing"을 쓴다.
## 정의에는 슬롯마다 {"item": 이름, "tint": 색} 또는 이름만 적는다.
func _dress() -> void:
	var default_build := str(preset.get("build", "normal"))
	build = default_build if default_build in Fit.BUILDS else "normal"
	var saved = _saved_outfit()
	if saved is Dictionary:
		for item in _in_wearing_order(saved.values()):
			wear(str(item), null, false)
	else:
		_wear_preset()
	_ready_done = true
	_refresh_masks()


## 모델과 의복만 다시 연결한다. 손 IK, 무기와 애니메이션은 같은 뼈대를 유지한다.
func set_build(value: String) -> bool:
	if value not in Fit.BUILDS or body == null:
		return false
	build = value
	_refit()
	_save_outfit()
	outfit_changed.emit()
	return true


func _refit() -> void:
	body.mesh = Fit.fit(_base, build, "body")
	for slot in worn:
		var item: Dictionary = worn[slot]
		var part: MeshInstance3D = item.mesh
		var shirt: bool = item.item == "basic_shirt"
		var cargo: bool = worn.has("bottom") and worn.bottom.item == "cargo_trousers"
		part.mesh = Fit.fit(item.original, build, slot, shirt and cargo)
		if shirt:
			part.material_override.set_shader_parameter("ease", Style.shirt_ease(worn.has("belt")))
	var custom_hair := not str(preset.get("hair", "")).is_empty()
	if civilian_style and not hair and not custom_hair:
		hair = _attach("Hair", Style.hair(_base, str(preset.get("body", "male"))))
		hair.material_override = layer_material(Style.HAIR_COLOR)
	if hair:
		hair.visible = (custom_hair or civilian_style) and not worn.has("head")


func _wear_preset() -> void:
	var wanted = preset.get("clothing", {})
	if not wanted is Dictionary:
		return
	var tints := {}
	for slot in wanted:
		var entry = wanted[slot]
		tints[str(entry.get("item", "")) if entry is Dictionary else str(entry)] = Color(str(entry["tint"])) if entry is Dictionary and entry.has("tint") else null
	for item in _in_wearing_order(tints.keys()):
		wear(item, tints[item], false)


## 다른 부위를 먼저 입어야 하는 파츠(조끼에 다는 파우치)가 뒤에 오게 줄을 세운다.
static func _in_wearing_order(items: Array) -> Array:
	var first := []
	var later := []
	for item in items:
		var needs := str(slot_info(str(read_item(str(item)).get("slot", ""))).get("requires", ""))
		(first if needs.is_empty() else later).append(str(item))
	return first + later


## 부위(슬롯) 목록: [{"id", "label", "group", "order", "requires"?}] (assets/character/clothing/slots.json의 순서대로)
static func slots() -> Array:
	if _slots.is_empty():
		_slots = read_preset(SLOTS_PATH).get("slots", [])
	return _slots


static func slot_info(slot: String) -> Dictionary:
	for entry in slots():
		if entry["id"] == slot:
			return entry
	return {}


## 파츠의 정의(item.json). 없으면 빈 Dictionary.
static func read_item(item: String) -> Dictionary:
	return read_preset(CLOTHING_DIR + item + "/item.json")


## 입을 수 있는 파츠 목록: [{"item", "slot", "order", "label", "set"}], 안쪽(order가 작은 것)부터.
static func available_items() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for item in DirAccess.get_directories_at(CLOTHING_DIR):
		var definition := read_item(item)
		if definition.has("slot") and not slot_info(str(definition["slot"])).is_empty():
			found.append({"item": item, "slot": str(definition["slot"]), "order": float(definition.get("order", 0)),
				"label": str(definition.get("label", item.capitalize())), "set": str(definition.get("set", ""))})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["order"] < b["order"] if a["order"] != b["order"] else a["item"] < b["item"])
	return found


## 한 부위에 입을 수 있는 파츠들.
static func items_for(slot: String) -> Array[Dictionary]:
	return available_items().filter(func(entry: Dictionary) -> bool: return entry["slot"] == slot)


## 세트 이름 -> 그 세트의 파츠 이름들.
static func available_sets() -> Dictionary:
	var sets := {}
	for entry in available_items():
		if not entry["set"].is_empty():
			if not sets.has(entry["set"]):
				sets[entry["set"]] = []
			sets[entry["set"]].append(entry["item"])
	return sets


## 공용 아이콘이 없는 실험용 파츠는 기존 미리보기를 쓴다.
static func thumbnail(item: String) -> Texture2D:
	const Icons := preload("res://assets/items/icons.gd")
	if Icons.has_picture(item):
		return Icons.picture(item)
	var definition := read_item(item)
	var path := CLOTHING_DIR + item + "/" + str(definition.get("thumbnail", ""))
	return load(path) if definition.has("thumbnail") and ResourceLoader.exists(path) else null


## 이 부위를 지금 고를 수 있는지 (먼저 입어야 하는 부위를 입고 있는지).
func slot_available(slot: String) -> bool:
	var needs := str(slot_info(slot).get("requires", ""))
	return needs.is_empty() or worn.has(needs)


## 파츠 하나를 입는다. 부위는 파츠의 정의에 적혀 있고, 그 부위에 입고 있던 것은 벗는다.
## tint를 주지 않으면 파츠의 기본 색(default_tint)을 쓴다. 먼저 입어야 하는 부위가 비어 있으면 입지 않는다.
func wear(item: String, tint: Variant = null, refresh := true) -> bool:
	var definition := read_item(item)
	var sex := str(preset.get("body", "male"))
	if body == null or not definition.has("slot") or not (definition.get("mesh") is Dictionary and definition["mesh"].has(sex)):
		push_error("Clothing item not found: " + item)
		return false
	var slot := str(definition["slot"])
	if not slot_available(slot):
		push_warning("%s needs the %s slot to be worn first" % [item, slot_info(slot).get("requires", "")])
		return false
	_remove(slot)
	var folder := CLOTHING_DIR + item + "/"
	var part := _attach(slot.to_pascal_case(), load(folder + str(definition["mesh"][sex])))
	if part == null:
		return false
	var default_color: String = definition.get("default_tint", "#ffffff")
	if civilian_style:
		default_color = Style.TINT.get(item, default_color)
	var colour: Color = tint if tint is Color else Color(default_color)
	var material := ShaderMaterial.new()
	material.shader = Garment
	material.set_shader_parameter("tint", colour)
	material.set_shader_parameter("roughness", float(definition.get("roughness", 0.9)))
	if definition.has("albedo"):
		material.set_shader_parameter(&"albedo_tex", load(folder + str(definition["albedo"])))
	part.material_override = material
	var mask: Texture2D = load(folder + str(definition["mask"][sex])) if definition.get("mask") is Dictionary else null
	worn[slot] = {"item": item, "order": float(definition.get("order", 0)), "mesh": part,
			"original": part.mesh, "mask": mask.get_image() if mask else null}
	if refresh:
		_refresh_masks()
	return true


## 부위의 파츠를 벗는다. 그 부위에 딸린 것(조끼의 파우치)도 같이 벗는다.
func take_off(slot: String, refresh := true) -> void:
	if not worn.has(slot):
		return
	_remove(slot)
	for other in worn.keys():
		if str(slot_info(other).get("requires", "")) == slot:
			_remove(other)
	if refresh:
		_refresh_masks()


func _remove(slot: String) -> void:
	if not worn.has(slot):
		return
	var part: MeshInstance3D = worn[slot]["mesh"]
	part.get_parent().remove_child(part)
	part.queue_free()
	worn.erase(slot)


## 세트의 파츠를 한 번에 입는다. 입고 있던 것은 모두 벗는다.
func wear_set(set_name: String) -> bool:
	var shared := Style.outfit(set_name)
	var items: Array = shared.values() if not shared.is_empty() else available_sets().get(set_name, [])
	if items.is_empty():
		return false
	civilian_style = not shared.is_empty()
	for slot in worn.keys():
		_remove(slot)
	for item in _in_wearing_order(items):
		wear(item, null, false)
	_refresh_masks()
	return true


## 모두 벗는다.
func strip() -> void:
	civilian_style = false
	for slot in worn.keys():
		_remove(slot)
	_refresh_masks()


## 캐릭터 정의에 적힌 처음 착장으로 되돌린다.
func reset_outfit() -> void:
	civilian_style = false
	build = str(preset.get("build", "normal"))
	if not build in Fit.BUILDS:
		build = "normal"
	for slot in worn.keys():
		_remove(slot)
	_wear_preset()
	_refresh_masks()


## 지난번에 고른 착장: 슬롯 -> 파츠 이름. 저장된 것이 없거나 기억하지 않으면 null.
## 빈 Dictionary는 "전부 벗은 채로 저장됨"이다. 지금은 없는 파츠는 뺀다.
func _saved_outfit() -> Variant:
	if not remember:
		return null
	var all := read_preset(save_path) if FileAccess.file_exists(save_path) else {}
	var saved = all.get(preset_path)
	if not saved is Dictionary:
		return null
	# 기존 슬롯 사전은 그대로 두고 인물별 부가 정보만 별도 키에 적는다.
	var styles = all.get("_appearance", {})
	var style = styles.get(preset_path) if styles is Dictionary else null
	if style is Dictionary:
		if style.get("build", "") in Fit.BUILDS:
			build = style.build
		civilian_style = style.get("civilian", false) == true
	var result := {}
	for slot in saved:
		if read_item(str(saved[slot])).get("slot") == slot:
			result[slot] = str(saved[slot])
	return result


func _save_outfit() -> void:
	if not remember or not _ready_done:
		return
	var all := read_preset(save_path) if FileAccess.file_exists(save_path) else {}
	var current := {}
	for slot in worn:
		current[slot] = worn[slot]["item"]
	all[preset_path] = current
	if not all.get("_appearance") is Dictionary:
		all["_appearance"] = {}
	all["_appearance"][preset_path] = {"build": build, "civilian": civilian_style}
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(all, "  "))


## 입은 파츠들의 마스크를 한 장으로 합쳐 몸의 재질에 건다. 마스크가 칠해진 살은 그려지지 않는다.
## (마스크는 밝기와 알파가 같은 LA8 그림이다. 알파가 있는 곳에 흰색을 찍는 방식으로 합친다.)
func _refresh_masks() -> void:
	_refit()
	var combined: Image = null
	var white: Image = null
	for slot in worn:
		var mask: Image = worn[slot]["mask"]
		if mask == null:
			continue
		if combined == null:
			combined = Image.create_empty(mask.get_width(), mask.get_height(), false, Image.FORMAT_L8)
			white = Image.create_empty(mask.get_width(), mask.get_height(), false, Image.FORMAT_L8)
			white.fill(Color.WHITE)
		combined.blit_rect_mask(white, mask, Rect2i(Vector2i.ZERO, mask.get_size()), Vector2i.ZERO)
	var masks: Array[Texture2D] = []
	if combined:
		masks.append(ImageTexture.create_from_image(combined))
	set_masks(body.material_override, masks)
	body_mask = masks[0] if masks else null
	_save_outfit()
	outfit_changed.emit()


## 두 손을 총에 붙이는 모디파이어를 뼈대 맨 뒤에 단다 (조준 오프셋이 끝난 뒤에 돌아야 한다).
func _attach_hands(weapon_name: String) -> void:
	var character := skeleton.get_parent().get_parent()
	var definition := WeaponHands.read_weapon(weapon_name)
	if definition.is_empty() or not character.has_node("Rifle"):
		push_warning("Weapon definition not found: " + weapon_name)
		return
	hands = WeaponHands.new()
	hands.name = "WeaponHands"
	hands.rifle = character.get_node("Rifle")
	skeleton.add_child(hands)
	if not hands.set_weapon(definition):
		push_error("Weapon definition is incomplete: " + weapon_name)
		hands.queue_free()
		hands = null
		return
	# 조립식 남녀의 기본 소품만 바꾼다. 애니메이션이 움직이는 노드는 유지한다.
	if weapon_name == "rifle":
		var visual := hands.rifle.get_node("Visual") as MeshInstance3D
		visual.mesh = SLATE_VISUAL
		character.idle_prop_clearance = Vector3(-0.077, 0.135, 0.18)


static func read_preset(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


static func layer_material(tint: Color, roughness := 0.85) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = LAYER_SHADER
	material.set_shader_parameter(&"tint", tint)
	material.set_shader_parameter(&"roughness", roughness)
	return material


## 바깥에 입은 옷들의 마스크를 이 재질에 건다. 마스크가 칠해진 곳은 그려지지 않는다. 최대 6장.
static func set_masks(material: ShaderMaterial, masks: Array[Texture2D], from_uv2 := false) -> void:
	material.set_shader_parameter(&"mask_from_uv2", from_uv2)
	for i in MASK_SLOTS.size():
		material.set_shader_parameter(MASK_SLOTS[i], masks[i] if i < masks.size() else null)


## 설계 자세로 만든 스킨 메시를 뼈대에 붙인다. 메시의 메타데이터 "bones"가 뼈 이름 목록이다.
func _attach(label: String, mesh: ArrayMesh) -> MeshInstance3D:
	if mesh == null or not mesh.has_meta("bones"):
		push_error("Character mesh missing or without bone names: " + label)
		return null
	var skin := Skin.new()
	for bone_name in mesh.get_meta("bones"):
		var full: String = SoldierPose.PREFIX + bone_name
		var bone := skeleton.find_bone(full)
		if bone < 0:
			push_error("Unknown character bone: " + full)
			return null
		skin.add_named_bind(full, _design[bone].affine_inverse())
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.skin = skin
	skeleton.add_child(part)
	part.skeleton = part.get_path_to(skeleton)
	return part
