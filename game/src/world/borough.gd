extends Node3D
## Eastern borough, x 41..281, z 17..158: town (z < 62), farm valley (62-108), mountain pass (108-158).
## Ground and bridge decks collide permanently, so nobody can fall through an unloaded area.
## Scenery, cover and lights stream in 24 m chunks around every player, a few jobs per frame.
## The lane z 39.6..44.4 is kept free of colliders from x 41 to x 281.

const X0 := 41.0
const X1 := 281.0
const Z0 := 16.0
const Z1 := 158.0
const CELL := 2.0
const SPAN := 12
const CHUNK := 24.0
const COLS := 11 # ten playable columns and one backdrop column past the eastern border
const ROWS := 6
const NX := 133
const NZ := 73
const LOAD_AT := 46.0
const DROP_AT := 66.0
const RUSH_AT := 12.0
const BUDGET := 2500 # microseconds of building per frame

const STEEL := Color("59615f")
const DARK := Color("202426")
const WOOD := Color("70513a")
const WARM := Color("ffc477")
const CONCRETE := Color("85877e")

## points (x, height, z), half width, kind: 0 asphalt, 1 farm concrete, 2 dirt trail
const ROADS := [
	[[Vector3(41, 0, 42), Vector3(281, 0, 42)], 5.2, 0],
	[[Vector3(100, 0, 42), Vector3(100, 0, 60), Vector3(100, 1, 76), Vector3(100, 1.2, 87)], 3.2, 0],
	[[Vector3(41, 0, 87), Vector3(52, 0, 87), Vector3(100, 1.2, 87), Vector3(130, 0, 87), Vector3(161, 0, 87), Vector3(216, 2, 87)], 2.4, 1],
	[[Vector3(216, 0, 42), Vector3(216, 0, 58), Vector3(216, 2, 87), Vector3(214, 3.4, 106), Vector3(206, 5.4, 121), Vector3(196, 6.4, 134)], 3.0, 1],
	[[Vector3(41, 0, 134), Vector3(52, 0, 134), Vector3(72, 2.4, 127), Vector3(92, 4.8, 137), Vector3(114, 4.8, 130), Vector3(137, 2.55, 134), Vector3(167, 2.55, 134), Vector3(182, 4.8, 129), Vector3(196, 6.4, 134), Vector3(224, 8.4, 143), Vector3(246, 7.4, 135), Vector3(262, 5.2, 123), Vector3(266, 3, 104)], 1.7, 2],
	[[Vector3(216, 2, 87), Vector3(226, 2.1, 100), Vector3(246, 2.4, 103), Vector3(266, 3, 104)], 2.2, 1],
	[[Vector3(266, 3, 104), Vector3(273, 2, 84), Vector3(270, 0, 60), Vector3(268, 0, 42)], 2.4, 1],
]
## x0, z0, x1, z1, height of levelled ground
const PADS := [
	[39.0, 83.0, 50.0, 91.0, 0.0], [39.0, 128.0, 50.0, 140.0, 0.0],
	[50.0, 66.0, 74.0, 81.0, .3], [50.0, 93.0, 74.0, 104.0, .3], [79.0, 65.0, 94.0, 82.0, .9],
	[108.0, 66.0, 132.0, 81.0, .8], [108.0, 92.0, 130.0, 104.0, .8], [161.0, 92.0, 173.0, 102.0, .5],
	[60.0, 112.0, 78.0, 122.0, 2.3], [96.0, 140.0, 114.0, 152.0, 4.8], [176.0, 114.0, 188.0, 123.0, 4.8],
	[214.0, 147.0, 232.0, 156.0, 8.4], [239.0, 140.0, 254.0, 151.0, 7.4],
]
## centre x, centre z, radius, name shown on the HUD
const PLACES := [
	[76.0, 26.0, 17.0, "한빛의원"], [120.0, 26.0, 15.0, "동부시장"], [187.0, 26.0, 20.0, "제일공업 폐공장"],
	[244.0, 26.0, 20.0, "동부터미널"], [194.0, 55.0, 14.0, "언덕공원"], [154.0, 42.0, 14.0, "동부교"],
	[62.0, 74.0, 15.0, "계단논"], [86.0, 74.0, 11.0, "비닐하우스"], [120.0, 73.0, 14.0, "폐축사"],
	[119.0, 98.0, 13.0, "마을회관"], [145.0, 87.0, 13.0, "농로 다리"], [167.0, 97.0, 9.0, "양수장"],
	[189.0, 72.0, 15.0, "과수원"], [244.0, 80.0, 25.0, "저수지"], [69.0, 117.0, 12.0, "야영장"],
	[105.0, 146.0, 13.0, "군 벙커"], [152.0, 134.0, 14.0, "출렁다리"], [182.0, 118.0, 10.0, "산불감시탑"],
	[223.0, 150.0, 13.0, "약수터 정자"], [246.0, 145.0, 12.0, "폐광 입구"],
]
const SPOTS := [
	[48, 33.5], [60, 33], [73, 32], [90, 33.5], [107, 33.8], [116, 24.6], [127, 29.4], [138, 33.5], [172, 33.8], [181, 24],
	[195, 27], [208, 33], [224, 33.5], [237, 33.4], [259, 33], [276, 35.4], [275, 50], [240, 49.4], [186, 50.5], [198, 60],
	[137, 50.5], [121, 49.4], [74, 49.4], [50, 49.4], [106, 58],
	[47, 82.6], [63, 83.8], [77, 83.6], [96, 91], [107, 84], [121, 83.5], [119, 91], [133, 92], [164, 91], [174, 98],
	[178, 83], [193, 83], [206, 91], [222, 95], [240, 99.5], [260, 100.5], [269, 90], [222, 68], [209, 73],
	[47, 130], [66, 118], [75, 122.5], [88, 132], [103, 141.5], [112, 145], [122, 133], [137, 130], [170, 131.5], [184, 124.5],
	[200, 130.5], [219, 148.5], [230, 147], [243, 139], [252, 142], [258, 130],
]
const SHADER := "shader_type spatial; varying vec3 w;
float h(vec3 p){p=fract(p*.3183+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float n(vec3 x){vec3 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z);}
void vertex(){w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){float a=n(w*.55+40.),b=n(w*7.+90.);vec3 paint=COLOR.rgb*(.74+.32*a+.30*b);
ALBEDO=OUTPUT_IS_SRGB ? paint : pow(paint,vec3(2.2));
EMISSION=ALBEDO*(OUTPUT_IS_SRGB ? vec3(.085,.135,.22) : vec3(.025,.046,.085));ROUGHNESS=.95-.4*smoothstep(.62,.85,a);}"
const WATER := "shader_type spatial; varying vec3 w;
void vertex(){w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){float a=sin(w.x*1.3+TIME*.7)+sin(w.z*1.7-TIME*.9)+sin((w.x+w.z)*2.9+TIME*1.3);
ALBEDO=mix(vec3(.012,.035,.05),vec3(.05,.12,.15),a*.16+.5);ROUGHNESS=.12;METALLIC=.2;ALPHA=.84;
NORMAL=normalize(NORMAL+vec3(cos(w.x*1.3+TIME*.7)*.07,cos(w.z*1.7-TIME*.9)*.07,0.));}"

## Stroke lettering: x1,y1,x2,y2 with y down; y2 = -1 marks a ring of radius x2.
const CHO := "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
const JONG := "ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ"
const INK := {
	"ㄱ": [.1, .15, .9, .15, .9, .15, .8, .9], "ㄴ": [.15, .1, .15, .85, .15, .85, .9, .85],
	"ㄷ": [.12, .15, .9, .15, .12, .15, .12, .85, .12, .85, .9, .85],
	"ㄹ": [.1, .12, .9, .12, .9, .12, .9, .48, .1, .48, .9, .48, .1, .48, .1, .86, .1, .86, .92, .86],
	"ㅁ": [.12, .15, .88, .15, .88, .15, .88, .85, .12, .85, .88, .85, .12, .15, .12, .85],
	"ㅂ": [.12, .1, .12, .88, .88, .1, .88, .88, .12, .48, .88, .48, .12, .88, .88, .88],
	"ㅅ": [.5, .1, .08, .9, .5, .1, .92, .9], "ㅇ": [.5, .5, .4, -1.0],
	"ㅈ": [.1, .15, .9, .15, .5, .15, .08, .9, .5, .15, .92, .9],
	"ㅊ": [.35, .0, .65, .0, .1, .25, .9, .25, .5, .25, .08, .95, .5, .25, .92, .95],
	"ㅋ": [.1, .12, .9, .12, .9, .12, .8, .9, .1, .48, .86, .48],
	"ㅌ": [.12, .12, .9, .12, .12, .5, .86, .5, .12, .12, .12, .88, .12, .88, .9, .88],
	"ㅍ": [.08, .15, .92, .15, .3, .15, .3, .85, .7, .15, .7, .85, .06, .85, .94, .85],
	"ㅎ": [.35, .02, .65, .02, .08, .25, .92, .25, .5, .65, .28, -1.0]}
const VOWEL := [
	[.78, .0, .78, 1.0, .78, .48, 1.0, .48], [.7, .0, .7, 1.0, .94, .0, .94, 1.0, .7, .48, .94, .48],
	[.78, .0, .78, 1.0, .78, .34, 1.0, .34, .78, .62, 1.0, .62], [.7, .0, .7, 1.0, .94, .0, .94, 1.0, .7, .34, .94, .34, .7, .62, .94, .62],
	[.86, .0, .86, 1.0, .64, .48, .86, .48], [.74, .0, .74, 1.0, .95, .0, .95, 1.0, .58, .48, .74, .48],
	[.86, .0, .86, 1.0, .64, .34, .86, .34, .64, .62, .86, .62], [.74, .0, .74, 1.0, .95, .0, .95, 1.0, .58, .34, .74, .34, .58, .62, .74, .62],
	[.5, .66, .5, .92, .02, .92, .98, .92], [.32, .62, .32, .86, .0, .86, .66, .86, .8, .0, .8, 1.0, .8, .48, 1.0, .48],
	[.32, .62, .32, .86, .0, .86, .6, .86, .74, .0, .74, 1.0, .95, .0, .95, 1.0, .74, .48, .95, .48],
	[.32, .62, .32, .86, .0, .86, .66, .86, .86, .0, .86, 1.0], [.34, .66, .34, .92, .66, .66, .66, .92, .02, .92, .98, .92],
	[.02, .7, .98, .7, .5, .7, .5, 1.0], [.0, .7, .62, .7, .32, .7, .32, 1.0, .88, .0, .88, 1.0, .7, .82, .88, .82],
	[.0, .7, .56, .7, .28, .7, .28, 1.0, .76, .0, .76, 1.0, .95, .0, .95, 1.0, .62, .82, .76, .82],
	[.0, .7, .66, .7, .32, .7, .32, 1.0, .86, .0, .86, 1.0], [.02, .7, .98, .7, .34, .7, .34, 1.0, .66, .7, .66, 1.0],
	[.02, .84, .98, .84], [.0, .86, .66, .86, .86, .0, .86, 1.0], [.84, .0, .84, 1.0]]

## Search box positions on the ground, fixed by setup().
var supplies: Array[Vector3] = []

var seed_used := 0
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var hgt := PackedFloat32Array() # terrain height per grid vertex
var rd := PackedFloat32Array() # distance to the nearest road edge per grid vertex
var ry := PackedFloat32Array() # height of that road
var decks: Array[Array] = [] # Rect2, height
var foot: Array[Rect2] = [] # solid landmark footprints
var jobs: Array[Array] = [] # per chunk: [method, x, z, yaw, arguments]
var mats: Array[Material] = []
var live: Dictionary[int, Node3D] = {}
var queue: Array[int] = []
var rush := 0
var frame := 0
# chunk under construction
var cur := -1
var step := 0
var node: Node3D
var body: StaticBody3D
var st: Dictionary[int, SurfaceTool] = {}
var org := Vector3.ZERO
var rot := Basis.IDENTITY


# ---- public API ----
func setup(seed_value: int) -> void:
	if not jobs.is_empty(): return
	seed_used = seed_value
	rng.seed = hash(Vector2i(seed_value, 4107))
	noise.seed = absi(seed_value) % 100000 + 77
	noise.frequency = .02
	noise.fractal_octaves = 2
	for c in COLS * ROWS: jobs.append([])
	decks = [
		[Rect2(_river(42.0) - 12.0, 36.4, 24.0, 11.2), 0.0],
		[Rect2(_river(87.0) - 12.0, 84.1, 24.0, 5.8), 0.0],
		[Rect2(_river(134.0) - 12.0, 132.4, 24.0, 3.2), 2.55]]
	_materials()
	_sculpt()
	_bedrock()
	_plan()


func update(positions: Array) -> void:
	if jobs.is_empty(): return
	var spots := PackedVector2Array()
	for p in positions:
		if p is Vector3:
			var v: Vector3 = p
			spots.append(Vector2(v.x, v.z))
	if spots.is_empty(): return
	if frame % 8 == 0: _survey(spots)
	frame += 1
	var stop: int = Time.get_ticks_usec() + BUDGET
	while cur >= 0 or not queue.is_empty():
		if cur < 0:
			var next: int = queue.pop_front()
			_begin(next)
		if _advance() and rush > 0: rush -= 1
		if rush <= 0 and Time.get_ticks_usec() > stop: break


func zone(at_point: Vector3) -> String:
	var area := "동부 시가지" if at_point.z < 62.0 else "동부 농촌" if at_point.z < 108.0 else "동부 산길"
	var spot := "큰길" if at_point.z < 62.0 else "농로" if at_point.z < 108.0 else "고갯길"
	var best := 1.0
	for p: Array in PLACES:
		var centre := Vector2(p[0], p[1])
		var radius: float = p[2]
		var d: float = centre.distance_to(Vector2(at_point.x, at_point.z)) / radius
		if d < best:
			best = d
			spot = p[3]
	return area + "  ·  " + spot


## Height of the surface people stand on, bridge decks included. Matches the collision triangles exactly.
func ground(x: float, z: float) -> float:
	for d: Array in decks:
		var r: Rect2 = d[0]
		if r.has_point(Vector2(x, z)):
			var y: float = d[1]
			return y
	if x <= X0 or hgt.is_empty(): return 0.0
	var gx: float = clampf((x - X0) / CELL, 0.0, NX - 1.001)
	var gz: float = clampf((z - Z0) / CELL, 0.0, NZ - 1.001)
	var i: int = floori(gz) * NX + floori(gx)
	var fx: float = gx - floorf(gx)
	var fz: float = gz - floorf(gz)
	if fx >= fz: return hgt[i] + (hgt[i + 1] - hgt[i]) * fx + (hgt[i + NX + 1] - hgt[i + 1]) * fz
	return hgt[i] + (hgt[i + NX + 1] - hgt[i + NX]) * fx + (hgt[i + NX] - hgt[i]) * fz


# ---- streaming ----
func _reach(c: int, spots: PackedVector2Array) -> float:
	var x: float = X0 + (c % COLS) * CHUNK
	var z: float = Z0 + floori(float(c) / COLS) * CHUNK
	var best := INF
	for s: Vector2 in spots:
		var dx: float = maxf(0.0, maxf(x - s.x, s.x - x - CHUNK))
		var dz: float = maxf(0.0, maxf(z - s.y, s.y - z - CHUNK))
		best = minf(best, sqrt(dx * dx + dz * dz))
	return best
func _survey(spots: PackedVector2Array) -> void:
	var order: Array[Vector2] = []
	queue.clear()
	rush = 0
	for c in jobs.size():
		var d: float = _reach(c, spots)
		if live.has(c):
			if d > DROP_AT:
				var old: Node3D = live[c]
				live.erase(c)
				old.queue_free()
		elif d < LOAD_AT and c != cur:
			order.append(Vector2(d, c))
			if d < RUSH_AT: rush += 1
	if cur >= 0 and (rush > 0 or _reach(cur, spots) < RUSH_AT): rush += 1
	order.sort()
	for o: Vector2 in order: queue.append(int(o.y))
func _begin(c: int) -> void:
	cur = c
	step = 0
	st.clear()
	node = Node3D.new()
	node.name = "Chunk%d" % c
	body = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	node.add_child(body)
func _advance() -> bool:
	var todo: Array = jobs[cur]
	if step < todo.size():
		var j: Array = todo[step]
		var x: float = j[1]
		var z: float = j[2]
		var yaw: float = j[3]
		var method: StringName = j[0]
		var given: Array = j[4]
		rng.seed = hash(Vector3i(seed_used, cur, step)) # independent of build order and frame rate
		place(x, z, yaw)
		callv(method, given)
		step += 1
		return false
	for m: int in st:
		var mi := MeshInstance3D.new()
		mi.mesh = st[m].commit()
		mi.material_override = mats[m]
		if m in [1, 2, 4]: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	st.clear()
	add_child(node)
	live[cur] = node
	cur = -1
	return true
func _exit_tree() -> void:
	if cur >= 0 and is_instance_valid(node): node.free()
	cur = -1
func _materials() -> void:
	for code: String in [SHADER, WATER]:
		var sh := Shader.new(); sh.code = code
		var sm := ShaderMaterial.new(); sm.shader = sh
		mats.append(sm)
	for m in range(1, 4):
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true; sm.vertex_color_is_srgb = true; sm.roughness = .28; sm.metallic = .25 if m == 3 else 0.0
		if m == 1: sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = Color(1.5, 1.5, 1.5)
		if m == 2: sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats.insert(m, sm) # order: matte, glow, translucent, glossy, water


# ---- terrain ----
func _river(z: float) -> float: return 150.0 + 5.0 * sin(z * .05)
func _bed(z: float) -> float: return -2.4 + 3.2 * smoothstep(95.0, 150.0, z)
func _lake(x: float, z: float) -> float: return Vector2((x - 244.0) / 18.0, (z - 80.0) / 12.0).length()
func _base(x: float, z: float) -> float:
	var n: float = noise.get_noise_2d(x, z)
	var farm: float = smoothstep(58.0, 72.0, z) * smoothstep(41.0, 54.0, x)
	var h: float = lerpf(farm * (1.2 + n * 2.2), 5.0 + n * 4.2, smoothstep(102.0, 126.0, z))
	h = lerpf(h, _bed(z) + 2.4, 1.0 - smoothstep(10.0, 36.0, absf(x - _river(z))))
	h = lerpf(h, 1.9, 1.0 - smoothstep(1.2, 1.45, _lake(x, z)))
	h = maxf(h, 9.4 * (1.0 - smoothstep(42.0, 60.0, x)) * smoothstep(106.0, 124.0, z)) # shoulder behind the old trail
	h += 1.6 * (1.0 - smoothstep(2.0, 10.0, Vector2(x - 203.0, z - 54.0).length()))
	h += 2.0 * smoothstep(148.0, 158.0, z)
	h += 7.0 * smoothstep(272.0, 294.0, x) * (smoothstep(9.0, 18.0, absf(z - 42.0)) if x < 282.0 else 1.0)
	return clampf(h, -1.0, 10.4)
func _sculpt() -> void:
	hgt.resize(NX * NZ); rd.resize(NX * NZ); ry.resize(NX * NZ)
	rd.fill(99.0)
	for iz in NZ:
		for ix in NX: hgt[iz * NX + ix] = _base(X0 + ix * CELL, Z0 + iz * CELL)
	for p: Array in PADS:
		var x0: float = p[0]; var z0: float = p[1]; var x1: float = p[2]; var z1: float = p[3]; var y: float = p[4]
		for iz in range(_gz(z0 - 9.0), _gz(z1 + 9.0) + 1):
			for ix in range(_gx(x0 - 9.0), _gx(x1 + 9.0) + 1):
				var x: float = X0 + ix * CELL; var z: float = Z0 + iz * CELL
				var out := Vector2(maxf(0.0, maxf(x0 - x, x - x1)), maxf(0.0, maxf(z0 - z, z - z1)))
				hgt[iz * NX + ix] = lerpf(hgt[iz * NX + ix], y, 1.0 - smoothstep(0.0, 8.5, out.length()))
	for r: Array in ROADS:
		var pts: Array = r[0]; var hw: float = r[1]
		for k in pts.size() - 1:
			var a: Vector3 = pts[k]; var b: Vector3 = pts[k + 1]
			var a2 := Vector2(a.x, a.z); var ab := Vector2(b.x - a.x, b.z - a.z)
			for iz in range(_gz(minf(a.z, b.z) - 15.0), _gz(maxf(a.z, b.z) + 15.0) + 1):
				for ix in range(_gx(minf(a.x, b.x) - 15.0), _gx(maxf(a.x, b.x) + 15.0) + 1):
					var q := Vector2(X0 + ix * CELL, Z0 + iz * CELL)
					var t: float = clampf((q - a2).dot(ab) / ab.length_squared(), 0.0, 1.0)
					var d: float = q.distance_to(a2 + ab * t) - hw
					if d < rd[iz * NX + ix]:
						rd[iz * NX + ix] = d
						ry[iz * NX + ix] = lerpf(a.y, b.y, t)
	for iz in NZ:
		for ix in NX:
			var i: int = iz * NX + ix; var x: float = X0 + ix * CELL; var z: float = Z0 + iz * CELL
			var h: float = lerpf(hgt[i], ry[i], 1.0 - smoothstep(1.6, 8.5, rd[i])) if x < 282.0 else hgt[i]
			h = lerpf(h, _bed(z), 1.0 - smoothstep(3.5, 11.0, absf(x - _river(z))))
			hgt[i] = h - 3.2 * (1.0 - smoothstep(.55, 1.15, _lake(x, z)))
func _gx(x: float) -> int: return clampi(roundi((x - X0) / CELL), 0, NX - 1)
func _gz(z: float) -> int: return clampi(roundi((z - Z0) / CELL), 0, NZ - 1)
func _vert(ix: int, iz: int) -> Vector3: return Vector3(X0 + ix * CELL, hgt[iz * NX + ix], Z0 + iz * CELL)


## Permanent collision: terrain, decks and the outer walls with their three gates.
func _bedrock() -> void:
	for band in 3:
		var floor_body := StaticBody3D.new()
		floor_body.name = ["TownGround", "FarmGround", "MountainGround"][band]
		floor_body.collision_layer = 1
		floor_body.collision_mask = 0
		floor_body.set_meta(&"surface", [&"concrete", &"grass", &"gravel"][band])
		add_child(floor_body)
		for row in range(band * 2, band * 2 + 2):
			for col in COLS:
				var faces := PackedVector3Array()
				for iz in range(row * SPAN, (row + 1) * SPAN):
					for ix in range(col * SPAN, (col + 1) * SPAN):
						var a: Vector3 = _vert(ix, iz); var c: Vector3 = _vert(ix + 1, iz + 1)
						faces.append_array(PackedVector3Array([a, _vert(ix + 1, iz), c, a, c, _vert(ix, iz + 1)]))
				var mesh_shape := ConcavePolygonShape3D.new(); mesh_shape.set_faces(faces)
				var hit := CollisionShape3D.new(); hit.shape = mesh_shape
				floor_body.add_child(hit)
	for i in decks.size():
		var r: Rect2 = decks[i][0]; var y: float = decks[i][1]
		_fixed(Vector3(r.get_center().x, y - .25, r.get_center().y), Vector3(r.size.x, .5, r.size.y), &"wood" if i == 2 else &"concrete")
	_fixed(Vector3(161, 6, 16.7), Vector3(241.2, 22, .6), &"concrete")
	_fixed(Vector3(161, 6, 158.3), Vector3(241.2, 22, .6), &"concrete")
	_fixed(Vector3(281.3, 6, 87.5), Vector3(.6, 22, 142.2), &"concrete")
	for g: Vector2 in [Vector2(16.4, 36), Vector2(48, 85), Vector2(89, 130), Vector2(138, 158.6)]:
		_fixed(Vector3(41.3, 6, (g.x + g.y) * .5), Vector3(.6, 22, g.y - g.x), &"concrete")
func _fixed(c: Vector3, s: Vector3, surface: StringName) -> void:
	var wall := StaticBody3D.new(); wall.collision_layer = 1; wall.collision_mask = 0; wall.position = c
	wall.set_meta(&"surface", surface)
	var shape := BoxShape3D.new(); shape.size = s
	var hit := CollisionShape3D.new(); hit.shape = shape
	wall.add_child(hit)
	add_child(wall)


# ---- plan: which chunk builds what ----
func _add(method: StringName, x: float, z: float, given: Array = [], w := 0.0, d := 0.0, yaw := 0.0) -> void:
	var c: int = clampi(floori((x - X0) / CHUNK), 0, COLS - 1) + clampi(floori((z - Z0) / CHUNK), 0, ROWS - 1) * COLS
	jobs[c].append([method, x, z, yaw, given])
	if w > 0.0: _claim(x, z, w, d)
func _claim(x: float, z: float, w: float, d: float) -> void: foot.append(Rect2(x - w * .5, z - d * .5, w, d))
func _plan() -> void:
	for c in COLS * ROWS:
		var x: float = X0 + (c % COLS + .5) * CHUNK; var z: float = Z0 + (floori(float(c) / COLS) + .5) * CHUNK
		_add(&"_soil", x, z, [c])
	for r: Array in ROADS:
		var pts: Array = r[0]
		for k in pts.size() - 1:
			var a: Vector3 = pts[k]; var b: Vector3 = pts[k + 1]; var n: int = ceili(a.distance_to(b) / 8.0)
			for i in n:
				var p: Vector3 = a.lerp(b, float(i) / n); var q: Vector3 = a.lerp(b, float(i + 1) / n)
				_add(&"_lay", (p.x + q.x) * .5, (p.z + q.z) * .5, [p, q, r[1], r[2]])
	for col in 10:
		var x: float = X0 + (col + .5) * CHUNK
		_add(&"_barrier", x, 17.4)
		_add(&"_street", x, 42.0)
	for z: float in [21.0, 29.0, 53.0, 61.0, 69.0, 77.0, 95.0, 103.0]: _add(&"_side_wall", 42.0, z)
	_add(&"_gate", 42.2, 42.0, ["동부시가지", 7.0]); _add(&"_gate", 42.2, 87.0, ["농로", 2.9]); _add(&"_gate", 42.2, 134.0, ["고갯길", 4.9])
	for s: float in [-1.0, 1.0]: _claim(42.2, 42.0 + s * 7.0, 1.0, 1.0); _claim(42.2, 87.0 + s * 2.9, 1.0, 1.0); _claim(42.2, 134.0 + s * 4.9, 1.0, 1.0)
	_add(&"_portal", 282.0, 42.0)
	for i in 3:
		var r: Rect2 = decks[i][0]
		_add(&"_bridge", r.get_center().x, r.get_center().y, [r.size.x, r.size.y * .5, i])
	for i in 12: _add(&"_stream", _river(22.0 + i * 12.0), 22.0 + i * 12.0)
	_plan_town(); _plan_farm(); _plan_mountain()
	for s: Array in SPOTS:
		var x: float = s[0]; var z: float = s[1]
		_choose(x + rng.randf_range(-.6, .6), z + rng.randf_range(-.3, .3))
	for i in supplies.size(): _add(&"_crate", supplies[i].x, supplies[i].z, [i], 0.0, 0.0, rng.randf_range(-.35, .35))
	for c in COLS * ROWS: # woods last, so every tree already knows what to avoid
		var z: float = Z0 + (floori(float(c) / COLS) + .5) * CHUNK; var x: float = X0 + (c % COLS + .5) * CHUNK
		if z > 62.0 or c % COLS == 10:
			for k in 2: _add(&"_woods", x, z, [c, 13 if z > 100.0 else 5])
func _plan_town() -> void:
	_add(&"_clinic", 75.0, 23.0, [], 22.0, 9.0); _claim(91.0, 23.0, 6.0, 8.0)
	for x: float in [66.0, 72.0]: _claim(x - .4, 30.2, 4.4, 3.4)
	_claim(82.0, 31.0, 5.8, 2.6)
	_add(&"_market", 120.0, 26.0)
	for iz in 2:
		for ix in 5: _claim(110.5 + ix * 4.8, 22.0 + iz * 5.4, 3.2, 1.8)
	_add(&"_factory", 187.0, 25.5)
	_walls(187.0, 25.5, 32.0, 13.0, 7.0); _claim(205.5, 21.0, 3.4, 3.4); _claim(168.0, 23.0, 4.4, 9.0)
	for p: Vector2 in [Vector2(-9, -2), Vector2(9, -2.5), Vector2(0, -3)]: _claim(187.0 + p.x, 25.5 + p.y, 4.4, 3.0)
	_add(&"_terminal", 245.0, 21.5, [], 24.0, 6.4)
	for i in 3: _claim(236.0 + i * 8.0, 29.5, 3.4, 9.6)
	var shops := [[51.0, 9.0, 4.2, "약국", "8d9189"], [65.0, 11.0, 6.0, "편의점", "a59a82"], [82.0, 12.0, 5.8, "세탁소", "8b5746"], [115.0, 11.0, 6.0, "철물점", "75503f"],
		[130.0, 10.0, 4.2, "분식", "9a8f7f"], [174.0, 9.0, 4.2, "다방", "7f4f41"], [231.0, 11.0, 6.0, "정미소", "8d9189"], [248.0, 12.0, 5.8, "여인숙", "8b5746"]]
	for s: Array in shops:
		var w: float = s[1]
		_add(&"_block", s[0], 55.4, [w, 8.0, s[2], Color(str(s[4])), s[3], -1.0], w, 8.0)
	for s: Array in [[50.0, 10.0, 8.4, "대피소", "75503f"], [138.0, 8.0, 6.0, "전당포", "8d9189"], [158.0, 9.0, 8.4, "목욕탕", "a59a82"], [216.0, 12.0, 8.4, "동부상가", "9a8f7f"], [269.0, 12.0, 8.4, "파출소", "8d9189"]]:
		var w: float = s[1]
		_add(&"_block", s[0], 23.5, [w, 9.0, s[2], Color(str(s[4])), s[3], 1.0], w, 9.0)
	_add(&"_park", 188.0, 55.0); _claim(184.0, 55.0, 3.0, 5.0); _claim(192.0, 56.0, 5.0, 1.6)
func _plan_farm() -> void:
	_add(&"_paddy", 62.0, 73.5, [22.0, 13.0]); _add(&"_field", 62.0, 98.5, [22.0, 10.0, 0])
	for x: float in [83.0, 90.5]: _add(&"_greenhouse", x, 73.5, [], 6.2, 15.4)
	_add(&"_barn", 119.0, 72.0, [], 18.0, 9.0); _claim(130.4, 69.0, 3.6, 3.6); _claim(130.4, 74.0, 3.6, 3.6)
	_add(&"_hall", 119.0, 98.5, [], 13.0, 7.0); _add(&"_tractor", 109.5, 82.6, [], 4.4, 3.0, 1.2)
	_add(&"_pump", 167.0, 96.5, [], 6.0, 5.0)
	for i in 4: _add(&"_orchard", 180.0 + (i % 2) * 14.0, 68.0 + floori(i * .5) * 8.0)
	_add(&"_field", 186.0, 97.0, [24.0, 10.0, 1]); _add(&"_field", 116.0, 111.0, [18.0, 6.0, 0])
	_add(&"_reservoir", 244.0, 80.0); _claim(244.0, 80.0, 4.4, 4.4)
func _plan_mountain() -> void:
	_add(&"_camp", 69.0, 116.5)
	for p: Vector2 in [Vector2(-5, -1), Vector2(0, -2.4), Vector2(5, -1)]: _claim(69.0 + p.x, 116.5 + p.y, 3.4, 3.4)
	_add(&"_bunker", 105.0, 146.5); _walls(105.0, 146.5, 12.0, 7.0, 2.6)
	for s: float in [-1.0, 1.0]: _claim(105.0 + s * 4.6, 141.4, 4.6, 1.4)
	_add(&"_watch", 182.0, 118.0, [], 3.6, 3.6)
	_add(&"_pavilion", 224.0, 151.5, [], 6.4, 6.4); _claim(217.5, 152.0, 2.6, 1.8)
	_add(&"_mine", 246.0, 147.5, [], 9.0, 6.0); _claim(240.8, 142.0, 2.4, 1.6)
func _walls(x: float, z: float, w: float, d: float, gap: float) -> void:
	_claim(x, z - d * .5, w, .8); _claim(x - w * .5, z, .8, d); _claim(x + w * .5, z, .8, d)
	var side: float = (w - gap) * .5
	for s: float in [-1.0, 1.0]: _claim(x + s * (gap + side) * .5, z + d * .5, side, .8)
func _choose(x: float, z: float) -> void: # nearest open patch to the requested spot
	for ring in 10:
		for k in (1 if ring == 0 else 8):
			var p: Vector2 = Vector2(x, z) + Vector2.from_angle(TAU * k / 8.0) * (ring * .8)
			if _open(p.x, p.y):
				supplies.append(Vector3(p.x, ground(p.x, p.y), p.y))
				return
func _open(x: float, z: float) -> bool:
	if x < 44.0 or x > 279.0 or z < 19.5 or z > 156.0 or absf(z - 42.0) < 5.6: return false
	if absf(x - _river(z)) < 12.5 or _lake(x, z) < 1.2 or _supply_near(x, z, 4.0) or _claimed(x, z, 1.0): return false
	var h: float = ground(x, z)
	return absf(ground(x + 1.0, z) - h) < .45 and absf(ground(x - 1.0, z) - h) < .45 and absf(ground(x, z + 1.0) - h) < .45 and absf(ground(x, z - 1.0) - h) < .45
func _claimed(x: float, z: float, r: float) -> bool:
	for f: Rect2 in foot:
		if f.grow(r).has_point(Vector2(x, z)): return true
	return false
func _supply_near(x: float, z: float, r: float) -> bool:
	for s: Vector3 in supplies:
		if Vector2(s.x - x, s.z - z).length() < r: return true
	return false


# ---- batching primitives (materials: 0 matte, 1 glow, 2 translucent, 3 glossy, 4 water) ----
func place(x: float, z: float, yaw := 0.0) -> void:
	org = Vector3(x, ground(x, z), z)
	rot = Basis(Vector3.UP, yaw)
func world() -> void:
	org = Vector3.ZERO
	rot = Basis.IDENTITY
func at(x: float, z: float, y := 0.0) -> Vector3: # local point that hugs the terrain
	var w: Vector3 = org + rot * Vector3(x, 0, z)
	return Vector3(x, ground(w.x, w.z) - org.y + y, z)
func rnd(a: float, b: float) -> float: return rng.randf_range(a, b)
func tone(c: Color, v := .12) -> Color: return c.lightened(rnd(0, v)) if rng.randf() > .5 else c.darkened(rnd(0, v))
func put(a: Vector3, b: Vector3, c: Vector3, n: Vector3, ca: Color, cb: Color, cc: Color, m: int) -> void:
	a = org + rot * a; b = org + rot * b; c = org + rot * c; n = rot * n
	if not st.has(m):
		var fresh := SurfaceTool.new()
		fresh.begin(Mesh.PRIMITIVE_TRIANGLES)
		st[m] = fresh
	var s: SurfaceTool = st[m]
	var flip: bool = (b - a).cross(c - a).dot(n) > 0.0 # Godot front faces wind clockwise
	s.set_normal(n)
	s.set_color(ca); s.add_vertex(a)
	s.set_color(cc if flip else cb); s.add_vertex(c if flip else b)
	s.set_color(cb if flip else cc); s.add_vertex(b if flip else c)
func facet(a: Vector3, b: Vector3, c: Vector3, inside: Vector3, tint: Color, m := 0) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() < 1e-10: return
	n = n.normalized()
	put(a, b, c, -n if n.dot((a + b + c) / 3.0 - inside) < 0.0 else n, tint, tint, tint, m)
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, tint: Color, m := 0) -> void:
	put(a, b, c, n, tint, tint, tint, m); put(a, c, d, n, tint, tint, tint, m)
