extends Node3D
## Southern outskirts: city block (z 16.5-62), farm hamlet (62-108), mountain trail and lookout (108-158).
## All scenery is batched into vertex-coloured chunks; one StaticBody3D (layer 1) holds every collider.
## Primitives work in the local frame set by place(x, z, yaw); place() returns to world space.

var supplies: Array[Vector3] = [
	Vector3(5.4, 0, 20.5), Vector3(-5.6, 0, 33), Vector3(5.5, 0, 52.0), Vector3(-5.4, 0, 58.5),
	Vector3(4.1, 0, 69), Vector3(-4.1, 0, 85.5), Vector3(4.1, 0, 99),
	Vector3(-3.7, 0, 112), Vector3(3.8, 0, 122.5), Vector3(-3.8, 0, 138), Vector3(3.6, 0, 150)]
const GLYPH := { # stroke lettering: x1,y1,x2,y2 (y down); x2,-1 = ring of radius x2
	"천": [.2,.02,.42,.02, .05,.15,.57,.15, .31,.15,.05,.5, .31,.15,.57,.5, .87,0,.87,.65, .64,.3,.87,.3, .2,.7,.2,.96, .2,.96,.92,.96],
	"히": [.2,.05,.42,.05, .05,.22,.57,.22, .31,.6,.2,-1, .87,0,.87,1],
	"주": [.15,.05,.85,.05, .5,.05,.15,.42, .5,.05,.85,.42, 0,.6,1,.6, .5,.6,.5,1],
	"유": [.5,.23,.2,-1, 0,.62,1,.62, .3,.62,.3,1, .7,.62,.7,1],
	"소": [.5,.02,.15,.42, .5,.02,.85,.42, .5,.5,.5,.88, 0,.88,1,.88]}
const SHADER := "shader_type spatial; varying vec3 w;
float h(vec3 p){p=fract(p*.3183+.1);p*=17.;return fract(p.x*p.y*p.z*(p.x+p.y+p.z));}
float n(vec3 x){vec3 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(mix(mix(h(i),h(i+vec3(1,0,0)),f.x),mix(h(i+vec3(0,1,0)),h(i+vec3(1,1,0)),f.x),f.y),mix(mix(h(i+vec3(0,0,1)),h(i+vec3(1,0,1)),f.x),mix(h(i+vec3(0,1,1)),h(i+vec3(1,1,1)),f.x),f.y),f.z);}
void vertex(){w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){float a=n(w*.55+40.),b=n(w*7.+90.);vec3 paint=COLOR.rgb*(.74+.32*a+.30*b);
ALBEDO=OUTPUT_IS_SRGB ? paint : pow(paint,vec3(2.2));
EMISSION=ALBEDO*(OUTPUT_IS_SRGB ? vec3(.085,.135,.22) : vec3(.025,.046,.085));ROUGHNESS=.95-.4*smoothstep(.62,.85,a);}"
const STEEL := Color("59615f")
const DARK := Color("202426")
const WOOD := Color("70513a")
const WARM := Color("ffc477")
var st := {}
var org := Vector3.ZERO
var rot := Basis.IDENTITY
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var body := StaticBody3D.new()
var trail := PackedVector2Array([Vector2(0,107), Vector2(0,113), Vector2(-14,118), Vector2(14,125), Vector2(-14,133), Vector2(12,141), Vector2(0,148)])

func zone(at: Vector3) -> String:
	return "주차장" if at.z < 16.5 else "남부 시가지  ·  주유소" if at.z < 62.0 else "농촌  ·  비닐하우스" if at.z < 108.0 else "산길  ·  송신탑"

func _ready() -> void:
	rng.seed = 4107
	noise.seed = 77
	noise.frequency = .07
	body.collision_layer = 1
	add_child(body)
	_ground(); _bounds(); _roads(); _city(); _station(); _farm(); _mountain(); _lookout(); _utilities()
	for i in supplies.size(): _supply(supplies[i], i)
	_commit()
	st.clear()
	var surface := preload("res://src/audio/surface.gd")
	for sign_x in [-1.0,1.0]:
		surface.finish(self,Vector3(sign_x*22,0.02,85), Vector2(37.75,46), &"grass")
	surface.finish(self,Vector3(0,0.02,128.0), Vector2(82,40), &"gravel")
	surface.finish(self,Vector3(0,0.02,153.0), Vector2(82,10), &"wood")

# ---- batching primitives (materials: 0 matte, 1 glow, 2 translucent, 3 glossy) ----
func place(x := 0.0, z := 0.0, yaw := 0.0) -> void:
	org = Vector3(x, 0, z)
	rot = Basis(Vector3.UP, yaw)
