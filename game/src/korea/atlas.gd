extends RefCounted
## EPSG:5179 기준점 (700000, 2100000)에서 동쪽과 남쪽으로 잰 미터.
## 경계에서는 전역 좌표의 소수점 손실을 피하도록 셀 내부 좌표로 메시를 만든다.

const DIR := "res://data/korea/"
const SIZE := 256
const STRIDE := 4096
const BAND := 128 * STRIDE
const MARGIN := 90
const MAP_START := Vector2(18000, 0)
const MAP_SIZE := Vector2(702000, 672000)

var cities: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "cities.json"))
var links: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "links.json"))
var _indexes := {}
var _cache := {}


static func key_of(p: Vector2) -> int:
	return floori(p.y / SIZE) * STRIDE + floori(p.x / SIZE)


static func corner(key: int) -> Vector2:
	return Vector2(key % STRIDE, floori(float(key) / STRIDE)) * SIZE


func city(name: String) -> Vector2:
	var xy: Array = cities[name]
	return Vector2(xy[0], xy[1])


func nearby(p: Vector2, radius: float) -> Dictionary:
	# 셀 밖으로 90 m보다 크게 걸친 건물은 별도 역색인으로 원래 셀을 찾는다.
	var lo := ((p - Vector2.ONE * (radius + MARGIN)) / SIZE).floor()
	var hi := ((p + Vector2.ONE * (radius + MARGIN)) / SIZE).floor()
	var keys := {}
	for y in range(int(lo.y), int(hi.y) + 1):
		for x in range(int(lo.x), int(hi.x) + 1):
			var key := y * STRIDE + x
			keys[key] = true
			for k in links.get(str(key), []):
				keys[int(k)] = true
	return keys


func cell_bytes(key: int, layer := "kr") -> PackedByteArray:
	var band := floori(float(key) / (32*STRIDE if layer == "land" else BAND))
	var source := DIR + ("%s%02d.krmap" % [layer,band])
	if not FileAccess.file_exists(source):
		return PackedByteArray()
	var f := FileAccess.open(source, FileAccess.READ)
	if not f:
		return PackedByteArray()
	if not _indexes.has(source):
		if f.get_buffer(4).get_string_from_ascii() != "KR01":
			push_error("잘못된 지도 파일 " + source)
			return PackedByteArray()
		var n := f.get_32()
		if n > BAND or n * 16 + 8 > f.get_length():
			return PackedByteArray()
		if _indexes.size() >= 8:
			_indexes.erase(_indexes.keys()[0])
		_indexes[source] = f.get_buffer(n * 16)
	var index: PackedByteArray = _indexes[source]
	var start := 0
	var end := index.size() >> 4
	while start < end:
		var mid := (start + end) >> 1
		var i := mid * 16
		var found := index.decode_u32(i)
		if found < key:
			start = mid + 1
		elif found > key:
			end = mid
		else:
			var at := index.decode_u32(i + 4)
			var length := index.decode_u32(i + 8)
			var full := index.decode_u32(i + 12)
			if at + length > f.get_length() or full > 16777216:
				return PackedByteArray()
			f.seek(at)
			return f.get_buffer(length).decompress(full, FileAccess.COMPRESSION_DEFLATE)
	return PackedByteArray()


