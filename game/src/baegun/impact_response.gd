extends Node
## 판정은 방장이 계속 처리한다. 명중을 확인한 공격자의 월드 뷰만 잠시 고정한다.
## 타이머, 채팅, 조작과 다른 플레이어의 화면은 멈추지 않는다.
const HITSTOP := 0.040
const FLASH_FRAMES := 2
const PUSH_TIME := 0.15
const MASK_LAYER := 1 << 19
const FlashShader := preload("res://src/baegun/hit_flash.gdshader")

var enabled := true
var remaining := 0.0
var _view: SubViewport
var _mode: SubViewport.UpdateMode
var _mask: SubViewport
var _lens: Camera3D
var _flash: TextureRect
var _camera: Camera3D
var _dirty := false
var _flashes := {}
var _pending := false
var _pushes := {}
var _shape := CapsuleShape3D.new()


func _ready() -> void:
	_view = get_viewport() as SubViewport
	# 흰색을 정지 화면에 구워 넣으면 높은 주사율에서 여러 프레임 동안 남는다.
	# 공용 3D 공간에서 맞은 모델만 한 번 더 그려 월드와 HUD 사이에 얹는다.
	_mask = SubViewport.new()
	_mask.name = "ImpactMask"
	_mask.transparent_bg = true
	_mask.gui_disable_input = true
	_mask.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_mask.positional_shadow_atlas_size = 0
	_mask.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
	add_child(_mask)
	_lens = Camera3D.new()
	_lens.cull_mask = MASK_LAYER
	_lens.environment = Environment.new()
	_lens.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_mask.add_child(_lens)
	_lens.current = true
	_flash = TextureRect.new()
	_flash.name = "ImpactFlash"
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flash.texture = _mask.get_texture()
	_flash.material = ShaderMaterial.new()
	_flash.material.shader = FlashShader
	_flash.hide()
	_view.get_parent().add_child(_flash)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shape.radius = 0.26
	_shape.height = 1.24
	set_process(false)


func show_hit(attacker: Node3D, victim: Node3D, camera: Camera3D, way: Vector3, strength: float, melee: bool) -> void:
	if not is_instance_valid(victim) or not victim.is_inside_tree():
		return
	var model: Node3D = victim.get("_model")
	if not model or not model.is_visible_in_tree() or not camera.is_position_in_frustum(victim.global_position + Vector3.UP * 0.8):
		return
	camera.jolt(-way, strength)
	if not enabled:
		return
	if melee:
		attacker.get_node("Model").hit_hold = HITSTOP
	if not _flashes.has(model):
		var parts: Array[MeshInstance3D] = []
		for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			if mesh.is_visible_in_tree() and mesh.mesh and mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				if not mesh.layers & MASK_LAYER:
					parts.append(mesh)
					mesh.layers |= MASK_LAYER
		_flashes[model] = {"parts":parts, "frames":FLASH_FRAMES}
	_flashes[model].frames = FLASH_FRAMES
	_camera = camera
	_dirty = true
	# 동시 폭발과 연사는 한 정지를 중첩해 늘리지 않는다.
	if remaining <= 0.0:
		_pending = true
	set_process(true)


func _process(delta: float) -> void:
	if _pending:
		_pending = false
		remaining = HITSTOP
		_mode = _view.render_target_update_mode
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	elif remaining > 0.0:
		remaining = maxf(0.0, remaining - delta)
		if remaining <= 0.0:
			_view.render_target_update_mode = _mode
	# 월드가 정지해도 사용자가 보는 화면은 매 프레임 갱신된다.
	for model in _flashes.keys():
		var flash: Dictionary = _flashes[model]
		if flash.frames == 0 or not is_instance_valid(model):
			_restore(flash)
			_flashes.erase(model)
			_dirty = true
		else:
			flash.frames -= 1
	if _flashes.is_empty():
		_flash.hide()
	elif _dirty or remaining == 0.0:
		_capture()
	_dirty = false
	if _flashes.is_empty() and remaining <= 0.0:
		set_process(false)


