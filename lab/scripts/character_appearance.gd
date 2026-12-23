extends Node
## Attach a Mixamo-named skin authored in the compact project design pose.
@export var appearance: PackedScene
@export var skeleton_path: NodePath
@export var foot_plant: Script
var helmet_style := 0
var pack_style := 0
const SoldierPose := preload("res://tools/soldier_pose.gd")


func _ready() -> void:
	var target := get_node(skeleton_path) as Skeleton3D
	var design := SoldierPose.global_transforms(target)
	var source := appearance.instantiate()
	var replacements: Array[MeshInstance3D] = []
	for item in source.find_children("*", "MeshInstance3D", true, false):
		var original := item as MeshInstance3D
		if original.skin == null:
			continue
		var source_rig := original.get_node(original.skeleton) as Skeleton3D
		var skin := Skin.new()
		for i in original.skin.get_bind_count():
			var label := original.skin.get_bind_name(i)
			if label.is_empty():
				label = source_rig.get_bone_name(original.skin.get_bind_bone(i))
			var bone := target.find_bone(label)
			if bone < 0:
				push_error("Unknown character bone: " + label)
				for pending in replacements:
					pending.free()
				source.free()
				return
			skin.add_named_bind(label, design[bone].affine_inverse())
		var part := MeshInstance3D.new()
		part.name = original.name
		part.mesh = original.mesh
		part.skin = skin
		replacements.append(part)
	source.free()
	if replacements.is_empty():
		push_error("No skinned meshes in " + appearance.resource_path)
		return
	for child in target.get_children():
		if child is MeshInstance3D:
			child.visible = (child.name == &"Helmet" and helmet_style == 1) or (child.name == &"Backpack" and pack_style == 1)
	for part in replacements:
		target.add_child(part, true)
		part.skeleton = part.get_path_to(target)
		if part.name == &"Scout_Helmet":
			part.visible = helmet_style == 0
		elif part.name == &"Scout_Pack":
			part.visible = pack_style == 0
	if foot_plant:
		var modifier := SkeletonModifier3D.new()
		modifier.name = "FootPlant"
		modifier.set_script(foot_plant)
		target.add_child(modifier)
