extends RefCounted
## tools/item_icons/build.mjs도 같은 순서로 원화를 배치한다. 물품 ID는 저장·통신과 같다.
const SHEET := preload("res://assets/items/sheet.png")
const CELL := 256
const ROWS := [
	["fist", "pipe", "knife", "pistol", "rifle", "grenade", "9mm", "556", "parts"],
	["basic_shirt", "basic_pants", "basic_boots", "basic_gloves", "uniform_jacket", "cargo_trousers", "boots", "gloves", "belt"],
	["carrier_vest", "pouches", "pack", "helmet", "disinfectant", "painkiller", "splint", "medkit", "medicine"],
	["bandage", "gauze", "surgical_tape", "field_dressing", "rehydration", "cold_pack", "pain_patch", "alcohol_swab", "saline"],
	["food", "cup_ramen", "instant_rice", "tuna_can", "seaweed", "choco_pie", "hardtack", "ration", "field_stew"],
	["water", "barley_tea", "soy_milk", "misugaru", "red_ginseng", "coffee_mix", "plum_juice", "canteen", "water_tablet"],
	["porridge", "peach", "dried_squid", "heat_pad", "foil_blanket", "thick_socks", "butane", "scarf", "work_rag"],
	["wet_wipes", "soap", "towel", "wash_kit", "batteries", "power_strip", "extension", "field_wire", "parcel"],
]
static var _tiles: Dictionary[String, AtlasTexture] = {}


static func _prepare() -> void:
	if not _tiles.is_empty():
		return
	for y in ROWS.size():
		for x in ROWS[y].size():
			var tile := AtlasTexture.new()
			tile.atlas = SHEET
			tile.region = Rect2(x * CELL, y * CELL, CELL, CELL)
			tile.filter_clip = true
			_tiles[ROWS[y][x]] = tile


static func has_picture(id: String) -> bool:
	_prepare()
	return _tiles.has(id)


static func picture(id: String) -> AtlasTexture:
	_prepare()
	return _tiles.get(id, _tiles.parcel)