func box(c: Vector3, s: Vector3, tint: Color, m := 0, b := Basis.IDENTITY) -> void:
	for axis in 3:
		for sg: float in [-1.0, 1.0]:
			if axis == 1 and sg < 0.0 and c.y - s.y * .5 < .3 and c.y > 0.0: continue
			var n := Vector3.ZERO; var u := Vector3.ZERO; var v := Vector3.ZERO
			n[axis] = sg; u[(axis + 1) % 3] = s[(axis + 1) % 3] * .5; v[(axis + 2) % 3] = s[(axis + 2) % 3] * .5
			var p: Vector3 = n * s[axis] * .5
			quad(c + b * (p - u - v), c + b * (p + u - v), c + b * (p + u + v), c + b * (p - u + v), b * n, tint, m)
func block(c: Vector3, s: Vector3, tint: Color, m := 0) -> void: # a box that also stops people and bullets
	box(c, s, tint, m); solid(c, s)
func cyl(p: Vector3, r0: float, r1: float, h: float, tint: Color, sides := 8, m := 0, b := Basis.IDENTITY) -> void:
	for i in sides:
		var d0 := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var d1 := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		var up: Vector3 = Vector3.UP * h; var mid: Vector3 = p + b * up * .4
		facet(p + b * (d0 * r0), p + b * (d1 * r0), p + b * (d1 * r1 + up), mid, tint, m)
		facet(p + b * (d0 * r0), p + b * (d1 * r1 + up), p + b * (d0 * r1 + up), mid, tint, m)
		facet(p + b * up, p + b * (d0 * r1 + up), p + b * (d1 * r1 + up), p, tint.lightened(.06), m)
