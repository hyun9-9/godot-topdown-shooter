extends "res://tests/baegun_test.gd"
## --fixed-fps 60. -- --frames 옵션은 실제 렌더러에서만 쓴다.
const Trip := preload("res://src/baegun/expedition.gd")
var layer
var field
var hero
var soldier
var camera
var response
var frames := false
var recording := false
var sequence := 0


func run() -> void:
	seed(103)
	frames = "--frames" in OS.get_cmdline_user_args()
	if frames and "--clip" in OS.get_cmdline_user_args():
		physics_frame.connect(_record)
	var shell := Node3D.new()
	root.add_child(shell)
	layer=Trip.new()
	layer.campaign_mode=true
	layer.start_site=16
	shell.add_child(layer)
	field=layer.survival.field
	hero=field.hero
	camera=field.camera
	response=field.response
	await wait_ticks(12)
	check(field.guards.size()>=1,"솔내 경비대")
	if field.guards.is_empty():
		quit(1)
		return
	soldier=field.guards[0]
	# 공격자가 같은 자리에 서도록 순찰만 고정. 탄도, 지형, 옷, 공격, 피격은 본편 것을 쓴다.
	for guard in field.guards:
		guard.set_physics_process(false)
	soldier._model.show()
	hero.position=soldier.position+Vector3(0,.07,.81)
	hero.rotation.y=0.
	hero.reset_physics_interpolation()
	layer.walk._goal_distance=9.5
	camera.set_view(84.,-40.,9.5)
	await wait_ticks(9)
	await controls()
	await evade()
	await contact()
	await cover()
	await shots()
	if not frames:flash_windows()
	await signs()
	if not frames:await shore()
	print("baegun_impact_test: ","FAIL" if failed else "PASS")
	quit(int(failed))


func controls() -> void:
	await press(KEY_M)
	await press(KEY_SPACE)
	check(layer.city.visible and not hero.jumping,"지도에서는 점프하지 않음")
	await press(KEY_M)
	await press(KEY_Z)
	check(layer.walk._goal_distance>30.,"Z 시점 높이")
	layer.walk._goal_distance=9.5
	camera.set_view(84.,-40.,9.5)
	recording=true
	await wait_ticks(8)
	var base_y:float=camera.global_position.y
	var cut_y:float=layer.walk.facade.get_shader_parameter("cut_height")
	await press(KEY_SPACE)
	check(hero.jumping and hero.velocity.y>0.,"Space 점프")
	await wait_ticks(14)
	check(absf(camera.global_position.y-base_y)<.01,"제자리 점프에서 카메라 높이 유지")
	var raised:float=layer.walk.facade.get_shader_parameter("cut_height")-cut_y
	print("도약 중 가림 높이 변화 ",raised," m")
	check(absf(raised)<.01,"도약 중 벽의 가림 높이 유지")
	await photo("jump")
	await wait_ticks(24)
	await photo("landing")
	await wait_ticks(21)
	recording=false
	check(hero.is_on_floor() and not hero.jumping,"점프 후 재착지")


func evade() -> void:
	var start:Vector3=soldier.position
	soldier.position+=Vector3.RIGHT*2.
	field.primary=true
	await wait_ticks(34)
	check(soldier.trauma.hp==100. and response._flashes.is_empty() and camera.trauma==0.,"헛손질")
	soldier.position=start
	field.primary=true
	await wait_ticks(8)
	check(field.fists.busy(),"접촉 직전")
	soldier.position+=Vector3.RIGHT*2.
	await wait_ticks(3)
	check(soldier.trauma.hp==100. and response.remaining==0. and camera.trauma==0.,"접촉 직전 회피")
	soldier.position=start
	await wait_ticks(25)


