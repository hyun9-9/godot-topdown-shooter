extends RefCounted
## 참가자의 실제 사망 지점에 배낭과 물자를 둔다. 같은 장소의 유품은 기존 물건에 합친다.
const Inventory:=preload("res://src/neighborhood/inventory.gd")
const Region:=preload("res://src/world/region.gd")
const GOODS:=["food","water","parts","bandage"]

static func leave(world,at:Vector3,gear,life:Dictionary)->void:
	var row:Dictionary=world.remains.get(at,{"bag":{},"goods":{}})
	for item:String in gear.bag:
		row.bag[item]=row.bag.get(item,0)+gear.bag[item]
	for gun:String in gear.loaded:
		if gear.loaded[gun]>0:
			var ammo:String=Inventory.GUNS[gun].ammo
			row.bag[ammo]=row.bag.get(ammo,0)+gear.loaded[gun]
	for key:String in GOODS:
		if life.get(key,0)>0:row.goods[key]=row.goods.get(key,0)+life[key]
	if not row.bag.is_empty() or not row.goods.is_empty():world.remains[at]=row

static func recover(world,at:Vector3,gear,life:Dictionary)->String:
	if not world.remains.has(at):return ""
	var row:Dictionary=world.remains[at]
	var parts:=PackedStringArray()
	for item:String in row.goods:
		life[item]+=row.goods[item]
		parts.append("%s +%d"%[Region.DISPLAY[item],row.goods[item]])
	row.goods.clear()
	if not row.bag.is_empty():parts.append(gear._pick(row.bag))
	if row.bag.is_empty():world.remains.erase(at)
	return "  ".join(parts)

static func nearby(rows:Dictionary,where:Vector3)->Dictionary:
	var found:={}
	for at:Vector3 in rows:
		if at.distance_squared_to(where)<256.0:found[at]=rows[at]
	return found

static func valid(rows:Variant)->bool:
	if not rows is Dictionary:return false
	for pos in rows:
		if not pos is Vector3 or not pos.is_finite() or (pos.length()>330 and not Region.valid(pos)):return false
		var row:Variant=rows[pos]
		if not row is Dictionary or not row.get("bag") is Dictionary or not row.get("goods") is Dictionary:return false
		for group:String in ["bag","goods"]:
			for item in row[group]:
				if not item is String or not (Inventory.GRAMS.has(item) if group=="bag" else item in GOODS):return false
				if not row[group][item] is int or row[group][item]<1 or row[group][item]>1000000:return false
	return true
