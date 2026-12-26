extends RefCounted
## Blender 원본 비율을 유지하고 같은 층의 동일 모델은 한 번에 그린다.
const SCENES:={
	"cooker":preload("res://art/cooker.glb"),
	"kettle":preload("res://art/kettle.glb"),
	"extinguisher":preload("res://art/extinguisher.glb"),
}
static var meshes:={}
var placements:={}


static func mesh_for(id:String)->Mesh:
	if meshes.has(id):return meshes[id][0]
	if not SCENES.has(id):
		# Polyfork 원본의 모든 하위 부품은 이관할 때 이미 모델 좌표로 결합했다.
		var asset: ArrayMesh=load("res://assets/polyfork/"+id+".res")
		meshes[id]=[asset,Transform3D.IDENTITY]
		return asset
	var root:Node3D=SCENES[id].instantiate()
	var instance:MeshInstance3D=root.find_children("*","MeshInstance3D",true,false)[0]
	var mesh:Mesh=instance.mesh
	var material:=StandardMaterial3D.new()
	material.vertex_color_use_as_albedo=true
	material.roughness=.53
	mesh.surface_set_material(0,material)
	meshes[id]=[mesh,instance.transform]
	root.free()
	return mesh


func put(id:String,frame:Transform3D,at:Vector3,yaw:float, size:=Vector3.ONE)->void:
	placements.get_or_add(id,[]).append(frame*Transform3D(Basis(Vector3.UP,yaw)*Basis.from_scale(size),at))


func finish(parent:Node3D, distance:=32.)->void:
	for id:String in placements:
		var batch:=MultiMesh.new()
		batch.transform_format=MultiMesh.TRANSFORM_3D
		batch.mesh=mesh_for(id)
		batch.instance_count=placements[id].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i,placements[id][i]*meshes[id][1])
		var visual:=MultiMeshInstance3D.new()
		visual.name=id
		visual.multimesh=batch
		visual.visibility_range_end=distance
		parent.add_child(visual)
	placements.clear()