func rnd(a: float, b: float) -> float: return rng.randf_range(a, b)
func tone(c: Color, v := .12) -> Color: return c.lightened(rnd(0, v)) if rng.randf() > .5 else c.darkened(rnd(0, v))
func put(a: Vector3, b: Vector3, c: Vector3, n: Vector3, ca: Color, cb: Color, cc: Color, m: int) -> void:
	a = org + rot * a; b = org + rot * b; c = org + rot * c; n = rot * n
	var k := clampi(int((a.z - 16.0) / 24.0), 0, 6) * 4 + m
	if not st.has(k):
		st[k] = SurfaceTool.new()
		st[k].begin(Mesh.PRIMITIVE_TRIANGLES)
	var s: SurfaceTool = st[k]
	var flip := (b - a).cross(c - a).dot(n) > 0.0 # Godot front faces wind clockwise
	s.set_normal(n)
	s.set_color(ca); s.add_vertex(a)
	s.set_color(cc if flip else cb); s.add_vertex(c if flip else b)
	s.set_color(cb if flip else cc); s.add_vertex(b if flip else c)
func facet(a: Vector3, b: Vector3, c: Vector3, inside: Vector3, tint: Color, m := 0) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10: return
	n = n.normalized()
	put(a, b, c, -n if n.dot((a + b + c) / 3.0 - inside) < 0.0 else n, tint, tint, tint, m)
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, tint: Color, m := 0) -> void:
	put(a, b, c, n, tint, tint, tint, m); put(a, c, d, n, tint, tint, tint, m)
func box(c: Vector3, s: Vector3, tint: Color, m := 0, b := Basis.IDENTITY) -> void:
	for axis in 3:
		for sg: float in [-1.0, 1.0]:
			if axis == 1 and sg < 0.0 and c.y - s.y * .5 < .3: continue
			var n := Vector3.ZERO; var u := Vector3.ZERO; var v := Vector3.ZERO
			n[axis] = sg; u[(axis + 1) % 3] = s[(axis + 1) % 3] * .5; v[(axis + 2) % 3] = s[(axis + 2) % 3] * .5
			var p := n * s[axis] * .5
			quad(c + b * (p - u - v), c + b * (p + u - v), c + b * (p + u + v), c + b * (p - u + v), b * n, tint, m)
func cyl(p: Vector3, r0: float, r1: float, h: float, tint: Color, sides := 8, m := 0, b := Basis.IDENTITY) -> void:
	for i in sides:
		var d0 := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var d1 := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		var up := Vector3.UP * h
		facet(p + b * (d0 * r0), p + b * (d1 * r0), p + b * (d1 * r1 + up), p + b * up * .4, tint, m)
		facet(p + b * (d0 * r0), p + b * (d1 * r1 + up), p + b * (d0 * r1 + up), p + b * up * .4, tint, m)
		facet(p + b * up, p + b * (d0 * r1 + up), p + b * (d1 * r1 + up), p, tint.lightened(.06), m)
func beam(a: Vector3, b: Vector3, t: float, tint: Color, m := 0) -> void:
	var d := (b - a).normalized()
	box((a + b) * .5, Vector3(t, t, a.distance_to(b)), tint, m, Basis.looking_at(d, Vector3.RIGHT if absf(d.y) > .9 else Vector3.UP))
func blob(c: Vector3, r: Vector3, tint: Color, sides := 6, j := .18, m := 0) -> void:
	var rings: Array[PackedVector3Array] = []
	for q: Vector2 in [Vector2(0, 1), Vector2(.72, .62), Vector2(1, -.05), Vector2(.7, -.8)]:
		var ring := PackedVector3Array()
		for i in sides: ring.append(c + r * Vector3(cos(TAU * i / sides) * q.x * rnd(1 - j, 1 + j), q.y, sin(TAU * i / sides) * q.x * rnd(1 - j, 1 + j)))
		rings.append(ring)
	for k in 3:
		for i in sides:
			var i2 := (i + 1) % sides
			var shade := tone(tint, .07).darkened(k * .08)
			facet(rings[k][i], rings[k + 1][i], rings[k + 1][i2], c, shade, m)
			facet(rings[k][i], rings[k + 1][i2], rings[k][i2], c, shade, m)
func flat(x0: float, z0: float, x1: float, z1: float, y: float, tint: Color, m := 0) -> void:
	quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, tint, m)
