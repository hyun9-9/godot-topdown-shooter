extends Node
## 조립식 캐릭터: 캐릭터 정의(JSON)를 읽어 몸, 머리카락을 뼈대에 붙인다. (옷과 장비는 다음 단계에서 추가)
## Player 아래에 둔다. 뼈대와 모션은 Tactical Soldier의 것을 그대로 쓰고 보이는 메시만 바꾼다.
## 메시는 "설계 자세"(tools/soldier_pose.gd)로 만들어져 있어서, 스킨의 바인드를 그 자세의 역변환으로 잡는다.
## 설계: 프로젝트 문서 캐릭터_조립_설계도.md

const SoldierPose := preload("res://tools/soldier_pose.gd")
const LAYER_SHADER := preload("res://shaders/character_layer.gdshader")
const BODY_DIR := "res://assets/character/body/"
const HAIR_DIR := "res://assets/character/hair/"
const MASK_SLOTS: Array[StringName] = [&"mask_a", &"mask_b", &"mask_c", &"mask_d", &"mask_e", &"mask_f"]

## 캐릭터 정의 파일. 예: res://assets/character/presets/base_male.json
@export_file("*.json") var preset_path: String
@export var skeleton_path := NodePath("../Character/Model/Skeleton3D")
## 오른손 뼈(손목) 기준 소총 중심의 위치 (오른쪽, 위, 앞쪽이 -Z). 손가락이 권총 손잡이를 감싸는 자리.
## 맨몸은 손이 실제 크기라서 Tactical Soldier의 값(0, 0.03, -0.25)으로는 손이 총몸 속에 묻힌다.
## 캐릭터 정의의 "rifle_offset": [x, y, z]로 바꿀 수 있다.
@export var rifle_offset := Vector3(0.0, 0.1, -0.23)

var preset: Dictionary
var skeleton: Skeleton3D
var body: MeshInstance3D
var hair: MeshInstance3D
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
	var grip = preset.get("rifle_offset")
	var character := skeleton.get_parent().get_parent()
	if "rifle_offset" in character:
		character.rifle_offset = Vector3(grip[0], grip[1], grip[2]) if grip is Array and grip.size() == 3 else rifle_offset
	var sex := str(preset.get("body", "male"))
	body = _attach("Body", load(BODY_DIR + sex + ".res"))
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
