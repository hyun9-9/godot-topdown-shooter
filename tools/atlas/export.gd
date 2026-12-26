extends SceneTree
## 저장소 루트에서 godot --headless --path game --script ../tools/atlas/export.gd
const Region := preload("res://src/world/region.gd")

func _initialize() -> void:
	var towns := []
	for city in Region.NAMES.size():
		var center := Region.center(city)
		var lots := []
		for index in 400:
			var house := Region.lookup(city*400+index)
			if house.is_empty(): continue
			lots.append([house.at.x,house.at.y,house.kind,index+1,int(Region.upstairs(house))])
		towns.append({"x":center.x,"y":center.y,"name":Region.NAMES[city],"title":Region.PROFILE[city],"lots":lots,"roads":Region.Geography.grid(city),"style":Region.Geography.STYLES[city]})
	var villages:=[]
	var routes:=Region.South.paths()
	for index in 15:
		var x:=Region.center(index%5).x
		villages.append({"name":Region.South.VILLAGES[index],"x":x,"y":roundi(Region.South.lane(index/5,x)),
			"lots":[],"title":["농경지","산림길","고갯길"][index/5],"style":Region.KINDS[Region.South.JOBS[index]],"line":routes[index/5].slice((index%5)*34,(index%5)*34+36)})
	for code in range(Region.South.START,Region.COUNT,2):
		var h:=Region.lookup(code)
		if not h.is_empty():
			villages[h.village].lots.append([h.at.x,h.at.y,h.kind,Region.number(h),int(Region.upstairs(h))])
	var data := JSON.stringify({"cities":towns,"villages":villages,"trails":routes,"kinds":Region.KINDS,"river":Region.Geography.banks(),"route":Region.Geography.riverside_path(),"bridges":Region.Geography.BRIDGES,"loft":Region.UP_LABELS})
	var root_path := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var template := FileAccess.get_file_as_string(root_path.path_join("tools/atlas/map.html.in")).replace("\r\n","\n")
	if not template.contains("ATLAS_DATA"):
		push_error("지도 원본을 열 수 없다.")
		quit(1)
		return
	var path:=root_path.path_join("docs/art/atlas.html")
	var html:=template.replace("ATLAS_DATA",data)
	if "--check" in OS.get_cmdline_user_args():
		if html!=FileAccess.get_file_as_string(path).replace("\r\n","\n"):
			push_error("지도를 다시 내보내야 한다.")
			quit(1)
			return
		var doors:=[]
		for code in Region.COUNT:
			var h:=Region.lookup(code)
			if h.is_empty():continue
			var at:=Region.door(code)
			var town:int=Region.NAMES.size()+h.village if h.has("village") else h.city
			doors.append([town,Region.number(h),h.kind,at.x,roundi(at.y),at.y<h.at.y,Region.upstairs(h)])
		print("DOORS ",JSON.stringify(doors))
		quit()
		return
	var file := FileAccess.open(path,FileAccess.WRITE)
	if not file:
		push_error("지도 파일을 쓸 수 없다.")
		quit(1)
		return
	file.store_string(html)
	file.close()
	quit()