func hangul(txt: String, o: Vector3, right: Vector3, down: Vector3, t: float, tint: Color, m := 0) -> void:
	var n := down.cross(right).normalized()
	for ch: String in txt:
		var g: Array = GLYPH[ch]
		for i in range(0, g.size(), 4):
			var ring: bool = g[i + 3] < 0
			for k in (8 if ring else 1):
				var p := Vector2(g[i], g[i + 1]); var q := Vector2(g[i + 2], g[i + 3])
				if ring:
					q = p + Vector2.from_angle(TAU * (k + 1) / 8.0) * float(g[i + 2])
					p += Vector2.from_angle(TAU * k / 8.0) * float(g[i + 2])
				var a := o + right * p.x + down * p.y; var b := o + right * q.x + down * q.y
				var side := (b - a).normalized().cross(n) * t * .5
				quad(a - side, a + side, b + side, b - side, n, tint, m)
		o += right * 1.25
func solid(c: Vector3, s: Vector3) -> void:
	var shape := BoxShape3D.new(); shape.size = s
	var node := CollisionShape3D.new(); node.shape = shape
	node.transform = Transform3D(rot, org + rot * c)
	body.add_child(node)
func light(p: Vector3, tint: Color, power: float, reach: float, spot := false) -> void:
	var l: Light3D = SpotLight3D.new() if spot else OmniLight3D.new()
	if spot: l.set("spot_range", reach); l.set("spot_angle", 56.0); l.rotation_degrees.x = -90
	else: l.set("omni_range", reach)
	l.light_color = tint; l.light_energy = power; l.position = org + rot * p
	l.distance_fade_enabled = true; l.distance_fade_begin = 55.0
	add_child(l)
func _commit() -> void:
	var mats: Array[Material] = [ShaderMaterial.new()]
	var sh := Shader.new(); sh.code = SHADER; mats[0].set("shader", sh)
	for m in range(1, 4):
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true; sm.vertex_color_is_srgb = true; sm.roughness = .28; sm.metallic = .25 if m == 3 else 0.0
		if m == 1: sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = Color(1.5, 1.5, 1.5)
		if m == 2: sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats.append(sm)
	for k: int in st:
		var mi := MeshInstance3D.new(); mi.mesh = st[k].commit(); mi.material_override = mats[k % 4]
		if k % 4 in [1, 2]: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

# ---- terrain, limits, roads ----
func edge(z: float) -> float: return lerpf(37.0, 21.0, smoothstep(106.0, 124.0, z)) + sin(z * .4) * 1.6
func height(x: float, z: float) -> float:
	if z > 158.7: return -(z - 158.0) * .75 - absf(noise.get_noise_2d(x, z)) * 4.0
	var d := absf(x) - edge(z)
	if x > 0.0:
		d -= 32.0 * (1.0 - smoothstep(7.0, 12.0, absf(z - 134.0)))
	return 0.0 if z < 107.0 or d <= 0.0 else maxf(.2, minf(d * .9, 10.0) + noise.get_noise_2d(x * 2.5, z * 2.5) * minf(d, 4.0))
func soil(p: Vector3) -> Color:
	var n := noise.get_noise_2d(p.x, p.z) + noise.get_noise_2d(p.x * 4, p.z * 4) * .5
	var c := Color("55564f").lerp(Color("5d6840"), smoothstep(57.0, 66.0, p.z + n * 6)).lerp(Color("59573f"), smoothstep(102.0, 113.0, p.z + n * 6))
	return c.lerp(Color("7a6a4c") if n > 0 else Color("34412f"), clampf(absf(n) * .75, 0, .6))
func _ground() -> void:
	for iz in 81:
		for ix in 42:
			var p: Array[Vector3] = []
			for o: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				var x := -42.0 + (ix + o.x) * 2; var z := 16.6 + (iz + o.y) * 2
				p.append(Vector3(x, height(x, z), z))
			for t: Vector3i in [Vector3i(0, 1, 2), Vector3i(0, 2, 3)]:
				var n := (p[t.y] - p[t.x]).cross(p[t.z] - p[t.x]).normalized()
				if n.y < 0: n = -n
				var rock := tone(Color("77756c"), .16); var k := smoothstep(.95, .75, n.y)
				put(p[t.x], p[t.y], p[t.z], n, soil(p[t.x]).lerp(rock, k), soil(p[t.y]).lerp(rock, k), soil(p[t.z]).lerp(rock, k), 0)
func _bounds() -> void:
	solid(Vector3(0, -.5, 87.5), Vector3(84, 1, 142))
	solid(Vector3(0, 3, 158.1), Vector3(84, 6, .6))
	for s: float in [-1.0, 1.0]:
		var runs := [Vector2(16.6,158.5)] if s < 0 else [Vector2(16.6,36),Vector2(48,85),Vector2(89,130),Vector2(138,158.5)]
		for span: Vector2 in runs:
			solid(Vector3(s * 41.3, 3, (span.x + span.y) * .5), Vector3(.6, 6, span.y-span.x))
			if span.x < 106:
				fence(Vector3(s * 40.7,0,maxf(span.x,17.4)),Vector3(s * 40.7,0,minf(span.y,106)),1.9)
		solid(Vector3(s * 22.8, 3, 17.0), Vector3(37, 6, .4))
		for i in 18: box(Vector3(s * (5.3 + i * 2.06), .8, 17.0), Vector3(2, 1.6, .22), tone(Color("8a867a")))
		box(Vector3(s * 4.3, 1.1, 17.0), Vector3(.45, 2.2, .45), Color("b9a64b"))
		for z in range(108, 158, 4):
			if s > 0 and z >= 128 and z < 140: continue
			var e := edge(z + 2.0) + .6
			solid(Vector3(s * (e + 41.5) * .5, 2.5, z + 2.0), Vector3(41.5 - e, 5, 4.1))