func contact() -> void:
	var from:Vector3=soldier.position
	var mode:int=hero.get_viewport().render_target_update_mode
	recording=true
	await wait_ticks(8)
	await photo("before")
	field.primary=true
	for i in 14:
		await physics_frame
		if soldier.trauma.hp<100.:break
	check(soldier.trauma.hp==74.,"장갑 표적에 단 한 번의 주먹 피해")
	check(camera.trauma>0. and hero._model.hit_hold>0.,"명중 때만 자세 고정과 흔들림")
	check(response._flashes.has(soldier._model) and not response._flashes.has(hero._model),"맞은 모델만 발광")
	check(response.remaining>0. and response.remaining<=.04,"로컬 정지")
	soldier.set_physics_process(true)
	var clock:float=layer.survival.community.clock
	await photo("impact")
	var frozen := PackedByteArray()
	if frames:
		frozen=hero.get_viewport().get_texture().get_image().get_data()
	check(response._flash.visible and response._flashes.get(soldier._model,{}).get("frames",-1)==1,"첫 화면의 섬광")
	await wait_ticks(1)
	await photo("still")
	check(response._flash.visible and response._flashes.get(soldier._model,{}).get("frames",-1)==0,"두 번째 화면의 섬광")
	await wait_ticks(1)
	await photo("restored")
	check(not response._flash.visible and response._flashes.is_empty(),"세 번째 화면에서 섬광만 제거")
	if frames:
		check(frozen==hero.get_viewport().get_texture().get_image().get_data(),"세 번째 화면까지 3D 정지")
		_check_flash_pixels()
	check(layer.survival.community.clock>clock and Engine.time_scale==1.0,"세계는 계속 진행")
	check(response.remaining>0.,"33ms까지 화면 고정")
	await wait_ticks(1)
	await photo("resume")
	check(response.remaining==0. and not response._flash.visible,"40ms가 지난 첫 화면에서 정지 해제")
	await wait_ticks(1)
	check(response._flashes.is_empty(),"재개 뒤에 섬광이 다시 나타나지 않음")
	await wait_ticks(3)
	await photo("release")
	check(soldier._model.scale.y<.99,"피격 시 장비를 포함한 외형만 수축")
	check(hero.get_viewport().render_target_update_mode==mode and response._flashes.is_empty(),"화면과 옷의 원상 복귀")
	await wait_ticks(18)
	recording=false
	soldier.set_physics_process(false)
	check(soldier._model.scale.is_equal_approx(Vector3.ONE),"피격 반동 뒤 외형 복원")
	var delta:Vector3=soldier.position-from
	check(delta.z<-.10 and delta.length()<.2 and camera.trauma==0.,"명중 방향으로 밀리고 감쇠")
	print("주먹 밀림 ",delta," m")


func _check_flash_pixels() -> void:
	# 월드 화면이 멈춰도 시계가 바뀔 수 있다. 두 인물이 보이는 중앙만 비교한다.
	var first := Image.load_from_file("user://impact.png")
	var second := Image.load_from_file("user://still.png")
	var third := Image.load_from_file("user://restored.png")
	var size := first.get_size()
	var area := Rect2i(size/3, size/3)
	check(first.get_region(area).get_data()==second.get_region(area).get_data(), "두 화면에서 섬광 유지")
	var lighter := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			if second.get_pixel(x,y).get_luminance()-third.get_pixel(x,y).get_luminance()>.2:
				lighter+=1
	print("섬광이 사라진 픽셀 수 ",lighter)
	check(lighter>area.get_area()*.002 and lighter<area.get_area()*.5, "세 번째 화면에 인물의 밝기 복원")


func cover() -> void:
	var wall:=StaticBody3D.new()
	var shape:=CollisionShape3D.new()
	shape.shape=BoxShape3D.new()
	shape.shape.size=Vector3(2,2,.08)
	wall.add_child(shape)
	field.add_child(wall)
	var start:Vector3=soldier.position
	wall.position=start+Vector3(0.,.9,-.38)
	await wait_ticks(1)
	response.push(soldier,Vector3.FORWARD,.42)
	await wait_ticks(14)
	check(start.z-soldier.position.z<=.09,"좁은 벽 앞에서 넉백 정지")
	wall.position=hero.position+Vector3(0.,.9,-.46)
	await wait_ticks(2)
	var hp:float=soldier.trauma.hp
	var at:Vector3=hero.position+Vector3.UP
	field.bullets.fire(hero,at,at+Vector3.FORWARD*.56,Vector3.FORWARD,81.,52.)
	await wait_ticks(3)
	check(hp==soldier.trauma.hp and response.remaining==0. and camera.trauma==0.,"벽에 맞은 탄은 명중 연출 없음")
	field._confirm(hero,soldier,Vector3.FORWARD,.2,false)
	check(not response._pending and camera.trauma==0.,"가림막 너머 명중 확인 억제")
	wall.queue_free()
	await wait_ticks(2)


