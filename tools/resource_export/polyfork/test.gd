extends SceneTree
## 본편과 실험실에서 공통 검사. 원본의 분리 부품과 텍스처가 변환 뒤에도 남아 있는지 확인한다.
const TRIANGLES:={"ammo":845,"bench":672,"car":1876,"crate":308,"fridge":344,"lamp":332,
	"pine":70,"tall":350,"oak":457,"water":608,"medic":702,"bed":730,"cone":122,"basket":766,
	"laundry":748,"sedan":1770,"hydrant":525,"ambulance":1656,"shelter":464}


func inspect(mesh:ArrayMesh, textured:bool)->int:
	var total:=0
	for i in mesh.get_surface_count():
		var arrays:=mesh.surface_get_arrays(i)
		var paint:=mesh.surface_get_material(i) as StandardMaterial3D
		if not paint:return -1
		if textured:
			if not paint.albedo_texture or not arrays[Mesh.ARRAY_TEX_UV] or paint.albedo_texture.get_width()!=2048:return -1
		elif not paint.vertex_color_use_as_albedo or not arrays[Mesh.ARRAY_COLOR]:return -1
		var indices=arrays[Mesh.ARRAY_INDEX]
		total+=(indices.size() if indices else arrays[Mesh.ARRAY_VERTEX].size())/3
	return total


func _initialize()->void:
	var failed:=false
	for id in TRIANGLES:
		var mesh:=load("res://assets/polyfork/"+id+".res") as ArrayMesh
		if not mesh:
			quit(1)
			return
		var n:=inspect(mesh,id=="shelter")
		var wheels:Array=mesh.get_meta("wheels")
		for pair:Array in wheels:n+=inspect(pair[1],false)
		print(id," ",n)
		if n!=TRIANGLES[id] or not str(mesh.get_meta("credit")).contains("CC BY 4.0"):
			failed=true
		if id in ["car","sedan","ambulance"] and wheels.size()!=4:failed=true
	if not failed:print("PASS Polyfork ",TRIANGLES.size())
	quit(int(failed))
