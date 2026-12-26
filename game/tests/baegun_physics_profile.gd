extends SceneTree
## 같은 지형 패치 위에서 탄도와 차량처럼 레이·상자를 질의한 뒤, 소형 물체 더미의 부하를 따로 잰다.
## --headless --fixed-fps 60. 디스플레이와 저장 파일은 사용하지 않는다.
const Relief := preload("res://src/baegun/relief.gd")


func _initialize() -> void:
	call_deferred("measure")


func measure() -> void:
	var land:=Relief.new()
	var base:=Relief.START+Vector2(9216,7680)
	var floor_body:=StaticBody3D.new()
	root.add_child(floor_body)
	land.surface(floor_body,base,ShaderMaterial.new())
	var spot:=Vector3(196,land.altitude(base+Vector2(196,48)),48)
	var brick:=BoxShape3D.new()
	brick.size=Vector3(.35,.24,.19)
	var query:=PhysicsShapeQueryParameters3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(1.9,1.55,4.2)
	query.shape=box
	var ray:=PhysicsRayQueryParameters3D.new()
	await physics_frame
	var space:=floor_body.get_world_3d().direct_space_state
	print("server ",space.get_class())
	for count in [0,180]:
		for i in count:
			var prop:=RigidBody3D.new()
			var hit:=CollisionShape3D.new()
			hit.shape=brick
			prop.add_child(hit)
			prop.position=spot+Vector3(.37*(i%6-3),.9+.31*floori(i/36.),.21*((i/6)%6-3))
			prop.can_sleep=false
			root.add_child(prop)
		var times:=[]
		var hits:=0
		for frame in 270:
			var then:=Time.get_ticks_usec()
			for i in 24:
				ray.from=spot+Vector3(-5,3,i*.18-2.)
				ray.to=spot+Vector3(5,-3,i*.18-2.)
				if not space.intersect_ray(ray).is_empty():hits+=1
			for i in 4:
				query.transform=Transform3D(Basis(Vector3.UP,frame*.01),spot+Vector3(-2+i,.65,0))
				space.intersect_shape(query,1)
			await physics_frame
			if frame>=30:times.append(Time.get_ticks_usec()-then)
		times.sort()
		print("bodies=%d hits=%d median_us=%d p95_us=%d"%[count,hits,times[120],times[228]])
		if hits<6300:quit(1);return
	quit()
