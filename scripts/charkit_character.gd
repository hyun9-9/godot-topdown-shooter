extends Node
## charkit으로 만든 캐릭터 외형. Player 노드의 자식으로 두면 그 플레이어의 몸을 이 캐릭터로 바꾼다.
## (씬 예: scenes/claude_trooper.tscn. 만드는 법은 tools/charkit/README.md)
##
## 캐릭터마다 팔다리 길이와 관절 위치가 다르므로, 이 플레이어 한 명에 대해서만 아래를 바꾼다.
## 기존 캐릭터의 파일과 공용 스크립트는 고치지 않는다.
##   1. 모션: 공용 모션 묶음을 복사해 뼈 크기·관절 위치·골반 높이·보폭을 이 캐릭터 비율로 고친다
##   2. 재생 배율 표: 보폭이 달라진 만큼 "모션의 원래 속도"를 고쳐 발이 미끄러지지 않게 한다
##   3. 메시: 기존 외형을 숨기고 body의 스킨 메시를 뼈대에 붙인다
##   4. 소총과 손: 소총을 총알이 나가는 자리(Weapon 노드)로 옮기고 두 손을 소총에 붙인다
##      (scripts/charkit_rifle_hands.gd)

const SoldierPose := preload("res://tools/soldier_pose.gd")
const RifleHands := preload("res://scripts/charkit_rifle_hands.gd")
const PREFIX := "mixamorig_"

## tools/charkit/build_charkit.gd가 만든 메시 (뼈대 비율이 메타데이터로 들어 있다)
@export var body: ArrayMesh
@export var character_path := NodePath("../Character")
## 다리가 짧으면 같은 속도에서 발을 더 빨리 굴려야 한다. 재생 배율 상한을 이 값까지 올린다
@export var max_time_scale := 3.0
## 소총 옮기기와 두 손 붙이기를 적용하는 정도. 0이면 모션 그대로 (비율이 X Bot과 비슷한 캐릭터용)
@export_range(0.0, 1.0) var rifle_hands_weight := 1.0
## 왼손(손목)이 올 자리: 소총(Rifle 노드) 기준, 앞쪽이 -Z
@export var left_hand_grip := Vector3(-0.05, -0.03, -0.08)
## 소총 끝과 총구 표시(Weapon/Muzzle) 사이 간격 (m)
@export var muzzle_gap := 0.04
## 떼어 둘 부품의 이름 (예: backpack). 부품 이름은 캐릭터 설정 파일의 parts에 있다
@export var hidden_parts := PackedStringArray()
## 게임 중에 이 키로 떼었다 붙였다 할 부품 (비워 두면 키를 쓰지 않는다). 키는 B
@export var toggle_part := "backpack"

var _applied := false
var _body: MeshInstance3D
var _hidden := {}


