extends "res://tests/baegun_test.gd"
## 전체 도시에서 실제로 지하가 배치된 현관을 찾고, 두 층을 따로 구워 끊긴 구간을 찾는다.
const Interior:=preload("res://src/baegun/room.gd")
const Indoor:=preload("res://src/baegun/passage_indoor.gd")
const Patch:=preload("res://src/korea/block.gd")
var counts:={}
var cabinets:=0
var entrances:=0


func run() -> void:
	var atlas:=Atlas.new()
	var patch:=Patch.new()
	patch.relief=Relief.new()
	root.add_child(patch)
	var district:=Rect2(Vector2.ZERO,Vector2.ONE*Relief.SIZE)
	for key in atlas.nearby(Relief.START+district.get_center(),Relief.SIZE*.5+512):
		patch.nw=Atlas.corner(key)
		var offset:Vector2=patch.nw-Relief.START
		for house in patch.relief.addresses.augment(atlas.read(key),offset).buildings:
			if not district.grow(512.).has_point(offset+house.pts[0]):continue
			house.entry=patch.relief.addresses.match_entry(house,offset)
			if house.entry.is_empty():continue
			var room:=Interior.new()
			room.collision_only=true
			room.layout(patch,house)
			var type:String=room.hall.below.kind
			if type:
				counts[type]=counts.get(type,0)+1
				patch.add_child(room)
				await inspect(room)
			room.free()
	print("지하 분포 ",counts," 지상 진입 ",entrances," 지하 수납 ",cabinets)
	check(counts.size()==7 and counts.get("bunker")==3,"지하 7종과 생활관 세 곳")
	print("baegun_cellars_test: ","FAIL" if failed else "PASS")
	quit(int(failed))


func inspect(room:Node3D) -> void:
	var indoor:=Indoor.new()
	indoor.setup(room.body,room.house)
	indoor.attach(room.body,room.house)
	var label:String=room.entry.title+" "+room.entry.id
	for level in [0,-1]:
		room.level(level)
		var storey=indoor.want(level)
		indoor.start(level,room,null)
		for tick in 480:
			# 고정 프레임 검사에서도 비동기 경로 생성을 기다린다.
			OS.delay_msec(1)
			await physics_frame
			indoor.collect()
			if storey.usable():break
		check(storey.usable(),"층 경로 "+label)
		if not storey.usable():continue
		if level==0:
			var at:=indoor.from_city(indoor.gate(false))
			var head:=indoor._head(-1)
			var path:=NavigationServer3D.map_get_path(storey.map,at,head,true)
			var reaches:=not path.is_empty() and path[0].distance_to(at)<.85 and path[-1].distance_to(head)<.65
			check(reaches,"현관에서 내림 계단 "+label)
			if reaches:entrances+=1
			continue
		var start:=indoor._toe(-1)
		check(room.fittings.holders.size()==3,"지하 수납 3개 "+label)
		for bin in room.fittings.holders:
			var path:=NavigationServer3D.map_get_path(storey.map,start,bin.pos,true)
			var ok:=not path.is_empty() and path[0].distance_to(start)<.65 and path[-1].distance_to(bin.pos)<1.75
			check(ok,"지하 계단에서 수납장 "+label+" "+bin.id)
			if ok:cabinets+=1
	indoor.dispose()