func fence(a: Vector3, b: Vector3, h: float, tint := STEEL) -> void:
	var n := maxi(1, roundi(a.distance_to(b) / 2.6))
	for i in n + 1: box(a.lerp(b, float(i) / n) + Vector3.UP * h * .5, Vector3(.09, h, .09), tint)
	for y: float in [.35, .97]: beam(a + Vector3.UP * h * y, b + Vector3.UP * h * y, .05, tint)
	quad(a, b, b + Vector3.UP * h, a + Vector3.UP * h, (b - a).cross(Vector3.UP).normalized(), Color(tint, .22), 2)
func _roads() -> void:
	for i in 16: # patched asphalt, then jointed farm concrete
		for x in 3: flat(-4.5 + x * 3, 16.5 + i * 2.85, -1.5 + x * 3, 19.35 + i * 2.85, .02, tone(Color("373a3b"), .05))
		flat(-3.1, 62.1 + i * 2.875, 3.1, 64.9 + i * 2.875, .02, tone(Color("8b877a"), .07))
	for s: float in [-1.0, 1.0]:
		for i in 9: flat(s * (4.5 + i * 4.05), 40, s * (8.55 + i * 4.05), 46, .02, tone(Color("3b3e3e"), .05))
		for i in 30:
			var z := 17.8 + i * 1.5
			if z < 39.3 or z > 46.6: box(Vector3(s * 5.9, .025, z), Vector3(2.5, .05, 1.46), tone(Color("86796c") if i % 4 else Color("9b8b45"), .08))
		for r: Vector2 in [Vector2(17, 39.5), Vector2(46.5, 62)]:
			flat(s * 4.2 - .06, r.x, s * 4.2 + .06, r.y, .035, Color("c9c6b4"))
			flat(s * .13 - .05, r.x, s * .13 + .05, r.y - 3, .035, Color("c79a2d"))
		for i in 9: flat(s * (6 + i * 4), 42.95, s * (8 + i * 4), 43.08, .035, Color("c79a2d"))
	for i in 9: flat(-4.05 + i * .95, 36.9, -3.55 + i * .95, 39.3, .045, tone(Color("d5d1c2"), .1))
	for i in 12: flat(-4.2 + i * .7, 49.5, -3.5 + i * .7, 50.7, .045, Color("d0a22f") if i % 2 else Color("d5d1c2"))
	hangul("천천히", Vector3(.6, .045, 54), Vector3(.95, 0, 0), Vector3(0, 0, 2.6), .15, Color("d5d1c2"))
	for i in 45: # leaves, scraps and tar repairs
		var p := Vector2(rnd(-4, 4), rnd(18, 106)); var q := rnd(.1, .3)
		flat(p.x, p.y, p.x + q, p.y + q * .7, .05, [Color("9c6a32"), Color("a39d8c"), DARK][i % 3])

# ---- city ----
func car(x: float, z: float, yaw: float, c: Color) -> void:
	place(x, z, yaw); solid(Vector3(0, .8, 0), Vector3(1.8, 1.6, 4.2))
	box(Vector3(0, .62, 0), Vector3(1.8, .6, 4.2), c, 3); box(Vector3(0, 1.12, .2), Vector3(1.6, .5, 2.2), Color("1c282d"), 3); box(Vector3(0, 1.4, .2), Vector3(1.45, .08, 1.8), c, 3)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.3, 1.3]: cyl(Vector3(sx * .92 + .1, .34, sz), .34, .34, .2, DARK, 9, 0, Basis(Vector3.BACK, PI * .5))
		box(Vector3(sx * .6, .7, -2.1), Vector3(.4, .18, .06), Color("bfc3b5")); box(Vector3(sx * .65, .7, 2.1), Vector3(.35, .18, .06), Color("8d2820"))
	place()
