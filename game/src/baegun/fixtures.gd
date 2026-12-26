extends StaticBody3D
## 직육면체 가구를 방 하나당 한 배치로 합친다. 충돌은 손잡이와 장식 대신 몸체만 만든다.
var collision_only:=false
var parts := []
var baffles:=PackedVector3Array()
var batch: MultiMesh
var tags := {}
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


# 눈높이 위를 잘라낸 벽도 광원에서 보면 천장까지 이어진다.
func occlude(at:Vector3,size:Vector3) -> void:
	if collision_only:return
	var corner:=at-size*.5
	for v in [Vector3(0,0,0),Vector3(1,0,1),Vector3(1,1,1),Vector3(1,1,1),Vector3(0,1,0),Vector3(0,0,0)]:
		baffles.append(corner+v*size)


func finish() -> void:
	if not baffles.is_empty():
		var screen:=MeshInstance3D.new()
		var mesh:=ArrayMesh.new()
		var data:=[]
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX]=baffles
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
		var paint:=StandardMaterial3D.new()
		paint.cull_mode=BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(0,paint)
		screen.mesh=mesh
		screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		add_child(screen)
	if parts.is_empty():return
	if not box:
		box=BoxMesh.new()
		var paint := StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo=true
		paint.vertex_color_is_srgb=true
		paint.roughness=.75
		box.material=paint
	batch = MultiMesh.new()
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
