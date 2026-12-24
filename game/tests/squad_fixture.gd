extends "res://src/neighborhood/block.gd"
## 수색과 밀치기 단위 검사의 고정 배치. 본편의 계단 이동은 walkthrough_test에서 확인한다.


func _ready() -> void:
	save_path = "user://stairs_103_practice.save"
	super()
	district = District.new()
	district.start(103)
	district.relations["구청"] = "흡수"
	district.people[0].alive = true
	district.advance(District.PERIOD + 2 * District.FLOOR_SECONDS, false, false)
	district.search(2)
	district.rooms[2].open = true
	show_floor(3, DOWN + Vector3.BACK * 0.98)
