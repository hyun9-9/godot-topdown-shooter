extends MultiMeshInstance3D
## 총성을 건드리지 않고, 근거리에서 탄피가 단단한 바닥에 처음 튈 때만 소리를 낸다.
const Surface := preload("res://src/audio/surface.gd")
const CAP := 36
const BARE := Transform3D(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
var shells: Array[Dictionary] = []
var mixer
var _gap := 0.0
var _index := 0
var contacts := 0


func _ready() -> void:
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color("dcaa58")
	gold.metallic = .65
	gold.roughness = .32
	var case := CylinderMesh.new()
	case.radial_segments = 6
	case.rings = 0
	case.height = .048
	case.top_radius = .008
	case.bottom_radius = .009
	case.material = gold
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = case
	multimesh.instance_count = CAP
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clear()


func eject(at: Vector3, aim: Vector3) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or camera.global_position.distance_squared_to(at)>54.*54.:return
	var side := aim.cross(Vector3.UP).normalized()
	if side.is_zero_approx():side=Vector3.RIGHT
	var p := at - aim*.31 + side*.065
	var vel := side*(1.25 + .18*(_index%5)) + Vector3.UP*(1.15+.21*(_index%3)) - aim*.45
	var shell := {"point":p,"vel":vel,"age":0.0,"hits":0,"axis":side}
	if shells.size()<CAP:shells.append(shell)
	else:shells[_index]=shell
	_index=(_index+1)%CAP
	visible=true


func step(delta: float) -> void:
	if not visible:return
	_gap=maxf(0.,_gap-delta)
	var space:=get_world_3d().direct_space_state
	var live:=false
	for i in shells.size():
		var shell:=shells[i]
		if shell.age>=3.:continue
		shell.age+=delta
		if shell.age>=3.:
			multimesh.set_instance_transform(i,BARE)
			continue
		live=true
		if shell.hits>=2:continue
		var start:Vector3=shell.point
		shell.vel.y-=9.81*delta
		var end:Vector3=start+shell.vel*delta
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(start,end,1))
		if not hit.is_empty():
			end=hit.position+hit.normal*.012
			shell.vel=shell.vel.bounce(hit.normal)*.32
			if hit.normal.y>.5:
				if shell.hits==0:_land(space,hit.position)
				shell.hits+=1
		shell.point=end
		var spin:float=PI*.5 if shell.hits>=2 else shell.age*33.
		multimesh.set_instance_transform(i,Transform3D(Basis(shell.axis,spin),end))
	visible=live


func _land(space: PhysicsDirectSpaceState3D, at: Vector3) -> void:
	contacts+=1
	if _gap>0.:return
	var surface:=Surface.at(space,at)
	if surface in [&"sand",&"grass",&"gravel"]:return
	mixer.play(&"combat/brass",at,-7. if surface==&"wood" else (-1. if surface==&"metal" else -4.))
	_gap=.09


func shift(offset: Vector3) -> void:
	for i in shells.size():
		shells[i].point-=offset
		var pose:=multimesh.get_instance_transform(i)
		pose.origin-=offset
		multimesh.set_instance_transform(i,pose)


func clear() -> void:
	visible=false
	for i in CAP:multimesh.set_instance_transform(i,BARE)
	shells.clear()
	_index=0
	_gap=0.