func beam(a: Vector3, b: Vector3, t: float, tint: Color, m := 0) -> void:
	var d: Vector3 = (b - a).normalized()
	box((a + b) * .5, Vector3(t, t, a.distance_to(b)), tint, m, Basis.looking_at(d, Vector3.RIGHT if absf(d.y) > .9 else Vector3.UP))
func blob(c: Vector3, r: Vector3, tint: Color, sides := 6, j := .18, m := 0) -> void:
	var rings: Array[PackedVector3Array] = []
	for q: Vector2 in [Vector2(0, 1), Vector2(.72, .62), Vector2(1, -.05), Vector2(.7, -.8)]:
		var ring := PackedVector3Array()
		for i in sides: ring.append(c + r * Vector3(cos(TAU * i / sides) * q.x * rnd(1 - j, 1 + j), q.y, sin(TAU * i / sides) * q.x * rnd(1 - j, 1 + j)))
		rings.append(ring)
	for k in 3:
		for i in sides:
			var i2: int = (i + 1) % sides; var shade: Color = tone(tint, .07).darkened(k * .08)
			facet(rings[k][i], rings[k + 1][i], rings[k + 1][i2], c, shade, m)
			facet(rings[k][i], rings[k + 1][i2], rings[k][i2], c, shade, m)