func read(key: int) -> Dictionary:
	if _cache.has(key):
		return _cache[key]
	var raw := cell_bytes(key)
	var i := 0
	var names := {}
	if not raw.is_empty():
		var labels := cell_bytes(key, "names")
		if not labels.is_empty():
			names = JSON.parse_string(labels.get_string_from_utf8())
	var cell := {"roads": [], "buildings": []}
	while i < raw.size():
		var kind := raw[i]
		var n := raw.decode_u16(i+4)
		var aux := raw.decode_u16(i+6)
		var info := {"type":kind, "flags":raw[i+1], "size_m":raw.decode_u16(i+2)*0.1,
			"osm":raw.decode_s64(i+8)}
		i += 16
		var pts := PackedVector2Array()
		pts.resize(n)
		for j in n:
			pts[j] = Vector2(raw.decode_s16(i), raw.decode_s16(i+2)) * 0.1
			i += 4
		info.pts = pts
		info.label = names.get(str(info.osm),"")
		if kind < 16:
			info.phase = aux * 0.1
			cell.roads.append(info)
		else:
			var rings: Array[PackedVector2Array] = []
			var first := 0
			for j in aux:
				var end := raw.decode_u16(i)
				rings.append(pts.slice(first, end))
				first = end
				i += 2
			var count := raw.decode_u32(i)
			i += 4
			var roof := PackedInt32Array()
			roof.resize(count)
			for j in count:
				roof[j] = raw.decode_u16(i)
				i += 2
			info.rings = rings
			info.roof = roof
			cell.buildings.append(info)
	if _cache.size() >= 110:
		_cache.erase(_cache.keys()[0])
	_cache[key] = cell
	return cell


func clear_at(p: Vector2) -> bool:
	for key in nearby(p, 1.0):
		var local := p - corner(key)
		for b in read(key).buildings:
			var inside := false
			for ring: PackedVector2Array in b.rings:
				if Geometry2D.is_point_in_polygon(local, ring):
					inside = not inside
				for j in ring.size():
					if local.distance_squared_to(Geometry2D.get_closest_point_to_segment(
							local, ring[j-1], ring[j])) < 0.36:
						return false
			if inside:
				return false
	return true


func landing(p: Vector2) -> Vector2:
	# 보행자가 설 수 있는 길을 가까운 순서대로 찾는다. 빈 바다를 임의로 메우지 않는다.
	var seen := {}
	for radius: float in [90.0, 350.0, 900.0, 1600.0]:
		var options := []
		for key in nearby(p, radius):
			if seen.has(key):
				continue
			seen[key] = true
			var local := p - corner(key)
			for road in read(key).roads:
				if road.type <= 2 or road.flags & 32:
					continue
				var pts: PackedVector2Array = road.pts
				var nearest := Vector2.INF
				for j in range(1, pts.size()):
					var q := Geometry2D.get_closest_point_to_segment(local, pts[j-1], pts[j])
					if q.distance_squared_to(local) < nearest.distance_squared_to(local):
						nearest = q
				var dist := local.distance_to(nearest)
				if dist <= 1600:
					options.append([dist + (25 if road.type <= 5 else 0), corner(key)+nearest])
		options.sort_custom(func(a, b): return a[0] < b[0])
		for candidate in options.slice(0, 48):
			if clear_at(candidate[1]):
				return candidate[1]
	return Vector2.INF


# EPSG:5179 횡메르카토르 투영, GRS80. 입력은 위도, 경도 순이다.
const E2 := 0.00669438002290

static func _arc(t: float) -> float:
	var e4 := E2 * E2
	var e6 := e4 * E2
	return 6378137.0 * ((1-E2/4-3*e4/64-5*e6/256)*t
		- (3*E2/8+3*e4/32+45*e6/1024)*sin(2*t)
		+ (15*e4/256+45*e6/1024)*sin(4*t) - 35*e6/3072*sin(6*t))


static func project(lat: float, lon: float) -> Vector2:
	if not (lat >= 32 and lat <= 39 and lon >= 124 and lon <= 132.5):
		return Vector2.INF
	var t := deg_to_rad(lat)
	var a := cos(t)*deg_to_rad(lon-127.5)
	var b := tan(t)*tan(t)
	var e := E2/(1-E2)
	var c := e*cos(t)*cos(t)
	var n := 6378137.0 / sqrt(1-E2*sin(t)*sin(t))
	var east := n*(a+(1-b+c)*pow(a,3)/6+(5-18*b+b*b+72*c-58*e)*pow(a,5)/120)
	var north := _arc(t)-_arc(deg_to_rad(38.0))+n*tan(t)*(a*a/2
		+(5-b+9*c+4*c*c)*pow(a,4)/24+(61-58*b+b*b+600*c-330*e)*pow(a,6)/720)
	return Vector2(300000+east*0.9996,100000-north*0.9996)
