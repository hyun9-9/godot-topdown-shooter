extends StaticBody3D
## 활성 실내의 계단실만 지표 삼각형에서 뺀다. 방장과 참가자가 같은 구멍을 공유한다.
var source: ArrayMesh
var original: Shape3D
var terrain: MeshInstance3D
var shape: CollisionShape3D
var cuts := {}
var uses := {}


func setup(ground: MeshInstance3D, collider: CollisionShape3D) -> void:
	terrain=ground
	shape=collider
	source=terrain.mesh
	original=shape.shape


func open(id:String, pose:Transform3D, box:Rect2) -> void:
	uses[id]=uses.get(id,0)+1
	if uses[id]>1:return
	var edge:=PackedVector2Array()
	var bounds:=Rect2()
	for pt in [box.position,Vector2(box.end.x,box.position.y),box.end,Vector2(box.position.x,box.end.y)]:
		var local:=pose*Vector3(pt.x,0,pt.y)
		var p:=Vector2(local.x,local.z)
		bounds=Rect2(p,Vector2.ZERO) if edge.is_empty() else bounds.expand(p)
		edge.append(p)
	cuts[id]=[bounds,edge]
	_rebuild()


func close(id:String) -> void:
	uses[id]-=1
	if uses[id]>0:return
	uses.erase(id)
	cuts.erase(id)
	if cuts.is_empty():
		terrain.mesh=source
		shape.shape=original
	else:_rebuild()


static func _outside(tri:PackedVector3Array, edge:PackedVector2Array) -> Array:
	var pieces:=[]
	for k in 4:
		if tri.size()<3:break
		var axis:=(edge[k]-edge[k-1]).orthogonal().normalized()
		var out:=PackedVector3Array()
		var inside:=PackedVector3Array()
		for j in tri.size():
			var a:=tri[j-1]
			var b:=tri[j]
			var u:=axis.dot(Vector2(a.x,a.z)-edge[k])
			var v:=axis.dot(Vector2(b.x,b.z)-edge[k])
			if u*v<0:
				var p:=a.lerp(b,u/(u-v))
				inside.append(p)
				out.append(p)
			if v<=0:inside.append(b)
			if v>=0:out.append(b)
		if out.size()>=3:pieces.append(out)
		tri=inside
	return pieces


func _rebuild() -> void:
	var data:=source.surface_get_arrays(0)
	var indices:PackedInt32Array=data[Mesh.ARRAY_INDEX]
	var pts:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
	var uv:PackedVector2Array=data[Mesh.ARRAY_TEX_UV]
	var normals:PackedVector3Array=data[Mesh.ARRAY_NORMAL]
	var builder:=SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0,indices.size(),3):
		var a:=indices[i]
		var b:=indices[i+1]
		var c:=indices[i+2]
		var rect:=Rect2(Vector2(pts[a].x,pts[a].z),Vector2.ZERO)
		rect=rect.expand(Vector2(pts[b].x,pts[b].z)).expand(Vector2(pts[c].x,pts[c].z))
		var polys:=[PackedVector3Array([pts[a],pts[b],pts[c]])]
		for cut in cuts.values():
			if not rect.intersects(cut[0]):continue
			var rest:=[]
			for poly in polys:rest.append_array(_outside(poly,cut[1]))
			polys=rest
		for poly in polys:
			for j in range(2,poly.size()):
				if (poly[j-1]-poly[0]).cross(poly[j]-poly[0]).length_squared()<1e-10:continue
				for p:Vector3 in [poly[0],poly[j-1],poly[j]]:
					var w:=Geometry3D.get_triangle_barycentric_coords(p,pts[a],pts[b],pts[c])
					builder.set_normal((normals[a]*w.x+normals[b]*w.y+normals[c]*w.z).normalized())
					builder.set_uv(uv[a]*w.x+uv[b]*w.y+uv[c]*w.z)
					builder.add_vertex(p)
	terrain.mesh=builder.commit()
	shape.shape=terrain.mesh.create_trimesh_shape()
