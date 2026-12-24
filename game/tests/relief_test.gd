extends SceneTree
## 상가의 부품, 공동 비축, 피난민과 계단 위 유품이 저장 경계를 넘는지 확인한다.
const World := preload("res://src/neighborhood/district.gd")
var failed := 0


func check(value: bool, action: String) -> void:
	if not value:
		printerr("relief_test: FAIL ", action)
		failed += 1


func _initialize() -> void:
	var world := World.new()
	world.start(103)
	var shops := world.stocks.duplicate()
	for i in 3:
		world.salvage(i)
		world.salvage(i)
		check(
			world.life.parts == i + 1 and world.parts_due[i] == 300.0 and world.stocks == shops,
			"independent shop cooldown"
		)
	world.fortify()
	check(world.life.parts == 3, "no charge at full strength")
	world.integrity = 2
	world.fortify()
	check(world.life.parts == 2 and world.integrity == 3, "repair")
	world.die(World.ARCADE, Vector3(11, 0, -2))
	world.rebirth()
	var remains := world.snapshot()
	check(world.restore(remains) and world.life.parts == 0 and world.bodies[0].parts == 2, "new resident")
	for i in 2:
		world.recover(world.bodies[0])
	check(world.life.parts == 2 and not World.has_loot(world.bodies[0]), "single recovery")
	world.family_note()
	world.search(1)
	world.organize()
	world.negotiate("방위대", true)
	world.negotiate("구청", true)
	var control := World.new()
	check(control.restore(world.snapshot()), "comparison")
	var stock: int = world.party.stock
	world.rebuild("방위대")
	check(world.life.parts == 0 and world.party.stock == stock - 1 and world.relations["방위대"] == "복속", "rebuild")
	control.advance(World.PERIOD, false, false)
	world.advance(World.PERIOD, false, false)
	check(control.integrity < world.integrity and not control.arrivals.available(control), "raided district")
	check(world.arrivals.available(world), "visitor")
	world.search(2)
	var count: int = world.party.members
	world.arrivals.help(world)
	check(world.party.members == count + 1 and world.arrivals.settled == 1, "resettled")
	var state := world.snapshot()
	check(world.restore(state), "valid state")
	world.arrivals.help(world)
	check(world.snapshot() == state, "no duplicate trade")
	for key in ["life", "parts_due", "arrivals"]:
		var invalid := state.duplicate(true)
		match key:
			"life":
				invalid.life.parts = -1
			"parts_due":
				invalid.parts_due[1] = INF
			"arrivals":
				invalid.arrivals.pending = 99
		check(not world.restore(invalid) and world.snapshot() == state, "atomic invalid " + key)
	state.erase("parts_due")
	state.erase("arrivals")
	state.life.erase("parts")
	state.bodies[0].erase("parts")
	check(world.restore(state) and world.life.parts == 0 and world.bodies[0].parts == 0, "old saves")
	world.salvage(0)
	world.die(2, Vector3(-5.1, 1.59, -3.51))
	check(world.restore(world.snapshot()) and world.bodies.back().parts == 1, "stair landing")
	print("relief_test: ", "PASS" if failed == 0 else "FAIL")
	quit(int(failed > 0))