func shots() -> void:
	camera.set_shake(false)
	var hp:float=soldier.trauma.hp
	var at:Vector3=hero.position+Vector3.UP
	field.bullets.fire(hero,at,at+Vector3.FORWARD*.15,Vector3.FORWARD,81.,52.)
	await wait_ticks(2)
	check(soldier.trauma.hp<hp and response.remaining>0. and camera.trauma==0.,"실탄 명중과 흔들림 끄기")
	field.clear_shots()
	check(response.remaining==0. and response._flashes.is_empty() and response._pushes.is_empty(),"탄도 초기화")
	soldier._model.hide()
	response.show_hit(hero,soldier,camera,Vector3.FORWARD,.2,true)
	check(not response._pending and response._flashes.is_empty(),"가려진 사람을 표시하지 않음")
	soldier._model.show()


func flash_windows() -> void:
	# 표시 프레임과 물리 틱의 비율이 달라도 정지 시간과 섬광 횟수를 별도로 유지한다.
	var previous:int = hero.get_viewport().render_target_update_mode
	for rate in [30, 50, 60, 120, 144, 240]:
		response.show_hit(hero,soldier,camera,Vector3.FORWARD,.2,false)
		var shown:=0
		var paused:=0
		for frame in 14:
			response._process(1./rate)
			if response._flash.visible:shown+=1
			if response.remaining>0.:paused+=1
		check(shown==2 and paused==ceili(.04*rate),"%dHz 섬광 2회, 정지 40ms"%rate)
		check(hero.get_viewport().render_target_update_mode==previous,"%dHz 화면 복구"%rate)
		print("%dHz 정지 %d프레임 / 섬광 %d프레임"%[rate,paused,shown])


func signs() -> void:
	camera.set_shake(true)
	camera.jolt(Vector3.RIGHT,.2)
	var first:float=camera.trauma
	camera.jolt(Vector3.RIGHT,.4)
	check(camera.trauma>first and camera.trauma<=1.,"트라우마 누적과 상한")
	camera.snap()
	check(camera.trauma==0.,"시점 초기화")
	response.enabled=false
	response.show_hit(hero,soldier,camera,Vector3.FORWARD,.4,true)
	check(not response._pending and response._flashes.is_empty() and camera.trauma>0.,"명중 정지와 섬광만 끄기")
	var point:Vector3=hero.position
	hero.take_hit(32.,Vector3.RIGHT,point+Vector3.UP)
	await wait_ticks(10)
	check(hero.position.x>point.x+.03 and hero.position.x<point.x+.25,"피격된 플레이어의 캡슐 이동")


func shore() -> void:
	# 백운시청 인근 물가를 향해 전진 키를 계속 누른다. 물로 진입하지 않고 같은 강변에 착지해야 한다.
	var walk=layer.walk
	walk.get_node("LocalPlayer").set_physics_process(false)
	hero.revive()
	check(walk.jump(layer.ORIGIN+Vector2(8926.4,7737.4),true),"시청 물가 진입")
	await wait_ticks(20)
	var way:=Vector3.RIGHT.rotated(Vector3.UP,deg_to_rad(-7.5))
	hero.move_direction=way
	hero.look_direction=way
	hero.wants_run=true
	var requested:=false
	var took_off:=false
	for i in 150:
		if not requested and not walk._footing(hero.position+way*.7):
			requested=true
			hero.request_jump()
		await physics_frame
		took_off=took_off or hero.jumping
	check(requested and took_off,"물가 앞에서 실제로 도약")
	check(hero.is_on_floor() and absf(hero.position.y-walk.relief.altitude(walk.at()))<.03,"물가 경계에서 전진 중에도 착지")


func photo(label:String) -> void:
	if frames:
		var image:Image=root.get_texture().get_image()
		check(image.save_png("user://"+label+".png")==OK,"화면 저장 "+label)


func _record() -> void:
	if recording:
		photo("seq%04d"%sequence)
		sequence+=1