func flat(x0: float, z0: float, x1: float, z1: float, y: float, tint: Color, m := 0) -> void:
	quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, tint, m)
func solid(c: Vector3, s: Vector3) -> void:
	var shape := BoxShape3D.new(); shape.size = s
	var hit := CollisionShape3D.new(); hit.shape = shape
	hit.transform = Transform3D(rot, org + rot * c)
	body.add_child(hit)
func light(p: Vector3, tint: Color, power: float, reach: float, spot := false) -> void:
	var l: Light3D = SpotLight3D.new() if spot else OmniLight3D.new()
	if spot: l.set("spot_range", reach); l.set("spot_angle", 56.0); l.rotation_degrees.x = -90
	else: l.set("omni_range", reach)
	l.light_color = tint; l.light_energy = power; l.position = org + rot * p
	l.distance_fade_enabled = true; l.distance_fade_begin = 38.0; l.distance_fade_length = 10.0
	node.add_child(l)
func text(words: String, o: Vector3, right: Vector3, down: Vector3, t: float, tint: Color, m := 1) -> void:
	for i in words.length():
		var code: int = words.unicode_at(i) - 0xAC00
		if code >= 0 and code < 11172:
			var vow: int = floori(code / 28.0) % 21; var tail: int = code % 28; var tall: float = .62 if tail > 0 else 1.0
			var area := Rect2(0, .08, .56, .8) if vow < 8 or vow == 20 else Rect2(.2, 0, .6, .55) if vow in [8, 12, 13, 17, 18] else Rect2(0, 0, .6, .55)
			_ink(INK.get(CHO[floori(code / 588.0)], []), Rect2(area.position.x, area.position.y * tall, area.size.x, area.size.y * tall), o, right, down, t, tint, m)
			_ink(VOWEL[vow], Rect2(0, 0, 1, tall), o, right, down, t, tint, m)
			if tail > 0: _ink(INK.get(JONG[tail - 1], []), Rect2(.18, .68, .7, .32), o, right, down, t, tint, m)
		o += right * 1.2
func _ink(g: Array, area: Rect2, o: Vector3, right: Vector3, down: Vector3, t: float, tint: Color, m: int) -> void:
	var n: Vector3 = down.cross(right).normalized()
	for i in range(0, g.size(), 4):
		var p0 := Vector2(g[i], g[i + 1]); var p1 := Vector2(g[i + 2], g[i + 3]); var ring: bool = p1.y < 0.0
		for k in (8 if ring else 1):
			var p: Vector2 = p0; var q: Vector2 = p1
			if ring:
				p = p0 + Vector2.from_angle(TAU * k / 8.0) * p1.x
				q = p0 + Vector2.from_angle(TAU * (k + 1) / 8.0) * p1.x
			p = area.position + p * area.size; q = area.position + q * area.size
			var a: Vector3 = o + right * p.x + down * p.y; var b: Vector3 = o + right * q.x + down * q.y
			var side: Vector3 = (b - a).normalized().cross(n) * t * .5
			quad(a - side, a + side, b + side, b - side, n, tint, m)
func board(words: String, c: Vector3, size: float, back: Color, ink: Color, m := 1) -> void: # sign facing +z, towards the camera
	var w: float = words.length() * size * 1.2
	box(c, Vector3(w + size * .5, size * 1.5, .16), back)
	text(words, c + Vector3(-w * .5 + size * .1, size * .5, .1), Vector3(size, 0, 0), Vector3(0, -size, 0), size * .11, ink, m)
func lamp(h: float, arm: Vector3, tint := WARM) -> void:
	box(Vector3(0, h * .5, 0), Vector3(.14, h, .14), STEEL); solid(Vector3(0, 1.5, 0), Vector3(.25, 3, .25))
	beam(Vector3(0, h, 0), arm + Vector3(0, h + .1, 0), .09, STEEL)
	cyl(arm + Vector3(0, h - .15, 0), .42, .12, .3, DARK); box(arm + Vector3(0, h - .2, 0), Vector3(.36, .06, .36), tint, 1)
	light(arm + Vector3(0, h - .28, 0), tint, 7.0, 12, true)


# ---- ground cover, roads, borders ----
func _soil(c: int) -> void:
	world()
	var cx: int = (c % COLS) * SPAN; var cz: int = floori(float(c) / COLS) * SPAN
	for iz in range(cz, cz + SPAN):
		for ix in range(cx, cx + SPAN):
			var p: Array[Vector3] = [_vert(ix, iz), _vert(ix + 1, iz), _vert(ix + 1, iz + 1), _vert(ix, iz + 1)]
			for t: Vector3i in [Vector3i(0, 1, 2), Vector3i(0, 2, 3)]:
				var n: Vector3 = (p[t.z] - p[t.x]).cross(p[t.y] - p[t.x]).normalized()
				var rock: Color = tone(Color("77756c"), .16); var k: float = smoothstep(.93, .74, n.y)
				put(p[t.x], p[t.y], p[t.z], n, _tint(p[t.x]).lerp(rock, k), _tint(p[t.y]).lerp(rock, k), _tint(p[t.z]).lerp(rock, k), 0)
func _tint(p: Vector3) -> Color:
	var n: float = noise.get_noise_2d(p.x * 3.0, p.z * 3.0) + noise.get_noise_2d(p.x * 11.0, p.z * 11.0) * .5
	var c: Color = Color("55564f").lerp(Color("5d6840"), smoothstep(57.0, 66.0, p.z + n * 6.0)).lerp(Color("4f573c"), smoothstep(102.0, 113.0, p.z + n * 6.0))
	c = c.lerp(Color("7a6a4c") if n > 0.0 else Color("34412f"), clampf(absf(n) * .75, 0.0, .6))
	c = c.lerp(Color("6c6a5e"), 1.0 - smoothstep(4.5, 9.0, absf(p.x - _river(p.z))))
	return c.lerp(Color("75684c"), 1.0 - smoothstep(.7, 1.15, _lake(p.x, p.z)))
func _skin(v: Vector3, lift: float) -> Vector3: return Vector3(v.x, ground(v.x, v.z) + lift, v.z)
func _lay(a: Vector3, b: Vector3, hw: float, kind: int) -> void:
	world()
	var dir := Vector3(b.x - a.x, 0, b.z - a.z); var side: Vector3 = dir.cross(Vector3.UP).normalized()
	var n: int = maxi(1, ceili(dir.length() / (2.0 if kind == 0 else 0.65))); var lanes: int = [4, 7, 5][kind]
	var base := Color(["373a3b", "8b877a", "8a7655"][kind])
	for i in n:
		var p: Vector3 = a.lerp(b, float(i) / n); var q: Vector3 = a.lerp(b, float(i + 1) / n)
		if absf((p.x + q.x) * .5 - _river(p.z)) < 12.0: continue # the bridge brings its own surface
		var fray: float = sin(p.x*.7+p.z*.32)*.11 if kind == 2 else 0.0
		for k in lanes:
			var u: float = lerpf(-hw - fray, hw + fray, float(k) / lanes); var v: float = lerpf(-hw - fray, hw + fray, float(k + 1) / lanes)
			var layer := .04 if kind == 0 else (.063 if kind == 1 else .084)
			quad(_skin(p + side * u, layer), _skin(p + side * v, layer), _skin(q + side * v, layer), _skin(q + side * u, layer), Vector3.UP, tone(base, .06))
		if kind > 0: continue
		if hw > 4.0 and (absf(p.x - 100.0) < 6.0 or absf(p.x - 216.0) < 6.0): continue
		for s: float in [-1.0, 1.0]:
			var w: Vector3 = side * s * (hw - .35)
			quad(_skin(p + w - side * .06, .06), _skin(p + w + side * .06, .06), _skin(q + w + side * .06, .06), _skin(q + w - side * .06, .06), Vector3.UP, Color("c9c6b4"))
		if i % 2 == 0: quad(_skin(p - side * .07, .06), _skin(p + side * .07, .06), _skin(q + side * .07, .06), _skin(q - side * .07, .06), Vector3.UP, Color("c79a2d"))
