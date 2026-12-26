extends SceneTree
## 지도 좌표 변환, 상세도, 이전 캠페인 복원과 신규 도시별 점령을 확인한다.
const Atlas := preload("res://src/ui/district_map.gd")
const Region := preload("res://src/world/region.gd")
const Campaign := preload("res://src/neighborhood/campaign.gd")
var failed:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool,label:String)->void:
	if not ok:
		printerr("FAIL ",label)
		failed+=1

func click(atlas:Control,p:Vector2,button:MouseButton,twice:=false)->void:
	var e:=InputEventMouseButton.new()
	e.position=p
	e.button_index=button
	e.pressed=true
	e.double_click=twice
	atlas._gui_input(e)
	e.pressed=false
	atlas._gui_input(e)

func run() -> void:
	var atlas:=Atlas.new()
	root.add_child(atlas)
	atlas.size=Vector2(592,254)
	atlas.recenter()
	var old:=Campaign.new()
	var saved:=old.snapshot()
	saved.version=1
	saved.zones.resize(7)
	check(old.restore(saved) and old.zones.size()==17,"expand old world")
	var broken:=saved.duplicate(true)
	broken.orgs[0].base=16
	check(not old.restore(broken),"old base bounds")
	for i in 10:
		click(atlas,Vector2(20,18),MOUSE_BUTTON_LEFT)
		var c:=Region.center(i)
		var xy:=atlas.point(c.x,c.y)
		check(Rect2(Vector2.ZERO,atlas.size).has_point(xy),"overview")
		click(atlas,xy,MOUSE_BUTTON_LEFT,true)
		check(atlas.extent.x==520,"city wide")
		var h:=Region.lot(i,-1,-1,2)
		var p:=Region.door(h.id)
		var pin:=atlas.point(p.x,p.y)
		click(atlas,pin,MOUSE_BUTTON_WHEEL_UP)
		check(atlas.point(p.x,p.y).distance_to(pin)<.01,"zoom at pointer")
		click(atlas,pin,MOUSE_BUTTON_LEFT)
		check(atlas.waypoint.distance_to(p)<.01,"set destination")
		click(atlas,pin,MOUSE_BUTTON_RIGHT)
		check(not atlas.waypoint.is_finite(),"clear")
		var sim:=Campaign.new()
		var bag:={"food":8,"water":6,"parts":3,"bandage":4}
		sim.command(1,"found",7+i,bag)
		check(sim.flags().size()==17 and sim.zones[7+i].owner==3 and sim.report(1,7+i).contains(Region.NAMES[i]),"city founding")
		check(Campaign.new().restore(sim.snapshot()),"new save")
		atlas.focus=Vector3(c.x,0,c.y)
		click(atlas,Vector2(65,18),MOUSE_BUTTON_LEFT)
		check(atlas.point(c.x,c.y).distance_to(atlas.size*.5)<.01,"recenter")
	for kind in 10:
		check(atlas.locate(kind,true)!="해당 건물 없음","upper story filter")
		var first:=atlas.waypoint
		var match_house:=Region.closest(first)
		check(match_house.kind==kind and Region.upstairs(match_house) and Region.door(match_house.id)==first,"door by type")
		atlas.locate(kind,true,true)
		check(first!=atlas.waypoint,"next match")
	atlas.queue_free()
	await process_frame
	print("atlas_test ", "PASS" if failed==0 else "FAIL")
	quit(int(failed>0))
