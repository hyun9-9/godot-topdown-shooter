extends RefCounted
## 교량마다 도로 양쪽에 연석, 철제 난간, 반사판을 놓아 강과 차도의 경계를 보이게 한다.
var _boxes := []
const STONE := Color("989384")
const STEEL := Color("656e71")
const CAP := Color("d2cfbd")
const AMBER := Color("e39834")


func _piece(center: Vector3, basis: Basis, size: Vector3, color: Color) -> void:
	_boxes.append([Transform3D(basis*Basis.from_scale(size),center),color])


func edge(terrain, nw: Vector2, a: Vector2, b: Vector2, phase: float) -> void:
	var distance := a.distance_to(b)
	if distance<.2:
		return
	var count := ceili(distance/4.0)
	var last := Vector3(a.x,terrain.altitude(nw+a)+.10,a.y)
	for i in count:
		var p := a.lerp(b,float(i+1)/count)
		var next := Vector3(p.x,terrain.altitude(nw+p)+.10,p.y)
		var mid := (last+next)*.5
		var direction := last.direction_to(next)
		var basis := Basis.looking_at(direction,Vector3.UP)
		var span := last.distance_to(next)+.035
		_piece(mid+Vector3.UP*.155,basis,Vector3(.28,.43,span),STONE)
		_piece(mid+Vector3.UP*.68,basis,Vector3(.135,.34,span),STEEL)
		_piece(mid+Vector3.UP*.975,basis,Vector3(.165,.1,span),CAP)
		_piece(last+Vector3.UP*.67,Basis.IDENTITY,Vector3(.19,.66,.15),STEEL)
		if floori((phase+distance*i/count)/4)%3==0:
			_piece(last+Vector3.UP*.82,Basis.IDENTITY,Vector3(.20,.125,.16),AMBER)
		last = next


func finish(parent: Node3D) -> void:
	if _boxes.is_empty():
		return
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = .74
	var box := BoxMesh.new()
	box.material = mat
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.mesh = box
	mesh.instance_count = _boxes.size()
	for i in _boxes.size():
		mesh.set_instance_transform(i,_boxes[i][0])
		mesh.set_instance_color(i,_boxes[i][1])
	var railing := MultiMeshInstance3D.new()
	railing.multimesh = mesh
	railing.set_layer_mask_value(19,true)
	parent.add_child(railing)
	_boxes.clear()
