extends SceneTree
## godot --headless --path game --script res://tests/campaign_test.gd

const Campaign := preload("res://src/neighborhood/campaign.gd")
var failures := 0


func _initialize() -> void:
	_test_growth()
	_test_two_players()
	_test_death()
	_test_absorb_and_defence()
	_test_resistance()
	_test_save()
	_test_long_run()
	print("campaign_test: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(mini(failures, 1))


func _check(passed: bool, label: String) -> void:
	if not passed:
		failures += 1
		printerr("FAIL: " + label)


func _bag() -> Dictionary:
	return {"food": 20, "water": 20, "bandage": 20, "parts": 20}


func _test_growth() -> void:
	var game := Campaign.new()
	var bag := _bag()
	for zone in game.zones.size():
		_check(game.choices(1,zone).size() <= 9, "at most nine visible actions")
	game.register(1, 0)
	var before := game.snapshot()
	for action: String in Campaign.ACTIONS:
		game.command(1, action, 0, {})
	game.command(101, "found", 0, bag)
	game.command(1, "found", 99, bag)
	_check(game.snapshot() == before, "refused commands change nothing")
	game.command(1, "found", 0, bag)
	_check(game.zones[0].owner == 3 and bag.food == 18, "founding claims 103 and spends food")
	game.command(1, "claim", 2, bag)
	_check(game.zones[2].owner == -1 and bag.parts == 20, "expansion needs members")
	game.command(1, "recruit", 0, bag)
	_check(game.orgs[3].members == 6, "civic and 103 recruit bonuses")
	game.command(1, "claim", 2, bag)
	_check(game.zones[2].owner == 3 and bag.parts == 19, "claims farmland")
	game.command(1, "recruit", 0, bag)
	game.command(1, "recruit", 0, bag)
	game.command(1, "attack", 3, bag)
	_check(game.zones[3].owner == 3 and bag.bandage == 19, "captures the tower")
	game.command(1, "attack", 4, bag)
	_check(game.zones[4].owner == 1 and bag.bandage == 19, "one sortie per wave")
	_check(not game.report(1, 3).is_empty(), "report has text")


func _test_two_players() -> void:
	var game := Campaign.new()
	var bag := _bag()
	var other := _bag()
	game.register(1, 1)
	game.register(2, 2)
	game.command(1, "found", 0, bag)
	game.command(2, "found", 5, other)
	game.command(1, "truce", 5, bag)
	_check(game.truces.is_empty() and game.offers.size() == 1, "a player must answer an offer")
	game.command(2, "truce", 5, other)
	_check(game.truces.size() == 1 and game.offers.is_empty(), "offer accepted at home")
	game.command(1, "attack", 5, bag)
	_check(game.zones[5].owner == 4 and bag.bandage == 19, "truce blocks attacks")
	for index in Campaign.TRUCE_WAVES:
		game.wave()
	_check(game.truces.is_empty(), "truce expires")


func _test_death() -> void:
	var game := Campaign.new()
	var bag := _bag()
	game.register(1, 0)
	game.command(1, "found", 0, bag)
	game.death(1)
	_check(game.orgs[3].leader == 0 and game.orgs[3].generation == 2, "an NPC succeeds")
	_check(game.players[0].org == -1 and game.zones[0].owner == 3, "organisation outlives its founder")
	var before := game.snapshot()
	game.death(1)
	_check(game.snapshot() == before, "death is idempotent")
	game.command(1, "join", 0, bag)
	game.command(1, "found", 0, bag)
	_check(game.orgs[3].leader == 0, "election needs merit")
	game.command(1, "recruit", 0, bag)
	game.command(1, "found", 0, bag)
	_check(game.orgs[3].leader == 1, "a returning player can be elected")


func _test_absorb_and_defence() -> void:
	var game := Campaign.new()
	var bag := _bag()
	game.register(1, 0)
	game.command(1, "found", 0, bag)
	game.orgs[3].members = 12
	game.command(1, "absorb", 4, bag)
	_check(game.orgs[1].members == 0 and game.zones[4].owner == 3, "absorbs a weaker faction")
	var whole := Campaign.new()
	var broken := Campaign.new()
	broken._collapse(0)
	_check(broken.wave() < whole.wave(), "losing the military weakens outside defence")


func _test_resistance() -> void:
	var game := Campaign.new()
	game.register(1, 1)
	game.command(1, "found", 0, _bag())
	game.zones[0].unrest = Campaign.MAX_UNREST
	game.wave()
	_check(game.zones[0].owner != 3, "angry residents expel the owner")
	for index in 3:
		game.wave()
	_check(game.orgs[3].members == 0 and game.players[0].org == -1, "a landless organisation disappears")


func _test_save() -> void:
	var game := Campaign.new()
	game.register(2, 1)
	game.command(2, "found", 6, _bag())
	game.wave()
	var saved := game.snapshot()
	var copy := Campaign.new()
	_check(copy.restore(saved) and copy.snapshot() == saved, "save round trip")
	var damaged := saved.duplicate(true)
	damaged.zones[0].owner = 8
	_check(not copy.restore(damaged) and copy.snapshot() == saved, "rejects a dead owner untouched")
	_check(not copy.restore({"version": 1}), "rejects missing fields")
	_check(copy.restore({}) and copy.snapshot() == Campaign.new().snapshot(), "empty save is a fresh game")


func _test_long_run() -> void:
	var game := Campaign.new()
	for id in range(1, 5):
		game.register(id, id % 3)
		game.command(id, "found", [0, 2, 5, 6][id - 1], _bag())
	for turn in 400:
		var shield := game.wave()
		if turn % 50 == 0:
			game.death(1 + floori(turn / 50.0) % 4)
		var alive := 0
		for org in game.orgs:
			alive += int(org.members > 0)
		var saved := game.snapshot()
		if shield < -1 or shield > 2 or alive == 0 or not Campaign.new().restore(saved):
			_check(false, "long run broke at wave %d" % turn)
			return
