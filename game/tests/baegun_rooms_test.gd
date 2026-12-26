extends "res://tests/baegun_community_test.gd"
## 103동의 일반 층과 방문자·길찾기용 층은 충돌 모양과 수납장을 공유해야 한다.
const Interior:=preload("res://src/baegun/room.gd")


func shapes(ref)->Array:
	var data:=[]
	for child in ref.fittings.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			data.append([child.transform,child.shape.size])
	return data


func run()->void:
	await start()
	await preset()
	var door:Dictionary={}
	for row in s.doors:
		if row.d.site==0:door=row
	if door.is_empty():quit(1);return
	var den=s.passage._den(door.patch,door.b)
	var shown:=Interior.new()
	var fast:=Interior.new()
	fast.collision_only=true
	for room in [shown,fast]:
		door.patch.add_child(room)
		room.layout(door.patch,door.b)
	var holders:={}
	var total:=0
	var matches:=0
	var time_full:=0
	var time_simple:=0
	for i in range(-1,den.hall.count):
		var t:=Time.get_ticks_usec()
		shown.level(i)
		var middle:=Time.get_ticks_usec()
		fast.level(i)
		time_simple+=Time.get_ticks_usec()-middle
		time_full+=middle-t
		check(shapes(shown)==shapes(fast),"%d층 충돌 일치"%(i+1))
		check(shown.fittings.holders==fast.fittings.holders,"%d층 수납 일치"%(i+1))
		check(fast.fittings.find_children("*","GeometryInstance3D",true,false).is_empty(),"불필요한 장식 생략")
		total+=shown.fittings.holders.size()
		holders[i]=shown.fittings.holders.duplicate(true)
		den.want(i)
	print("B1 + 10 floors, full us ",time_full," collision only us ",time_simple)
	shown.queue_free()
	fast.queue_free()
	await wait_ticks(2)
	for i:int in holders:
		var level=den.want(i)
		for tick in 120:
			if level.usable():break
			await physics_frame
		if not level.usable():
			check(false,"층 경로 없음 %d"%i)
			continue
		var origin:Vector3=den._toe(-1) if i==-1 else (den._head(i-1) if i else den.from_city(den.gate(false)))
		for shelf in holders[i]:
			var p:Vector3=shelf.pos
			var path:=NavigationServer3D.map_get_path(level.map,origin,p,true)
			if not path.is_empty() and path[0].distance_to(origin)<.65 and path[-1].distance_to(p)<1.75:
				matches+=1
			else:
				print("no route ",i," ",shelf.id," ",p," ",path[-1] if path.size() else "-")
	print("reachable ",matches,"/",total)
	check(matches==total and holders[-1].size()==3 and total-holders[-1].size()==160,"103동 지하·지상 보관함까지 실내 경로")
	if not failed:print("PASS baegun rooms")
	quit(1 if failed else 0)
