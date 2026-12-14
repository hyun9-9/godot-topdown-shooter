extends SceneTree

const MENU := "res://scenes/character_select.tscn"
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(label: String, success: bool) -> void:
	print("PASS " if success else "FAIL ", label)
	if not success:
		failures += 1


func _run() -> void:
	# The headless display driver starts with a 64 by 64 viewport.
	if DisplayServer.get_name() == "headless":
		root.content_scale_size = Vector2i(1280, 720)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	for sex: String in ["male", "female"]:
		change_scene_to_file(MENU)
		await scene_changed
		await process_frame
		var menu := current_scene
		var label := "Codex " + sex.capitalize()
		var index: int = menu.character_names.find(label)
		check(label + " listed", index >= 0)
		if index < 0:
			continue
		var node_name := label.replace(" ", "")
		var card: Control = menu.cards.get_child(index)
		var preview := card.find_child(node_name, true, false) as MeshInstance3D
		check(label + " preview", preview != null and preview.is_visible_in_tree())
		if not preview:
			continue
		var expected_mesh := preview.mesh
		var button: Button = menu.choices[index]
		check(label + " button in viewport", root.get_visible_rect().encloses(button.get_global_rect()))
		button.grab_focus()
		button.pressed.emit()
		check(label + " selectable", menu.selected == index and not menu.deploy.disabled)
		menu.deploy.pressed.emit()
		await scene_changed
		var player := current_scene.get_node("Player") as CharacterBody3D
		var rig := player.get_node("Character/Model/Skeleton3D")
		var part := rig.get_node_or_null(node_name) as MeshInstance3D
		check(label + " deploys its preview mesh", current_scene.scene_file_path == "res://scenes/codex_%s.tscn" % sex and part != null and part.mesh == expected_mesh and part.skin != null)
		if not part:
			continue
		var material := part.get_active_material(0) as BaseMaterial3D
		check(label + " loads both baked maps", material != null and material.albedo_texture != null and material.normal_texture != null)
		player.global_position = Vector3(-2.5, 0.05, 2.25)
		for i in 15:
			await physics_frame
		Input.action_press("move_back")
		for i in 26:
			await physics_frame
		check(label + " walks", player.velocity.z > 2.5)
		Input.action_press("vault")
		for i in 3:
			await physics_frame
		Input.action_release("vault")
		var vaulting: bool = player.get_node("Character").is_action_playing("Vault")
		for i in 74:
			await physics_frame
		Input.action_release("move_back")
		check(label + " vaults and lands beyond wall", vaulting and player.global_position.z > 5.0)
	print("Codex selection errors: ", failures)
	quit(1 if failures else 0)