func _barrier() -> void: # noise wall closing the northern edge
	for i in 6:
		var x: float = -10.0 + i * 4.0
		box(Vector3(x - 2.0, 2.4, 0), Vector3(.22, 4.8, .3), STEEL)
		box(Vector3(x, 1.4, 0), Vector3(3.8, 2.8, .16), tone(Color("7d8478"), .1)); quad(Vector3(x - 1.9, 2.8, 0), Vector3(x + 1.9, 2.8, 0), Vector3(x + 1.9, 4.6, 0), Vector3(x - 1.9, 4.6, 0), Vector3.BACK, Color(.55, .75, .72, .28), 2)
func _side_wall() -> void: # visual cladding of the closed western border, 8 m per piece
	for i in 4: box(at(0, -3.0 + i * 2.0, 1.0), Vector3(.24, 2.2, 1.96), tone(Color("8a867a")))
	for i in 5: beam(at(0, -4.0 + i * 2.0, 2.0), at(0, -4.0 + i * 2.0, 2.9), .07, STEEL)
	for y: float in [2.35, 2.8]: beam(at(0, -4, y), at(0, 4, y), .04, STEEL)
func _gate(words: String, half: float) -> void:
	for s: float in [-1.0, 1.0]:
		block(Vector3(0, 1.5, s * half), Vector3(.6, 3.0, .6), Color("8a867a"))
		box(Vector3(0, 3.1, s * half), Vector3(.4, .2, .4), WARM, 1)
		for k in 4: box(Vector3(0, .4 + k * .3, s * half), Vector3(.64, .15, .64), DARK if k % 2 else Color("c79a2d"))
	board(words, Vector3(.8 + words.length() * .3, 3.0, -half - .2), .5, Color("245a49"), Color("eee5c9"))
	light(Vector3(0, 3.6, 0), WARM, 2.0, 9)
func _portal() -> void: # collapsed tunnel mouth where the main street ends
	for s: float in [-1.0, 1.0]: box(Vector3(.4, 3.5, s * 7.0), Vector3(1.6, 7, 3.6), CONCRETE)
	box(Vector3(.4, 6.6, 0), Vector3(1.6, 1.8, 14), CONCRETE.lightened(.05)); box(Vector3(1.4, 3, 0), Vector3(.4, 6, 11), Color("0c0e0f"))
	for i in 26: blob(Vector3(rnd(.2, 1.2), rnd(.1, 2.6), rnd(-5, 5)), Vector3.ONE * rnd(.4, 1.0), tone(Color("6d6b63")), 6, .25)
	for z: float in [-3.6, 0.0, 3.6]: box(Vector3(-.6, .5, z), Vector3(.6, 1, 2.6), Color("a5a293")); box(Vector3(-.92, .7, z), Vector3(.05, .25, 2.4), Color("ff6a30"), 1)
	light(Vector3(-1.6, 2.6, 0), Color("ff6a40"), 2.2, 10)
func _street() -> void: # pavement, lamps, planted trees and wrecks; nothing solid between z 39.6 and 44.4
	for i in 16:
		var x: float = -11.25 + i * 1.5; var gx: float = org.x + x
		if absf(gx - _river(42.0)) < 12.6: continue
		for s: float in [-1.0, 1.0]:
			if s > 0.0 and (absf(gx - 100.0) < 4.2 or absf(gx - 216.0) < 4.0 or absf(gx - 268.0) < 3.4): continue
			box(Vector3(x, .03, s * 6.5), Vector3(1.46, .06, 2.4), tone(Color("86796c") if i % 4 else Color("9b8b45"), .08))
	var here: Vector3 = org
	for gx: float in [100.0, 216.0]: # crossings
		if absf(gx - here.x) > 12.0: continue
		for sx: float in [-6.4, 5.0]:
			for i in 10: flat(gx - here.x + sx, -4.9 + i, gx - here.x + sx + 1.6, -4.4 + i, .075, tone(Color("d5d1c2"), .1))
		text("서행", Vector3(gx - here.x - 12.0, .075, 3.4), Vector3(0, 0, -1.5), Vector3(2.4, 0, 0), .16, Color("d5d1c2"), 0)
	for i in 2:
		var x: float = here.x - 7.0 + i * 12.0; var s: float = -1.0 if i else 1.0
		if absf(x - _river(42.0)) > 13.0 and absf(x - 100.0) > 5.0 and absf(x - 216.0) > 5.0:
			place(x, 42.0 + s * 6.0); lamp(5.4, Vector3(0, 0, -s * 1.5))
	for i in 5:
		var x: float = here.x + rnd(-11, 11); var s: float = -1.0 if rng.randf() < .5 else 1.0
		if absf(x - _river(42.0)) < 15.0 or absf(x - 100.0) < 8.0 or absf(x - 216.0) < 8.0 or absf(x - 268.0) < 7.0 or x < 47.0 or x > 276.0 or _supply_near(x, 42.0 + s * 7.4, 2.4): continue
		if i < 2:
			place(x, 42.0 + s * 3.75 + s * .1, PI * .5 + rnd(-.05, .05)) # parked against the kerb
			car(tone([Color("6c7c85"), Color("8a4835"), Color("b8b4a5"), Color("314b5c")][rng.randi() % 4]))
		elif i < 4:
			place(x, 42.0 + s * 7.3); cyl(Vector3.ZERO, .16, .1, 2.6, Color("4b392c"), 5); solid(Vector3(0, 1, 0), Vector3(.4, 2, .4))
			for k in 3: blob(Vector3(rnd(-.5, .5), 2.9 + k * .5, rnd(-.5, .5)), Vector3(1.0, .7, 1.0), tone(Color("b58a35")), 6)
		else:
			place(x, 42.0 + s * 7.2)
			for k in 4: blob(Vector3(rnd(-.7, .7), .25, rnd(-.3, .3)), Vector3(.35, .32, .32), [DARK, Color("c5c4b5"), Color("9a8f4b")][k % 3])
func car(c: Color) -> void:
	solid(Vector3(0, .8, 0), Vector3(1.7, 1.6, 4.2))
	box(Vector3(0, .62, 0), Vector3(1.7, .6, 4.2), c, 3); box(Vector3(0, 1.12, .2), Vector3(1.55, .5, 2.2), Color("1c282d"), 3); box(Vector3(0, 1.4, .2), Vector3(1.4, .08, 1.8), c, 3)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.3, 1.3]: cyl(Vector3(sx * .87 + .1, .34, sz), .34, .34, .2, DARK, 9, 0, Basis(Vector3.BACK, PI * .5))
		box(Vector3(sx * .6, .7, -2.1), Vector3(.4, .18, .06), Color("bfc3b5")); box(Vector3(sx * .62, .7, 2.1), Vector3(.35, .18, .06), Color("8d2820"))
func _stream() -> void: # 12 m of river surface
	var mid: float = org.z
	world()
	for i in 6:
		var z: float = mid - 6.0 + i * 2.0; var z2: float = minf(z + 2.0, 160.0)
		quad(Vector3(_river(z) - 6.6, _bed(z) + .5, z), Vector3(_river(z) + 6.6, _bed(z) + .5, z), Vector3(_river(z2) + 6.6, _bed(z2) + .5, z2), Vector3(_river(z2) - 6.6, _bed(z2) + .5, z2), Vector3.UP, Color.WHITE, 4)
	for i in 9: # reeds and boulders on the banks
		var z: float = mid + rnd(-6, 6); var x: float = _river(z) + (rnd(5.6, 8.0) if i % 2 else rnd(-8.0, -5.6))
		if absf(z-42)<6.7 or absf(z-87)<4.1 or absf(z-134)<2.9: continue
		if i % 3 == 0: blob(_skin(Vector3(x, 0, z), .1), Vector3(rnd(.3, .7), rnd(.2, .45), rnd(.3, .6)), tone(Color("77766d")), 6)
		else:
			for k in 5: cyl(_skin(Vector3(x + rnd(-.5, .5), 0, z + rnd(-.5, .5)), 0.0), .035, .01, rnd(.7, 1.4), tone(Color("8d8a55")), 3)
func _bridge(run: float, half: float, kind: int) -> void:
	var c: Color = [Color("4a4d4d"), Color("8b877a"), WOOD][kind]
	if kind == 2:
		for i in 48: box(Vector3(-run * .5 + .25 + i * .5, -.03, 0), Vector3(.44, .12, half * 2), tone(c, .14))
	else:
		box(Vector3(0, -.22, 0), Vector3(run, .5, half * 2), c)
		for i in 8: flat(-run * .5 + i * 3.0 + .5, -.07, -run * .5 + i * 3.0 + 2.3, .07, .05, Color("c79a2d"))
		for x: float in [-5.0, 5.0]: box(Vector3(x, -1.7, 0), Vector3(1.0, 2.6, half * 1.7), CONCRETE.darkened(.15))
	for s: float in [-1.0, 1.0]:
		var z: float = s * (half - .12)
		solid(Vector3(0, .6, z), Vector3(run, 1.2, .2))
		for i in 9: box(Vector3(-run * .5 + i * run / 8.0, .55, z), Vector3(.14, 1.1, .14), STEEL if kind < 2 else WOOD)
		for y: float in [.55, 1.08]: beam(Vector3(-run * .5, y, z), Vector3(run * .5, y, z), .08, STEEL if kind < 2 else WOOD.lightened(.2))
		if kind == 2: # suspension cables
			for i in 8:
				var t0: float = i / 4.0 - 1.0; var t1: float = (i + 1) / 4.0 - 1.0
				beam(Vector3(t0 * run * .5, 1.2 + t0 * t0 * 2.0, z), Vector3(t1 * run * .5, 1.2 + t1 * t1 * 2.0, z), .07, STEEL)
			for x: float in [-run * .5, run * .5]: box(Vector3(x, 1.7, z), Vector3(.3, 3.4, .3), WOOD)
		if kind == 0:
			for x: float in [-7.0, 7.0]:
				box(Vector3(x, 1.7, z), Vector3(.2, 1.4, .2), DARK); blob(Vector3(x, 2.6, z), Vector3.ONE * .24, Color("ffe2ae"), 7, 0, 1)
	board(["동부교", "농로교", "출렁다리"][kind], Vector3(-run * .5 + 2.0, 1.75, -half + .1), .42, Color("245a49"), Color("eee5c9"))
	light(Vector3(0, 2.8, 0), Color("ffe2ae") if kind < 2 else WARM, 2.4, 13)


# ---- town ----
func panes(w: float, y: float, z: float, n: int, odds := .2) -> void: # windows on a south face
	for i in n:
		var x: float = -w * .5 + (i + .5) * w / n; var lit: bool = rng.randf() < odds
		box(Vector3(x, y, z), Vector3(1.5, 1.35, .12), Color("c3bca8")); box(Vector3(x, y, z), Vector3(1.3, 1.15, .18), tone(WARM.darkened(.25)) if lit else Color("29373d"), 1 if lit else 3)
func _block(w: float, d: float, h: float, c: Color, words: String, front: float) -> void:
	block(Vector3(0, h * .5, 0), Vector3(w, h, d), c)
	flat(-w * .5, -d * .5, w * .5, d * .5, h + .03, tone(Color("477a61"), .1)) # Korean green waterproofed roof
	for e: float in [-1.0, 1.0]: box(Vector3(e * w * .5, h + .3, 0), Vector3(.22, .7, d + .2), c.lightened(.12)); box(Vector3(0, h + .3, e * d * .5), Vector3(w, .7, .22), c.lightened(.12))
	for f in floori(h / 2.8):
		box(Vector3(0, f * 2.8 + 2.75, 0), Vector3(w + .16, .14, d + .16), c.lightened(.18))
		if f > 0 or front < 0.0: panes(w - 1.0, f * 2.8 + 1.6, d * .5, floori(w / 2.4))
	var glow: Color = [Color("c8ffe0"), Color("ffd9a0"), Color("bfe4ff")][rng.randi() % 3]
	box(Vector3(0, 1.4, front * d * .5), Vector3(w - 2.0, 2.2, .2), glow.darkened(.12), 1); box(Vector3(0, 2.75, front * (d * .5 + .3)), Vector3(w - 1.0, .14, .8), tone(Color("3aa58a")))
	for i in 5: box(Vector3(-w * .5 + 1.0 + i * (w - 2.0) / 4.0, 1.4, front * (d * .5 + .1)), Vector3(.1, 2.4, .12), DARK)
	light(Vector3(0, 2.3, front * (d * .5 + 1.6)), glow, 2.2, 8)
	board(words, Vector3(0, h + 1.0 if front < 0.0 else 3.7, d * .5 + .12), .8, Color("23302f"), [Color("9dffcf"), Color("ffb27a"), Color("ffe9b8")][rng.randi() % 3])
	cyl(Vector3(w * .25, h + .1, -d * .2), .95, .85, 1.5, [Color("d1a531"), Color("3b719b")][rng.randi() % 2], 10)
	for i in 2: box(Vector3(-w * .3 + i * 1.3, h + .4, -d * .1), Vector3(.85, .7, .5), Color("a9aaa1"))