func _ready() -> void:
	if _applied or body == null:
		return
	_applied = true
	var character := get_node(character_path)
	var skeleton: Skeleton3D = character.get_node("Model/Skeleton3D")
	var rig: Dictionary = body.get_meta("charkit_rig")
	var bone_scale: Dictionary = rig["bone_scale"]
	var bone_shift: Dictionary = rig["bone_shift"]

	# 관절을 옮긴 뼈의 새 위치(부모 뼈 기준). 옮길 거리는 모델 공간 값이라 부모 뼈의 방향으로 바꿔 준다
	var positions := {}
	for bone in bone_shift:
		var index := skeleton.find_bone(PREFIX + bone)
		var parent_basis := skeleton.get_bone_global_rest(skeleton.get_bone_parent(index)).basis.orthonormalized()
		positions[bone] = skeleton.get_bone_rest(index).origin + parent_basis.inverse() * _vec(bone_shift[bone])

	# 1. 모션. 공용 묶음은 다른 캐릭터도 쓰므로 복사본을 고친다
	var base_leg: float = SoldierPose.BONE_SCALE["LeftUpLeg"]
	var hips_y := skeleton.get_bone_global_rest(skeleton.find_bone(PREFIX + "Hips")).origin.y
	var leg_y := skeleton.get_bone_global_rest(skeleton.find_bone(PREFIX + "LeftUpLeg")).origin.y
	var base_height := (hips_y - leg_y + leg_y * base_leg) / hips_y      # tools/build_character.gd와 같은 식
	var height_ratio: float = rig["hips_height_scale"] / base_height
	var stride_ratio: float = rig["stride_scale"] / base_leg
	var player: AnimationPlayer = character.get_node("AnimationPlayer")
	var tree: AnimationTree = character.get_node("AnimationTree")
	var source := player.get_animation_library("")
	var library := AnimationLibrary.new()
	for clip in source.get_animation_list():
		var animation: Animation = source.get_animation(clip).duplicate(true)
		_fit_animation(animation, bone_scale, positions, height_ratio, stride_ratio)
		library.add_animation(clip, animation)
	for mixer: AnimationMixer in [player, tree]:
		if mixer.has_animation_library(""):
			mixer.remove_animation_library("")
		mixer.add_animation_library("", library)

	# 2. 재생 배율 표: 행마다 (이동 속도, 모션의 원래 속도, 사이클 길이)
	for table in ["standing_rows", "crouch_rows"]:
		var rows: PackedVector3Array = character.get(table)
		for i in rows.size():
			rows[i] = Vector3(rows[i].x, rows[i].y * stride_ratio, rows[i].z)
		character.set(table, rows)
	character.max_time_scale = maxf(character.max_time_scale, max_time_scale)

	# 3. 메시. 바인드 자세 = 이 캐릭터의 설계 자세(T-포즈에 비율만 적용)
	var design := _design_pose(skeleton, rig, positions)
	var skin := Skin.new()
	for bone: String in body.get_meta("charkit_bones"):
		skin.add_named_bind(PREFIX + bone, design[skeleton.find_bone(PREFIX + bone)].affine_inverse())
	for child in skeleton.get_children():
		if child is MeshInstance3D:
			child.hide()
	var part := MeshInstance3D.new()
	part.name = "CharkitBody"
	part.mesh = body
	part.skin = skin
	skeleton.add_child(part)
	part.skeleton = part.get_path_to(skeleton)
	_body = part
	for hidden in hidden_parts:
		set_part_visible(hidden, false)

	# 4. 소총과 손. 소총 위치가 정해진 뒤(조준 오프셋 다음)에 돌아야 하므로 뼈대 맨 뒤에 붙인다
	if rifle_hands_weight > 0.0:
		var hands := RifleHands.new()
		hands.name = "CharkitRifleHands"
		hands.rifle = character.get_node("Rifle")
		hands.weight = rifle_hands_weight
		hands.left_grip = left_hand_grip
		var owner_player := character.get_parent()
		var weapon: Node3D = owner_player.get_node("Weapon")
		var front: float = -(hands.rifle.get_node("Visual") as MeshInstance3D).mesh.get_aabb().position.z
		var target := Vector3(weapon.position.x, 0.0, weapon.get_node("Muzzle").position.z + muzzle_gap + front)
		# 정지 조준 자세에서 소총이 놓이는 자리를 모션에서 미리 계산해, 목표와의 차이만큼 옮긴다
		var to_character: Transform3D = character.get_node("Model").transform * skeleton.transform
		var grip: Vector3 = character.rifle_offset
		var stand: Vector3 = to_character * _bone_origin(skeleton, library.get_animation("idle_aiming"), "RightHand") + grip
		var crouch: Vector3 = to_character * _bone_origin(skeleton, library.get_animation("idle_crouching_aiming"), "RightHand") + grip
		hands.stand_shift = Vector3(target.x, owner_player.get("aim_height"), target.z) - stand
		hands.crouch_shift = Vector3(target.x, owner_player.get("crouch_aim_height"), target.z) - crouch
		skeleton.add_child(hands)
		print_verbose("charkit: 소총 옮김 서기 %s, 앉기 %s" % [hands.stand_shift, hands.crouch_shift])


