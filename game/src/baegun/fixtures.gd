extends StaticBody3D
## 직육면체 가구를 방 하나당 한 배치로 합친다. 충돌은 손잡이와 장식 대신 몸체만 만든다.
var collision_only:=false
var parts := []
var holders := []
var frame := Transform3D.IDENTITY
static var box: BoxMesh


func piece(at: Vector3, size: Vector3, tint: String, solid := false, yaw := 0.0) -> void:
	var pose := frame*Transform3D(Basis(Vector3.UP,yaw),at)
	if not collision_only:parts.append([pose*Transform3D(Basis.from_scale(size),Vector3.ZERO),Color(tint)])
	if solid:
		block(pose,size)


func block(pose: Transform3D, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var hull := BoxShape3D.new()
	hull.size=size
	collider.shape=hull
	collider.transform=pose
	add_child(collider)


func detail(x: float,y: float,z: float,w: float,h: float,d: float,col: String) -> void:
	piece(Vector3(x,y,z),Vector3(w,h,d),col)


func finish() -> void:
	if parts.is_empty():return
	if not box:
		box=BoxMesh.new()
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo=true
		paint.vertex_color_is_srgb=true
		paint.roughness=.75
		box.material=paint
	var batch := MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.mesh=box
	batch.instance_count=parts.size()
	for i in parts.size():
		batch.set_instance_transform(i,parts[i][0])
		batch.set_instance_color(i,parts[i][1])
	parts.clear()
	var visual := MultiMeshInstance3D.new()
	visual.multimesh=batch
	add_child(visual)
