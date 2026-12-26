extends RefCounted
# Visual dressing for the five river bridges (X +-5.4, Z +-31). Only thin decals enter |x| < 4.5.
const STONE: Array[String] = ["8e8c84", "83857e", "968f82", "8c9091", "7b7972"]
const STEEL: Array[String] = ["66736f", "4c7278", "a0563a", "c3c0b2", "6b5a49"]
const BOARD: Array[String] = ["1f6b4a", "28558c", "6b4a2f", "a33a2c", "c2952c"]

static func decorate(road: Node3D, center: Vector3, index: int) -> void:
	var kind: int = posmod(index, 5)
	var stone: String = STONE[kind]
	var steel: String = STEEL[kind]
	_row(road, center, Vector3(0, .1, 0), Vector3(9, .012, .5), "5f5f5a", 5, 15.35) # Expansion joints above the piers.
	_row(road, center, Vector3(0, .11, 0), Vector3(9, .012, .12), "1a1b1c", 5, 15.35)
	_row(road, center, Vector3(0, -2, 0), Vector3(9.6, 4, 1.5), stone, 3, 15.35)
	_row(road, center, Vector3(4.97, .2, 0), Vector3(.86, .4, 15.2), stone, 4, 15.35) # Kerbs, gullies, rust runs under posts.
	_row(road, center, Vector3(4.4, .1, 5.4), Vector3(.17, .012, .6), "1a1b1c", 4, 15.35)
	_row(road, center, Vector3(4.533, .22, -2.2), Vector3(.014, .36, .12), "75462f", 4, 13.2)
	_row(road, center, Vector3(.14, .1, 0), Vector3(.1, .012, 14.6), "c2952c", 4, 15.35) # Double yellow centre, white edges.
	_row(road, center, Vector3(4.2, .1, 0), Vector3(.13, .012, 14.6 - .4 * kind), "b8b7ad", 4, 15.35)
	for i: int in 4: # One asphalt patch and one sealed crack per span, shuffled per bridge.
		var x: float = [-2.9, 1.3, 3.1, -1.2][(i + kind) % 4]
		var span: Vector3 = center + Vector3(x, .1, 15.35 * i - 23.025)
		road._paint(road._mesh, span + Vector3(-1.8 * x, .007, 1.6 * kind - 3.2), Vector3(1.7 + .4 * i, .012, 2.2 + .5 * kind), Color("2d2f31"))
		road._paint(road._mesh, span, Vector3(.05, .012, 5.2), Color("1a1b1c"))
		road._paint(road._mesh, span + Vector3(.5, 0, 1.2), Vector3(1, .012, .05), Color("1a1b1c"))
	_row(road, center, Vector3(5.3, -.4, 0), Vector3(.2, .8, 62), steel) # Edge girder, guard rails, amber reflectors.
	_row(road, center, Vector3(4.94, 1.04, 0), Vector3(.2, .12, 60), "a2a49d")
	_row(road, center, Vector3(4.94, .74, 0), Vector3(.1, .16, 60), "888b85")
	_row(road, center, Vector3(4.94, .72, 0), Vector3(.14, .68, .16), steel, 13, 4.4)
	_row(road, center, Vector3(4.855, .9, 0), Vector3(.03, .09, .08), "ffb23e", 5, 13.2, true)
	_row(road, center, Vector3(5.1, 3.2, 0), Vector3(.1, 5.6, .1), "888b85", 4, 14.0) # Street lights; outer ones carry a district board.
	_row(road, center, Vector3(4.84, 6, 0), Vector3(.62, .09, .2), "888b85", 4, 14.0)
	_row(road, center, Vector3(4.76, 5.94, 0), Vector3(.4, .04, .14), "ffb23e", 4, 14.0, true)
	_row(road, center, Vector3(4.86, 3.1, 0), Vector3(.6, 1.2, .05), BOARD[kind], 2, 42.16)
	_row(road, center, Vector3(4.86, 3.3, 0), Vector3(.44, .16, .02), "e4e2d6", 2, 42.23)
	_row(road, center, Vector3(4.97, .8, 0), Vector3(.86, 1.6, .9), stone, 2, 60.9) # Name pillars, beacons, hazard boards.
	_row(road, center, Vector3(4.528, 1.05, 0), Vector3(.03, .34, .6), "1a1b1c", 2, 60.9)
	_row(road, center, Vector3(4.97, 1.67, 0), Vector3(.16, .14, .16), "ffb23e", 2, 60.9, true)
	_row(road, center, Vector3(4.97, .96, 0), Vector3(.76, 1, .06), "d6a323", 2, 61.86)
	for i: int in 8: # Two black stripes of four steps each, falling towards the lane.
		_row(road, center, Vector3(4.67 + .08 * (i % 4) + .36 * (i >> 2), .585 + .25 * (i % 4), 0), Vector3(.16, .25, .03), "1a1b1c", 2, 61.95)
	match kind:
		0: # Riverside noise wall: louvres, tinted panes printed with an apartment skyline, one bay lost.
			_row(road, center, Vector3(5.32, 1.45, 0), Vector3(.14, 2.1, .16), steel, 9, 7.5)
			_row(road, center, Vector3(5.32, .85, 0), Vector3(.08, .9, 7.34), "8d978f", 8, 7.5)
			_row(road, center, Vector3(5.32, 1.85, -3.75), Vector3(.05, 1.1, 7.34), "7fa39d", 7, 7.5)
			for i: int in 7:
				_row(road, center, Vector3(5.289, 1.5 + .08 * (i % 4), 7.5 * i - 27.0 + .8 * (i % 3)), Vector3(.012, .4 + .16 * (i % 4), 2.8), "53736f")
		1: # Old steel truss frame: rusted tie, gusset plates, stepped end rakers.
			_row(road, center, Vector3(5.28, 3.5, 0), Vector3(.22, .3, 48.6), steel)
			_row(road, center, Vector3(5.28, 2.1, 0), Vector3(.1, .14, 48), "75462f")
			_row(road, center, Vector3(5.28, 1.9, 0), Vector3(.16, 3, .26), steel, 9, 6.0)
			_row(road, center, Vector3(5.28, 3.2, 0), Vector3(.2, .46, .8), "75462f", 9, 6.0)
			for i: int in 4:
				_row(road, center, Vector3(5.28, 3.1 - .77 * i, 0), Vector3(.18, .8, .78), steel, 2, 48.8 + 1.5 * i)
		2: # Oxide-red tied arch of stepped ribs, pale hangers, lanterns.
			for i: int in 21:
				var t: float = (i - 10) / 10.5
				var y: float = 6.5 - 6.0 * t * t
				_row(road, center, Vector3(5.28, y, 28.0 * t), Vector3(.22, .34 + 1.15 * absf(t), 2.68), steel)
				if i % 2 == 0 and absf(t) < .6:
					_row(road, center, Vector3(5.28, .2 + y * .5, 28.0 * t), Vector3(.08, y - .4, .08), "cfc6b0")
			_row(road, center, Vector3(5.28, 2.4, 0), Vector3(.18, .26, .18), "ffb23e", 3, 10.667, true)
		3: # Pale harp bridge: fins swell towards twin pylons with red aviation bands.
			for i: int in 21:
				var near: float = 1.0 - absf(absf(2.8 * i - 28.0) - 15.35) / 15.35
				_row(road, center, Vector3(5.28, 1.0 + 2.8 * near * near, 2.8 * i - 28.0), Vector3(.1, 1.2 + 5.6 * near * near, .22), "aeb5b6")
			_row(road, center, Vector3(5.28, 4.5, 0), Vector3(.22, 8.2, .9), steel, 2, 30.7)
			_row(road, center, Vector3(5.28, 7.9, 0), Vector3(.23, .6, .94), "a33a2c", 2, 30.7)
			_row(road, center, Vector3(5.28, 8.68, 0), Vector3(.14, .16, .14), "ffb23e", 2, 30.7, true)
		4: # Factory district: lagged steam main, yellow gas line, rusty flanges, banded vent stacks.
			_row(road, center, Vector3(5.28, 1.62, 0), Vector3(.2, .34, 60), "979a95")
			_row(road, center, Vector3(5.28, 2.06, 0), Vector3(.12, .14, 60), "c2952c")
			_row(road, center, Vector3(5.28, 1.35, 0), Vector3(.08, 1.9, .16), steel, 10, 6.0)
			_row(road, center, Vector3(5.28, 1.62, 2.2), Vector3(.22, .44, .12), "75462f", 10, 6.0)
			for i: int in 6:
				_row(road, center, Vector3(5.28, 1.0 + 1.2 * i, -12), Vector3(.22, 1.2, .24), "a33a2c" if i % 2 == 0 else "e4e2d6")
			_row(road, center, Vector3(5.28, 7.68, -12), Vector3(.14, .16, .14), "ffb23e", 1, 0.0, true)

static func _row(road: Node3D, center: Vector3, at: Vector3, size: Vector3, hex: String, count: int = 1, step: float = 0.0, lit: bool = false) -> void:
	for i: int in count: # Evenly spaced along Z around at.z; mirrored across the road unless at.x is 0.
		for side: float in ([1.0] if at.x == 0.0 else [-1.0, 1.0]):
			var spot: Vector3 = center + Vector3(at.x * side, at.y, at.z + step * (i - (count - 1) * .5))
			road._paint(road._lamps if lit else road._mesh, spot, size, Color(hex))