func _city() -> void:
	# 길 한가운데와 바깥쪽 우회로 사이에 시야가 끊기는 지점을 둔다.
	car(-3.3,34.8,0.16,Color("6c7c85"))
	car(3.25,44.9,-0.23,Color("8a4835"))
	car(-3.5,52.3,-0.15,Color("656a68"))
	for v: Array in [[20,35.5,.1,"8d9290"], [27,35.8,0,"314b5c"], [18,44.8,1.55,"b8b4a5"], [-21,41.3,1.62,"6d2e29"], [37.5,24,0,"3b4241"], [-37.5,52,.2,"a5a89f"], [37.5,55,3,"596a4b"]]: car(v[0], v[1], v[2], Color(v[3]))
	place(11.5, 35.8) # pojangmacha street-food tent
	solid(Vector3(0, 1, 0), Vector3(4, 2, 2.4)); box(Vector3(0, .5, .2), Vector3(3.4, 1, 1), Color("a8aaa3"), 3)
	for sg: float in [-1.0, 1.0]: box(Vector3(0, 2.45, sg * .65), Vector3(4.4, .07, 1.5), Color("cf5c2b"), 0, Basis(Vector3.RIGHT, sg * .35)); box(Vector3(sg * 2, 1.2, 0), Vector3(.05, 2.4, 2.3), Color("b84b27"))
	for i in 4: cyl(Vector3(-1.5 + i, 0, 2), .2, .16, .45, Color("3566a0")); blob(Vector3(-1.5 + i, 1.95, 1.3), Vector3.ONE * .11, WARM, 6, 0, 1)
	light(Vector3(0, 1.9, 1.8), Color("ff9b50"), 2.4, 7); place()
	for i in 34: # bagged rubbish, crates and planters hug walls and leave the road clear
		var p := Vector3([7.4, -7.4, 21.3, -21.2][i % 4] + rnd(-.3, .3), 0, rnd(49, 60))
		if i % 3: blob(p + Vector3.UP * .25, Vector3(.35, .35, .32), [DARK, Color("c5c4b5"), Color("9a8f4b")][i % 3])
		else: box(p + Vector3.UP * .2, Vector3(.6, .4, .5), tone(Color("85452f"))); blob(p + Vector3.UP * .55, Vector3(.3, .3, .3), Color("506b3b"))
func _station() -> void:
	for i in 50: flat(-37 + (i % 10) * 3, 20 + (i / 10) * 3.7, -34.05 + (i % 10) * 3, 23.65 + (i / 10) * 3.7, .025, tone(Color("77766e"), .09))
	for sx: float in [-20.5, -8.5]:
		for sz: float in [25.0, 33.0]: box(Vector3(sx, 2.3, sz), Vector3(.4, 4.6, .4), Color("b5b1a2")); solid(Vector3(sx, 2, sz), Vector3(.45, 4, .45))
	for i in 7: # stripped canopy: missing panels keep the forecourt readable from above
		beam(Vector3(-21 + i * 2.2, 4.6, 24.4), Vector3(-21 + i * 2.2, 4.6, 33.6), .14, Color("77483a"))
		if i in [0, 1, 4]: box(Vector3(-19.9 + i * 2.2, 4.75, 27.2), Vector3(2.1, .08, 5.4), tone(Color("aaa899")))
	for z: float in [24.4, 33.6]: box(Vector3(-14.4, 4.7, z), Vector3(13.6, .9, .2), Color("ad3f2e"))
	for x: float in [-21.2, -7.6]: box(Vector3(x, 4.7, 29), Vector3(.2, .9, 9.4), Color("c5b98f"))
	hangul("주유소", Vector3(-16.2, 5.03, 33.72), Vector3(1, 0, 0), Vector3(0, -.68, 0), .09, Color("fff0c5"), 1)
	hangul("주유소", Vector3(-7.48, 5.03, 30.8), Vector3(0, 0, -1), Vector3(0, -.68, 0), .09, Color("ad3f2e"))
	for x: float in [-17.5, -11.5]:
		box(Vector3(x, .1, 29), Vector3(1.5, .2, 5), Color("bbae67")); solid(Vector3(x, .8, 29), Vector3(1, 1.6, 3.6))
		for z: float in [27.8, 30.2]: box(Vector3(x, .95, z), Vector3(.75, 1.5, .55), Color("9f3d30"), 3); box(Vector3(x, 1.4, z + .29), Vector3(.5, .3, .03), Color("a2b7a7")); beam(Vector3(x + .4, 1.2, z), Vector3(x + .7, .25, z + .5), .05, DARK)

