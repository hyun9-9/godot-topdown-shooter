extends Node
## 조립식 캐릭터: 캐릭터 정의(JSON)를 읽어 몸, 머리카락, 파츠(옷과 장비)를 뼈대에 붙인다.
## 파츠는 게임 중에도 wear()와 take_off()로 입고 벗는다. F2로 여는 창(scripts/outfit_panel.gd)에서 고를 수 있다.
## Player 아래에 둔다. 뼈대와 모션은 Tactical Soldier의 것을 그대로 쓰고 보이는 메시만 바꾼다.
## 메시는 "설계 자세"(tools/soldier_pose.gd)로 만들어져 있어서, 스킨의 바인드를 그 자세의 역변환으로 잡는다.
## 설계: 프로젝트 문서 캐릭터_조립_설계도.md

const SoldierPose := preload("res://tools/soldier_pose.gd")
const LAYER_SHADER := preload("res://shaders/character_layer.gdshader")
const WeaponHands := preload("res://scripts/weapon_hands.gd")
const OutfitPanel := preload("res://scripts/outfit_panel.gd")
const SLATE_VISUAL := preload("res://assets/character/slate.res")
const BODY_DIR := "res://assets/character/body/"
const HAIR_DIR := "res://assets/character/hair/"
const CLOTHING_DIR := "res://assets/character/clothing/"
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

var preset: Dictionary
var skeleton: Skeleton3D
var body: MeshInstance3D
var hair: MeshInstance3D
var hands: SkeletonModifier3D
## 입은 파츠: 슬롯 -> {"item", "order", "mesh": MeshInstance3D, "mask": Image}
var worn: Dictionary = {}
## 지금 몸에 걸린 마스크 (입은 파츠들의 마스크를 합친 것). 아무것도 안 입었으면 null
var body_mask: Texture2D
var _design: Array[Transform3D]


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
	body = _attach("Body", load(BODY_DIR + sex + ".res"))
	if body == null:
		return
	var skin_material := layer_material(Color(str(preset.get("skin", "#c89a7a"))))
	skin_material.set_shader_parameter(&"use_albedo_tex", true)
	skin_material.set_shader_parameter(&"albedo_tex", load(BODY_DIR + sex + "_albedo.res"))
	body.material_override = skin_material
	_dress()
	var style := str(preset.get("hair", ""))
	if not style.is_empty():
		hair = _attach("Hair", load(HAIR_DIR + style + ".res"))
		if hair:
			hair.material_override = layer_material(Color(str(preset.get("hair_color", "#3a2a20"))), 0.7)
	if show_outfit_panel and not available_items().is_empty():
		var panel := OutfitPanel.new()
		panel.assembly = self
		add_child(panel)


## 캐릭터 정의의 "clothing"을 읽어 파츠를 입힌다. 슬롯마다 {"item": 이름, "tint": 색} 또는 이름만 적는다.
func _dress() -> void:
	var wanted = preset.get("clothing", {})
	if not wanted is Dictionary:
		return
	for slot in wanted:
		var entry = wanted[slot]
		if entry is Dictionary:
			wear(str(entry.get("item", "")), Color(str(entry.get("tint", "#ffffff"))), false)
		else:
			wear(str(entry), Color.WHITE, false)
	_refresh_masks()


## 파츠의 정의(item.json). 없으면 빈 Dictionary.
static func read_item(item: String) -> Dictionary:
	return read_preset(CLOTHING_DIR + item + "/item.json")


## 입을 수 있는 파츠 목록: [{"item", "slot", "order"}], 안쪽(order가 작은 것)부터.
static func available_items() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for item in DirAccess.get_directories_at(CLOTHING_DIR):
		var definition := read_item(item)
		if definition.has("slot"):
			found.append({"item": item, "slot": str(definition["slot"]), "order": float(definition.get("order", 0))})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["order"] < b["order"])
	return found


## 파츠 하나를 입는다. 슬롯은 파츠의 정의에 적혀 있고, 그 슬롯에 입고 있던 것은 벗는다.
func wear(item: String, tint := Color.WHITE, refresh := true) -> bool:
	var definition := read_item(item)
	var sex := str(preset.get("body", "male"))
	if body == null or not definition.has("slot") or not (definition.get("mesh") is Dictionary and definition["mesh"].has(sex)):
		push_error("Clothing item not found: " + item)
		return false
	var slot := str(definition["slot"])
	take_off(slot, false)
	var folder := CLOTHING_DIR + item + "/"
	var part := _attach(slot.to_pascal_case(), load(folder + str(definition["mesh"][sex])))
	if part == null:
		return false
	var material := layer_material(tint, float(definition.get("roughness", 0.9)))
	if definition.has("albedo"):
		material.set_shader_parameter(&"use_albedo_tex", true)
		material.set_shader_parameter(&"albedo_tex", load(folder + str(definition["albedo"])))
	part.material_override = material
	var mask: Texture2D = load(folder + str(definition["mask"][sex])) if definition.get("mask") is Dictionary else null
	worn[slot] = {"item": item, "order": float(definition.get("order", 0)), "mesh": part, "mask": mask.get_image() if mask else null}
	if refresh:
		_refresh_masks()
	return true


## 슬롯의 파츠를 벗는다.
func take_off(slot: String, refresh := true) -> void:
	if not worn.has(slot):
		return
	var part: MeshInstance3D = worn[slot]["mesh"]
	part.get_parent().remove_child(part)
	part.queue_free()
	worn.erase(slot)
	if refresh:
		_refresh_masks()


## 입은 파츠들의 마스크를 한 장으로 합쳐 몸의 재질에 건다. 마스크가 칠해진 살은 그려지지 않는다.
## (마스크는 밝기와 알파가 같은 LA8 그림이다. 알파가 있는 곳에 흰색을 찍는 방식으로 합친다.)
func _refresh_masks() -> void:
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
