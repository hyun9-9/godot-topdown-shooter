extends "res://tests/baegun_community_test.gd"
## 실제 폭격은 다른 검사에서 다룬다. 이 검사는 경보와 안전 해제만 주입한다.
func run()->void:
	await start()
	await preset()
	var city=s.citylife
	var town=city.residents
	var door:Dictionary={}
	for row in s.doors:
		if row.d.site==0:door=row
	if door.is_empty():quit(1);return
	s.book.opened[door.d.id]=true
	door.patch.refresh_doors()
	city.front.alert(0)
	city.front.countdown=120.
	var old:={}
	for body in town.actors:old[body]=body.position
	var inside:=0
	var largest:=0.
	for i in 660:
		await physics_frame
		inside=0
		for body in town.actors:
			if old.has(body):largest=maxf(largest,old[body].distance_to(body.position))
			old[body]=body.position
			var local:Vector2=s.city_at(body)-door.patch.nw
			if Geometry2D.is_point_in_polygon(local,door.b.rings[0]):inside+=1
		if inside>=2:break
	print("refuge ",inside," trips ",town.refuge.trips.size()," step ",largest)
	check(inside>0 and largest<.20 and not town.refuge.trips.is_empty(),"주민의 실내 대피")
	check(town.valid(town.snapshot()),"대피 중 기록")
	city.front.incoming=-1
	city.front.countdown=0.
	for i in 1800:
		if town.refuge.trips.is_empty():break
		await physics_frame
	check(town.refuge.trips.is_empty(),"경보 해제 이후 귀환")
	if not failed:print("PASS baegun refuge")
	quit(1 if failed else 0)