func _clinic() -> void: # main ward, annex, triage tents and an ambulance
	var white := Color("b9c2bd")
	block(Vector3(0, 3.6, 0), Vector3(22, 7.2, 9), white); flat(-11, -4.5, 11, 4.5, 7.23, Color("6d7f79"))
	block(Vector3(16, 1.9, 0), Vector3(6, 3.8, 8), white.darkened(.1)); box(Vector3(12, 2.7, 0), Vector3(2.4, .3, 2.6), STEEL)
	panes(20.0, 5.0, 4.5, 8, .35)
	for i in 2: box(Vector3(-6.0 + i * 12.0, 1.6, 4.52), Vector3(5, 1.8, .1), Color("29373d"), 3)
	box(Vector3(0, 1.4, 4.55), Vector3(4.4, 2.6, .12), Color("d8fff0"), 1); box(Vector3(0, 3.1, 5.8), Vector3(7, .22, 2.8), white.lightened(.2))
	board("한빛의원", Vector3(-4, 8.0, 4.4), 1.1, Color("1f3a34"), Color("9dffcf"))
	box(Vector3(6.5, 8.2, 4.4), Vector3(.7, 2.1, .2), Color("4dff9b"), 1); box(Vector3(6.5, 8.2, 4.4), Vector3(2.1, .7, .2), Color("4dff9b"), 1)
	light(Vector3(0, 3, 7.4), Color("c8ffe8"), 3.0, 12); light(Vector3(6.5, 7.6, 6), Color("4dff9b"), 1.6, 9)
	for x: float in [-9.4, -3.4]: # triage tents with cots
		for sg: float in [-1.0, 1.0]: box(Vector3(x, 2.1, 7.2 + sg * .8), Vector3(4.2, .07, 1.8), Color("c9cdbb"), 0, Basis(Vector3.RIGHT, sg * .4))
		for sx: float in [-1.9, 1.9]: box(Vector3(x + sx, 1.0, 5.9), Vector3(.08, 2, .08), STEEL); box(Vector3(x + sx, 1.0, 8.5), Vector3(.08, 2, .08), STEEL)
		block(Vector3(x, .35, 7.2), Vector3(1.9, .7, .8), Color("7f9a94")); light(Vector3(x, 1.7, 7.2), WARM, 1.4, 6)
	block(Vector3(7, 1.25, 8), Vector3(5.2, 2.3, 2.1), Color("c5c8c0"), 3); box(Vector3(7, 1.3, 9.08), Vector3(5.1, .3, .04), Color("b5382c")) # ambulance
	box(Vector3(9.2, 1.7, 8), Vector3(.9, .8, 2.14), Color("1c282d"), 3); box(Vector3(8, 2.5, 8), Vector3(.5, .2, 1.4), Color("ff4030"), 1); light(Vector3(8, 3, 9), Color("ff4a38"), 1.4, 8)
	for sx: float in [5.2, 8.8]: cyl(Vector3(sx, .4, 9.0), .4, .4, .14, DARK, 9, 0, Basis(Vector3.RIGHT, PI * .5))
func _market() -> void: # stall rows below strings of bulbs
	for iz in 2:
		for ix in 5:
			var p := Vector3(-9.5 + ix * 4.8, 0, -4.0 + iz * 5.4); var cloth: Color = tone([Color("cf5c2b"), Color("3566a0"), Color("3f7a52"), Color("b99a3a")][(ix + iz) % 4])
			block(p + Vector3(0, .5, 0), Vector3(3.0, 1.0, 1.5), tone(WOOD))
			for sx: float in [-1.5, 1.5]: box(p + Vector3(sx, 1.2, -.7), Vector3(.07, 2.4, .07), STEEL); box(p + Vector3(sx, 1.05, .8), Vector3(.07, 2.1, .07), STEEL)
			box(p + Vector3(0, 2.3, .05), Vector3(3.4, .07, 1.9), cloth, 0, Basis(Vector3.RIGHT, .16))
			for k in 6: blob(p + Vector3(-1.2 + k * .48, 1.08, rnd(-.4, .4)), Vector3(.2, .16, .2), [Color("a13c28"), Color("809450"), Color("c98a35")][(ix + k) % 3], 5)
			blob(p + Vector3(0, 1.9, .6), Vector3.ONE * .13, WARM, 6, 0, 1)
		light(Vector3(-5, 2.6, -2.6 + iz * 5.4), Color("ffb066"), 2.6, 10); light(Vector3(6, 2.6, -2.6 + iz * 5.4), Color("ffb066"), 2.6, 10)
	for i in 22: blob(Vector3(-11.5 + i * 1.1, 3.6 - absf(sin(i * .57)) * .5, 6.6), Vector3.ONE * .09, WARM if i % 3 else Color("ff8a70"), 5, 0, 1)
	for sx: float in [-1.0, 1.0]: block(Vector3(sx * 5, 2.2, 7.6), Vector3(.4, 4.4, .4), Color("8f3f32"))
	board("동부시장", Vector3(0, 4.8, 7.6), 1.1, Color("6f2a22"), Color("ffe9b8"))
func shell(w: float, d: float, h: float, gap: float, c: Color) -> void: # roofless walls with a south doorway
	block(Vector3(0, h * .5, -d * .5), Vector3(w, h, .4), c); block(Vector3(-w * .5, h * .5, 0), Vector3(.4, h, d), c); block(Vector3(w * .5, h * .35, 0), Vector3(.4, h * .7, d), c)
	var side: float = (w - gap) * .5
	for s: float in [-1.0, 1.0]: block(Vector3(s * (gap + side) * .5, h * .22, d * .5), Vector3(side, h * .44, .4), c.lightened(.05))
func _factory() -> void: # gutted hall: open roof trusses, dead machines, chimney and tanks
	shell(32, 13, 7.0, 7.0, Color("7a6a5c"))
	for ix in 8:
		for iz in 3: flat(-15.8 + ix * 3.95, -6.3 + iz * 4.2, -11.9 + ix * 3.95, -2.15 + iz * 4.2, .05, tone(Color("6d6c66"), .1))
	for i in 5:
		var x: float = -14.0 + i * 7.0
		beam(Vector3(x, 6.6, -6.3), Vector3(x, 5.0, 6.3), .2, Color("6b4436")); beam(Vector3(x, 5.0, 6.3), Vector3(x, 0, 6.3), .2, Color("6b4436"))
		if i < 4 and i != 1: box(Vector3(x + 3.5, 6.9, -4.6), Vector3(6.6, .1, 3.4), tone(Color("5d6a6b")), 0, Basis(Vector3.RIGHT, .3))
	for p: Vector2 in [Vector2(-9, -2), Vector2(9, -2.5), Vector2(0, -3)]:
		block(Vector3(p.x, .8, p.y), Vector3(4, 1.6, 2.4), tone(Color("4f6a5b"))); cyl(Vector3(p.x - .8, 1.6, p.y), .6, .6, 1.0, STEEL, 10); box(Vector3(p.x + 1.2, 1.9, p.y + .6), Vector3(.8, .6, .4), Color("9fb8a8")); box(Vector3(p.x + 1.2, 1.9, p.y + .82), Vector3(.12, .12, .04), Color("ff5038"), 1)
	cyl(Vector3(18.5, 0, -4.5), 1.4, .95, 13.2, Color("8d5444"), 12); solid(Vector3(18.5, 3, -4.5), Vector3(2.6, 6, 2.6)) # chimney
	for y: float in [9.0, 11.4]: cyl(Vector3(18.5, y, -4.5), 1.22, 1.18, .6, Color("c9c3b0"), 12)
	blob(Vector3(18.5, 13.5, -4.5), Vector3.ONE * .26, Color("ff3829"), 6, 0, 1)
	for z: float in [-4.6, .0]: cyl(Vector3(-19, 0, z), 2.0, 2.0, 4.6, tone(Color("8b8f86")), 14); solid(Vector3(-19, 2.2, z), Vector3(3.5, 4.4, 3.5))
	board("제일공업", Vector3(-9.6, 4.2, 6.7), 1.0, Color("3a3330"), Color("ffb27a"))
	light(Vector3(-9, 3.4, 1.5), Color("ffb070"), 2.4, 11); light(Vector3(9, 3.4, 1), Color("9fc8ff"), 2.0, 11); light(Vector3(0, 3.6, 8), WARM, 2.0, 9)
func _terminal() -> void: # ticket hall, platform roof and three stranded buses
	block(Vector3(0, 2.6, 0), Vector3(24, 5.2, 6.4), Color("9aa09a")); flat(-12, -3.2, 12, 3.2, 5.23, Color("536a72"))
	box(Vector3(0, 1.6, 3.25), Vector3(20, 2.4, .1), Color("bfe4ff").darkened(.25), 1)
	for i in 9: box(Vector3(-10 + i * 2.5, 1.6, 3.32), Vector3(.14, 2.6, .1), DARK)
	board("동부터미널", Vector3(0, 6.1, 3.2), 1.1, Color("1d3550"), Color("cfe8ff"))
	box(Vector3(0, 3.6, 4.6), Vector3(23, .16, 2.8), Color("c5b98f")); light(Vector3(-6, 3, 5), Color("cfe8ff"), 2.4, 10); light(Vector3(6, 3, 5), Color("cfe8ff"), 2.4, 10)
	for i in 3:
		var x: float = -9.0 + i * 8.0; var c: Color = [Color("9d3f33"), Color("3d6b52"), Color("b9b6a4")][i]
		block(Vector3(x, 1.6, 8), Vector3(2.5, 2.5, 9), c, 3); box(Vector3(x, 1.95, 8), Vector3(2.54, .9, 8.2), Color("1c282d"), 3); box(Vector3(x, 1.8, 12.52), Vector3(2.2, 1.2, .06), Color("263840"), 3)
		for sx: float in [-.8, .8]: box(Vector3(x + sx, .75, 12.53), Vector3(.35, .2, .06), Color("ffe6b0"), 1 if i == 1 else 0)
		for sz: float in [4.8, 10.8]: box(Vector3(x, .42, sz), Vector3(2.6, .8, .85), DARK)