# ---- farm ----
func field(x0: float, x1: float, z0: float, z1: float, crop: int) -> void:
	for i in int((z1 - z0) / 1.35):
		var z := z0 + i * 1.35
		box(Vector3((x0 + x1) * .5, .07, z), Vector3(x1 - x0, .14, .75), tone(Color("594431"), .1) if crop != 1 else Color("292c2b"))
		for k in int((x1 - x0) / 1.05):
			var p := Vector3(x0 + .5 + k * 1.05 + rnd(-.1, .1), .22, z + rnd(-.08, .08))
			if rng.randf() < .09: continue
			if crop == 0: blob(p, Vector3(.33, .25, .33), tone(Color("809450"), .2), 5)
			elif crop == 1: cyl(p, .13, 0, .4, tone(Color("647f42")), 3)
			else: box(p + Vector3.UP * .35, Vector3(.05, .9, .05), WOOD); blob(p + Vector3.UP * .3, Vector3(.24, .35, .24), Color("a13c28") if k % 3 == 0 else Color("4e6337"), 4)
func _farm() -> void:
	field(-38, -8, 89, 105, 0); field(-38, -25, 66, 84, 1); field(27, 38, 89, 104, 2)
	flat(8, 65, 38, 84, .025, Color("35464a"), 3) # flooded rice paddy with stubble and earth bunds
	for i in 6: box(Vector3(8 + i * 6, .09, 74.5), Vector3(.5, .18, 19.5), tone(Color("6a603f")))
	for z: float in [65.0, 74.5, 84.0]: box(Vector3(23, .1, z), Vector3(30.5, .2, .55), Color("6d6541"))
	for i in 520: cyl(Vector3(8.8 + (i % 40) * .73, .02, 66 + (i / 40) * 1.4 + rnd(-.1, .1)), .1, .04, rnd(.15, .32), tone(Color("a28c50")), 3)
	for s: float in [-1.0, 1.0]: flat(s * 5.6 - .3, 62, s * 5.6 + .3, 107, .02, Color("26383a"), 3)
	for gx: float in [-11.5, -19.5]: # vinyl greenhouse tunnels
		place(gx, 75); solid(Vector3(0, 1.4, 0), Vector3(6, 2.8, 17))
		for i in 9:
			for k in 8:
				var a := Vector3(cos(PI * k / 8) * 3, sin(PI * k / 8) * 2.9, -8.5 + i * 2.125); var b := Vector3(cos(PI * (k + 1) / 8) * 3, sin(PI * (k + 1) / 8) * 2.9, a.z)
				beam(a, b, .06, Color("b6bdb5"))
				if i < 8 and not (i == 5 and k in [2, 3]): quad(a, b, b + Vector3(0, 0, 2.125), a + Vector3(0, 0, 2.125), Vector3(a.x + b.x, a.y + b.y, 0).normalized(), Color(.78, .88, .8, .27), 2)
		for i in 48: blob(Vector3(-1.8 + (i % 4) * 1.2, .4, -7.8 + (i / 4) * 1.4), Vector3(.35, .45, .4), tone(Color("5b8440"), .2), 5)
		box(Vector3(0, 2.6, 0), Vector3(.08, .06, 14), Color("ffd3e6"), 1); light(Vector3(0, 2.1, 0), Color("ffc0d0"), 1.8, 9); place()
	place(16, 95)
	for i in 11: blob(Vector3(6.5 + (i % 4) * .8, .45, 3 + (i / 4) * .85), Vector3(.36, .5, .36), tone(Color("633b2b")), 8, 0, 3) # onggi jars
	for i in 5: cyl(Vector3(-7 + (i % 3) * 1.6, 0, 9 + (i / 3) * 1.6), .7, .7, 1.2, tone(Color("d0d0bd"), .07), 10); solid(Vector3(-7 + (i % 3) * 1.6, .6, 9 + (i / 3) * 1.6), Vector3(1.2, 1.2, 1.2))
	cyl(Vector3(2, 0, 9), .28, .16, 3, WOOD); solid(Vector3(2, 1, 9), Vector3(.6, 2, .6)) # persimmon tree
	for i in 7: beam(Vector3(2, 2.4, 9), Vector3(2 + cos(i * .9) * 1.7, 3.6 + (i % 3) * .3, 9 + sin(i * .9) * 1.7), .09, WOOD)
	for i in 26: blob(Vector3(2 + rnd(-1.9, 1.9), rnd(2.9, 4.4), 9 + rnd(-1.9, 1.9)), Vector3.ONE * .14, Color("d86c25"), 5)
	place(-6.8, 87.2); beam(Vector3.ZERO, Vector3(0, 2, 0), .1, WOOD); beam(Vector3(-.8, 1.45, 0), Vector3(.8, 1.45, 0), .09, WOOD) # scarecrow
	box(Vector3(0, 1.2, 0), Vector3(.75, .8, .25), Color("825047")); blob(Vector3(0, 1.95, 0), Vector3.ONE * .22, Color("b7a47c")); cyl(Vector3(0, 2.05, 0), .5, 0, .3, Color("a3853f")); place()

