extends "res://tests/baegun_test.gd"
## 거점 전환만 검사 준비로 수행한다. 두 층 사이에서는 캐릭터의 실제 이동 입력만 쓴다.
const Trip:=preload("res://src/baegun/expedition.gd")
const CASES:=[
	["garage",9419.34,7732.27],["bunker",9760.,9017.],["metro",12944.25,1389.48],
	["morgue",11166.78,12254.77],["vault",9290.31,7389.16],["pantry",9449.34,7926.03],
	["shelter",8757.06,7717.]]
var e
var s
var hero
var w
var room
var frames:=false


func run() -> void:
	frames="--frames" in OS.get_cmdline_user_args()
	if frames:RenderingServer.render_loop_enabled=false
	var shell:=Node3D.new()
	root.add_child(shell)
	e=Trip.new()
	e.campaign_mode=true
	shell.add_child(e)
	s=e.survival
	w=e.walk
	hero=s.hero
	w.get_node("LocalPlayer").set_physics_process(false)
	await wait_ticks(6)
	if frames:
		await photo("street")
		for patch in w.blocks.values():
			var wreck:Vector2=patch.streets.debris.wreck
			if not wreck.is_finite():continue
			var spot:Vector2=patch.nw+wreck
			var old_distance:float=w._goal_distance
			w._goal_distance=10.5
			w.camera.set_view(w.camera.yaw+36.,-40.,10.5)
			w.camera._focus=Vector3(spot.x-w.origin.x,w.relief.altitude(spot)+.72,spot.y-w.origin.y)
			w.camera._place()
			w.camera.reset_physics_interpolation()
			w.camera.set_physics_process(false)
			await photo("wreck")
			w._goal_distance=old_distance
			w.camera.set_view(w.camera.yaw-36.,-45.,old_distance)
			w.camera.set_physics_process(true)
			w.camera.snap()
			break
		e.overview()
		await wait_ticks(3)
		await photo("map")
		e.city._zoom=38.
		e.city._center=Vector2(9380,7650)
		e.city.queue_redraw()
		await wait_ticks(4)
		await photo("blocks")
		e.city._zoom=21.
		e.city.queue_redraw()
		await wait_ticks(4)
		await photo("shops")
		check(e.city._footprints>1,"전도 확대와 건물")
		e._walk()
		w.get_node("LocalPlayer").set_physics_process(false)
	for row in CASES:
		if frames and "--quick" in OS.get_cmdline_user_args() and row[0]!="garage":continue
		if not await enter(row):continue
		await stairs(row[0])
		if failed:break
	print("baegun_below_test: ","FAIL" if failed else "PASS")
	quit(int(failed))


func enter(row:Array) -> bool:
	s.leave()
	var p:Vector2=e.ORIGIN+Vector2(row[1],row[2])
	w.jump(p,true)
	hero.revive()
	hero.velocity=Vector3.ZERO
	s.scan()
	for rec in s.doors:
		if (rec.patch.nw+rec.d.at).distance_to(p)>.15:continue
		s.book.opened[rec.d.id]=true
		rec.patch.refresh_doors()
		var inside:Vector2=rec.patch.nw+rec.d.at-rec.d.out*.8
		hero.position=Vector3(inside.x-w.origin.x,w.relief.altitude(inside)+.05,inside.y-w.origin.y)
		hero.reset_physics_interpolation()
		s._door_and_room()
		room=s.current
		break
	check(is_instance_valid(s.current) and s.current.hall.below.kind==row[0],"현관 "+row[0])
	if failed:return false
	await wait_ticks(4)
	return true


