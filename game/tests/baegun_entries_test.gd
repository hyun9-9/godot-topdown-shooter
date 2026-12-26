extends "res://tests/baegun_test.gd"
## 백운시 전 구역의 원본 도형과 현관 색인을 대조하고 기존 16개 거점의 현관을 연다.
const ROOMS := preload("res://src/baegun/room.gd")
const BOOK := preload("res://src/baegun/addresses.gd")


func run() -> void:
	var atlas := Atlas.new()
	var relief := Relief.new()
	var book := relief.addresses
	var unique := {}
	var sites := {}
	var kinds := {}
	var total := 0
	var district := Rect2(Vector2.ZERO,Vector2.ONE*Relief.SIZE)
	for key in atlas.nearby(Relief.START+district.get_center(),Relief.SIZE*.5+512):
		var offset := Atlas.corner(key)-Relief.START
		for b in atlas.read(key).buildings:
			var rect := Rect2(offset+b.pts[0],Vector2.ZERO)
			for p in b.pts:rect=rect.expand(offset+p)
			if not district.intersects(rect,true):continue
			total+=1
			var d := book.match_entry(b,offset)
			if d.is_empty():continue
			check(not unique.has(d.id),"중복 "+d.id)
			unique[d.id]=true
			check(d.width>1.1 and ROOMS.BOOK.has(d.role),"폭 또는 용도 "+d.id)
			check(district.has_point(offset+d.at+d.out) and district.has_point(offset+d.at-d.out),"경계 "+d.id)
			check(Geometry2D.is_point_in_polygon(d.at-d.out*.52,b.rings[0]),"현관 안쪽 "+d.id)
			kinds[d.role]=kinds.get(d.role,0)+1
			if d.site>=0:
				sites[d.site]={"p":offset+d.at+d.out*1.24,"direction":d.out}
	print("원본 ",total," / 일치 ",unique.size()," / 용도 ",kinds)
	check(unique.size()==book.raw.decode_u32(4) and sites.size()==16,"도형 전체와 거점 출입구 수")
	if failed:
		quit(1)
		return
	root.size=Vector2i(1280,720)
	change_scene_to_file("res://src/main.tscn")
	await scene_changed
	await physics_frame
	await press(KEY_O)
	var e=current_scene.get_node("KoreaExplorer")
	var s=e.survival
	var w=e.walk
	for n in 16:
		w.jump(e.ORIGIN+sites[n].p,true)
		w.camera.set_view(rad_to_deg(atan2(sites[n].direction.x,sites[n].direction.y)),-50,16)
		await wait_ticks(6)
		await press(KEY_E)
		await wait_ticks(3)
		if not s.current or s.current.entry.site!=n:
			check(false,"현관 %d  "%n+s.prompt.text)
			continue
		var r=s.current
		check(not r.fittings.holders.is_empty(),"비어 있는 거점 %d"%n)
		Input.action_press("move_forward")
		await wait_ticks(63)
		Input.action_release("move_forward")
		await wait_ticks(5)
		check(not w.inside_surface.is_empty(),"거점 %d 도보 진입"%n)
		print(n+1," ",r.entry.title," ",r.hall.count,"층 1층 보관함 ",r.fittings.holders.size())
		s.leave()
	print("baegun_entries_test: ","FAIL" if failed else "PASS")
	quit(1 if failed else 0)
