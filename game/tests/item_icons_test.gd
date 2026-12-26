extends SceneTree
## godot --headless --path game --fixed-fps 60 --script res://tests/item_icons_test.gd
const Icons := preload("res://assets/items/icons.gd")
const Kit := preload("res://src/neighborhood/inventory.gd")
const PanelUI := preload("res://src/ui/field_panel.gd")
const Outfit := preload("res://src/ui/wardrobe_panel.gd")
const Avatar := preload("res://src/character/civilian_model.tscn")
var failures := 0
var picked := ""


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		printerr("item_icons: ", detail)
		failures += 1


func _art(ids: Array) -> void:
	# 헤드리스에서는 렌더러 대신 PNG 원본으로 경계와 중복을 검사한다.
	var image := Image.new()
	var bytes := FileAccess.get_file_as_bytes("res://assets/items/sheet.png")
	_check(image.load_png_from_buffer(bytes) == OK, "원본 읽기")
	_check(image.get_size() == Vector2i(Icons.SHEET.get_size()), "가져온 크기")
	var hashes := {}
	for id: String in ids + ["parcel"]:
		var tile := Icons.picture(id)
		_check(tile == Icons.picture(id), id + " 캐시")
		_check(tile.atlas == Icons.SHEET and tile.get_size() == Vector2(256, 256), id + " 규격")
		var part := image.get_region(Rect2i(tile.region))
		var used := part.get_used_rect()
		_check(used.get_area() > 8000 and Rect2i(4, 4, 248, 248).encloses(used), id + " 여백 " + str(used))
		var digest := hash(part.get_data())
		_check(not hashes.has(digest), id + " 중복 " + str(hashes.get(digest, "")))
		hashes[digest] = id
	_check(Icons.picture("unknown") == Icons.picture("parcel"), "미등록 물품")
	_check(hashes.size() == Icons.ROWS.size() * Icons.ROWS[0].size(), "사용하지 않는 칸")


func _rows(panel: PanelUI, ids: Array) -> void:
	var index := 0
	for row in panel._body.get_children():
		if not row is PanelUI.Row or not row.visible:
			continue
		if index >= ids.size():
			_check(false, "목록 초과")
			break
		var id: String = ids[index]
		_check(row.picture == Icons.picture(id), id + " 목록 그림")
		_check(row.text == Kit.LABELS.get(id, PanelUI.SUPPLIES.get(id, "")), id + " 한국어 이름")
		var tip: Control = row._make_custom_tooltip(row.tooltip_text)
		_check(tip.get_child(0).texture == row.picture and row.tooltip_text.contains(row.text), id + " 설명 그림")
		tip.free()
		picked = ""
		if not row.disabled:
			row.pressed.emit()
		else:
			_check(id == "fist", id + " 비활성 상태")
			index += 1
			continue
		_check(picked == id, id + " 선택")
		index += 1
	_check(index == ids.size(), "항목 수 %d / %d" % [index, ids.size()])


