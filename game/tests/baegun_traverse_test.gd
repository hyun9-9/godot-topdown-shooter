extends SceneTree
## 긴 검사. 실제로 노면을 따라 주행하는 검사와 구별해, 경로를 일정 간격으로 표본화한다.
const Relief := preload("res://src/baegun/relief.gd")
const Route := preload("res://src/baegun/route.gd")
const Walk := preload("res://src/korea/walk.tscn")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func sample(w, mode: String, start: Vector2, finish: Vector2, spacing: float) -> void:
	var route := Route.new()
	if not route.load_graph(FileAccess.get_file_as_bytes(Relief.DIR+mode+".bwg")):
		failures+=1
		return
	var path := route.path(start,finish)
	var distance := 0.0
	var next := 0.0
	var count := 0
	var river := 0
	for i in range(1,path.size()):
		var length := path[i-1].distance_to(path[i])
		while next < distance+length:
			var local := path[i-1].lerp(path[i],(next-distance)/length)
			var point := Relief.START+local
			if not w.jump(point,true):
				failures+=1
				return
			await physics_frame
			var expected := Vector3(w.hero.position.x,w.relief.altitude(point),w.hero.position.z)
			var ray := PhysicsRayQueryParameters3D.create(expected+Vector3.UP,expected-Vector3.UP,1)
			var hit: Dictionary = w.get_world_3d().direct_space_state.intersect_ray(ray)
			var height_error := absf(hit.position.y-expected.y) if not hit.is_empty() else INF
			var road: StringName = w.road_surface(expected)
			if height_error>.08 or road.is_empty() or w.blocks.size()>25:
				printerr("FAIL ",mode," ",local," 높이 오차 ",height_error," 노면 ",road)
				failures+=1
			if w.land_at(point)==8:
				river+=1
			next+=spacing
			count+=1
		distance+=length
	if count<100 or river==0:
		failures+=1
	print(mode," ",roundi(distance)," m, 표본 ", count,", 수면 위 ", river)


func run() -> void:
	var w = Walk.instantiate()
	w.relief = Relief.new()
	root.add_child(w)
	await physics_frame
	await sample(w,"walk",Vector2.ZERO,Vector2.ONE*19999,96)
	await sample(w,"drive",Vector2(9418.9,7727.7),Vector2(11164.5,12254.6),48)
	print("baegun_traverse_test: ","PASS" if failures==0 else "FAIL")
	quit(int(failures>0))