## 모션의 첫 순간에 뼈 하나가 뼈대 공간의 어디에 있는지. 골반부터 그 뼈까지 차례로 곱한다.
func _bone_origin(skeleton: Skeleton3D, animation: Animation, bone: String) -> Vector3:
	var chain: Array[int] = []
	var index := skeleton.find_bone(PREFIX + bone)
	while index >= 0:
		chain.push_front(index)
		index = skeleton.get_bone_parent(index)
	var tracks := {}
	for track in animation.get_track_count():
		tracks["%s|%d" % [animation.track_get_path(track), animation.track_get_type(track)]] = track
	var result := Transform3D.IDENTITY
	for i in chain:
		var rest := skeleton.get_bone_rest(i)
		var path := "Skeleton3D:" + skeleton.get_bone_name(i)
		var position := rest.origin
		var rotation := rest.basis.get_rotation_quaternion()
		var size := rest.basis.get_scale()
		if tracks.has("%s|%d" % [path, Animation.TYPE_POSITION_3D]):
			position = animation.position_track_interpolate(tracks["%s|%d" % [path, Animation.TYPE_POSITION_3D]], 0.0)
		if tracks.has("%s|%d" % [path, Animation.TYPE_ROTATION_3D]):
			rotation = animation.rotation_track_interpolate(tracks["%s|%d" % [path, Animation.TYPE_ROTATION_3D]], 0.0)
		if tracks.has("%s|%d" % [path, Animation.TYPE_SCALE_3D]):
			size = animation.scale_track_interpolate(tracks["%s|%d" % [path, Animation.TYPE_SCALE_3D]], 0.0)
		result = result * Transform3D(Basis(rotation).scaled_local(size), position)
	return result.origin


## 부품을 떼거나(false) 붙인다(true). 뗀 부품은 그리지 않고 그림자도 만들지 않는다.
func set_part_visible(part: String, shown: bool) -> void:
	var surface := body.surface_find_by_name(part)
	if surface < 0 or _body == null:
		return
	if shown:
		_hidden.erase(part)
		_body.set_surface_override_material(surface, null)
	else:
		var shader := Shader.new()
		shader.code = "shader_type spatial;\nvoid fragment() { discard; }\n"
		var nothing := ShaderMaterial.new()
		nothing.shader = shader
		_hidden[part] = true
		_body.set_surface_override_material(surface, nothing)


func is_part_visible(part: String) -> bool:
	return not _hidden.has(part)


func _unhandled_key_input(event: InputEvent) -> void:
	if toggle_part != "" and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_B:
		set_part_visible(toggle_part, not is_part_visible(toggle_part))


func _vec(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


## 모션 하나를 이 캐릭터 비율로 고친다.
func _fit_animation(animation: Animation, bone_scale: Dictionary, positions: Dictionary, height_ratio: float, stride_ratio: float) -> void:
	var moved := {}
	for track in animation.get_track_count():
		var bone := str(animation.track_get_path(track)).get_slice(":", 1).trim_prefix(PREFIX)
		match animation.track_get_type(track):
			Animation.TYPE_SCALE_3D:
				if bone_scale.has(bone):
					for key in animation.track_get_key_count(track):
						animation.track_set_key_value(track, key, Vector3.ONE * bone_scale[bone])
			Animation.TYPE_POSITION_3D:
				if bone == "Hips":
					# 높이는 골반 높이 비율로, 앞뒤·좌우 흔들림은 보폭 비율로
					for key in animation.track_get_key_count(track):
						var value: Vector3 = animation.track_get_key_value(track, key)
						animation.track_set_key_value(track, key, Vector3(value.x * stride_ratio, value.y * height_ratio, value.z * stride_ratio))
				elif positions.has(bone):
					for key in animation.track_get_key_count(track):
						animation.track_set_key_value(track, key, positions[bone])
					moved[bone] = true
	for bone in positions:
		if not moved.has(bone):
			var track := animation.add_track(Animation.TYPE_POSITION_3D)
			animation.track_set_path(track, NodePath("Skeleton3D:" + PREFIX + bone))
			animation.position_track_insert_key(track, 0.0, positions[bone])


## 설계 자세에서 각 뼈의 모델 공간 변환: 기본 자세에 골반 내리기, 뼈 크기, 관절 이동만 적용한 것.
## tools/charkit/charkit.py의 build_rig와 같은 계산이어야 메시와 뼈가 어긋나지 않는다.
func _design_pose(skeleton: Skeleton3D, rig: Dictionary, positions: Dictionary) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i).trim_prefix(PREFIX)
		var local := skeleton.get_bone_rest(i)
		if bone == "Hips":
			local.origin += _vec(rig["hips_offset"])
		if positions.has(bone):
			local.origin = positions[bone]
		if rig["bone_scale"].has(bone):
			local.basis = local.basis.scaled_local(Vector3.ONE * rig["bone_scale"][bone])
		var parent := skeleton.get_bone_parent(i)       # 부모가 항상 앞 번호다
		result.append(local if parent < 0 else result[parent] * local)
	return result