# ---- mountain ----
func conifer(p: Vector3, h: float) -> void:
	cyl(p, .2, .1, h * .5, Color("4b392c"), 5)
	for k in 4: cyl(p + Vector3(rnd(-.08, .08), h * (.2 + k * .19), rnd(-.08, .08)), h * (.29 - k * .055), 0, h * .32, tone(Color("2d4937").lightened(k * .035), .1), 7, 0, Basis(Vector3.UP, rnd(0, 1)))
func _mountain() -> void:
	for i in trail.size() - 1:
		var a := trail[i]; var b := trail[i + 1]; var n := int(a.distance_to(b) / 1.5) + 1; var side := (b - a).orthogonal().normalized()
		for k in n:
			var p := a.lerp(b, float(k) / n); var q := a.lerp(b, float(k + 1) / n); var w := side * rnd(1.25, 1.6)
			quad(Vector3(p.x - w.x, .025, p.y - w.y), Vector3(p.x + w.x, .025, p.y + w.y), Vector3(q.x + w.x, .025, q.y + w.y), Vector3(q.x - w.x, .025, q.y - w.y), Vector3.UP, tone(Color("8a7655"), .07))
		cyl(Vector3(b.x, 0, b.y), 1.5, 1.45, .03, Color("8a7655"), 12)
	for i in 38: box(Vector3(rnd(-.12, .12), .03, 108.5 + i), Vector3(rnd(2.2, 2.8), .05, .24), tone(WOOD, .15)) # flush sleepers on the direct path
	for i in 300:
		var p := Vector2(rnd(-40, 40), rnd(109, 157)); var gap := 99.0; var tree := i % 5 < 2
		if p.x > 0 and absf(p.y-134)<6: continue
		for k in trail.size() - 1: gap = minf(gap, p.distance_to(Geometry2D.get_closest_point_to_segment(p, trail[k], trail[k + 1])))
		if absf(p.x) < (6.5 if tree else 4.6) or gap < 2.7 or (p.y > 140 and absf(p.x) < 19.5): continue
		var base := Vector3(p.x, height(p.x, p.y) - .1, p.y); var r := rnd(.3, 1.3)
		if tree: conifer(base, rnd(4, 7.5)); solid(base + Vector3.UP, Vector3(.5, 2, .5))
		else:
			blob(base + Vector3.UP * r * .35, Vector3(r, r * rnd(.6, 1), r * .85), tone(Color("77766d"), .16), 7, .24)
			if r > .6: solid(base + Vector3.UP * .6, Vector3(r * 1.5, 1.4, r * 1.3))
	for i in 22: conifer(Vector3(-40 + i * 3.8, height(-40 + i * 3.8, 164 + (i % 3) * 4) - .4, 164 + (i % 3) * 4), rnd(3, 4.5))
	for c: Vector2 in [Vector2(-5.2, 110.5), Vector2(5.4, 129.5), Vector2(-5.4, 144.5)]: # wish-stone cairns
		for k in 6: blob(Vector3(c.x, .12 + k * .22, c.y), Vector3(.62 - k * .09, .15, .58 - k * .09), tone(Color("8a877b")), 7)
func _lookout() -> void:
	for i in 28: box(Vector3(0, .035, 148.2 + i * .28), Vector3(14, .07, .25), tone(WOOD.lightened(.12), .1))
	fence(Vector3(-7, 0, 156.2), Vector3(7, 0, 156.2), 1.15, WOOD); solid(Vector3(0, .6, 156.2), Vector3(14, 1.2, .2))
	for x: float in [-5.0, 5.0]: box(Vector3(x, .45, 153.5), Vector3(2, .12, .6), WOOD); box(Vector3(x, .2, 153.5), Vector3(1.6, .4, .3), STEEL); solid(Vector3(x, .3, 153.5), Vector3(2, .6, .6))
	cyl(Vector3(3.6, 0, 155.4), .12, .09, 1.2, STEEL); box(Vector3(3.6, 1.35, 155.4), Vector3(.45, .3, .6), Color("4d7276"), 3)
	for i in 90: box(Vector3(rnd(-40, 40), -14.5, rnd(171, 177)), Vector3(.18, .18, .18), WARM if i % 4 else Color("a9d8ff"), 1) # distant town
	place(13.5, 150.5); solid(Vector3(0, 2, 0), Vector3(4, 4, 4)); box(Vector3(0, .12, 0), Vector3(4.8, .24, 4.8), Color("8c8d85"))
	for k in 9:
		var r0 := 1.8 - k * .17; var r1 := r0 - .17; var tint := Color("b34332") if k % 2 == 0 else Color("cbc8b9")
		for q in 4:
			var a := Vector3(1, 0, 1).rotated(Vector3.UP, q * PI * .5); var b := Vector3(1, 0, 1).rotated(Vector3.UP, (q + 1) * PI * .5); var y := Vector3.UP * k * 2.0; var y1 := y + Vector3.UP * 2
			beam(a * r0 + y, a * r1 + y1, .13, tint); beam(a * r0 + y, b * r1 + y1, .06, tint); beam(a * r1 + y1, b * r1 + y1, .07, tint)
	beam(Vector3(0, 18, 0), Vector3(0, 21.5, 0), .1, STEEL); blob(Vector3(0, 21.6, 0), Vector3.ONE * .24, Color("ff3829"), 6, 0, 1); light(Vector3(0, 4.5, 2.5), Color("ff5040"), 1.6, 11)
	for i in 3: cyl(Vector3(.6, 9 + i * 2.4, .8), .25, .8, .35, Color("c9cabd"), 10, 0, Basis(Vector3.RIGHT, PI * .5))
	place(13.5, 144); solid(Vector3(0, 1.3, 0), Vector3(4, 2.6, 3)); box(Vector3(0, 1.25, 0), Vector3(4, 2.5, 3), Color("697568")); box(Vector3(0, 2.6, 0), Vector3(4.4, .2, 3.4), Color("4c5250"))
	box(Vector3(-1, 1, 1.52), Vector3(.9, 1.9, .06), Color("3d4946")); box(Vector3(1, 1.6, 1.54), Vector3(.8, .3, .06), Color("8fe0a0"), 1); place()