func _park() -> void:
	for i in 40: flat(-8.0 + (i % 8) * 1.6, -4.0 + floori(i / 8.0) * 1.6, -6.45 + (i % 8) * 1.6, -2.45 + floori(i / 8.0) * 1.6, .06, tone(Color("a5794a") if i % 2 else Color("4f7d6c"), .08))
	box(Vector3(-4, 1.5, -1.6), Vector3(1.6, .14, 1.6), Color("c79a2d")); solid(Vector3(-4, .9, 0), Vector3(1.6, 1.8, 4.6)) # slide
	for sx: float in [-.7, .7]: box(Vector3(-4 + sx, 1.3, -2.3), Vector3(.12, 2.6, .12), Color("b34332")); box(Vector3(-4 + sx, .9, -.9), Vector3(.12, 1.8, .12), Color("b34332"))
	box(Vector3(-4, .85, .8), Vector3(1.0, .1, 3.6), Color("3b719b"), 3, Basis(Vector3.RIGHT, .42))
	for sx: float in [-2.2, 2.2]: beam(Vector3(4 + sx, 0, .4), Vector3(4 + sx, 2.6, 1), .12, Color("3f7a52")); beam(Vector3(4 + sx, 0, 1.6), Vector3(4 + sx, 2.6, 1), .12, Color("3f7a52")); solid(Vector3(4 + sx, 1, 1), Vector3(.3, 2, 1.2))
	beam(Vector3(1.8, 2.6, 1), Vector3(6.2, 2.6, 1), .12, Color("3f7a52"))
	for x: float in [3.0, 5.0]: box(Vector3(x, .6, 1), Vector3(.6, .06, .3), DARK); beam(Vector3(x - .25, .6, 1), Vector3(x - .25, 2.6, 1), .03, STEEL); beam(Vector3(x + .25, .6, 1), Vector3(x + .25, 2.6, 1), .03, STEEL)
	for x: float in [-9.0, 9.0]: block(at(x, 3, .25), Vector3(1.8, .5, .6), WOOD)
	place(196.0, 51.0); lamp(3.8, Vector3(-.8, 0, .5), Color("bfe4ff"))


# ---- farm valley ----
func _paddy(w: float, d: float) -> void: # flooded terraces with bunds and stubble
	flat(-w * .5, -d * .5, w * .5, d * .5, .05, Color("35464a"), 3)
	for i in 4: box(Vector3(-w * .5 + i * w / 3.0, .1, 0), Vector3(.55, .2, d), tone(Color("6a603f")))
	for z: float in [-d * .5, 0.0, d * .5]: box(Vector3(0, .11, z), Vector3(w + .5, .22, .55), Color("6d6541"))
	for i in 190: cyl(Vector3(-w * .5 + .6 + (i % 19) * (w - 1.2) / 18.0, .05, -d * .5 + .9 + floori(i / 19.0) * (d - 1.8) / 9.0 + rnd(-.1, .1)), .1, .04, rnd(.15, .34), tone(Color("a28c50")), 3)
	place(org.x + 6.0, org.z + d * .5 + 1.2); beam(Vector3.ZERO, Vector3(0, 2, 0), .1, WOOD); beam(Vector3(-.8, 1.45, 0), Vector3(.8, 1.45, 0), .09, WOOD) # scarecrow
	box(Vector3(0, 1.2, 0), Vector3(.75, .8, .25), Color("825047")); blob(Vector3(0, 1.95, 0), Vector3.ONE * .22, Color("b7a47c")); cyl(Vector3(0, 2.05, 0), .5, 0, .3, Color("a3853f"))
func _field(w: float, d: float, crop: int) -> void:
	for i in floori(d / 1.4):
		var z: float = -d * .5 + .7 + i * 1.4
		for k in floori(w / 2.0): box(at(-w * .5 + 1.0 + k * 2.0, z, .04), Vector3(2.0, .16, .75), tone(Color("594431"), .1))
		for k in floori(w / 1.1):
			if rng.randf() < .12: continue
			var p: Vector3 = at(-w * .5 + .5 + k * 1.1 + rnd(-.1, .1), z, .22)
			if crop == 0: blob(p, Vector3(.33, .25, .33), tone(Color("809450"), .2), 5)
			else: box(p + Vector3.UP * .35, Vector3(.05, .9, .05), WOOD); blob(p + Vector3.UP * .3, Vector3(.24, .35, .24), Color("a13c28") if k % 3 == 0 else Color("4e6337"), 4)
func _greenhouse() -> void: # vinyl tunnel lit by grow lamps
	solid(Vector3(0, 1.4, 0), Vector3(6, 2.8, 15))
	for i in 8:
		for k in 8:
			var a := Vector3(cos(PI * k / 8.0) * 3, sin(PI * k / 8.0) * 2.9, -7.5 + i * 2.14); var b := Vector3(cos(PI * (k + 1) / 8.0) * 3, sin(PI * (k + 1) / 8.0) * 2.9, a.z)
			beam(a, b, .06, Color("b6bdb5"))
			if i < 7 and not (i == 4 and k in [2, 3]): quad(a, b, b + Vector3(0, 0, 2.14), a + Vector3(0, 0, 2.14), Vector3(a.x + b.x, a.y + b.y, 0).normalized(), Color(.78, .88, .8, .27), 2)
	for i in 36: blob(Vector3(-1.8 + (i % 4) * 1.2, .4, -6.8 + floori(i / 4.0) * 1.6), Vector3(.35, .45, .4), tone(Color("5b8440"), .2), 5)
	box(Vector3(0, 2.6, 0), Vector3(.08, .06, 13), Color("ffd3e6"), 1); light(Vector3(0, 2.1, 0), Color("ffc0d0"), 2.0, 9)
func gable(w: float, d: float, y: float, c: Color) -> void:
	for sg: float in [-1.0, 1.0]:
		box(Vector3(0, y + d * .11, sg * d * .27), Vector3(w + 1.2, .16, d * .6), c, 0, Basis(Vector3.RIGHT, sg * .4))
		for i in floori(w / .8): box(Vector3(-w * .5 + i * .8, y + d * .11 + .1, sg * d * .27), Vector3(.12, .12, d * .6), c.darkened(.15), 0, Basis(Vector3.RIGHT, sg * .4))
	box(Vector3(0, y + d * .23, 0), Vector3(w + 1.3, .2, .4), c.darkened(.2))
func _barn() -> void: # abandoned cattle shed and feed silos
	block(Vector3(0, 1.6, 0), Vector3(18, 3.2, 9), Color("8a5a45")); gable(18, 9, 3.2, Color("5f6a6c"))
	for i in 5: box(Vector3(-7.2 + i * 3.6, 1.5, 4.52), Vector3(2.4, 2.4, .1), Color("1d1a18")); beam(Vector3(-8.4 + i * 3.6, .4, 4.6), Vector3(-6.0 + i * 3.6, 2.6, 4.6), .12, Color("c8bfa8"))
	for z: float in [-3.0, 2.0]:
		cyl(Vector3(11.4, 0, z), 1.7, 1.7, 5.2, tone(Color("b9bdb5")), 14, 3); cyl(Vector3(11.4, 5.2, z), 1.8, .2, 1.1, Color("6d7674"), 14); solid(Vector3(11.4, 2.5, z), Vector3(3.0, 5, 3.0))
	for i in 5: block(Vector3(-7.5 + (i % 3) * 1.7, .6, 7.0 + floori(i / 3.0) * 1.7), Vector3(1.2, 1.2, 1.2), tone(Color("d0d0bd"), .07))
	board("폐축사", Vector3(3, 3.6, 5.1), .7, Color("4a3a30"), Color("ffd9a0")); light(Vector3(2, 3, 6.4), WARM, 2.4, 10)
func _hall() -> void: # village hall under a lit eave, with a flagpole and onggi jars
	block(Vector3(0, 1.6, 0), Vector3(13, 3.2, 7), Color("c0b595")); gable(13, 7, 3.1, Color("355c70"))
	panes(12.0, 1.7, 3.5, 5, .5); board("마을회관", Vector3(0, 3.5, 4.3), .7, Color("5a4634"), Color("ffe9b8"))
	box(Vector3(0, .2, 4.1), Vector3(9, .4, 1.1), WOOD); light(Vector3(0, 2.6, 5.4), WARM, 2.8, 10)
	cyl(Vector3(8.4, 0, 2.5), .07, .05, 6.4, Color("c9c6b4"), 6); solid(Vector3(8.4, 1, 2.5), Vector3(.3, 2, .3)); box(Vector3(9.0, 5.7, 2.5), Vector3(1.2, .8, .04), Color("d8d4c4"))
	for i in 8: blob(Vector3(-8.4 + (i % 4) * .8, .45, 2.6 + floori(i / 4.0) * .8), Vector3(.36, .5, .36), tone(Color("633b2b")), 8, 0, 3)
	solid(Vector3(-7.2, .5, 3.0), Vector3(3.0, 1.0, 1.6))
func _tractor() -> void:
	solid(Vector3(0, .9, 0), Vector3(1.8, 1.8, 3.4)); box(Vector3(0, 1.0, -.7), Vector3(.9, .8, 1.9), Color("a63a2a"), 3); box(Vector3(0, 1.1, .8), Vector3(1.3, .5, 1.1), Color("a63a2a"), 3)
	for sx: float in [-.75, .75]:
		cyl(Vector3(sx + .15, .75, .8), .75, .75, .3, DARK, 12, 0, Basis(Vector3.BACK, PI * .5)); cyl(Vector3(sx * .8 + .1, .42, -1.2), .42, .42, .2, DARK, 10, 0, Basis(Vector3.BACK, PI * .5)); box(Vector3(sx * .8, 1.9, 1.2), Vector3(.07, 1.4, .07), STEEL)
	box(Vector3(0, 2.6, .8), Vector3(1.5, .08, 1.4), Color("a63a2a"), 3)
func _pump() -> void: # river pumping station
	block(Vector3(0, 1.7, 0), Vector3(6, 3.4, 5), Color("7f8a86")); box(Vector3(0, 3.5, 0), Vector3(6.6, .24, 5.6), Color("55605e")); panes(5.0, 1.8, 2.5, 2, .9)
	for z: float in [-1.4, .2]: beam(at(-3, z, .9), at(-12, z, .6), .5, Color("3b719b"), 3)
	board("양수장", Vector3(0, 4.3, 2.5), .7, Color("1d3550"), Color("cfe8ff")); light(Vector3(0, 2.8, 4), Color("bfe4ff"), 2.4, 9)
func _orchard() -> void: # persimmon trees
	var here: Vector3 = org
	for i in 6:
		var x: float = here.x - 4.5 + (i % 3) * 4.5; var z: float = here.z - 2.0 + floori(i / 3.0) * 4.0
		if _supply_near(x, z, 2.2): continue
		place(x, z, rnd(0, TAU)); cyl(Vector3.ZERO, .22, .13, 1.9, WOOD, 6); solid(Vector3(0, 1, 0), Vector3(.5, 2, .5))
		for k in 4: beam(Vector3(0, 1.6, 0), Vector3(cos(k * 1.6) * 1.1, 2.6 + (k % 2) * .3, sin(k * 1.6) * 1.1), .09, WOOD)
		for k in 9: blob(Vector3(rnd(-1.3, 1.3), rnd(2.1, 3.3), rnd(-1.3, 1.3)), Vector3.ONE * .13, Color("d86c25"), 5)
func _reservoir() -> void: # drought-shrunk lake, intake tower on a pier, warning sign
	for i in 28: # water stays wading-deep, so nobody can be trapped below it
		var a: float = TAU * i / 28.0; var b: float = TAU * (i + 1) / 28.0; var y: float = -.75 - org.y
		put(Vector3(0, y, 0), Vector3(cos(a) * 14.6, y, sin(a) * 9.8), Vector3(cos(b) * 14.6, y, sin(b) * 9.8), Vector3.UP, Color.WHITE, Color.WHITE, Color.WHITE, 4)
	block(Vector3(0, 2.4, 0), Vector3(4, 5.6, 4), Color("8f948c")); box(Vector3(0, 5.3, 0), Vector3(4.8, .3, 4.8), Color("55605e")); panes(3.4, 3.9, 2.0, 1, 1.0)
	box(Vector3(0, 5.8, 0), Vector3(.3, .8, .3), STEEL); blob(Vector3(0, 6.4, 0), Vector3.ONE * .22, Color("ff3829"), 6, 0, 1); light(Vector3(0, 4.4, 3.4), Color("9fd0ff"), 3.0, 15)
	for i in 9: # broken gangway above the mud
		if i != 5: box(Vector3(2.8 + i * 1.6, 2.6, 0), Vector3(1.5, .12, 1.3), tone(WOOD)); box(Vector3(2.8 + i * 1.6, 1.0, .5), Vector3(.14, 3.2, .14), STEEL)
	place(236.0, 97.0); block(Vector3(-1.6, 1, 0), Vector3(.14, 2, .14), STEEL); block(Vector3(1.6, 1, 0), Vector3(.14, 2, .14), STEEL); board("저수지", Vector3(0, 2.1, 0), .8, Color("1d3550"), Color("cfe8ff"))
	place(228.0, 103.4); lamp(4.6, Vector3(0, 0, -1.2), Color("cfe8ff")); place(254.0, 106.6); lamp(4.6, Vector3(0, 0, -1.2), Color("cfe8ff"))


