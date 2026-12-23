extends Control

const Asset := preload("res://scripts/workshop_asset.gd")
const ScoutMap := preload("res://scenes/codex_scout.tscn")

@export var character_names: PackedStringArray
@export var game_scenes: Array[PackedScene]

var selected := 0
var choices: Array[Button] = []
var group := ButtonGroup.new()
var slots: Array[Dictionary] = []
var slot_index := 0
var custom_index := -1
var custom_frame: SubViewportContainer
var custom_body: PackedScene

@onready var cards: GridContainer = %Cards
@onready var deploy: Button = %Deploy


func _ready() -> void:
	preload("res://scripts/sfx.gd").manager(self).play_bgm("menu")
	preload("res://scripts/sfx.gd").manager(self).stop_ambience()
	%Workshop.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/character_workshop.tscn"))
	slots = Asset.library()
	if not slots.is_empty():
		custom_index = game_scenes.size()
		game_scenes = game_scenes.duplicate()
		game_scenes.append(ScoutMap)
		character_names.append(slots[0].name)
		custom_body = Asset.slot_model(slots[0])
		for entry in slots:
			%Saved.add_item(entry.name)
		%Saved.show()
		%Saved.item_selected.connect(_choose_slot)
	for i in game_scenes.size():
		var card := VBoxContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cards.add_child(card)
		var frame := SubViewportContainer.new()
		frame.stretch = true
		frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
		frame.gui_input.connect(_preview_input.bind(i))
		frame.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.add_child(frame)
		if i == custom_index:
			custom_frame = frame
		_build_preview(frame, game_scenes[i], i == custom_index)
		var choice := Button.new()
		choice.text = character_names[i]
		choice.clip_text = true
		choice.tooltip_text = character_names[i]
		choice.toggle_mode = true
		choice.button_group = group
		choice.custom_minimum_size.y = 48
		choice.add_theme_font_size_override("font_size", 20)
		choice.pressed.connect(_select.bind(i))
		card.add_child(choice)
		choices.append(choice)
	var initial := maxi(0, character_names.find("Claude Trooper"))
	if get_tree().has_meta("workshop_new_slot"):
		get_tree().remove_meta("workshop_new_slot")
		if custom_index >= 0:
			initial = custom_index
	selected = initial
	_select(initial)
	choices[initial].grab_focus()
	deploy.pressed.connect(_start)


func _configure_slot(map: Node) -> void:
	var appearance := map.get_node("ScoutAppearance")
	appearance.appearance = custom_body
	appearance.helmet_style = int(slots[slot_index].helmet)
	appearance.pack_style = int(slots[slot_index].pack)


func _choose_slot(index: int) -> void:
	slot_index = index
	custom_body = Asset.slot_model(slots[index])
	character_names[custom_index] = slots[index].name
	choices[custom_index].text = slots[index].name
	choices[custom_index].tooltip_text = slots[index].name
	for child in custom_frame.get_children():
		child.free()
	_build_preview(custom_frame, ScoutMap, true)
	_select(custom_index)


func _build_preview(frame: SubViewportContainer, scene: PackedScene, custom := false) -> void:
	if custom and not custom_body:
		return
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	frame.add_child(viewport)
	var world := Node3D.new()
	viewport.add_child(world)
	# Extract the real player and its appearance, without starting the training map.
	var map := scene.instantiate()
	if custom:
		_configure_slot(map)
	var player := map.get_node("Player") as CharacterBody3D
	player.owner = null
	map.remove_child(player)
	world.add_child(player)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	player.get_node("Weapon").set_physics_process(false)
	player.get_node("AimMarker").hide()
	player.aim_point = Vector3(0, 1.05, -8)
	for child in map.get_children():
		if child.get_script() == preload("res://scripts/character_appearance.gd"):
			child.owner = null
			map.remove_child(child)
			world.add_child(child)
	map.free()
	var camera := Camera3D.new()
	viewport.add_child(camera)
	camera.position = Vector3(1.8, 1.75, -3.7)
	camera.look_at(Vector3(0, 0.85, 0))
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.1
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#243238")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.65
	camera.environment = env
	var light := DirectionalLight3D.new()
	world.add_child(light)
	light.rotation_degrees = Vector3(-40, 145, 0)
	light.light_energy = 1.4


func _preview_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_select(index)
		choices[index].grab_focus()


func _select(index: int) -> void:
	if index != selected:
		preload("res://scripts/sfx.gd").play(self, &"ui/select")
	selected = index
	choices[index].button_pressed = true
	for i in choices.size():
		choices[i].modulate = Color("#87e5ce") if i == index else Color.WHITE
	deploy.text = "Start  ·  " + character_names[index]
	deploy.disabled = index == custom_index and not custom_body
	if deploy.disabled:
		deploy.text = "Saved model unavailable"


func _start() -> void:
	preload("res://scripts/sfx.gd").play(self, &"ui/confirm")
	deploy.disabled = true
	var error: Error
	if selected == custom_index:
		var map := ScoutMap.instantiate()
		_configure_slot(map)
		error = get_tree().change_scene_to_node(map)
		if error != OK:
			map.free()
	else:
		error = get_tree().change_scene_to_packed(game_scenes[selected])
	if error != OK:
		deploy.disabled = false
		push_error(error_string(error))
