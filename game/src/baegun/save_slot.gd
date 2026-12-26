extends RefCounted
## 검증이 끝날 때까지 현재 세계, 주 저장과 백업을 바꾸지 않는다.
const Stock := preload("res://src/baegun/stock.gd")
const CityLife := preload("res://src/baegun/city_life.gd")
const Community := preload("res://src/baegun/community.gd")
const Session := preload("res://src/baegun/session.gd")


static func write(path:String,state:Dictionary,relief,sites:Array) -> bool:
	var target:=ProjectSettings.globalize_path(path)
	var temp:=target+".tmp"
	var file:=FileAccess.open(temp,FileAccess.WRITE)
	if not file:return false
	var ok:=file.store_var(state)
	file.flush()
	ok=ok and file.get_error()==OK
	file.close()
	if not ok or read(temp,relief,sites).is_empty():return false
	# 손상된 주 기록은 이전의 정상 백업을 밀어내지 않는다.
	if FileAccess.file_exists(target) and not read(target,relief,sites).is_empty():
		var backup:=target+".bak"
		if DirAccess.copy_absolute(target,backup+".tmp")!=OK:return false
		if DirAccess.rename_absolute(backup+".tmp",backup)!=OK:return false
	return DirAccess.rename_absolute(temp,target)==OK


static func record(path:String) -> Dictionary:
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file or file.get_length()<8:return {}
	# store_var가 쓴 단일 레코드인지 확인한 다음에만 디코딩한다.
	if file.get_32()!=file.get_length()-4:return {}
	file.seek(0)
	var data:Variant=file.get_var(false)
	file.close()
	if not data is Dictionary or not data.get("format") is int or not data.format in [1,2,3]:return {}
	return data


static func read(path:String,relief,sites:Array) -> Dictionary:
	var data:=record(path)
	if data.is_empty():return {}
	for key_name in ["doors","shelves","drops","guards","kit","life"]:
		if not data.get(key_name) is Dictionary:return {}
	if data.has("survivor") and not preload("res://src/baegun/survivor.gd").valid(data.survivor):return {}
	var next := Stock.new()
	if not data.get("at") is Vector3 or not data.at.is_finite() or not relief.contains(Vector2(data.at.x,data.at.z)):return {}
	if not data.get("people") is Array or data.people.is_empty() or not next.gear.restore(data.kit):return {}
	if not Stock.valid_life(data.life) or data.life.id!=data.people.size():return {}
	for index in data.people.size():
		var person:Variant=data.people[index]
		if not next.district._fits(person,Stock.District.SHAPES.person) or person.owner!=index+1:return {}
	for key in data.doors:
		if typeof(key) not in [TYPE_STRING,TYPE_STRING_NAME] or not data.doors[key] is bool or not data.doors[key]:return {}
	for key in data.shelves:
		# 점 표기법으로 채운 보관함은 StringName, 주소로 만든 보관함은 String이다.
		if typeof(key) not in [TYPE_STRING,TYPE_STRING_NAME]:return {}
		var item:Variant=data.shelves[key]
		if not item is Dictionary or not item.get("bag") is Dictionary or not item.get("supplies") is Dictionary:return {}
		for key_name in item.bag:
			if not Stock.Kit.GRAMS.has(key_name) or not item.bag[key_name] is int or item.bag[key_name]<=0:return {}
		for key_name in item.supplies:
			if not key_name in Stock.FOOD or not item.supplies[key_name] is int or item.supplies[key_name]<=0:return {}
	for id in data.drops:
		if not data.shelves.has(id) or not data.drops[id] is Dictionary:return {}
		if not data.drops[id].get("point") is Vector3 or not data.drops[id].point.is_finite():return {}
		if not data.drops[id].get("kind") in ["body","drop"]:return {}
	for key_name in ["clock","health","pain","stamina","limp","limp_side","recovery_wait"]:
		if not data.get(key_name) is float or not is_finite(data[key_name]):return {}
	if data.clock<0 or absf(data.at.y)>1000. or absf(data.limp_side)>1.:return {}
	for gauge in ["limp","pain","stamina","recovery_wait"]:
		if data[gauge]<0 or data[gauge]>1.:return {}
	if data.health<0 or data.health>100 or data.life.dead!=(data.health==0) or not data.get("exhausted") is bool:return {}
	for record in data.guards.values():
		if not record is Dictionary or not record.get("offset") is Vector3 or not record.offset.is_finite():return {}
		if not record.get("health") is Dictionary or not preload("res://src/combat/trauma.gd").new().restore(record.health):return {}
	var social:=Community.new()
	social.setup(sites,0)
	if data.format==3:
		if not CityLife.valid(data.get("citylife")):return {}
		for id in data.citylife.works:
			var row:Dictionary=data.citylife.works[id]
			if row.has("broken") and not data.doors.has(id):return {}
			if (row.has("lock") or row.has("board")) and data.doors.has(id):return {}
	if data.format>=2:
		if not data.get("society") is Dictionary or not social.restore(data.society):return {}
		if not Session.valid(data.get("visitors")):return {}
	else:
		social.seed=hash(data.at)
		social.arrive(1,0)
		if data.life.dead:social.death(1)
	var companions:Variant=data.get("companions",{})
	if not companions is Dictionary or companions.size()>social.kin.records.size():return {}
	for id in companions:
		var mark:Variant=companions[id]
		if not id is int or not social.kin.records.has(id) or not mark is Dictionary:return {}
		if not mark.get("at") is Vector3 or not mark.at.is_finite() or not mark.get("follow") is bool:return {}
		if absf(mark.at.y)>4000. or not Community.BOUNDS.has_point(Vector2(mark.at.x,mark.at.z)):return {}
	next.district.life=data.life
	next.district.people.assign(data.people)
	next.district.clock=data.clock
	next.shelves=data.shelves
	next.drops=data.drops
	return {"data":data,"stock":next,"community":social}