# ---- mountain pass ----
func conifer(p: Vector3, h: float) -> void:
	cyl(p, .2, .1, h * .5, Color("4b392c"), 5)
	for k in 4: cyl(p + Vector3(rnd(-.08, .08), h * (.2 + k * .19), rnd(-.08, .08)), h * (.29 - k * .055), 0, h * .32, tone(Color("2d4937").lightened(k * .035), .1), 7, 0, Basis(Vector3.UP, rnd(0, 1)))
func _woods(c: int, count: int) -> void:
	for i in count:
		var x: float = X0 + (c % COLS + rng.randf()) * CHUNK; var z: float = Z0 + (floori(float(c) / COLS) + rng.randf()) * CHUNK
		var tree: bool = rng.randf() < .7; var tall: float = rnd(3.0, 4.6); var r: float = rnd(.4, 1.2); var spin: float = rnd(0, TAU)
		if c % COLS < 10 and not _wild(x, z): continue
		if z > 157.4 or (x > 280.0 and x < 284.0): continue
		place(x, z, spin)
		if tree: conifer(Vector3(0, -.15, 0), tall); solid(Vector3.UP, Vector3(.5, 2, .5))
		else:
			blob(Vector3(0, r * .3, 0), Vector3(r, r * .8, r * .85), tone(Color("77766d"), .16), 7, .24)
			if r > .6: solid(Vector3(0, r * .4, 0), Vector3(r * 1.5, r * 1.3, r * 1.3))
func _wild(x: float, z: float) -> bool: # clear of roads, water, landmarks and search boxes
	if x < 43.5 or z < 60.0 or absf(x - _river(z)) < 8.0 or _lake(x, z) < 1.25 or rd[_gz(z) * NX + _gx(x)] < 2.2 or _supply_near(x, z, 2.6) or _claimed(x, z, 1.4): return false
	if Rect2(171, 61, 36, 20).has_point(Vector2(x, z)) or Rect2(173, 91, 27, 13).has_point(Vector2(x, z)) or Rect2(106, 107, 20, 8).has_point(Vector2(x, z)): return false
	for p: Array in PADS:
		var x0: float = p[0]; var z0: float = p[1]; var x1: float = p[2]; var z1: float = p[3]
		if x > x0 and x < x1 and z > z0 and z < z1: return false
	return true
func _camp() -> void: # ring of tents around a live fire
	for p: Vector2 in [Vector2(-5, -1), Vector2(0, -2.4), Vector2(5, -1)]:
		var c: Color = tone([Color("b5682f"), Color("3f6f7d"), Color("6d7a3c")][floori(p.x / 5.0) + 1]); solid(Vector3(p.x, .8, p.y), Vector3(2.6, 1.6, 2.8))
		for s: float in [-1.0, 1.0]: quad(Vector3(p.x, 1.8, p.y - 1.4), Vector3(p.x, 1.8, p.y + 1.4), Vector3(p.x + s * 1.4, .02, p.y + 1.5), Vector3(p.x + s * 1.4, .02, p.y - 1.5), Vector3(s, .75, 0).normalized(), c)
		put(Vector3(p.x, 1.8, p.y + 1.4), Vector3(p.x - 1.4, .02, p.y + 1.5), Vector3(p.x + 1.4, .02, p.y + 1.5), Vector3.BACK, c.darkened(.5), c.darkened(.3), c.darkened(.3), 0)
	for i in 8: blob(Vector3(cos(TAU * i / 8.0) * .7, .12, 2.6 + sin(TAU * i / 8.0) * .7), Vector3.ONE * .2, tone(Color("6d6b63")), 6)
	for i in 5: cyl(Vector3(rnd(-.25, .25), .05, 2.6 + rnd(-.25, .25)), .16, 0, rnd(.5, 1.0), [Color("ff8a3a"), Color("ffc65a")][i % 2], 5, 1)
	light(Vector3(0, 1.1, 2.6), Color("ff9040"), 3.4, 11)
	place(74.0, 124.0); board("야영장", Vector3(0, 1.7, 0), .5, WOOD, Color("ffe9b8")); block(Vector3(0, .7, -.05), Vector3(.16, 1.4, .16), WOOD)
func _bunker() -> void: # roofless command post behind sandbags
	shell(12, 7, 2.6, 2.6, Color("6f766a"))
	for ix in 6: flat(-5.8 + ix * 1.95, -3.3, -3.9 + ix * 1.95, 3.3, .05, tone(Color("5c5f58"), .1))
	box(Vector3(-3.4, 2.7, -1.8), Vector3(5.2, .3, 3.4), Color("5a6156")); for_sandbags()
	block(Vector3(3.6, .45, -2.4), Vector3(2.4, .9, 1.0), Color("59683b")); box(Vector3(3.6, 1.15, -2.5), Vector3(.8, .5, .3), Color("2c3430")); box(Vector3(3.6, 1.15, -2.33), Vector3(.6, .32, .04), Color("8fe0a0"), 1)
	beam(Vector3(5.6, 2.4, -3.2), Vector3(5.6, 8.2, -3.2), .1, STEEL); blob(Vector3(5.6, 8.3, -3.2), Vector3.ONE * .18, Color("ff3829"), 6, 0, 1)
	board("출입금지", Vector3(-4.2, 2.0, 3.9), .55, Color("7a2a22"), Color("ffe9b8"))
	light(Vector3(2.6, 2.0, -1.2), Color("8fe0a0"), 2.0, 7); light(Vector3(0, 2.6, 4.6), Color("ff5a40"), 2.0, 8)
func for_sandbags() -> void:
	for s: float in [-1.0, 1.0]:
		solid(Vector3(s * 4.6, .5, -5.1), Vector3(4.2, 1.0, .9))
		for y in 3:
			for i in 6: blob(Vector3(s * 4.6 - 1.75 + i * .7, .18 + y * .3, -5.1), Vector3(.42, .2, .36), tone(Color("8f8361")), 6, .1)
func _watch() -> void: # fire lookout on stilts
	solid(Vector3(0, 2, 0), Vector3(3.2, 4, 3.2))
	for sx: float in [-1.3, 1.3]:
		for sz: float in [-1.3, 1.3]: beam(Vector3(sx * 1.2, 0, sz * 1.2), Vector3(sx, 4.4, sz), .2, WOOD)
	for s: float in [-1.0, 1.0]: beam(Vector3(-1.5, .4, s * 1.5), Vector3(1.3, 4.0, s * 1.35), .1, WOOD); beam(Vector3(s * 1.5, .4, 1.5), Vector3(s * 1.35, 4.0, -1.3), .1, WOOD)
	box(Vector3(0, 4.5, 0), Vector3(3.8, .2, 3.8), WOOD); box(Vector3(0, 5.5, 0), Vector3(2.8, 1.9, 2.8), Color("7c5b41")); box(Vector3(0, 5.8, 0), Vector3(2.86, .8, 2.4), Color("ffd38a"), 1); box(Vector3(0, 5.8, 0), Vector3(2.4, .8, 2.86), Color("ffd38a"), 1)
	cyl(Vector3(0, 6.4, 0), 2.5, .1, 1.2, Color("8f3f32"), 4, 0, Basis(Vector3.UP, PI * .25))
	board("산불조심", Vector3(0, 3.6, 1.8), .6, Color("b34332"), Color("fff0c5")); light(Vector3(0, 4.0, 3.0), WARM, 3.0, 13)
func _pavilion() -> void: # octagonal pavilion beside a mineral spring
	cyl(Vector3.ZERO, 3.2, 3.1, .35, Color("8c8d85"), 8); solid(Vector3(0, .17, 0), Vector3(5.6, .34, 5.6))
	for i in 8:
		var d := Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0)); cyl(d * 2.5 + Vector3(0, .35, 0), .16, .15, 2.4, Color("8f3a2c"), 7); solid(d * 2.5 + Vector3(0, 1.4, 0), Vector3(.34, 2.4, .34))
	cyl(Vector3(0, 2.7, 0), 3.1, 2.9, .3, Color("2f6b5b"), 8); cyl(Vector3(0, 3.0, 0), 3.9, .3, 1.5, Color("39444a"), 8); blob(Vector3(0, 4.6, 0), Vector3(.25, .4, .25), Color("b9a64b"), 7)
	block(Vector3(-6.5, .4, .5), Vector3(2.2, .8, 1.4), Color("77766d")); box(Vector3(-6.5, .78, .5), Vector3(1.7, .06, .9), Color("3f7f8a"), 3); board("약수터", Vector3(-6.5, 1.7, -.4), .55, WOOD, Color("ffe9b8"))
	light(Vector3(0, 2.4, 0), WARM, 2.8, 10); light(Vector3(-6.5, 1.8, 1.4), Color("9fe8ff"), 1.8, 7)
func _mine() -> void: # sealed adit, ore cart and rails
	solid(Vector3(0, 2, 0), Vector3(8.4, 4, 5.4))
	for i in 20: blob(Vector3(rnd(-3.6, 3.6), rnd(.6, 3.2), rnd(-2.6, 1.2)), Vector3(rnd(1, 1.8), rnd(.8, 1.4), rnd(1, 1.6)), tone(Color("6d6b63")), 7, .24)
	box(Vector3(0, 1.5, 2.7), Vector3(3.0, 3.0, .2), Color("0c0e0f"))
	for s: float in [-1.0, 1.0]: box(Vector3(s * 1.6, 1.6, 2.85), Vector3(.35, 3.2, .35), WOOD); beam(Vector3(s * 1.4, .4, 2.95), Vector3(-s * 1.4, 2.8, 2.95), .2, tone(WOOD)); beam(at(s * .5, 3.0, .1), at(s * .5, 3.4, .1), .08, STEEL)
	box(Vector3(0, 3.3, 2.85), Vector3(4.0, .4, .4), WOOD); board("폐광", Vector3(0, 4.1, 2.9), .7, Color("4a3a30"), Color("ffb27a"))
	block(Vector3(-5.2, .75, -5.5), Vector3(1.8, .9, 1.2), Color("6b4436")); for_ore()
	light(Vector3(0, 2.6, 4.4), Color("ffac68"), 2.6, 9)
func for_ore() -> void:
	for i in 7: blob(Vector3(-5.2 + rnd(-.6, .6), 1.25, -5.5 + rnd(-.3, .3)), Vector3.ONE * .24, tone(Color("4f5352")), 6)


# ---- search boxes ----
func _crate(i: int) -> void:
	var c := Color("d56a24") if i % 2 == 0 else Color("59683b")
	box(Vector3(0, .24, 0), Vector3(1, .36, .58), c); box(Vector3(0, .47, 0), Vector3(1.04, .12, .62), c.lightened(.1)); box(Vector3(0, .41, 0), Vector3(1.05, .025, .63), DARK)
	for s: float in [-1.0, 1.0]: box(Vector3(s * .28, .29, 0), Vector3(.09, .5, .66), Color("2b2d27")); box(Vector3(s * .28, .4, .34), Vector3(.13, .1, .04), Color("c2bea6"), 3)
	box(Vector3(0, .54, 0), Vector3(.26, .012, .07), Color("eee5c9")); box(Vector3(0, .54, 0), Vector3(.07, .014, .26), Color("eee5c9")); box(Vector3(.44, .56, .2), Vector3(.05, .04, .16), Color("9dff8a"), 1)
