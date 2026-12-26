extends "res://tests/baegun_test.gd"
## 실제 주소 데이터 전체에서 현관 안쪽, 계단의 양 끝과 외벽 높이를 검사한다.
const Rooms:=preload("res://src/baegun/room.gd")
const Stair:=preload("res://src/baegun/stair.gd")


func run() -> void:
	var atlas:=Atlas.new()
	var relief:=Relief.new()
	var stairs:=0
	var total:=0
	var bad:=0
	var high:=0
	var old_high:=0
	var maximum:=-INF
	var district:=Rect2(Vector2.ZERO,Vector2.ONE*Relief.SIZE)
	for key in atlas.nearby(Relief.START+district.get_center(),Relief.SIZE*.5+512):
		var nw:Vector2=Atlas.corner(key)
		var offset:=nw-Relief.START
		for b in atlas.read(key).buildings:
			if not district.grow(512.).has_point(offset+b.pts[0]):continue
			var entry:=relief.addresses.match_entry(b,offset)
			if entry.is_empty():continue
			total+=1
			b.entry=entry
			var room:=Rooms.new()
			room.layout({"relief":relief,"nw":nw},b)
			var ok:=room.inside(Vector2(0,-.52))
			var hall=room.hall
			if hall.count>1:
				stairs+=1
				var step:=Vector2(hall.direction,0.)
				ok=ok and room.inside(hall.foot-step) and room.inside(hall.foot+step*(hall.RUN+1.))
				var highest:=-INF
				for p in b.pts:highest=maxf(highest,relief.altitude(nw+p))
				var gap:float=highest+Stair.facade_height(b.size_m)-hall.crown()
				if highest+b.size_m-hall.crown()>1.3:old_high+=1
				if gap>Stair.LIP:high+=1
				maximum=maxf(maximum,gap)
			if not ok:
				bad+=1
				if bad<=5:print("확인할 현관 ",entry.id)
			room.free()
	print("현관 ",total," 계단 ",stairs," 현관·계단 오류 ",bad," 기존 1.3m 초과 ",old_high," 수정 후 난간 초과 ",high," 최대 ",maximum)
	check(total==relief.addresses.raw.decode_u32(4) and stairs>0,"모든 현관과 계단 집계")
	check(not bad and not high,"계단 양쪽 출입과 난간 사선")
	print("baegun_layout_test: ","FAIL" if failed else "PASS")
	quit(int(failed))
