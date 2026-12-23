extends SceneTree
## Mixamo FBX에서 게임용 리소스를 만들어 저장하는 빌드 스크립트.
## 실행: godot --headless --path . --script res://tools/build_character.gd
## (FBX를 바꾸거나 모션을 추가했을 때만 다시 돌리면 된다)
##
## 만드는 것
##   res://assets/anim/rifle_locomotion.res  제자리걸음으로 고치고 반복 재생을 켠 AnimationLibrary
##   res://scenes/character.tscn             군인 외형(모듈형 스킨 메시) + 소총 + 반동·조준 모디파이어 + AnimationPlayer + AnimationTree

const SRC := "res://assets/mixamo/"
const LIB_PATH := "res://assets/anim/rifle_locomotion.res"
const SCENE_PATH := "res://scenes/character.tscn"

## 블렌드 스페이스의 행. speed는 그 모션을 쓰는 이동 속도(m/s)로, player.gd의 속도 값과 같아야 한다.
const STANDING := {
	"idle": "idle_aiming",
	"rows": [
		{"prefix": "walk", "speed": 3.0},
		{"prefix": "run", "speed": 5.2},
		{"prefix": "sprint", "speed": 7.0},
	],
}
const CROUCH := {
	"idle": "idle_crouching_aiming",
	"rows": [
		{"prefix": "walk_crouching", "speed": 2.0},
	],
}

## 한 번 재생하고 끝나는 동작. file = FBX 이름. start/length를 주면 그 구간만 쓴다(초).
const ACTIONS := {
	"reload": {"file": "reloading"},
	# 원본은 "달리다가 슬라이드하고 다시 달리기"라서, 내려앉아 미끄러지다 일어나기 시작하는 구간만 쓴다
	"slide": {"file": "running_slide", "start": 0.1, "length": 1.0, "lock_root": true},
	# Mixamo "Jumping"(두 손을 짚고 넘기, 1.2초). 발을 떼는 순간부터 착지까지만 쓴다. 앞뒤는 달려오고 달려 나가는 걸음이다
	"vault": {"file": "vault_two_hands", "start": 0.07, "length": 0.83, "lock_root": true},
	# Mixamo "Toss Grenade"(소총을 왼손에 든 채 오른손으로 던지기, 3.2초). 팔을 뒤로 빼는 순간부터 다시 겨눌 때까지만 쓴다.
	# 트리에 따로 넣지 않고, character_anim.gd가 재장전용 상체 OneShot에 바꿔 끼워 재생한다
	"throw": {"file": "throw_grenade", "start": 1.05, "length": 1.45},
}

## 이동 방향(도) → 파일 이름 뒷부분. 0 = 앞, +90 = 오른쪽, ±180 = 뒤.
const DIRECTIONS := {
	0.0: "forward",
	45.0: "forward_right",
	90.0: "right",
	135.0: "backward_right",
	180.0: "backward",
	-180.0: "backward",
	-135.0: "backward_left",
	-90.0: "left",
	-45.0: "forward_left",
}

## 모션 이름 → 원래 나아가던 속도 (m/s). 재생 배율 계산에 쓴다.
var natural_speeds := {}