func stairs(title:String) -> void:
	var h=room.hall
	var plan=h.below
	var way:=Vector2(h.direction,0)
	var top:Vector2=h.foot+way*(h.RUN+.88)
	var toe:Vector2=h.foot-way*.87
	if title=="garage":
		await step_to(Vector2(0,-2.48))
		await step_to(Vector2(top.x,-2.48))
		await step_to(top)
		if failed:return
	else:
		hero.position=room.to_global(Vector3(top.x,room.height_at(top)+.065,top.y))
		hero.reset_physics_interpolation()
	w._goal_distance=12.
	w.camera.set_view(rad_to_deg(room.global_rotation.y),-51.,12.)
	await wait_ticks(6)
	check(room.active==0 and hero.is_on_floor(),"계단 입구 접지")
	await photo(title+"-top")
	if title=="pantry" and frames:
		w.camera._focus=room.to_global(Vector3(14.,room.hall.y0+.9,-4.))
		w.camera.distance=31.
		w.camera._place()
		w.camera.reset_physics_interpolation()
		w.camera.set_physics_process(false)
		await photo("pantry-hall")
		w.camera.set_physics_process(true)
		w.camera.snap()
	if title=="garage" and frames:
		for t in [.82,.45,.15]:
			await step_to(h.foot+way*(h.RUN*t))
			await photo("flight"+str(int(t*100)))
	await step_to(toe)
	check(room.active==-1 and absf(hero.position.y-plan.bottom)<.13 and hero.is_on_floor(),"지하 접지 "+title)
	if failed:return
	print(title," ",room.entry.title," 층고 ",snappedf(plan.lip-hero.position.y,.001)," 수납 ",room.fittings.holders.size())
	check(room.fittings.holders.size()>=2 and "/-1/" in room.fittings.holders[0].id,"지하 수납")
	if not frames:
		var den=s.passage._den(room.body,room.house)
		var floor_map=den.want(-1)
		for tick in 120:
			if floor_map.usable():break
			await physics_frame
		check(floor_map.usable(),"지하 내비게이션 "+title)
		if failed:return
		var start:Vector3=den._toe(-1)
		for bin in room.fittings.holders:
			var path:=NavigationServer3D.map_get_path(floor_map.map,start,bin.pos,true)
			check(not path.is_empty() and path[0].distance_to(start)<.65 and path[-1].distance_to(bin.pos)<1.75,"지하 수납 경로 "+bin.id)
	await photo(title+"-bottom")
	if frames:
		s.citylife.flashlight=true
		hero.look_direction=-room.global_basis.z
		await wait_ticks(21)
		await photo(title+"-light")
		s.citylife.flashlight=false
		w._goal_distance=29.
		w.camera.set_view(rad_to_deg(room.global_rotation.y)-18.,-60.,29.)
		await wait_ticks(4)
		await photo(title+"-wide")
		if title!="bunker":
			var center:Vector2=plan.area.get_center()
			w.camera._focus=room.to_global(Vector3(center.x,plan.bottom+.62,center.y))
			w.camera._place()
			w.camera.reset_physics_interpolation()
			w.camera.set_physics_process(false)
			await photo(title+"-plan")
			w.camera.set_physics_process(true)
			w.camera.snap()
		w._goal_distance=12.
	if title=="bunker":
		await ladder_trip()
		if failed:return
		await step_to(toe)
	if title=="garage":
		var bin:Dictionary=room.fittings.holders[0]
		var aisle:=Vector2(plan.area.get_center().x,-6.08)
		var far:=Vector2(aisle.x,bin.pos.z+1.27)
		var lane:=[Vector2(toe.x,aisle.y),aisle,far,Vector2(bin.pos.x,far.y)]
		for stop in lane:
			await step_to(stop)
			if failed:return
		check(s.target.get("id","")==bin.id,"실제로 다가간 지하 수납장만 선택")
		if failed:return
		await photo("shelf")
		s.act(false)
		var saved:Dictionary=s.storage.shelves[bin.id].duplicate(true)
		var slot:="user://basement-trial.dat"
		var at:Vector3=hero.position
		check(s.save_game(slot) and s.load_game(slot),"지하 저장 불러오기")
		room=s.current
		await wait_ticks(5)
		check(is_instance_valid(room) and room.active==-1 and hero.position.distance_to(at)<.2,"지하 위치 복원")
		if failed:return
		check(s.storage.shelves[bin.id]==saved,"지하 물자 조사 결과 유지")
		lane.reverse()
		lane.pop_front()
		for stop in lane:
			await step_to(stop)
			if failed:return
		await step_to(toe)
	await step_to(top)
	check(room.active==0 and absf(hero.position.y-room.height_at(top))<.16,"지상 복귀 "+title)


func step_to(point:Vector2) -> void:
	var largest:=0.
	for i in 485:
		var prev:Vector3=hero.position
		var at:Vector3=room.to_local(prev)
		var gap:=point-Vector2(at.x,at.z)
		if gap.length()<.16:break
		hero.move_direction=room.global_basis*Vector3(gap.x,0,gap.y).normalized()
		hero.look_direction=hero.move_direction
		await physics_frame
		largest=maxf(largest,hero.position.distance_to(prev))
	hero.move_direction=Vector3.ZERO
	await wait_ticks(9)
	var end:Vector3=room.to_local(hero.position)
	print("목표 ",point," 결과 ",end," 최대변위 ",largest," 층 ",room.active)
	check(point.distance_to(Vector2(end.x,end.z))<.4 and largest<.13,"도보 이동 연속성")


func ladder_trip() -> void:
	var l:Vector2=room.hall.below.ladder
	await step_to(l+Vector2.DOWN*1.08)
	for up in [true,false]:
		s.key(KEY_E)
		check(is_instance_valid(hero.climb),"사다리 잡기")
		if failed:return
		var biggest:=0.
		for i in 315:
			if not hero.climb:break
			var prev:Vector3=hero.position
			hero.move_direction=Vector3.FORWARD if up else Vector3.BACK
			await physics_frame
			biggest=maxf(biggest,hero.position.distance_to(prev))
			if i==95:
				hero.move_direction=Vector3.ZERO
				var pause:Vector3=hero.position
				await wait_ticks(10)
				check(hero.position.distance_to(pause)<.002 and hero.climb!=null,"사다리에서 멈추기")
				if up:await photo("ladder")
		hero.move_direction=Vector3.ZERO
		await wait_ticks(20)
		print("사다리 ",up," ",room.to_local(hero.position)," 최대변위 ",biggest)
		check(biggest<.09 and not hero.climb and hero.is_on_floor() and room.active==(0 if up else -1),"사다리 왕복")
		if failed:return


func photo(label:String) -> void:
	if frames:
		await process_frame
		RenderingServer.force_draw(false)
		await process_frame
		print(label," camera ",w.camera.cull_mask," world ",w.get_node("Sky").environment.background_color," torch ",s.citylife.raid._torch.layers," ",s.citylife.raid._torch.visible)
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_png("user://"+label+".png")