func _pack_limit(panel: PanelUI) -> void:
	var stock := preload("res://src/baegun/stock.gd").new()
	var kit: Kit = stock.gear
	kit.bag = {"pack": 1, "ration": 24, "9mm": 1}
	kit.equip("pack")
	kit.equip("pack")
	_check(kit.worn.is_empty() and kit.bag.pack == 1, "한도 미만 해제")
	kit.equip("pack")
	kit.bag.ration += 1
	var before := kit.snapshot()
	panel.open_bag(kit, {})
	_check(panel._note.text.begins_with("14.012 /"), "탄 한 발까지 구분")
	_check(kit.removal_excess("pack") == 12, "배낭 해제 시 12g 초과")
	_check(stock.use(null, "pack", Vector3.ZERO).contains("12g") and before == kit.snapshot(), "거부 시 보존")
	var warned := false
	for row in panel._body.get_children():
		if row is PanelUI.Row and row.visible and row.text == Kit.LABELS.pack:
			warned = row.lit and row.get_child(0).text.contains("12g")
	_check(warned, "장비 행에 초과량 표시")
	stock.use(null, "drop_9mm", Vector3.ZERO)
	_check(stock.shelves.size() == 1 and stock.shelves.values()[0].bag == {"9mm": 1}, "내려놓은 탄 한 발")
	_check(kit.weight() == 14.0 and kit.removal_excess("pack") == 0, "한도 일치")
	stock.use(null, "pack", Vector3.ZERO)
	_check(kit.worn.is_empty() and kit.bag == {"pack": 1, "ration": 25}, "한도에서 해제")
	# 배낭까지 내려놓아도 한도를 넘는다면 거부하고 바닥에 복제하지 않는다.
	kit.bag = {"pack": 1, "ration": 28, "9mm": 1}
	kit.equip("pack")
	before = kit.snapshot()
	var msg := stock.use(null, "drop_pack", Vector3.ZERO)
	_check(msg.contains("12g") and kit.snapshot() == before and stock.shelves.size() == 1, "배낭 자체 무게를 뺀 초과량")
	kit = Kit.new()
	# 조끼와 탄입대는 같이 풀린다. 장전한 한 발도 무게에 들어간다.
	kit.bag = {"carrier_vest": 1, "pouches": 1, "pistol": 1, "ration": 18, "basic_gloves": 1}
	kit.equip("carrier_vest")
	kit.equip("pouches")
	kit.loaded.pistol = 1
	_check(kit.removal_excess("carrier_vest") == 12, "조끼에 딸린 탄입대와 장탄 계산")
	kit.drop("carrier_vest")
	_check(not kit.worn.has("pouches") and not kit.bag.has("carrier_vest"), "버리면 조끼 무게도 제외")


func _run() -> void:
	var kit := Kit.new()
	var ids := Kit.LABELS.keys()
	var stock := {}
	for id in PanelUI.SUPPLIES:
		stock[id] = 1
	_art(ids + stock.keys())
	ids.erase("fist")
	for id in ids:
		kit.bag[id] = 1
	var panel := PanelUI.new()
	root.add_child(panel)
	panel.selected.connect(func(id: String) -> void: picked = id)
	panel.open_bag(kit, stock)
	_rows(panel, ["fist"] + ids + stock.keys())
	panel.open_shelf(kit, "수납장", {"bag": kit.bag, "supplies": stock}, {}, false)
	_rows(panel, stock.keys() + ids)
	panel.open_shelf(kit, "보관함", {}, kit.bag, true)
	_rows(panel, ids)
	kit.bag = {"pistol": 1, "basic_shirt": 1}
	kit.equip("pistol")
	kit.equip("basic_shirt")
	_check(kit.weapon == "pistol" and kit.worn.get("top") == "basic_shirt", "착용 상태")
	panel.open_bag(kit, {})
	var equipped := ["pistol", "basic_shirt"]
	_rows(panel, equipped)
	_pack_limit(panel)
	panel.free()

	var model := Avatar.instantiate()
	root.add_child(model)
	var outfits := Outfit.new()
	root.add_child(outfits)
	outfits.setup(model.wardrobe)
	var seen := {}
	for preset in Outfit.SETS:
		model.wardrobe.wear_set(preset)
		for slot in outfits._rows:
			var id: String = model.wardrobe.worn.get(slot, "")
			var icon: Texture2D = outfits._rows[slot].icon
			_check(icon == (null if id.is_empty() else Icons.picture(id)), "착장 " + slot)
			if not id.is_empty():
				seen[id] = true
	for id in Kit.SLOT_OF:
		if not seen.has(id):
			_check(model.wardrobe.wear(id), "단품 착용 " + id)
			_check(outfits._rows[Kit.SLOT_OF[id]].icon == Icons.picture(id), "단품 아이콘 " + id)
			seen[id] = true
	_check(seen.size() == Kit.SLOT_OF.size(), "착장 세트")
	outfits.free()
	model.free()
	print("item_icons: ", "PASS" if failures == 0 else "FAIL", " 물품 ", ids.size() + stock.size(), "종, 맨손과 예비 그림")
	quit(0 if failures == 0 else 1)