func _initialize() -> void:
	_hips_height_scale = _compute_hips_height_scale()
	print("뼈대 비율: 다리 %.2f, 팔 %.2f → 골반 높이 %.2f배" % [BONE_SCALE["LeftUpLeg"], BONE_SCALE["LeftArm"], _hips_height_scale])
	var lib := AnimationLibrary.new()
	var names := []
	for set_def in [STANDING, CROUCH]:
		names.append(set_def["idle"])
		for row in set_def["rows"]:
			for suffix in DIRECTIONS.values():
				var n: String = row["prefix"] + "_" + suffix
				if n not in names:
					names.append(n)
	for n in names:
		var anim := _load_animation(n)
		_apply_proportions(anim)
		var drift := _make_in_place(anim)
		anim.loop_mode = Animation.LOOP_LINEAR
		lib.add_animation(n, anim)
		natural_speeds[n] = drift.length() / anim.length
		print("%-34s %.2fs  원래 이동 속도 %.2f m/s" % [n, anim.length, natural_speeds[n]])
	for action in ACTIONS:
		var def: Dictionary = ACTIONS[action]
		var anim := _load_animation(def["file"])
		_apply_proportions(anim)
		if def.get("lock_root", false):
			_lock_root(anim)
		anim.loop_mode = Animation.LOOP_NONE
		lib.add_animation(action, anim)
		print("%-34s %.2fs  (동작)" % [action, anim.length])
	var err := ResourceSaver.save(lib, LIB_PATH)
	print("saved ", LIB_PATH, " (모션 %d개) err=%d" % [lib.get_animation_list().size(), err])
	lib = load(LIB_PATH)

	var root := Node3D.new()
	root.name = "Character"
	root.set_script(load("res://scripts/character_anim.gd"))
	# 행마다 (이동 속도, 모션의 원래 속도, 사이클 길이). character_anim.gd가 재생 배율을 계산할 때 쓴다
	root.set("standing_rows", _row_table(STANDING, lib))
	root.set("crouch_rows", _row_table(CROUCH, lib))
	# 동작 클립이 실제로 재생되는 길이(초). 재생 속도를 게임 쪽 시간에 맞출 때 쓴다
	var action_lengths := {}
	for action in ACTIONS:
		action_lengths[action] = ACTIONS[action].get("length", lib.get_animation(action).length)
	root.set("action_lengths", action_lengths)
	# 구간을 잘라 쓰는 동작의 시작 지점(초)
	var action_starts := {}
	for action in ACTIONS:
		if ACTIONS[action].has("start"):
			action_starts[action] = ACTIONS[action]["start"]
	root.set("action_starts", action_starts)

	# Mixamo 캐릭터는 +Z를 보고 있어서 Godot의 앞(-Z)에 맞게 180° 돌린다
	var model: Node3D = (load(SRC + "x_bot.fbx") as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	model.name = "Model"
	model.rotation_degrees = Vector3(0, 180, 0)
	root.add_child(model)
	model.owner = root
	# 인스턴스 안쪽(Skeleton3D 아래)에 노드를 추가하려면 "자식 편집 가능"이 켜져 있어야 한다
	root.set_editable_instance(model, true)
	var skeleton: Skeleton3D = model.get_node("Skeleton3D")

	# 사격 반동: 애니메이션이 적용된 뒤에 상체 뼈를 살짝 젖히는 모디파이어
	var recoil := SkeletonModifier3D.new()
	recoil.name = "RecoilModifier"
	recoil.set_script(load("res://scripts/recoil_modifier.gd"))
	skeleton.add_child(recoil)
	recoil.owner = root

	# 조준 오프셋: 몸통보다 상체가 먼저 커서를 향하게 척추를 비튼다 (반동 다음 순서로 적용)
	var aim_offset := SkeletonModifier3D.new()
	aim_offset.name = "AimOffsetModifier"
	aim_offset.set_script(load("res://scripts/aim_offset_modifier.gd"))
	skeleton.add_child(aim_offset)
	aim_offset.owner = root

	# 군인 외형: Blender에서 만든 모듈를 뼈대에 입힌다. X Bot 메시는 숨긴다
	_build_soldier(root, skeleton)
	for mesh_name in ["Beta_Surface", "Beta_Joints"]:
		skeleton.get_node(mesh_name).visible = false

	# 소총: GLB의 독립 무기 메시를 사용. 위치와 방향은 character_anim.gd가 매 프레임 오른손에 맞춘다
	_build_rifle(root)

	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	root.add_child(player)
	player.owner = root
	player.root_node = player.get_path_to(model)
	player.add_animation_library("", lib)

	var tree := AnimationTree.new()
	tree.name = "AnimationTree"
	root.add_child(tree)
	tree.owner = root
	tree.root_node = tree.get_path_to(model)
	tree.anim_player = tree.get_path_to(player)
	tree.tree_root = _build_tree(skeleton)
	tree.active = true

	var packed := PackedScene.new()
	packed.pack(root)
	err = ResourceSaver.save(packed, SCENE_PATH)
	print("saved ", SCENE_PATH, " err=", err)
	root.free()
	quit()


func _load_animation(file: String) -> Animation:
	var scene: Node = (load(SRC + file + ".fbx") as PackedScene).instantiate()
	var ap: AnimationPlayer = scene.find_child("AnimationPlayer", true, false)
	var anim: Animation = ap.get_animation("mixamo_com").duplicate(true)
	scene.free()
	return anim


# ---------------------------------------------------------------- 군인 외형

## 뼈대 비율과 메시를 빚는 기준 자세는 tools/soldier_pose.gd에 있다 (메시 생성 쪽과 같이 쓴다)
const SoldierPose := preload("res://tools/soldier_pose.gd")
const BONE_SCALE := SoldierPose.BONE_SCALE
## 다리 길이 변화에 맞춘 골반 높이 배율 (빌드할 때 계산)
var _hips_height_scale := 1.0


## 모듈의 꼭짓점은 공통 설계 자세 좌표로 내보낸다. 각 메시가 같은 바인드 자세를 쓴다.
const MODULE_PATH := "res://assets/character/tactical_modules.glb"


func _build_soldier(root: Node, skeleton: Skeleton3D) -> void:
	var source: Node = load(MODULE_PATH).instantiate()
	var design := SoldierPose.global_transforms(skeleton)
	var skin := Skin.new()
	for i in skeleton.get_bone_count():
		skin.add_named_bind(skeleton.get_bone_name(i), design[i].affine_inverse())
	for node in source.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var label := String(part.name)
		if label == "RifleVisual":
			continue
		var chain := _module_bones(label)
		var ids: Array[int] = []
		for bone in chain:
			var index := skeleton.find_bone(SoldierPose.PREFIX + bone)
			assert(index >= 0)
			ids.append(index)
		var mesh := ArrayMesh.new()
		for s in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(s)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices := PackedInt32Array()
			var weights := PackedFloat32Array()
			indices.resize(vertices.size() * 4)
			weights.resize(vertices.size() * 4)
			for v in vertices.size():
				indices[v*4] = ids[0]
				weights[v*4] = 1.0
				if ids.size() == 2:
					var axis := (design[ids[1]].origin - design[ids[0]].origin).normalized()
					var along := (vertices[v] - design[ids[1]].origin).dot(axis)
					var blend := smoothstep(-0.065, 0.065, along)
					indices[v*4+1] = ids[1]
					weights[v*4] = 1.0 - blend
					weights[v*4+1] = blend
			arrays[Mesh.ARRAY_BONES] = indices
			arrays[Mesh.ARRAY_WEIGHTS] = weights
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(s, part.mesh.surface_get_material(s))
		var module := MeshInstance3D.new()
		module.name = label
		module.mesh = mesh
		module.skin = skin
		skeleton.add_child(module)
		module.owner = root
		module.skeleton = module.get_path_to(skeleton)
	source.free()


func _module_bones(label: String) -> PackedStringArray:
	var side := "Left" if label.begins_with("Left") else "Right"
	match label.trim_prefix(side):
		"Sleeve": return [side+"Arm", side+"ForeArm"]
		"Trousers": return [side+"UpLeg", side+"Leg"]
		"Boot": return [side+"Foot"]
		"Glove": return [side+"Hand"]
		"Helmet", "Head": return ["Head"]
		"Pelvis": return ["Hips"]
		"Torso", "Vest": return ["Spine", "Spine2"]
		"Backpack": return ["Spine2"]
	assert(false, "Unknown character module: " + label)
	return []


func _rest_origin(skeleton: Skeleton3D, bone: String) -> Vector3:
	return skeleton.get_bone_global_rest(skeleton.find_bone("mixamorig_" + bone)).origin


## 소총. 원점은 예전 막대의 중심(오른손에서 앞으로 0.25m), 총구는 -Z 쪽.
func _build_rifle(root: Node) -> Node3D:
	var rifle := Node3D.new()
	rifle.name = "Rifle"
	root.add_child(rifle)
	rifle.owner = root
	var source: Node = load(MODULE_PATH).instantiate()
	var visual := source.find_child("RifleVisual", true, false) as MeshInstance3D
	var instance := MeshInstance3D.new()
	instance.name = "Visual"
	instance.mesh = visual.mesh
	rifle.add_child(instance)
	instance.owner = root
	source.free()
	return rifle


# ---------------------------------------------------------------- 뼈대 비율

## 다리가 짧아진 만큼 골반이 내려가야 발이 땅에 닿는다.
## 골반 높이 = (골반 ~ 다리 시작점) + (다리 시작점 높이 × 다리 배율)
func _compute_hips_height_scale() -> float:
	var model: Node = (load(SRC + "x_bot.fbx") as PackedScene).instantiate()
	var skeleton: Skeleton3D = model.get_node("Skeleton3D")
	var hips_y := _rest_origin(skeleton, "Hips").y
	var leg_y := _rest_origin(skeleton, "LeftUpLeg").y
	model.free()
	return (hips_y - leg_y + leg_y * BONE_SCALE["LeftUpLeg"]) / hips_y


## 모션 하나에 뼈대 비율을 적용한다: 줄일 뼈에 고정 크기 트랙을 넣고, 골반의 높이와 이동 거리를 줄인다.
func _apply_proportions(anim: Animation) -> void:
	var leg_scale: float = BONE_SCALE["LeftUpLeg"]
	for t in range(anim.get_track_count() - 1, -1, -1):
		var path := str(anim.track_get_path(t))
		var bone := path.get_slice(":", 1).trim_prefix("mixamorig_")
		if anim.track_get_type(t) == Animation.TYPE_SCALE_3D and BONE_SCALE.has(bone):
			anim.remove_track(t)
		elif anim.track_get_type(t) == Animation.TYPE_POSITION_3D and bone == "Hips":
			for k in anim.track_get_key_count(t):
				var v: Vector3 = anim.track_get_key_value(t, k)
				# 높이는 골반 배율로, 앞뒤·좌우 이동(보폭)은 다리 배율로 줄인다
				anim.track_set_key_value(t, k, Vector3(v.x * leg_scale, v.y * _hips_height_scale, v.z * leg_scale))
	for bone in BONE_SCALE:
		var track := anim.add_track(Animation.TYPE_SCALE_3D)
		anim.track_set_path(track, NodePath("Skeleton3D:mixamorig_" + bone))
		anim.scale_track_insert_key(track, 0.0, Vector3.ONE * BONE_SCALE[bone])


# ---------------------------------------------------------------- 모션

## 골반(Hips)이 앞으로 나아가는 만큼을 빼서 제자리걸음으로 만든다.
## 좌우 흔들림과 위아래 움직임은 남긴다. 뺀 이동량(한 사이클)을 돌려준다.
func _make_in_place(anim: Animation) -> Vector3:
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		if not str(anim.track_get_path(t)).ends_with("mixamorig_Hips"):
			continue
		var count := anim.track_get_key_count(t)
		var first: Vector3 = anim.track_get_key_value(t, 0)
		var last: Vector3 = anim.track_get_key_value(t, count - 1)
		var drift := Vector3(last.x - first.x, 0.0, last.z - first.z)
		for k in count:
			var ratio := anim.track_get_key_time(t, k) / anim.length
			var v: Vector3 = anim.track_get_key_value(t, k)
			anim.track_set_key_value(t, k, v - drift * ratio)
		return drift
	return Vector3.ZERO


## 골반의 수평 이동을 통째로 없앤다 (위아래 움직임만 남김). 실제 이동은 player.gd가 맡는 동작용.
func _lock_root(anim: Animation) -> void:
	for t in anim.get_track_count():
		if anim.track_get_type(t) != Animation.TYPE_POSITION_3D:
			continue
		if not str(anim.track_get_path(t)).ends_with("mixamorig_Hips"):
			continue
		var first: Vector3 = anim.track_get_key_value(t, 0)
		for k in anim.track_get_key_count(t):
			var v: Vector3 = anim.track_get_key_value(t, k)
			anim.track_set_key_value(t, k, Vector3(first.x, v.y, first.z))


## Standing(BlendSpace2D) ─┐
##                           ├→ Posture(Blend2) → TimeScale ─┐
## Crouch(BlendSpace2D) ────┘                                ├→ UpperBody(Blend2, 상체 뼈 필터) → output
## Aim(조준 자세) ───────────────────────────────────────────┘
## 그 뒤로 한 번 재생하는 동작(OneShot)을 차례로 얹는다:
##   → Reload(상체만) → Slide(전신) → Vault(전신) → output
func _build_tree(skeleton: Skeleton3D) -> AnimationNodeBlendTree:
	# Blend2의 필터에 든 뼈만 두 번째 입력(Aim)으로 덮어쓴다. 골반과 다리는 하체 모션 그대로.
	var upper := AnimationNodeBlend2.new()
	upper.filter_enabled = true
	# 재장전은 상체만 덮는다. 걷거나 뛰면서도 다리는 그대로 움직인다.
	var reload := AnimationNodeOneShot.new()
	reload.filter_enabled = true
	reload.fadein_time = 0.15
	reload.fadeout_time = 0.2
	var upper_count := 0
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		if _is_upper_body(bone):
			upper.set_filter_path(NodePath("Skeleton3D:" + bone), true)
			reload.set_filter_path(NodePath("Skeleton3D:" + bone), true)
			upper_count += 1
	print("상체 필터 뼈 %d개 / 전체 %d개" % [upper_count, skeleton.get_bone_count()])

	var tree := AnimationNodeBlendTree.new()
	tree.add_node("Standing", _build_space(STANDING), Vector2(0, 0))
	tree.add_node("Crouch", _build_space(CROUCH), Vector2(0, 200))
	tree.add_node("Posture", AnimationNodeBlend2.new(), Vector2(260, 100))
	tree.add_node("TimeScale", AnimationNodeTimeScale.new(), Vector2(520, 100))
	tree.add_node("Aim", _clip(STANDING["idle"]), Vector2(520, 300))
	tree.add_node("UpperBody", upper, Vector2(780, 160))
	tree.connect_node("Posture", 0, "Standing")
	tree.connect_node("Posture", 1, "Crouch")
	tree.connect_node("TimeScale", 0, "Posture")
	tree.connect_node("UpperBody", 0, "TimeScale")
	tree.connect_node("UpperBody", 1, "Aim")

	# 동작마다: 클립 → 재생 속도(TimeScale) → OneShot의 shot 입력
	var slide := AnimationNodeOneShot.new()
	slide.fadein_time = 0.1
	slide.fadeout_time = 0.2
	var vault := AnimationNodeOneShot.new()
	vault.fadein_time = 0.08
	vault.fadeout_time = 0.15
	var previous := "UpperBody"
	var x := 1040.0
	for item in [["Reload", reload, "reload"], ["Slide", slide, "slide"], ["Vault", vault, "vault"]]:
		var node_name: String = item[0]
		var clip := _clip(item[2])
		var def: Dictionary = ACTIONS[item[2]]
		if def.has("start"):
			clip.use_custom_timeline = true
			clip.stretch_time_scale = false
			clip.start_offset = def["start"]
			clip.timeline_length = def["length"]
		tree.add_node(node_name + "Clip", clip, Vector2(x - 260, 360))
		tree.add_node(node_name + "Speed", AnimationNodeTimeScale.new(), Vector2(x - 130, 300))
		tree.add_node(node_name, item[1], Vector2(x, 160))
		tree.connect_node(node_name + "Speed", 0, node_name + "Clip")
		tree.connect_node(node_name, 0, previous)
		tree.connect_node(node_name, 1, node_name + "Speed")
		previous = node_name
		x += 260.0
	tree.set_node_position("output", Vector2(x, 160))
	tree.connect_node("output", 0, previous)
	return tree


## 가로축 = 이동 방향(도), 세로축 = 속도(m/s). 맨 아래 행은 정지 5개, 그 위로 행마다 9개.
func _build_space(set_def: Dictionary) -> AnimationNodeBlendSpace2D:
	var rows: Array = set_def["rows"]
	var space := AnimationNodeBlendSpace2D.new()
	space.min_space = Vector2(-180, 0)
	space.max_space = Vector2(180, rows[-1]["speed"])
	space.snap = Vector2(45, 0.1)
	space.x_label = "direction"
	space.y_label = "speed"
	space.sync = true
	var count := 0
	for angle in [-180.0, -90.0, 0.0, 90.0, 180.0]:
		space.add_blend_point(_clip(set_def["idle"]), Vector2(angle, 0), -1, "idle_%d" % int(angle))
		count += 1
	for row in rows:
		for angle in DIRECTIONS:
			space.add_blend_point(_clip(row["prefix"] + "_" + DIRECTIONS[angle]), Vector2(angle, row["speed"]), -1, "%s_%d" % [row["prefix"], int(angle)])
			count += 1
	print("블렌드 스페이스 (%s): 점 %d개" % [set_def["idle"], count])
	return space


## 행마다 Vector3(이동 속도, 여덟 방향 모션의 원래 속도 평균, 한 사이클 길이(초))
func _row_table(set_def: Dictionary, lib: AnimationLibrary) -> PackedVector3Array:
	var table := PackedVector3Array()
	for row in set_def["rows"]:
		var total := 0.0
		var seen := []
		for suffix in DIRECTIONS.values():
			if suffix in seen:
				continue
			seen.append(suffix)
			total += natural_speeds[row["prefix"] + "_" + suffix]
		var length := lib.get_animation(row["prefix"] + "_forward").length
		table.append(Vector3(row["speed"], total / seen.size(), length))
	return table


## 골반(Hips)과 다리 뼈를 뺀 나머지가 상체
func _is_upper_body(bone: String) -> bool:
	for lower in ["Hips", "UpLeg", "Leg", "Foot", "Toe"]:
		if bone.contains(lower):
			return false
	return true


func _clip(anim_name: String) -> AnimationNodeAnimation:
	var node := AnimationNodeAnimation.new()
	node.animation = anim_name
	return node