func _capture() -> void:
	if not is_instance_valid(_camera):
		clear_view()
		return
	var size := Vector2(_view.size)
	_mask.size = Vector2i((size * minf(1.0, 1280.0 / maxf(size.x, 1.0))).round()).maxi(2)
	_lens.keep_aspect = _camera.keep_aspect
	_lens.set_perspective(_camera.fov, _camera.near, _camera.far)
	_lens.global_transform = _camera.get_global_transform_interpolated()
	_mask.render_target_update_mode = SubViewport.UPDATE_ONCE
	_flash.show()


func _restore(flash: Dictionary) -> void:
	for mesh in flash.parts:
		if is_instance_valid(mesh):
			mesh.layers &= ~MASK_LAYER


func clear_view() -> void:
	if remaining > 0.0 and is_instance_valid(_view):
		_view.render_target_update_mode = _mode
	remaining = 0.0
	_pending = false
	_dirty = false
	if is_instance_valid(_flash):
		_flash.hide()
	if is_instance_valid(_mask):
		_mask.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for flash in _flashes.values():
		_restore(flash)
	_flashes.clear()
	set_process(false)


func reset() -> void:
	clear_view()
	_pushes.clear()


func _exit_tree() -> void:
	reset()
	if is_instance_valid(_flash):
		_flash.queue_free()


## 길찾기로 움직이는 NPC는 물리 캡슐이 없다. 직접 이동시키기 전 몸통과
## 착지할 바닥을 확인하고, 계단에서 층을 건너뛰거나 절벽으로 밀지 않는다.
func push(victim: Node3D, direction: Vector3, distance: float) -> void:
	var way := (direction * Vector3(1, 0, 1)).normalized()
	if distance <= 0.0 or way.is_zero_approx():
		return
	_pushes[victim] = {"travel":way * distance, "left":PUSH_TIME}


func advance(delta: float, field) -> void:
	if _pushes.is_empty():
		return
	for victim in _pushes.keys():
		if not is_instance_valid(victim) or not victim.is_inside_tree() or victim.is_queued_for_deletion():
			_pushes.erase(victim)
			continue
		var p: Dictionary = _pushes[victim]
		var before: float = p.left / PUSH_TIME
		p.left = maxf(0.0, p.left - delta)
		# Cubic Out의 두 시각 사이 거리만 움직여 물리 주기와 무관하게 같은 거리를 민다.
		var step: Vector3 = p.travel * (pow(before, 3) - pow(p.left / PUSH_TIME, 3))
		var moved := _slide(victim, step)
		if moved.is_zero_approx() or p.left <= 0.0:
			_pushes.erase(victim)
		if moved.is_zero_approx():
			continue
		victim.global_position += moved
		var kin: int = field.family.identity(victim)
		if kin:
			if field.family._orders.has(kin):
				field.family._remember(kin, victim, victim.position)
			else:
				victim.drift += Vector2(moved.x, moved.z)
		elif victim in field.citylife.residents.actors and not victim.away:
			victim.stray += Vector2(moved.x, moved.z)


func _slide(actor: Node3D, step: Vector3) -> Vector3:
	var space := actor.get_world_3d().direct_space_state
	var test := PhysicsShapeQueryParameters3D.new()
	test.shape = _shape
	test.collision_mask = 1
	test.transform = Transform3D(Basis.IDENTITY, actor.global_position + Vector3.UP * 0.91)
	test.motion = step
	test.margin = 0.015
	var safe := step * space.cast_motion(test)[0]
	var dest := actor.global_position + safe
	test.transform.origin += safe
	test.motion = Vector3.ZERO
	if not space.intersect_shape(test, 1).is_empty():
		return Vector3.ZERO
	var foot := PhysicsRayQueryParameters3D.create(dest + Vector3.UP * 0.18, dest + Vector3.DOWN * 0.23, 1)
	var ground := space.intersect_ray(foot)
	if ground.is_empty() or ground.normal.y < 0.6:
		return Vector3.ZERO
	return ground.position - actor.global_position
