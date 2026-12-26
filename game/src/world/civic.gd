extends RefCounted
## Rooftop landmarks for cities 0..9. Every cuboid stays inside X -5..5, Y 0..6, Z -4..4 around the roof centre.

static func dress(road: Node3D, base: Vector3, city: int) -> void:
	match city:
		0: # Market: brick clock tower, tiled skirt roof with lifted eaves, striped awnings over produce crates
			_put(road, road._mesh, base, Vector3(4.0, 1.8, 4.0), "b89f78 a5563b", 2, Vector3(0, 1.8, 0), Vector3(-1.4, 1.2, -1.4))
			_put(road, road._mesh, base + Vector3(0, 1.8, 0), Vector3(5.4, 0.3, 5.4), "2f8f78 2d3a44 41525e 2d3a44", 4, Vector3(0, 0.3, 0), Vector3(-0.8, 0, -0.8))
			_put(road, road._mesh, base + Vector3(-2.55, 2.0, -2.55), Vector3(0.5, 0.45, 0.5), "41525e", 2, Vector3(5.1, 0, 0), Vector3.ZERO, 2, Vector3(0, 0, 5.1))
			_put(road, road._lamps, base + Vector3(0, 3.15, 0), Vector3(1.5, 1.5, 3.2), "fff0b5", 2, Vector3.ZERO, Vector3(1.7, 0, -1.7))
			_put(road, road._mesh, base + Vector3(0, 3.85, 0), Vector3(0.14, 0.65, 3.36), "2b2420", 2, Vector3.ZERO, Vector3(3.22, 0, -3.22))
			_put(road, road._mesh, base + Vector3(0.2, 3.83, 0), Vector3(0.54, 0.14, 3.34), "2b2420", 2, Vector3(-0.2, 0, 0.2), Vector3(2.8, 0, -2.8))
			_put(road, road._mesh, base + Vector3(0, 4.8, 0), Vector3(3.0, 0.23, 3.0), "b23a2e 2d3a44 41525e 2d3a44 e6b84a", 5, Vector3(0, 0.23, 0), Vector3(-0.7, 0, -0.7))
			_put(road, road._mesh, base + Vector3(-3.2, 1.15, -2.75), Vector3(2.5, 0.18, 1.1), "d8433b f6ead0", 6, Vector3(0, 0, 1.1), Vector3.ZERO, 2, Vector3(6.4, 0, 0))
			_put(road, road._mesh, base + Vector3(-4.0, 0, -2.5), Vector3(1.9, 0.6, 0.9), "7db548 d63f2c f39a2d e9d8a6", 6, Vector3(0, 0, 1.0), Vector3.ZERO, 2, Vector3(8.0, 0, 0))
		1: # Industrial: turbine fan on a ribbed housing, glowing louvres, twin banded stacks, climbing duct
			_put(road, road._mesh, base + Vector3(1.9, 0, 0.9), Vector3(5.4, 1.3, 5.4), "6c757a 23292c e0a62c", 3, Vector3(0, 0.9, 0), Vector3(-2.1, -0.4, -2.1))
			_put(road, road._mesh, base + Vector3(-0.5, 1.3, 0.9), Vector3(0.14, 0.1, 5.2), "525b60", 13, Vector3(0.4, 0, 0))
			_put(road, road._mesh, base + Vector3(1.9, 1.8, 0.9), Vector3(4.8, 0.16, 0.8), "b4bec1", 2, Vector3.ZERO, Vector3(-4.0, 0.06, 4.0))
			_put(road, road._lamps, base + Vector3(0.1, 0.35, 3.6), Vector3(0.6, 0.6, 0.12), "ff8a2b", 5, Vector3(0.9, 0, 0))
			_put(road, road._mesh, base + Vector3(-3.9, 0, -2.7), Vector3(1.7, 0.9, 1.7), "c8452f ece5d8", 6, Vector3(0, 0.9, 0), Vector3(-0.1, 0, -0.1), 2, Vector3(2.0, 0, 0))
			_put(road, road._lamps, base + Vector3(-3.9, 5.4, -2.7), Vector3(0.7, 0.2, 0.7), "ff4a35", 2, Vector3(2.0, 0, 0))
			_put(road, road._mesh, base + Vector3(-1.15, 0, 1.4), Vector3(0.7, 1.0, 1.4), "8d979b 6b767b", 5, Vector3(-0.7, 0, 0), Vector3(0, 0.3, 0))
		2: # Medical: octagonal helipad with ring and H, edge lights, glazed stair tower, green cross
			_put(road, road._mesh, base + Vector3(1.2, 0, 0.1), Vector3(7.2, 0.7, 5.2), "5a6870", 2, Vector3.ZERO, Vector3(-2.0, 0, 2.0))
			_put(road, road._mesh, base + Vector3(1.2, 0.7, 0.1), Vector3(5.0, 0.06, 5.0), "f2f5f1 2f8068 f2f5f1", 3, Vector3(0, 0.06, 0), Vector3(-1.0, 0, -1.0))
			_put(road, road._mesh, base + Vector3(1.2, 0.88, -0.85), Vector3(1.2, 0.05, 1.1), "2f8068", 2, Vector3(0, 0, 1.9))
			_put(road, road._lamps, base + Vector3(-2.1, 0.7, -2.1), Vector3(0.24, 0.24, 0.24), "7dffc0 ffd45c", 5, Vector3(0, 0, 1.1), Vector3.ZERO, 2, Vector3(6.6, 0, 0))
			_put(road, road._lamps, base + Vector3(-1.0, 0.7, -3.2), Vector3(0.24, 0.24, 0.24), "7dffc0 ffd45c", 5, Vector3(1.1, 0, 0), Vector3.ZERO, 2, Vector3(0, 0, 6.6))
			_put(road, road._mesh, base + Vector3(-3.7, 0, -1.9), Vector3(2.3, 0.72, 3.6), "eef2f0 7cc4c8", 5, Vector3(0, 0.72, 0))
			_put(road, road._lamps, base + Vector3(-3.7, 3.6, -1.9), Vector3(0.7, 2.1, 0.7), "25d695")
			_put(road, road._lamps, base + Vector3(-3.7, 4.3, -1.9), Vector3(2.1, 0.7, 0.7), "25d695", 2, Vector3.ZERO, Vector3(-1.4, 0, 1.4))
		3: # Culinary: giant bibimbap pot with egg and steel chopsticks, striped cafe stall, takeaway cup, parasols
			_put(road, road._mesh, base + Vector3(-2.4, 0, 0.5), Vector3(2.0, 0.45, 2.0), "2e2a28 413a36", 4, Vector3(0, 0.45, 0), Vector3(0.8, 0, 0.8))
			_put(road, road._mesh, base + Vector3(-3.6, 1.8, -0.7), Vector3(1.2, 0.2, 1.2), "5f9e3c f2a43a d43a2c f7efe0 fff8ea 8a5a34 8fbf4f c9573a f2d98a", 3, Vector3(1.2, 0, 0), Vector3.ZERO, 3, Vector3(0, 0, 1.2))
			_put(road, road._mesh, base + Vector3(-2.4, 2.0, 0.5), Vector3(1.5, 0.1, 1.5), "fffaf0 ffb726", 2, Vector3(0, 0.1, 0), Vector3(-0.8, 0.1, -0.8))
			_put(road, road._mesh, base + Vector3(-1.2, 2.0, 1.1), Vector3(0.16, 0.16, 5.0), "cfd6d9", 2, Vector3(0.4, 0, 0))
			_put(road, road._mesh, base + Vector3(0.95, 0, -2.2), Vector3(0.7, 1.9, 2.8), "e8533f f7ecd5", 6, Vector3(0.7, 0, 0))
			_put(road, road._lamps, base + Vector3(0.95, 1.6, -0.75), Vector3(0.22, 0.22, 0.22), "ffd98a ff9d5c", 6, Vector3(0.7, 0, 0))
			_put(road, road._mesh, base + Vector3(2.7, 1.9, -2.2), Vector3(1.2, 0.56, 1.2), "f7f1e6 9a6a42 9a6a42 f7f1e6 2f2420", 5, Vector3(0, 0.55, 0), Vector3(0.12, 0, 0.12))
			_put(road, road._mesh, base + Vector3(1.6, 0, 2.0), Vector3(0.16, 1.5, 0.16), "7a5a3c 2f9e8f 7a5a3c f2b632", 2, Vector3(0, 1.5, 0), Vector3(1.8, -1.25, 1.8), 2, Vector3(2.2, 0, 0))
		4: # Civic: stepped podium, colonnade, ribbed tile roof, copper dome, corner lanterns, flags
			_put(road, road._mesh, base, Vector3(9.6, 0.3, 7.6), "cfc6b4 b9af9c", 3, Vector3(0, 0.3, 0), Vector3(-0.8, 0, -0.8))
			_put(road, road._mesh, base + Vector3(-3.5, 0.9, -2.5), Vector3(0.5, 1.9, 0.5), "f7f1e2", 6, Vector3(1.4, 0, 0), Vector3.ZERO, 3, Vector3(0, 0, 2.5))
			_put(road, road._mesh, base + Vector3(0, 2.8, 0), Vector3(8.0, 0.35, 6.0), "e8dec8 8f3b2e d8ccb2", 3, Vector3(0, 0.35, 0), Vector3(-1.3, 0, -1.3))
			_put(road, road._mesh, base + Vector3(-3.9, 3.15, 0), Vector3(0.2, 0.1, 6.2), "a8573f", 14, Vector3(0.6, 0, 0))
			_put(road, road._mesh, base + Vector3(0, 3.85, 0), Vector3(3.0, 0.42, 3.0), "3f8f86 57aaa0 3f8f86 57aaa0 f1c75b", 5, Vector3(0, 0.42, 0), Vector3(-0.68, 0, -0.68))
			_put(road, road._lamps, base + Vector3(-4.2, 0.6, -3.2), Vector3(0.4, 0.6, 0.4), "ffd98a", 2, Vector3(8.4, 0, 0), Vector3.ZERO, 2, Vector3(0, 0, 6.4))
			_put(road, road._mesh, base + Vector3(-3.6, 0.3, 3.6), Vector3(0.12, 3.9, 0.12), "cfd6d8 2f5fa8", 2, Vector3(0.56, 3.0, 0), Vector3(0.88, -3.0, -0.06), 2, Vector3(7.2, 0, 0))
		5: # Rural: ribbed vinyl greenhouse with grow lights, planted beds, water tower
			_put(road, road._mesh, base + Vector3(-2.2, 0, 0), Vector3(4.8, 0.75, 6.7), "9fd4c6 b9e4d8", 4, Vector3(0, 0.75, 0), Vector3(-1.1, 0, 0))
			_put(road, road._mesh, base + Vector3(-2.2, 0, -3.4), Vector3(5.0, 0.82, 0.2), "f5faf7", 4, Vector3(0, 0.75, 0), Vector3(-1.1, 0, 0), 5, Vector3(0, 0, 1.7))
			_put(road, road._lamps, base + Vector3(-2.2, 3.0, -2.55), Vector3(0.6, 0.12, 1.2), "ff9ad5", 4, Vector3(0, 0, 1.7))
			_put(road, road._mesh, base + Vector3(1.2, 0, 0), Vector3(0.8, 0.18, 7.4), "6b4a30", 4, Vector3(1.0, 0, 0))
			_put(road, road._mesh, base + Vector3(1.2, 0.18, -3.3), Vector3(0.55, 0.4, 0.6), "5fa03a 86c552 5fa03a d8402f", 4, Vector3(1.0, 0, 0), Vector3.ZERO, 8, Vector3(0, 0, 0.95))
			_put(road, road._mesh, base + Vector3(3.6, 0, -2.6), Vector3(1.2, 2.6, 1.2), "8b6b47 3f86bf", 2, Vector3(0, 2.6, 0), Vector3(0.8, -1.0, 0.8))
			_put(road, road._mesh, base + Vector3(3.6, 4.2, -2.6), Vector3(2.3, 0.3, 2.3), "c8553a a8432c", 4, Vector3(0, 0.3, 0), Vector3(-0.6, 0, -0.6))
		6: # Pharmaceutical: racked test tubes with glowing reagents, two-tone capsule on a cradle, tablets
			_put(road, road._mesh, base + Vector3(0, 0, -2.6), Vector3(9.2, 0.3, 1.5), "7b8a96", 2, Vector3(0, 1.5, 0))
			_put(road, road._mesh, base + Vector3(-3.6, 0, -2.6), Vector3(1.0, 2.6, 1.0), "cfe6ee", 5, Vector3(1.8, 0, 0), Vector3(0, 0.45, 0))
			_put(road, road._lamps, base + Vector3(-3.6, 2.6, -2.6), Vector3(0.7, 0.5, 0.7), "42e8c8 ff6fae ffd24a 7aa8ff a6f05a", 5, Vector3(1.8, 0.45, 0))
			_put(road, road._mesh, base + Vector3(-1.2, 0.6, 1.7), Vector3(2.4, 2.0, 1.3), "e2483d e2483d f5f3ee f5f3ee", 2, Vector3(0, 0.35, 0), Vector3(0, -0.7, 0.7), 2, Vector3(2.4, 0, 0))
			_put(road, road._mesh, base + Vector3(-2.6, 1.0, 1.7), Vector3(0.4, 1.2, 1.2), "e2483d f5f3ee", 2, Vector3(5.2, 0, 0))
			_put(road, road._mesh, base + Vector3(-1.5, 0, 1.7), Vector3(0.6, 1.0, 2.4), "566470", 2, Vector3(3.0, 0, 0))
			_put(road, road._mesh, base + Vector3(-4.0, 0, 0.6), Vector3(1.1, 0.4, 1.1), "7fd6c2 f5f3ee", 3, Vector3(0, 0, 1.3), Vector3.ZERO, 2, Vector3(8.0, 0, 0))
		7: # Garment: giant sewing machine feeding striped cloth, row of wound thread bobbins
			_put(road, road._mesh, base + Vector3(0.1, 0, 1.6), Vector3(7.6, 0.6, 2.8), "5a3d2b 2f6a83", 2, Vector3(0, 2.2, 0), Vector3(-3.6, 0.4, -1.6))
			_put(road, road._mesh, base + Vector3(-2.3, 1.3, 1.6), Vector3(1.2, 2.0, 1.4), "27566b", 2, Vector3(4.9, -0.7, 0), Vector3(0.2, 0.7, 0))
			_put(road, road._mesh, base + Vector3(3.5, 1.9, 1.6), Vector3(0.4, 1.7, 1.7), "d9b45a")
			_put(road, road._mesh, base + Vector3(-2.3, 0.6, -0.6), Vector3(2.2, 0.08, 0.6), "e0567a f7d9e0", 8, Vector3(0, 0, 0.6))
			_put(road, road._lamps, base + Vector3(-2.3, 1.9, 2.34), Vector3(0.7, 0.25, 0.12), "fff3c4 dff4ff", 2, Vector3(0, -1.2, 0.06), Vector3(-0.56, 0.95, 0.02))
			_put(road, road._mesh, base + Vector3(-3.6, 0.3, -2.6), Vector3(1.6, 0.3, 1.6), "d8433b f2b632 2f9fa8 8a4fa3 b23128 cf9620 257f87 6f3d86", 4, Vector3(2.4, 0, 0), Vector3.ZERO, 6, Vector3(0, 0.3, 0))
			_put(road, road._mesh, base + Vector3(-3.6, 0, -2.6), Vector3(1.9, 0.3, 1.9), "c99a62", 2, Vector3(0, 2.1, 0), Vector3(-0.9, 0.4, -0.9), 4, Vector3(2.4, 0, 0))
		8: # Auto service: car on a hydraulic lift, tyre stack, upright spanner, hazard-striped apron
			_put(road, road._mesh, base + Vector3(-4.4, 0, 3.5), Vector3(0.8, 0.08, 0.7), "f5c518 26272b", 12, Vector3(0.8, 0, 0))
			_put(road, road._mesh, base + Vector3(0.4, 0, 0.2), Vector3(1.0, 1.5, 1.0), "2f6fb0 8a9298", 2, Vector3(0, 1.5, 0), Vector3(3.4, -1.08, 0.6))
			_put(road, road._mesh, base + Vector3(0.4, 1.9, 0.2), Vector3(5.0, 0.8, 2.3), "d8342b 1f2a33 d8342b", 3, Vector3(-0.2, 0.6, 0), Vector3(-1.2, -0.2, -0.2))
			_put(road, road._mesh, base + Vector3(-1.2, 1.5, -0.85), Vector3(0.95, 0.95, 0.4), "1b1b1d", 2, Vector3(3.2, 0, 0), Vector3.ZERO, 2, Vector3(0, 0, 2.1))
			_put(road, road._lamps, base + Vector3(2.8, 2.4, -0.5), Vector3(0.3, 0.35, 0.5), "fff2b0", 2, Vector3(0, 0, 1.4))
			_put(road, road._mesh, base + Vector3(-4.0, 0, -2.6), Vector3(1.6, 0.42, 1.6), "232326 9aa3a8 38383d 9aa3a8", 2, Vector3.ZERO, Vector3(-0.9, 0.05, -0.9), 5, Vector3(0, 0.42, 0))
			_put(road, road._mesh, base + Vector3(4.1, 0, -2.9), Vector3(0.5, 3.6, 0.5), "c3ccd1", 2, Vector3(0, 3.6, 0), Vector3(1.1, -3.0, 0))
			_put(road, road._mesh, base + Vector3(3.55, 4.2, -2.9), Vector3(0.5, 1.0, 0.5), "c3ccd1", 2, Vector3(1.1, 0, 0))
		9: # Warehouse: corrugated container stacks under a travelling gantry crane with beacons
			_put(road, road._mesh, base + Vector3(-2.7, 0, -2.1), Vector3(0.6, 1.5, 1.8), "c4472f 2f6f9f d9a02b a93a25 275c85 b98520", 3, Vector3(0, 0, 2.1), Vector3.ZERO, 10, Vector3(0.6, 0, 0))
			_put(road, road._mesh, base + Vector3(-2.1, 1.5, -2.1), Vector3(0.6, 1.5, 1.8), "4f8f5a e7e2d6 3f7648 cbc5b6", 2, Vector3(0, 0, 2.1), Vector3.ZERO, 8, Vector3(0.6, 0, 0))
			_put(road, road._mesh, base + Vector3(-4.5, 0, -3.4), Vector3(0.45, 4.6, 0.45), "f0b21c", 2, Vector3(9.0, 0, 0), Vector3.ZERO, 2, Vector3(0, 0, 6.8))
			_put(road, road._mesh, base + Vector3(0, 4.6, -3.4), Vector3(9.6, 0.45, 0.55), "d99a10", 2, Vector3(0, 0, 6.8))
			_put(road, road._mesh, base + Vector3(0.9, 3.4, 0), Vector3(3.0, 0.3, 1.4), "d8433b f0b21c", 2, Vector3(0, 1.65, 0), Vector3(-2.0, 0.25, 6.0))
			_put(road, road._mesh, base + Vector3(0.6, 3.7, 0), Vector3(0.1, 1.35, 0.1), "1d2327", 2, Vector3(0.6, 0, 0))
			_put(road, road._lamps, base + Vector3(-4.5, 5.05, -3.4), Vector3(0.3, 0.3, 0.3), "ffb02e", 2, Vector3(9.0, 0, 0), Vector3.ZERO, 2, Vector3(0, 0, 6.8))

## Stamps count x rows cuboids. foot: bottom centre of the first; step/lane: offset per item/row; grow: size change per item; hexes: cycled colours.
static func _put(road: Node3D, layer: Variant, foot: Vector3, size: Vector3, hexes: String, count: int = 1,
		step: Vector3 = Vector3.ZERO, grow: Vector3 = Vector3.ZERO, rows: int = 1, lane: Vector3 = Vector3.ZERO) -> void:
	var palette: PackedStringArray = hexes.split(" ")
	for row: int in rows:
		for i: int in count:
			var part: Vector3 = size + grow * i
			road._paint(layer, foot + step * i + lane * row + Vector3(0, part.y * 0.5, 0), part, Color(palette[(row * count + i) % palette.size()]))