# ---- lamps, powerlines, supply cases ----
func _utilities() -> void:
	for i in 11: # hooded lamps, alternating sides, lower timber posts on the mountain
		var z: float = [23, 35.5, 48, 60.5, 73, 86.5, 101, 114.5, 127.5, 140, 151.5][i]
		var s := -1.0 if i % 2 else 1.0; var h := 5.4 if z < 108 else 3.8; var arm := 1.5 if z < 108 else .7
		place(s * (5.2 if z < 108 else 4.2), z); solid(Vector3(0, 1.5, 0), Vector3(.25, 3, .25))
		box(Vector3(0, h * .5, 0), Vector3(.14, h, .14), STEEL if z < 108 else WOOD); beam(Vector3(0, h, 0), Vector3(-s * arm, h + .1, 0), .09, STEEL)
		cyl(Vector3(-s * arm, h - .15, 0), .42, .12, .3, DARK); box(Vector3(-s * arm, h - .2, 0), Vector3(.36, .06, .36), WARM, 1)
		light(Vector3(-s * arm, h - .28, 0), WARM, 7.0, 12, true)
	place()
	for i in 7:
		var z := 19.0 + i * 14.5; var x := 6.75
		cyl(Vector3(x, 0, z), .17, .12, 7.8, Color("89877c")); solid(Vector3(x, 1.5, z), Vector3(.35, 3, .35)); box(Vector3(x, 7.2, z), Vector3(1.9, .12, .12), STEEL)
		for k in 5: box(Vector3(x, .5 + k * .28, z), Vector3(.37, .14, .37), DARK if k % 2 else Color("c79a2d"))
		if i % 2 == 0: cyl(Vector3(x + .4, 5.6, z), .3, .3, .9, Color("747b78"))
		for w in (3 if i < 6 else 0):
			for k in 6:
				var t0 := k / 6.0; var t1 := (k + 1) / 6.0; var wx := x - .85 + w * .85
				beam(Vector3(wx, 7.3 - sin(PI * t0) * .8, z + t0 * 14.5), Vector3(wx, 7.3 - sin(PI * t1) * .8, z + t1 * 14.5), .035, DARK)
func _supply(p: Vector3, i: int) -> void:
	place(p.x, p.z, rnd(-.35, .35)); var c := Color("d56a24") if i % 2 == 0 else Color("59683b")
	box(Vector3(0, .24, 0), Vector3(1, .36, .58), c); box(Vector3(0, .47, 0), Vector3(1.04, .12, .62), c.lightened(.1)); box(Vector3(0, .41, 0), Vector3(1.05, .025, .63), DARK)
	for s: float in [-1.0, 1.0]: box(Vector3(s * .28, .29, 0), Vector3(.09, .5, .66), Color("2b2d27")); box(Vector3(s * .28, .4, .34), Vector3(.13, .1, .04), Color("c2bea6"), 3); box(Vector3(s * .54, .32, 0), Vector3(.05, .06, .3), DARK)
	box(Vector3(0, .54, 0), Vector3(.26, .012, .07), Color("eee5c9")); box(Vector3(0, .54, 0), Vector3(.07, .014, .26), Color("eee5c9")); box(Vector3(.44, .56, .2), Vector3(.05, .04, .16), Color("9dff8a"), 1); place()
