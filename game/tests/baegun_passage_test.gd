extends "res://tests/baegun_community_test.gd"
## 군인에게 제공하는 이동 콜백을 한 프레임에 여러 번 불러 현관에서 옥상까지 왕복한다.
var probe:Node3D
var largest:=0.
var distance:=0.
var calls:=0


func travel(goal:Vector3,frames:int)->bool:
	for j in frames:
		for i in 12:
			var next:Vector3=s.field._navigate(probe,goal,.054)
			var step:=probe.position.distance_to(next)
			largest=maxf(largest,step)
			distance+=step
			calls+=1
			probe.position=next
			if next.distance_to(goal)<.23:return true
			if step<.00001:break
		await physics_frame
	print("end ",probe.position," goal ",goal," dist ",distance)
	return false


func run()->void:
	await start()
	await preset()
	Input.action_press("move_forward")
	await wait_ticks(154)
	Input.action_release("move_forward")
	await wait_ticks(9)
	var door:Dictionary=s.near_door
	if door.is_empty():quit(1);return
	var address:String=door.d.id
	await press(KEY_E)
	Input.action_press("move_forward")
	await wait_ticks(88)
	Input.action_release("move_forward")
	await wait_ticks(10)
	var room=s.current
	if not room:quit(1);return
	probe=Node3D.new()
	w.add_child(probe)
	var outside:Vector3=room.to_global(Vector3(0,0,2.75))
	outside.y=w.relief.altitude(w.origin+Vector2(outside.x,outside.z))
	probe.position=outside
	var h=room.hall
	var last:Vector2=h.foot+Vector2(h.direction*(h.RUN+.91),0)
	var roof:Vector3=room.to_global(Vector3(last.x,h.y0+h.RISE*h.count,last.y))
	s.book.opened.erase(address)
	door.patch.refresh_doors()
	check(not await travel(roof,64) and room.to_local(probe.position).z>.12,"닫힌 현관을 통과하지 않음")
	s.book.opened[address]=true
	door.patch.refresh_doors()
	var toe:Vector2=h.foot-Vector2(h.direction*.94,0)
	var cellar:Vector3=room.to_global(Vector3(toe.x,h.below.bottom,toe.y))
	check(await travel(cellar,280),"현관 밖에서 직접 지하주차장까지")
	print("지하 ",room.to_local(probe.position))
	if not failed:check(await travel(outside,280),"지하주차장에서 현관 밖까지")
	check(await travel(roof,680),"현관 밖에서 옥상까지")
	print("up ",distance," floors ",h.count," step ",largest)
	if not failed:check(await travel(outside,680),"옥상에서 다시 현관 밖으로")
	print("total ",distance," calls ",calls," step ",largest)
	check(largest<.05405,"발을 한 걸음씩 이동")
	probe.queue_free()
	await press(KEY_O)
	await wait_ticks(6)
	if not failed:print("PASS baegun passage")
	quit(1 if failed else 0)
