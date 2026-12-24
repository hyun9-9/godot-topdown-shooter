extends Node3D
## 걸어 들어가는 건물 여덟 채: 시가지 여섯 곳, 정비소, 농가. 순간 이동 없이 모두 y=0 위에 있다.
## 각 건물은 place()로 정한 로컬 좌표(+Z가 출입구 바깥쪽)에서 그리고, 보임 단위(Part)와 재질별로 메시 하나씩 묶는다.
## 카메라는 +X, +Z 위쪽에서 내려다본다. 그쪽 벽과 지붕을 걷으면 실내가 보인다. 이 노드는 원점에 둔다.

const Surface := preload("res://src/audio/surface.gd")

## door는 개구부 바닥 중앙, normal은 바깥쪽, shelf는 물건을 뒤질 때 서는 자리다 (모두 세계 좌표)
const ENTRIES := [
	{"name": "한빛마트", "type": "market", "door": Vector3(8.12, 0, 26), "normal": Vector3(-1, 0, 0), "shelf": Vector3(17.7, 0, 26)},
	{"name": "은하빌라", "type": "apartment", "door": Vector3(30.5, 0, 31.38), "normal": Vector3(0, 0, 1), "shelf": Vector3(30.5, 0, 21.2)},
	{"name": "행복약국", "type": "pharmacy", "door": Vector3(8.62, 0, 54.5), "normal": Vector3(-1, 0, 0), "shelf": Vector3(15.45, 0, 54.5)},
	{"name": "순이네국밥", "type": "restaurant", "door": Vector3(28.5, 0, 49.12), "normal": Vector3(0, 0, -1), "shelf": Vector3(28.5, 0, 56.25)},
	{"name": "번개피시방", "type": "pcroom", "door": Vector3(-8.62, 0, 54.5), "normal": Vector3(1, 0, 0), "shelf": Vector3(-17.2, 0, 54.5)},
	{"name": "백두목욕탕", "type": "bathhouse", "door": Vector3(-28.5, 0, 49.12), "normal": Vector3(0, 0, -1), "shelf": Vector3(-29.9, 0, 58.5)},
	{"name": "강철카센터", "type": "garage", "door": Vector3(-24.12, 0, 31.7), "normal": Vector3(1, 0, 0), "shelf": Vector3(-34.25, 0, 31.7)},
	{"name": "감나무집", "type": "farmhouse", "door": Vector3(11.12, 0, 95), "normal": Vector3(-1, 0, 0), "shelf": Vector3(19.3, 0, 95)}]
const HINTS := ["라면 진열대 뒤지기", "부엌 찬장 뒤지기", "조제대 서랍 뒤지기", "주방 선반 뒤지기", "카운터 간식장 뒤지기", "옷장 뒤지기", "작업대 공구함 뒤지기", "안방 장롱 뒤지기"]
## x, z, 가로(x), 세로(z), 전체 높이, 1층 벽 높이, 외벽, 내벽, 문 폭, 문 높이, 문 치우침(로컬 x), 강조색
const LOTS := [
	[14.0, 26.0, 12.0, 11.0, 6.2, 3.0, "9a8f7f", "d8d6c6", 2.2, 2.4, 0.0, "3aa58a"],
	[29.0, 25.5, 13.0, 12.0, 9.0, 3.0, "7f4f41", "c9bd9f", 1.8, 2.3, 1.5, "d7b45a"],
	[14.0, 54.5, 11.0, 11.0, 8.6, 3.0, "8b5746", "dfe8e0", 2.0, 2.4, 0.0, "2f9e57"],
	[28.5, 54.5, 12.0, 11.0, 6.0, 3.0, "8d9189", "c7a77a", 2.0, 2.3, 0.0, "c8452f"],
	[-14.0, 54.5, 11.0, 11.0, 6.0, 3.0, "a59a82", "4a5070", 2.0, 2.4, 0.0, "6a5cd8"],
	[-28.5, 54.5, 12.0, 11.0, 9.0, 3.0, "75503f", "b9d3d2", 2.0, 2.3, 0.0, "2c86b0"],
	[-30.0, 29.0, 12.0, 11.0, 4.4, 3.0, "85877e", "8f9388", 3.4, 2.7, -2.7, "c98a24"],
	[16.0, 95.0, 10.0, 6.0, 4.2, 2.8, "c0b595", "d9c79a", 1.8, 2.2, 0.0, "a5562f"]]
## 간판 그림. x1,y1,x2,y2 (y는 아래로), 마지막이 -1이면 반지름 x2인 고리다
const LOGOS := {
	"market": [0, .35, 1, .35, 0, .35, .18, 1, .18, 1, .82, 1, .82, 1, 1, .35, .25, .35, .5, 0, .5, 0, .75, .35, .4, .5, .4, .85, .6, .5, .6, .85],
	"apartment": [0, .45, .5, 0, .5, 0, 1, .45, .12, .4, .12, 1, .88, .4, .88, 1, .12, 1, .88, 1, .4, 1, .4, .65, .6, .65, .6, 1, .4, .65, .6, .65],
	"pharmacy": [.5, .1, .5, .9, .1, .5, .9, .5, .5, .5, .5, -1],
	"restaurant": [0, .5, 1, .5, 0, .5, .2, 1, .2, 1, .8, 1, .8, 1, 1, .5, .3, .35, .4, .05, .6, .35, .7, .05],
	"pcroom": [.65, 0, .25, .55, .25, .55, .7, .5, .7, .5, .35, 1],
	"bathhouse": [.5, .72, .3, -1, .28, .6, .36, .1, .5, .6, .58, 0, .72, .6, .8, .1],
	"garage": [.22, .22, .2, -1, .36, .36, .9, .9, .78, 1, 1, .78],
	"farmhouse": [.5, .1, .5, 1, .5, .3, .15, .1, .5, .3, .85, .1, .5, .55, .1, .35, .5, .55, .9, .35]}
const JAMO := {
	"ㄱ": [0, 0, 1, 0, 1, 0, .85, 1], "ㄴ": [0, 0, 0, 1, 0, 1, 1, 1], "ㄷ": [0, 0, 1, 0, 0, 0, 0, 1, 0, 1, 1, 1],
	"ㄹ": [0, 0, 1, 0, 1, 0, 1, .5, 1, .5, 0, .5, 0, .5, 0, 1, 0, 1, 1, 1], "ㅁ": [0, 0, 1, 0, 1, 0, 1, 1, 1, 1, 0, 1, 0, 1, 0, 0],
	"ㅂ": [0, 0, 0, 1, 1, 0, 1, 1, 0, .5, 1, .5, 0, 1, 1, 1], "ㅅ": [.5, 0, 0, 1, .5, 0, 1, 1], "ㅇ": [.5, .5, .48, -1],
	"ㅈ": [0, 0, 1, 0, .5, 0, 0, 1, .5, 0, 1, 1], "ㅊ": [.3, 0, .7, 0, 0, .25, 1, .25, .5, .25, 0, 1, .5, .25, 1, 1],
	"ㅋ": [0, 0, 1, 0, 1, 0, .85, 1, 0, .5, .95, .5], "ㅌ": [0, 0, 1, 0, 0, .5, 1, .5, 0, 1, 1, 1, 0, 0, 0, 1],
	"ㅍ": [0, 0, 1, 0, 0, 1, 1, 1, .3, 0, .3, 1, .7, 0, .7, 1], "ㅎ": [.3, 0, .7, 0, 0, .25, 1, .25, .5, .7, .3, -1],
	"ㅏ": [.4, 0, .4, 1, .4, .5, 1, .5], "ㅐ": [.25, 0, .25, 1, .85, 0, .85, 1, .25, .5, .85, .5], "ㅑ": [.4, 0, .4, 1, .4, .35, 1, .35, .4, .65, 1, .65],
	"ㅒ": [.25, 0, .25, 1, .85, 0, .85, 1, .25, .35, .85, .35, .25, .65, .85, .65], "ㅓ": [.75, 0, .75, 1, .1, .5, .75, .5],
	"ㅔ": [.5, 0, .5, 1, .95, 0, .95, 1, 0, .5, .5, .5], "ㅕ": [.75, 0, .75, 1, .1, .35, .75, .35, .1, .65, .75, .65],
	"ㅖ": [.5, 0, .5, 1, .95, 0, .95, 1, 0, .35, .5, .35, 0, .65, .5, .65], "ㅣ": [.6, 0, .6, 1],
	"ㅗ": [0, 1, 1, 1, .5, .1, .5, 1], "ㅛ": [0, 1, 1, 1, .33, .1, .33, 1, .67, .1, .67, 1], "ㅜ": [0, .1, 1, .1, .5, .1, .5, 1],
	"ㅠ": [0, .1, 1, .1, .33, .1, .33, 1, .67, .1, .67, 1], "ㅡ": [0, .5, 1, .5]}
const PAIRS := {"ㄲ": "ㄱㄱ", "ㄸ": "ㄷㄷ", "ㅃ": "ㅂㅂ", "ㅆ": "ㅅㅅ", "ㅉ": "ㅈㅈ", "ㄳ": "ㄱㅅ", "ㄵ": "ㄴㅈ", "ㄶ": "ㄴㅎ", "ㄺ": "ㄹㄱ", "ㄻ": "ㄹㅁ", "ㄼ": "ㄹㅂ", "ㄽ": "ㄹㅅ", "ㄾ": "ㄹㅌ", "ㄿ": "ㄹㅍ", "ㅀ": "ㄹㅎ", "ㅄ": "ㅂㅅ"}
const INITIAL := "ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ"
const FINAL := "ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ"
const VOWELS := ["ㅏ", "ㅐ", "ㅑ", "ㅒ", "ㅓ", "ㅔ", "ㅕ", "ㅖ", "ㅗ", "ㅗㅏ", "ㅗㅐ", "ㅗㅣ", "ㅛ", "ㅜ", "ㅜㅓ", "ㅜㅔ", "ㅜㅣ", "ㅠ", "ㅡ", "ㅡㅣ", "ㅣ"]
## overworld.gd와 같은 칠. 서로 preload하지 않도록 여기에도 적는다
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
const COOL := Color("d8f2ea")
const PAPER := Color("e6dfc9")
const SNACKS := ["c8452f", "e0a632", "3f7fae", "d9d2bd", "5c9a4b", "b8568a"]
const PILLS := ["e8ece6", "7fbf9a", "d9e3ea", "e0b24a", "c45548", "86a9cf"]

## 함께 보이고 사라지는 묶음. LEFT, RIGHT는 움직이는 문짝이다
enum Part { BASE, FAR, NEAR, TOP, ROOM, CAP, LEFT, RIGHT }
const THICK := .24  # 외벽 두께. 바깥면이 원래 건물의 외곽선이다
const CUT := 1.05  # 걷어 낸 벽에서 남기는 높이
const LEAN := Vector2(.368, .755)  # 인물에서 카메라 쪽으로 1m 올라갈 때 수평으로 가는 거리 (yaw 26, pitch -50)
const DOOR_REACH := 1.75
const SHELF_REACH := 1.4
const SLIDE_TIME := .35

## 벽과 가구의 충돌체. 자식은 모두 BoxShape3D를 쓰는 CollisionShape3D다 (순찰로 계산에도 그대로 넘길 수 있다)
var body := StaticBody3D.new()
var gates := StaticBody3D.new()
var st := {}
var org := Vector3.ZERO
var rot := Basis.IDENTITY
var rng := RandomNumberGenerator.new()
var cur := 0
var part: int = Part.BASE
var wide := 0.0
var deep := 0.0
var front: int = Part.FAR
var _parts: Array[Array] = []
var _shapes: Array[CollisionShape3D] = []
var _open: Array[bool] = []
var _slide: Array[float] = []
var _cut: Array[bool] = []


func _ready() -> void:
	rng.seed = 7103
	for holder: StaticBody3D in [body, gates]:
		holder.collision_layer = 1
		holder.collision_mask = 0
		add_child(holder)
	for i in LOTS.size():
		_raise(i)
	_commit()
	st.clear()
	update(Vector3(0, 0, -200))
	set_physics_process(false)


# ---- API ----
## at에 선 사람이 보는 화면에 맞춰 지붕과 벽을 걷고, 밖에서는 실내를 숨긴다. 매 틱 부른다.
func update(at: Vector3) -> void:
	var here := inside(at)
	for i in LOTS.size():
		var lot: Array = LOTS[i]
		var door: Vector3 = ENTRIES[i].door
		var normal: Vector3 = ENTRIES[i].normal
		var tall: float = lot[4]
		var wall: float = lot[5]
		var close := _lot(i).get_center().distance_to(Vector2(at.x, at.z)) < 75.0
		var away := Vector2(at.x - door.x, at.z - door.z).length()
		var was := _cut[i]
		var see_in := here == i or (_open[i] and away < (9.6 if was else 9.0))
		var cut := see_in or away < (4.2 if was else 3.6) or _hides(i, at, tall, was)
		var behind := cut and here != i and _hides(i, at, wall, was)
		_cut[i] = cut
		_show(i, Part.BASE, close)
		_show(i, Part.FAR, close and not behind)
		_show(i, Part.NEAR, close and not cut)
		_show(i, Part.TOP, close and not cut)
		_show(i, Part.ROOM, close and see_in)
		_show(i, Part.CAP, close and cut and not see_in)
		# 카메라 쪽 벽에 달린 문은 안에 있을 때 낮춰서 인물을 가리지 않는다
		var low := here == i and (normal.x > .5 or normal.z > .5)
		for leaf: int in [Part.LEFT, Part.RIGHT]:
			_show(i, leaf, close and _slide[i] < 1.0)
			var panel: Node3D = _parts[i][leaf]
			panel.scale.y = .45 if low else 1.0


## 손이 닿는 문이나 진열대. 없으면 빈 사전
func nearby(at: Vector3) -> Dictionary:
	if absf(at.y) > 1.5:
		return {}
	var best := DOOR_REACH
	var found := {}
	for i in ENTRIES.size():
		var door: Vector3 = ENTRIES[i].door
		var gap := Vector2(at.x - door.x, at.z - door.z).length()
		if gap < best:
			best = gap
			found = {"id": "door", "index": i, "title": "%s  ·  문 %s" % [ENTRIES[i].name, "닫기" if _open[i] else "열기"]}
	var room := inside(at)
	if room >= 0:
		var shelf: Vector3 = ENTRIES[room].shelf
		var reach := Vector2(at.x - shelf.x, at.z - shelf.z).length()
		if reach < minf(best, SHELF_REACH):
			found = {"id": "shelf", "index": room, "title": HINTS[room]}
	return found


## 문 여덟 짝의 열림 상태. 충돌은 바로 바뀌고 그림은 0.35초 동안 따라간다
func apply(opened: Array) -> void:
	for i in mini(opened.size(), _open.size()):
		var want: bool = opened[i]
		if _open[i] == want:
			continue
		_open[i] = want
		_shapes[i].disabled = want
		set_physics_process(true)


## 들어가 있는 건물 번호. 밖이면 -1
func inside(at: Vector3) -> int:
	if absf(at.y) < 2.6:
		for i in LOTS.size():
			if _lot(i).grow(-THICK * .5).has_point(Vector2(at.x, at.z)):
				return i
	return -1


## 문짝이 닫힐 자리에 서 있는지. 닫기 전에 확인하면 몸이 끼지 않는다
func in_doorway(index: int, at: Vector3) -> bool:
	var door: Vector3 = ENTRIES[index].door
	var normal: Vector3 = ENTRIES[index].normal
	var gap := (at - door) * Vector3(1, 0, 1)
	var width: float = LOTS[index][8]
	return absf(gap.dot(normal)) < .5 and (gap - normal * gap.dot(normal)).length() < width * .5 + .3


func _physics_process(delta: float) -> void:
	var busy := false
	for i in _open.size():
		var goal := 1.0 if _open[i] else 0.0
		if _slide[i] == goal:
			continue
		_slide[i] = move_toward(_slide[i], goal, delta / SLIDE_TIME)
		busy = busy or _slide[i] != goal
		var t := smoothstep(0.0, 1.0, _slide[i])
		var normal: Vector3 = ENTRIES[i].normal
		var width: float = LOTS[i][8]
		var head: float = LOTS[i][9]
		var along := normal.cross(Vector3.DOWN) * width * .5
		var left: Node3D = _parts[i][Part.LEFT]
		var right: Node3D = _parts[i][Part.RIGHT]
		var rolls: bool = ENTRIES[i].type == "garage"
		left.position = Vector3.UP * head * t if rolls else -along * t
		right.position = Vector3.UP * head * t if rolls else along * t
	set_physics_process(busy)


func _show(i: int, which: int, on: bool) -> void:
	var node: Node3D = _parts[i][which]
	node.visible = on
func _lot(i: int) -> Rect2:
	var lot: Array = LOTS[i]
	var size := Vector2(lot[2], lot[3])
	return Rect2(Vector2(lot[0], lot[1]) - size * .5, size)
## 인물에서 카메라로 가는 선이 높이 tall인 건물을 지나는지
func _hides(i: int, at: Vector3, tall: float, slack: bool) -> bool:
	var area := _lot(i).grow(.28 if slack else .2)
	for k in 9:
		if area.has_point(Vector2(at.x, at.z) + LEAN * tall * k / 8.0):
			return true
	return false


# ---- 묶음 그리기 (재질: 0 무광, 1 발광, 2 반투명, 3 광택, 4 빛줄기) ----
func place(x: float, z: float, yaw := 0.0) -> void:
	org = Vector3(x, 0, z)
	rot = Basis(Vector3.UP, yaw)
func rnd(a: float, b: float) -> float: return rng.randf_range(a, b)
func tone(c: Color, v := .12) -> Color: return c.lightened(rnd(0, v)) if rng.randf() > .5 else c.darkened(rnd(0, v))
func put(a: Vector3, b: Vector3, c: Vector3, n: Vector3, ca: Color, cb: Color, cc: Color, m: int) -> void:
	a = org + rot * a; b = org + rot * b; c = org + rot * c; n = rot * n
	var k := cur * 100 + part * 10 + m
	if not st.has(k):
		var fresh := SurfaceTool.new()
		fresh.begin(Mesh.PRIMITIVE_TRIANGLES)
		st[k] = fresh
	var s: SurfaceTool = st[k]
	var flip := (b - a).cross(c - a).dot(n) > 0.0 # Godot 앞면은 시계 방향이다
	s.set_normal(n)
	s.set_color(ca); s.add_vertex(a)
	s.set_color(cc if flip else cb); s.add_vertex(c if flip else b)
	s.set_color(cb if flip else cc); s.add_vertex(b if flip else c)
func facet(a: Vector3, b: Vector3, c: Vector3, core: Vector3, tint: Color, m := 0) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10: return
	n = n.normalized()
	put(a, b, c, -n if n.dot((a + b + c) / 3.0 - core) < 0.0 else n, tint, tint, tint, m)
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, tint: Color, m := 0) -> void:
	put(a, b, c, n, tint, tint, tint, m); put(a, c, d, n, tint, tint, tint, m)
func flat(x0: float, z0: float, x1: float, z1: float, y: float, tint: Color, m := 0) -> void:
	quad(Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, tint, m)
func box(c: Vector3, s: Vector3, tint: Color, m := 0, b := Basis.IDENTITY) -> void:
	for axis in 3:
		for sg: float in [-1.0, 1.0]:
			if axis == 1 and sg < 0.0 and c.y - s.y * .5 < .3: continue
			var n := Vector3.ZERO; var u := Vector3.ZERO; var v := Vector3.ZERO
			n[axis] = sg; u[(axis + 1) % 3] = s[(axis + 1) % 3] * .5; v[(axis + 2) % 3] = s[(axis + 2) % 3] * .5
			var p := n * s[axis] * .5
			quad(c + b * (p - u - v), c + b * (p + u - v), c + b * (p + u + v), c + b * (p - u + v), b * n, tint, m)
## x, z는 중심이고 y는 바닥 높이다
func cube(x: float, y: float, z: float, w: float, h: float, d: float, tint: Color, m := 0) -> void:
	box(Vector3(x, y + h * .5, z), Vector3(w, h, d), tint, m)
func cyl(p: Vector3, r0: float, r1: float, h: float, tint: Color, sides := 8, m := 0, b := Basis.IDENTITY) -> void:
	var up := Vector3.UP * h
	for i in sides:
		var d0 := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var d1 := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		facet(p + b * (d0 * r0), p + b * (d1 * r0), p + b * (d1 * r1 + up), p + b * up * .4, tint, m)
		facet(p + b * (d0 * r0), p + b * (d1 * r1 + up), p + b * (d0 * r1 + up), p + b * up * .4, tint, m)
		facet(p + b * up, p + b * (d0 * r1 + up), p + b * (d1 * r1 + up), p, tint.lightened(.06), m)
func beam(a: Vector3, b: Vector3, t: float, tint: Color, m := 0) -> void:
	var d := (b - a).normalized()
	box((a + b) * .5, Vector3(t, t, a.distance_to(b)), tint, m, Basis.looking_at(d, Vector3.RIGHT if absf(d.y) > .9 else Vector3.UP))
func blob(c: Vector3, r: Vector3, tint: Color, m := 0) -> void:
	var rings: Array[PackedVector3Array] = []
	for q: Vector2 in [Vector2(0, 1), Vector2(.72, .62), Vector2(1, -.05), Vector2(.7, -.8)]:
		var ring := PackedVector3Array()
		for i in 7: ring.append(c + r * Vector3(cos(TAU * i / 7) * q.x, q.y, sin(TAU * i / 7) * q.x))
		rings.append(ring)
	for k in 3:
		for i in 7:
			var j := (i + 1) % 7
			facet(rings[k][i], rings[k + 1][i], rings[k + 1][j], c, tint, m)
			facet(rings[k][i], rings[k + 1][j], rings[k][j], c, tint, m)
func solid(c: Vector3, s: Vector3) -> void:
	_collider(body, c, s)
func _collider(holder: StaticBody3D, c: Vector3, s: Vector3) -> CollisionShape3D:
	var shape := BoxShape3D.new(); shape.size = s
	var node := CollisionShape3D.new(); node.shape = shape
	node.transform = Transform3D(rot, org + rot * c)
	holder.add_child(node)
	return node
## 보이는 상자와 같은 크기의 충돌체를 함께 둔다
func prop(x: float, z: float, w: float, h: float, d: float, tint: Color, m := 0) -> void:
	cube(x, 0, z, w, h, d, tint, m)
	solid(Vector3(x, h * .5, z), Vector3(w, h, d))
func light(p: Vector3, tint: Color, power: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.omni_range = reach; l.light_color = tint; l.light_energy = power; l.position = org + rot * p
	l.distance_fade_enabled = true; l.distance_fade_begin = 45.0
	var holder: Node3D = _parts[cur][part]
	holder.add_child(l)
## 등기구 하나: 갓, 발광면, 아래로 퍼지는 빛줄기, 실제 조명
func lamp(x: float, z: float, y: float, w: float, d: float, tint: Color, power := 2.0, reach := 7.0) -> void:
	cube(x, y, z, w + .1, .07, d + .1, STEEL); cube(x, y - .05, z, w, .05, d, tint, 1)
	for s: float in [-1.0, 1.0]: beam(Vector3(x + s * w * .3, y + .07, z), Vector3(x + s * w * .3, y + .4, z), .025, DARK)
	for k in 4:
		var a0 := PI * .5 * k + PI * .25; var a1 := a0 + PI * .5
		var p0 := Vector3(signf(cos(a0)), 0, signf(sin(a0))); var p1 := Vector3(signf(cos(a1)), 0, signf(sin(a1)))
		var half := Vector3(w * .5, 0, d * .5); var spread := half + Vector3(.75, 0, .75)
		var t0 := Vector3(x, y - .05, z) + p0 * half; var t1 := Vector3(x, y - .05, z) + p1 * half
		var b0 := Vector3(x, .1, z) + p0 * spread; var b1 := Vector3(x, .1, z) + p1 * spread
		var n := ((p0 + p1) * .5).normalized(); var top := Color(tint, .11); var end := Color(tint, 0.0)
		put(t0, t1, b1, n, top, top, end, 4); put(t0, b1, b0, n, top, end, end, 4)
	light(Vector3(x, y - .35, z), tint, power, reach)
func _commit() -> void:
	var paint := ShaderMaterial.new()
	var code := Shader.new(); code.code = SHADER; paint.shader = code
	var mats: Array[Material] = [paint]
	for m in range(1, 5):
		var sm := StandardMaterial3D.new()
		sm.vertex_color_use_as_albedo = true; sm.vertex_color_is_srgb = true; sm.roughness = .28; sm.metallic = .25 if m == 3 else 0.0
		if m == 1 or m == 4: sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		if m == 1: sm.albedo_color = Color(1.5, 1.5, 1.5)
		if m == 2 or m == 4: sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		if m == 4: sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mats.append(sm)
	for k: int in st:
		var tool: SurfaceTool = st[k]
		var mi := MeshInstance3D.new(); mi.mesh = tool.commit(); mi.material_override = mats[k % 10]
		if k % 10 in [1, 2, 4]: mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var holder: Node3D = _parts[k / 100][(k / 10) % 10]
		holder.add_child(mi)


# ---- 획으로 쓰는 한글과 간판 ----
func _fit(src: Array, x: float, y: float, w: float, h: float) -> Array:
	var out := []
	for i in range(0, src.size(), 4):
		var x1: float = src[i]; var y1: float = src[i + 1]; var x2: float = src[i + 2]; var y2: float = src[i + 3]
		out.append_array([x + x1 * w, y + y1 * h, x2 * minf(w, h), -1.0] if y2 < 0.0 else [x + x1 * w, y + y1 * h, x + x2 * w, y + y2 * h])
	return out
func _letters(ch: String, x: float, y: float, w: float, h: float) -> Array:
	var pair: String = PAIRS.get(ch, ch)
	var each := w / pair.length()
	var out := []
	for k in pair.length():
		out.append_array(_fit(JAMO[pair[k]], x + each * k, y, each * (.8 if pair.length() > 1 else 1.0), h))
	return out
func glyph(ch: String) -> Array:
	var code := ch.unicode_at(0) - 0xAC00
	if code < 0 or code > 11171: return []
	var last := code % 28
	var vowel: String = VOWELS[(code % 588) / 28]
	var tall := .64 if last > 0 else 1.0
	var low: bool = vowel[0] in "ㅗㅛㅜㅠㅡ"
	var side := not low or vowel.length() > 1
	var out := []
	if low:
		out.append_array(_letters(INITIAL[code / 588], 0.05 if side else .2, 0, .48 if side else .6, tall * .5))
		out.append_array(_fit(JAMO[vowel[0]], 0, tall * .62, .6 if side else 1.0, tall * .32))
	else:
		out.append_array(_letters(INITIAL[code / 588], 0, tall * .08, .5, tall * .8))
	if side: out.append_array(_fit(JAMO[vowel[vowel.length() - 1]], .62, 0, .38, tall))
	if last > 0: out.append_array(_letters(FINAL[last - 1], .18, .73, .64, .27))
	return out
func strokes(g: Array, o: Vector3, right: Vector3, down: Vector3, t: float, tint: Color, m := 1) -> void:
	var n := down.cross(right).normalized()
	for i in range(0, g.size(), 4):
		var x1: float = g[i]; var y1: float = g[i + 1]; var x2: float = g[i + 2]; var y2: float = g[i + 3]
		var ring := y2 < 0.0
		for k in (10 if ring else 1):
			var p := Vector2(x1, y1); var q := Vector2(x2, y2)
			if ring:
				q = p + Vector2.from_angle(TAU * (k + 1) / 10.0) * x2
				p += Vector2.from_angle(TAU * k / 10.0) * x2
			var a := o + right * p.x + down * p.y; var b := o + right * q.x + down * q.y
			var way := (b - a).normalized()
			var side := way.cross(n) * t * .5
			a -= way * t * .4; b += way * t * .4
			quad(a - side, a + side, b + side, b - side, n, tint, m)
func words(txt: String, o: Vector3, right: Vector3, down: Vector3, t: float, tint: Color, m := 1, stacked := false) -> void:
	for ch: String in txt:
		strokes(glyph(ch), o, right, down, t, tint, m)
		o += down * 1.3 if stacked else right * (1.22 if ch != " " else .6)
## 벽면 간판. n이 보는 쪽이고 그림, 상호 순서로 가운데에 맞춘다
func board(c: Vector3, n: Vector3, w: float, h: float, txt: String, logo: String, back: Color, ink: Color) -> void:
	var right := n.cross(Vector3.DOWN)
	box(c, right.abs() * w + Vector3.UP * h + n.abs() * .14, back, 1)
	box(c - n * .03, right.abs() * (w + .1) + Vector3.UP * (h + .1) + n.abs() * .1, DARK)
	var cells := txt.length() * 1.22 + (1.5 if logo else 0.0)
	var size := minf(h * .66, (w - .3) / cells)
	var o := c + n * .085 - right * cells * size * .5 + Vector3.UP * size * .5
	if logo:
		strokes(LOGOS[logo], o, right * size, Vector3.DOWN * size, size * .13, ink)
		o += right * size * 1.5
	words(txt, o, right * size, Vector3.DOWN * size, size * .12, ink)
## 벽에서 튀어나온 세로 간판. 길을 따라 걷는 화면에서도 옆면의 글자가 읽힌다
func blade(x: float, y: float, txt: String, logo: String, back: Color, ink: Color) -> void:
	var size := .5; var h := (txt.length() + 1) * size * 1.3 + .2; var z := deep * .5 + .62
	box(Vector3(x, y, z), Vector3(.18, h, .8), back, 1); box(Vector3(x, y, z), Vector3(.12, h + .1, .9), DARK)
	for s: float in [-1.0, 1.0]:
		beam(Vector3(x, y + s * h * .35, deep * .5), Vector3(x, y + s * h * .35, z), .07, STEEL)
		var n := Vector3.RIGHT * s; var right := n.cross(Vector3.DOWN)
		var o := Vector3(x, y + h * .5 - .14, z) + n * .1 - right * size * .5
		strokes(LOGOS[logo], o, right * size, Vector3.DOWN * size, .07, ink)
		words(txt, o + Vector3.DOWN * size * 1.3, right * size, Vector3.DOWN * size, .06, ink, 1, true)


# ---- 공통 뼈대 ----
func _raise(i: int) -> void:
	cur = i
	var nodes: Array[Node3D] = []
	for k in Part.size():
		var node := Node3D.new()
		add_child(node)
		nodes.append(node)
	_parts.append(nodes)
	_open.append(false); _slide.append(0.0); _cut.append(false)
	var lot: Array = LOTS[i]
	var normal: Vector3 = ENTRIES[i].normal
	var turned := absf(normal.x) > .5
	wide = lot[3] if turned else lot[2]
	deep = lot[2] if turned else lot[3]
	var yaw := atan2(normal.x, normal.z)
	place(lot[0], lot[1], yaw)
	_walls(lot)
	_doorway(lot)
	_storefront(i, lot)
	part = Part.TOP
	solid(Vector3(0, (lot[5] + lot[4]) * .5, 0), Vector3(wide, lot[4] - lot[5], deep))
	place(lot[0], lot[1])
	_upper(i, lot)
	place(lot[0], lot[1], yaw)
	part = Part.CAP
	flat(-wide * .5 + THICK, -deep * .5 + THICK, wide * .5 - THICK, deep * .5 - THICK, CUT - .05, Color("15191b"))
	part = Part.ROOM
	match i:
		0: _mart()
		1: _villa()
		2: _pharmacy()
		3: _diner()
		4: _pc_room()
		5: _bathhouse()
		6: _garage()
		7: _farmhouse()
	if i in [1, 7]: # 장판과 마루는 농지의 풀밭 재질 판보다 살짝 위에 둔다
		Surface.finish(self, Vector3(lot[0], .05, lot[1]), Vector2(lot[2] - .5, lot[3] - .5), &"wood")
func _walls(lot: Array) -> void:
	var tall: float = lot[5]; var skin := Color(lot[6]); var lining := Color(lot[7])
	var gate: float = lot[8]; var head: float = lot[9]; var off: float = lot[10]
	for side in 4:
		var n: Vector3 = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT][side]
		var along := n.cross(Vector3.DOWN)
		var c := n * ((deep if side < 2 else wide) - THICK) * .5
		var seen := rot * n
		var upper: int = Part.NEAR if seen.x > .5 or seen.z > .5 else Part.FAR
		if side == 0:
			front = upper
			for run: Vector2 in [Vector2(-wide * .5, off - gate * .5), Vector2(off + gate * .5, wide * .5)]:
				_slab(c + along * (run.x + run.y) * .5, n, run.y - run.x, tall, skin, lining, upper)
			part = upper
			box(c + Vector3(off, (head + tall) * .5, 0), Vector3(gate, tall - head, THICK), skin)
			solid(c + Vector3(off, (head + tall) * .5, 0), Vector3(gate, tall - head, THICK))
			continue
		var span := wide if side < 2 else deep - THICK * 2.0
		_slab(c, n, span, tall, skin, lining, upper)
		var count := int(span / 2.7)
		for k in count: # 1층 옆창과 방범창
			var p := c + along * (k - (count - 1) * .5) * 2.6 + Vector3.UP * 1.82
			var lit := rng.randf() < .3
			box(p + n * .13, along.abs() * 1.5 + Vector3.UP * 1.2 + n.abs() * .08, Color("c3bca8"))
			box(p + n * .15, along.abs() * 1.32 + Vector3.UP * 1.02 + n.abs() * .08, tone(WARM.darkened(.3)) if lit else Color("29373d"), 1 if lit else 3)
			for g in 5: box(p + n * .24 + along * (g - 2) * .27, along.abs() * .03 + Vector3.UP * 1.1 + n.abs() * .03, STEEL)
			if side > 1: box(p - n * .16, along.abs() * 1.4 + Vector3.UP * 1.1 + n.abs() * .05, Color("35505c"), 3)
func _slab(c: Vector3, n: Vector3, length: float, tall: float, skin: Color, lining: Color, upper: int) -> void:
	var run := n.cross(Vector3.DOWN).abs() * length
	var core := run + n.abs() * THICK; var sheet := run + n.abs() * .03; var inner := c - n * (THICK * .5 + .015)
	part = Part.BASE
	box(c + Vector3.UP * CUT * .5, core + Vector3.UP * CUT, skin)
	box(c + n * .03 + Vector3.UP * .15, core + Vector3.UP * .3, skin.darkened(.35))
	box(inner + Vector3.UP * CUT * .5, sheet + Vector3.UP * CUT, lining.darkened(.22))
	part = upper
	box(c + Vector3.UP * (CUT + tall) * .5, core + Vector3.UP * (tall - CUT), skin)
	box(inner + Vector3.UP * (CUT + tall) * .5, sheet + Vector3.UP * (tall - CUT), lining)
	solid(c + Vector3.UP * tall * .5, core + Vector3.UP * tall)
func _doorway(lot: Array) -> void:
	var gate: float = lot[8]; var head: float = lot[9]; var off: float = lot[10]
	var accent := Color(lot[11]); var z := deep * .5 - THICK * .5
	var kind: String = ENTRIES[cur].type
	var old := kind == "farmhouse"; var rolls := kind == "garage"
	var frame := WOOD if old else STEEL.darkened(.3)
	part = Part.BASE
	flat(off - gate * .5, z - .2, off + gate * .5, z + .2, .05, frame.lightened(.15))
	flat(off - gate * .45, deep * .5 + .1, off + gate * .45, deep * .5 + .95, .055, accent.darkened(.45)) # 발판
	for s: float in [-1.0, 1.0]: cube(off + s * (gate * .5 - .03), 0, z, .07, head, THICK + .06, frame)
	cube(off, head - .07, z, gate, .08, THICK + .06, frame)
	light(Vector3(off, 2.5, deep * .5 + 1.5), Color(accent.lightened(.45), 1.0), 1.9, 7.5)
	for s: float in [-1.0, 1.0]:
		part = Part.LEFT if s < 0.0 else Part.RIGHT
		var w := gate * .5 - .02; var x := off + s * gate * .25
		if rolls:
			for k in 11: cube(x, k * head / 11.0, z, gate * .5, head / 11.0 - .025, .07, tone(Color("6f8587"), .06))
			cube(x, .02, z, gate * .5, .1, .11, Color("c79a2d"))
		elif old: # 창호지를 바른 미닫이
			cube(x, 0, z, w, .55, .07, WOOD)
			cube(x, .55, z, w - .1, head - .7, .03, PAPER)
			for k in 4: cube(x + (k - 1.5) * w * .27, .55, z, .035, head - .7, .06, WOOD.darkened(.15))
			for k in 6: cube(x, .55 + k * (head - .7) / 5.0, z, w, .035, .06, WOOD.darkened(.15))
		else:
			cube(x, 0, z, w, .4, .06, frame.lightened(.1))
			cube(x, .4, z, w - .1, head - .55, .03, Color(.55, .75, .78, .42), 2)
			cube(x, head - .16, z, w, .09, .06, frame.lightened(.1))
			for e: float in [-1.0, 1.0]: cube(x + e * (w * .5 - .03), .4, z, .06, head - .55, .06, frame.lightened(.1))
			cube(x, 1.18, z, w - .1, .1, .045, accent)
			for f: float in [-1.0, 1.0]: cube(off + s * .12, .8, z + f * .06, .035, .6, .035, Color("d9ddd6"), 3)
	_shapes.append(_collider(gates, Vector3(off, head * .5, z), Vector3(gate, head, .14)))
## 출입구 쪽 1층: 진열창, 차양, 문 위 안내판
func _storefront(i: int, lot: Array) -> void:
	var gate: float = lot[8]; var off: float = lot[10]; var head: float = lot[9]
	var accent := Color(lot[11]); var kind: String = ENTRIES[i].type; var z := deep * .5
	part = front
	if kind == "farmhouse":
		for s: float in [-1.0, 1.0]:
			cube(s * 1.95, 1.2, z + .02, 1.0, 1.0, .08, PAPER.darkened(.1)); cube(s * 1.95, 1.65, z + .05, 1.1, .05, .06, WOOD); cube(s * 1.95, 1.1, z + .05, .05, 1.15, .06, WOOD)
		board(Vector3(0, 2.52, z + .1), Vector3.BACK, 1.9, .36, "감나무집", "", WOOD, Color("f2e2b4"))
		return
	if kind == "garage": # 닫힌 두 번째 칸
		part = Part.BASE; cube(2.7, 0, z + .05, 3.6, CUT, .1, Color("6f8587"))
		part = front
		cube(2.7, CUT, z + .05, 3.6, 1.65, .1, Color("6f8587"))
		for k in 7: cube(2.7, CUT + k * .24, z + .1, 3.6, .03, .06, DARK)
		words("정비중", Vector3(1.8, 2.3, z + .14), Vector3(.5, 0, 0), Vector3(0, -.5, 0), .06, Color("e8c34a"), 0)
		return
	for run: Vector2 in [Vector2(-wide * .5 + .3, off - gate * .5 - .15), Vector2(off + gate * .5 + .15, wide * .5 - .3)]:
		var w := run.y - run.x; var x := (run.x + run.y) * .5
		if kind == "apartment":
			for r in 3: # 우편함과 관리실 창
				for k in 4: cube(run.x + .6 + k * .42, 1.2 + r * .32, z + .06, .36, .27, .14, tone(Color("8c9a9c"), .1), 3)
			continue
		cube(x, 1.15, z + .02, w, 1.35, .08, Color("d9e6c8") if kind in ["market", "pharmacy"] else accent.darkened(.35).lerp(WARM, .45), 1)
		for k in int(w / 1.1) + 1: cube(run.x + k * w / int(w / 1.1), 1.1, z + .06, .07, 1.45, .1, DARK)
		for k in 3: cube(x + (k - 1) * w * .28, 1.3 + (k % 2) * .3, z + .09, .5, .62, .02, tone(Color([ "c8452f", "e6dfc9", "e0a632"][k]), .1))
		part = Part.BASE
		for k in int(w / .5): cube(run.x + .25 + k * .5, .32, z + .02, .47, .66, .06, tone(accent.darkened(.35), .08))
		part = front
	if kind in ["market", "restaurant"]: # 줄무늬 차양
		for k in int(wide / .6):
			box(Vector3(-wide * .5 + .3 + k * .6, 2.68, z + .55), Vector3(.6, .05, 1.2), accent if k % 2 else PAPER, 0, Basis(Vector3.RIGHT, .3))
	else:
		cube(off, head + .05, z + .5, gate + 1.2, .1, 1.0, accent.darkened(.2))
func _upper(i: int, lot: Array) -> void:
	var w: float = lot[2]; var d: float = lot[3]; var h: float = lot[4]; var wall: float = lot[5]
	var c := Color(lot[6]); var accent := Color(lot[11]); var normal: Vector3 = ENTRIES[i].normal
	var title: String = ENTRIES[i].name; var kind: String = ENTRIES[i].type; var ink := Color("fff4d4"); var yaw := atan2(normal.x, normal.z)
	if kind == "farmhouse":
		_farm_roof(c)
		return
	box(Vector3(0, (wall + h) * .5, 0), Vector3(w, h - wall, d), c)
	if kind == "garage":
		for k in 12: box(Vector3(-5.5 + k, h + .08, 0), Vector3(.5, .16, d + .4), tone(Color("4e6671"), .15))
		box(Vector3(-3, h + .5, -2), Vector3(1.6, .9, 1.6), Color("9aa09b")); cyl(Vector3(2.5, h, -3), .35, .35, 1.1, STEEL)
		board(Vector3(0, 3.7, d * .5 + .08), Vector3.BACK, 7.2, .95, title, kind, accent.darkened(.25), ink)
		place(lot[0], lot[1], yaw)
		board(Vector3(0, 3.7, deep * .5 + .08), Vector3.BACK, 8.4, .95, title, kind, accent.darkened(.25), ink)
		return
	flat(-w * .5, -d * .5, w * .5, d * .5, h + .03, tone(Color("477a61"), .1)) # 초록 방수 옥상
	for e: float in [-1.0, 1.0]:
		box(Vector3(e * w * .5, h + .3, 0), Vector3(.22, .7, d + .2), c.lightened(.12)); box(Vector3(0, h + .3, e * d * .5), Vector3(w, .7, .22), c.lightened(.12))
	for f in range(1, int(h / 2.8)):
		var y := f * 2.8 + 1.6
		box(Vector3(0, y + 1.15, 0), Vector3(w + .16, .14, d + .16), c.lightened(.18))
		for side in 4:
			var n: Vector3 = [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT][side]
			var along := n.cross(Vector3.DOWN).abs(); var span := w if side % 2 == 0 else d
			for k in int(span / 2.4):
				var p := along * (-span * .5 + 1.4 + k * 2.4) + n * (d if side % 2 == 0 else w) * .5 + Vector3.UP * y
				var lit := rng.randf() < .16
				box(p, along * 1.5 + Vector3.UP * 1.35 + n.abs() * .12, Color("c3bca8")); box(p, along * 1.3 + Vector3.UP * 1.15 + n.abs() * .18, tone(WARM.darkened(.25)) if lit else Color("29373d"), 1 if lit else 3)
				box(p, along * .05 + Vector3.UP * 1.15 + n.abs() * .22, Color("c3bca8"))
				if kind == "apartment": # 베란다 난간과 화분
					box(p + n * .35 - Vector3.UP * .75, along * 1.8 + Vector3.UP * .08 + n.abs() * .7, c.lightened(.2))
					for g in 7: box(p + n * .66 + along * (g - 3) * .28 - Vector3.UP * .45, along * .04 + Vector3.UP * .55 + n.abs() * .04, STEEL)
					if k % 2: blob(p + n * .4 - Vector3.UP * .5, Vector3(.22, .24, .22), Color("506b3b"))
				elif k % 3 == 0: box(p + along * .3 - Vector3.UP * .9 + n * .3, along * .8 + Vector3.UP * .5 + n.abs() * .4, Color("b9b9ad"))
	box(Vector3(-w * .25, h + 1.1, -d * .25), Vector3(2.6, 2.2, 2.6), c.darkened(.1)); box(Vector3(-w * .25, h + 1, -d * .25 + 1.32), Vector3(.9, 1.8, .06), Color("5d3f35"))
	cyl(Vector3(w * .25, h + .3, -d * .2), .95, .85, 1.5, Color("d1a531") if i % 2 else Color("3b719b"), 10)
	for k in 3: box(Vector3(w * .1 + k * 1.2, h + .4, d * .3), Vector3(.85, .7, .5), Color("a9aaa1")); cyl(Vector3(w * .1 + k * 1.2, h + .75, d * .3), .2, .2, .03, DARK)
	beam(Vector3(-w * .4, h + 1.6, d * .3), Vector3(0, h + 1.6, d * .3), .03, DARK)
	for k in 4: box(Vector3(-w * .36 + k * .9, h + 1.2, d * .3), Vector3(.6, .75, .03), tone(Color(["9c4a42", "c8c3b3", "4d6786"][k % 3])))
	if kind == "bathhouse": # 멀리서도 보이는 굴뚝
		cyl(Vector3(w * .32, h, d * .22), .85, .62, 6.0, Color("8d4b3a"), 10); cyl(Vector3(w * .32, h + 5.6, d * .22), .74, .74, .3, PAPER, 10)
		strokes(LOGOS[kind], Vector3(w * .32 - .45, h + 5.2, d * .22 + .8), Vector3(.9, 0, 0), Vector3(0, -.9, 0), .11, Color("ff7a5c"))
		words("목욕", Vector3(w * .32 - .4, h + 4.0, d * .22 + .84), Vector3(.8, 0, 0), Vector3(0, -.8, 0), .1, ink, 1, true)
	if normal.z < .5: board(Vector3(0, 3.36, d * .5 + .08), Vector3.BACK, w * .62, .58, title, kind, accent.darkened(.2), ink)
	place(lot[0], lot[1], yaw)
	board(Vector3(0, 3.36, deep * .5 + .08), Vector3.BACK, wide * .8, .62, title, kind, accent.darkened(.2), ink)
	blade(wide * .5 - .35, minf(h - 1.2, 5.6), title, kind, accent.darkened(.3), ink)
func _farm_roof(c: Color) -> void:
	for sg: float in [-1.0, 1.0]:
		box(Vector3(0, 3.4, sg * 1.85), Vector3(11.4, .16, 4.1), Color("355c70"), 0, Basis(Vector3.RIGHT, sg * .4))
		for k in 19: box(Vector3(-5.4 + k * .6, 3.5, sg * 1.85), Vector3(.12, .12, 4.1), Color("2c4b5c"), 0, Basis(Vector3.RIGHT, sg * .4))
		facet(Vector3(sg * 5, 2.8, -3), Vector3(sg * 5, 2.8, 3), Vector3(sg * 5, 4.08, 0), Vector3.UP * 3.0, c.darkened(.1))
	box(Vector3(0, 4.22, 0), Vector3(11.5, .2, .4), Color("294553"))
	part = Part.BASE # 마당 쪽 툇마루
	box(Vector3(0, .25, 3.5), Vector3(7, .4, 1.0), WOOD); solid(Vector3(0, .22, 3.5), Vector3(7, .45, 1.0))
	for k in 12: box(Vector3(-3.2 + k * .58, .47, 3.5), Vector3(.54, .04, 1.0), tone(WOOD.lightened(.12), .08))


# ---- 실내 공통 ----
func _floor(step: float, a: Color, b: Color) -> void:
	var x0 := -wide * .5 + THICK; var z0 := -deep * .5 + THICK
	flat(x0, z0, -x0, -z0, .03, a.darkened(.45))
	for ix in ceili(-2.0 * x0 / step):
		for iz in ceili(-2.0 * z0 / step):
			flat(x0 + ix * step, z0 + iz * step, minf(x0 + (ix + 1) * step - .02, -x0), minf(z0 + (iz + 1) * step - .02, -z0), .045, tone(a if (ix + iz) % 2 == 0 else b, .05))
	for k in 16: # 흩어진 전단과 부스러기
		var p := Vector2(rnd(x0 + .4, -x0 - .7), rnd(z0 + .4, -z0 - .7)); var q := rnd(.1, .28)
		flat(p.x, p.y, p.x + q, p.y + q * .7, .055, Color(["a39d8c", "c9c2a8", "4b4a45"][k % 3]))
## 물건이 양쪽으로 꽂힌 진열대. 긴 쪽을 따라 물건을 놓는다
func rack(x: float, z: float, w: float, d: float, h: float, hues: Array, levels := 3) -> void:
	solid(Vector3(x, h * .5, z), Vector3(w, h, d))
	var long := d >= w; var span := d if long else w; var depth := w if long else d
	cube(x, 0, z, .05 if long else w, h, d if long else .05, Color("a9aea6"))
	for k in levels + 1: cube(x, .06 + k * (h - .1) / levels, z, w, .04, d, STEEL)
	for k in levels:
		for j in int(span / .29):
			for s: float in [-1.0, 1.0]:
				if rng.randf() < .16: continue # 이미 털린 자리
				var o := -span * .5 + .17 + j * .29; var tall := rnd(.16, (h - .1) / levels - .1); var y := .1 + k * (h - .1) / levels
				var tint := tone(Color(hues[(j / 3 + k * 2) % hues.size()]), .14)
				if long: cube(x + s * depth * .27, y, z + o, depth * .36, tall, .23, tint)
				else: cube(x + o, y, z + s * depth * .27, .23, tall, depth * .36, tint)
## 낮게 잘라 그린 칸막이. 충돌은 천장까지 막는다
func screen(x: float, z: float, w: float, d: float, tint: Color) -> void:
	cube(x, 0, z, w, 1.1, d, tint); cube(x, 1.1, z, w + .04, .05, d + .04, tint.darkened(.35)); solid(Vector3(x, 1.4, z), Vector3(w, 2.8, d))
func bottle(x: float, y: float, z: float, tint: Color) -> void:
	cyl(Vector3(x, y, z), .05, .05, .17, tint, 6, 3); cyl(Vector3(x, y + .17, z), .025, .02, .08, tint.lightened(.3), 5)
## 등받이가 facing(로컬 방향)의 반대쪽에 있는 의자
func chair(x: float, z: float, facing: Vector3, tint: Color) -> void:
	cube(x, .4, z, .44, .08, .44, tint); cyl(Vector3(x, 0, z), .2, .05, .4, DARK, 5)
	box(Vector3(x, .8, z) - facing * .2, Vector3(.44, .75, .44) - facing.abs() * .36, tint.darkened(.12))


# ---- 실내 여덟 곳 (로컬 좌표. 문은 +Z, 안쪽은 -Z) ----
func _mart() -> void:
	_floor(1.0, Color("b9bcb0"), Color("a7aba1"))
	for s: float in [-1.0, 1.0]: rack(s * 2.3, -.4, .8, 4.4, 1.35, SNACKS)
	rack(4.9, -1.0, .6, 8.0, 1.9, ["d9d2bd", "c37331", "5c9a4b", "9c3b34", "e0c36a"], 4)
	prop(-4.9, -2.0, .7, 2.1, 6.4, Color("cfd8d8"), 3) # 음료 냉장고
	for k in 6:
		cube(-4.53, .25, -4.68 + k * 1.07, .04, 1.65, .97, Color("8fd3e6"), 1)
		for r in 3:
			for j in 4: bottle(-4.46, .35 + r * .52, -5.0 + k * 1.07 + j * .21, tone(Color(SNACKS[(k + r) % 6]), .1))
	prop(-3.4, 3.7, 2.4, .95, .9, WOOD) # 계산대
	cube(-3.4, .95, 3.7, 2.5, .05, 1.0, Color("d6d2c4")); cube(-3.0, 1.0, 3.6, .5, .3, .4, DARK); cube(-3.0, 1.3, 3.55, .42, .3, .05, Color("7ff0c0"), 1)
	for k in 5: cube(-4.35 + k * .16, 1.0, 3.95, .12, .18, .1, tone(Color(SNACKS[k])))
	prop(0, -4.95, 3.6, .9, .8, Color("8a5a3a")) # 라면 진열대
	for k in 11:
		for r in 2: cube(-1.6 + k * .32, .9 + r * .2, -5.0, .28, .19, .5, tone(Color("d8512f") if (k + r) % 3 else Color("e8b23c"), .1))
	words("라면", Vector3(-.75, 2.55, -5.7), Vector3(.62, 0, 0), Vector3(0, -.62, 0), .08, Color("ffd36a"))
	for k in 5: # 장바구니와 쌀 포대
		cube(2.0 + (k % 3) * .55, (k / 3) * .24, 4.9, .5, .22, .7, tone(PAPER, .08)) if k < 4 else cube(3.9, 0, 4.9, .5, .3, .4, Color("c8452f"))
	solid(Vector3(2.6, .3, 4.9), Vector3(1.7, .6, .7))
	for z: float in [-3.4, 2.4]: lamp(0, z, 2.75, .3, 2.2, COOL, 1.12, 6.8)
func _villa() -> void:
	_floor(.9, Color("b98f58"), Color("ad8450"))
	screen(-1.2, 3.68, .16, 4.16, Color("cfc4a8")); screen(-1.2, -2.88, .16, 5.76, Color("cfc4a8"))
	flat(.4, 4.3, 2.7, 5.7, .06, Color("5f6a6c"), 3) # 현관 바닥과 신발
	for k in 6: cube(.65 + (k % 3) * .3, .06, 4.6 + (k / 3) * .4, .1, .1, .26, Color(["26303a", "8c3f36", "d8d4c6"][k % 3]))
	prop(4.4, 5.5, 1.8, .9, .4, WOOD.lightened(.15)); blob(Vector3(5.0, 1.15, 5.5), Vector3(.22, .28, .2), Color("506b3b"))
	prop(3.4, -5.4, 5.4, .9, .7, Color("d9d3c3")) # 부엌
	cube(3.4, .9, -5.4, 5.5, .05, .75, Color("6f7775"), 3); cube(3.4, 1.75, -5.55, 5.3, .7, .38, Color("c9c1ac"))
	for k in 7: cube(1.0 + k * .76, .12, -5.03, .04, .7, .02, STEEL); cube(1.0 + k * .76, 1.8, -5.34, .03, .58, .02, STEEL)
	cube(3.0, .94, -5.35, .9, .04, .5, DARK); cube(5.0, .95, -5.4, .8, .06, .5, DARK)
	for k in 2: cyl(Vector3(4.8 + k * .42, 1.01, -5.4), .17, .15, .16, Color("b8bdb6"), 9, 3)
	cyl(Vector3(1.9, .95, -5.4), .2, .18, .3, PAPER, 9); cube(1.2, .95, -5.35, .35, .28, .3, Color("c8452f")) # 밥솥과 라면 상자
	prop(.1, -5.35, .8, 1.85, .75, Color("bfc8c8"), 3); cube(.1, 1.1, -4.96, .74, .03, .02, DARK)
	prop(4.0, .2, 1.5, .36, 1.1, WOOD); for k in 4: cyl(Vector3(3.6 + (k % 2) * .8, .36, -.05 + (k / 2) * .5), .13, .1, .06, PAPER, 8) # 밥상
	for s: float in [-1.0, 1.0]: cube(4.0, .05, .2 + s * .95, .6, .09, .55, tone(Color("8c4a50")))
	prop(5.95, .2, .45, .5, 2.2, WOOD.darkened(.2)); cube(5.88, .55, .2, .07, .75, 1.3, DARK); cube(5.83, .6, .2, .02, .65, 1.2, Color("4f86b8"), 1)
	prop(4.0, 3.1, 2.4, .42, .9, Color("5d6b58")); cube(4.0, .42, 3.5, 2.4, .45, .22, Color("53604f")); cube(3.3, .42, 3.05, .45, .3, .16, Color("d0a24c"))
	prop(-4.4, -3.6, 2.0, .28, 2.7, PAPER); cube(-4.4, .28, -3.1, 2.06, .12, 1.9, Color("8a4e63")); cube(-4.4, .28, -4.6, 1.1, .16, .42, Color("e9e4d6")) # 이부자리
	prop(-5.88, 1.0, .65, 2.0, 2.4, Color("2f2723"), 3) # 자개장
	for k in 10: cube(-5.54, .5 + rnd(0, 1.2), .0 + k * .22, .02, .1, .07, Color("a9e0d4"), 1)
	prop(-3.6, 5.35, 1.8, .74, .7, WOOD); cube(-3.6, .74, 5.35, .5, .03, .35, DARK); cube(-3.6, .77, 5.5, .5, .33, .03, Color("8fc3e8"), 1); chair(-3.6, 4.6, Vector3.BACK, Color("3d4a58"))
	for k in 3: beam(Vector3(-2.9, 1.0, -.2 - k * .3), Vector3(-1.7, 1.0, -.2 - k * .3), .03, STEEL); cube(-2.3, .55, -.2 - k * .3, .7, .45, .03, tone(Color(["9c4a42", "c8c3b3", "4d6786"][k]))) # 빨래 건조대
	lamp(3.6, .6, 2.5, .9, .9, WARM.lightened(.3), 2.0, 7.5); lamp(-3.8, -1.0, 2.5, .7, .7, WARM, 1.4, 6.0)
	lamp(2.4, -4.4, 2.6, 1.4, .25, COOL, 1.2, 5.0)
func _pharmacy() -> void:
	_floor(.8, Color("dde2da"), Color("c9d6cc"))
	prop(0, -2.4, 6.8, 1.0, .8, Color("e9efe9")) # 조제대
	cube(0, .7, -1.99, 6.8, .16, .03, Color("2f9e57"), 1); cube(0, 1.0, -2.4, 6.9, .05, .9, Color("bcd5cf"), 3)
	cube(-2.4, 1.05, -2.4, .5, .34, .1, DARK); cube(-2.4, 1.1, -2.34, .42, .26, .02, Color("8fe8ff"), 1); cube(1.9, 1.05, -2.5, .55, .22, .4, Color("dfe3dc"))
	for k in 9: bottle(.2 + k * .15, 1.05, -2.6 + (k % 2) * .14, tone(Color(PILLS[k % 6]), .08))
	for k in 6: cube(-1.4 + k * .22, 1.05, -2.35, .16, .1, .12, tone(Color(PILLS[(k + 2) % 6])))
	prop(0, -4.95, 9.6, 2.1, .55, Color("a8794e")) # 약장
	for c in 16:
		for r in 6:
			cube(-4.5 + c * .6, .12 + r * .33, -4.66, .54, .28, .05, tone(Color("c39a69"), .09)); cube(-4.5 + c * .6, .24 + r * .33, -4.62, .09, .04, .03, Color("e8dcae"))
	for s: float in [-1.0, 1.0]: rack(s * 4.85, 1.0, .6, 4.6, 1.7, PILLS, 4)
	prop(-2.9, 2.6, .6, .42, 2.2, Color("3f8f66")); cube(-3.15, .42, 2.6, .1, .45, 2.2, Color("357a57")) # 대기 의자
	prop(3.0, 3.6, .6, 1.1, .6, Color("e4e8e2")); cube(2.68, .75, 3.6, .04, .25, .4, Color("7ff0c0"), 1); cube(3.0, 1.1, 3.6, .5, .3, .3, Color("8fb7d6")) # 혈압계
	prop(-4.7, 4.6, .4, 1.1, .4, Color("d6dedf")); cyl(Vector3(-4.7, 1.1, 4.6), .16, .16, .4, Color("9ad0e8"), 8, 2) # 정수기
	strokes(LOGOS["pharmacy"], Vector3(-.5, 2.85, -4.97), Vector3(1, 0, 0), Vector3(0, -.75, 0), .13, Color("6dff9e"))
	words("조제실", Vector3(1.0, 2.75, -4.97), Vector3(.5, 0, 0), Vector3(0, -.5, 0), .06, Color("eafff1"))
	for z: float in [-3.5, 1.6]: lamp(0, z, 2.75, 2.4, .3, COOL, 1.12, 6.8)
func _diner() -> void:
	_floor(.7, Color("8f7a5c"), Color("84704f"))
	for s: float in [-1.0, 1.0]:
		for z: float in [2.6, -.3]:
			var x := s * 3.9
			cube(x, .7, z, 1.6, .06, .9, WOOD.lightened(.18)); cyl(Vector3(x, 0, z), .3, .07, .7, STEEL)
			solid(Vector3(x, .4, z), Vector3(1.7, .8, 2.0))
			cyl(Vector3(x, .76, z), .2, .17, .07, DARK, 9); cyl(Vector3(x, .83, z), .19, .15, .15, Color("4a3a33"), 9, 3); cyl(Vector3(x, .97, z), .15, .15, .015, Color("d9a05c"), 9) # 가스버너와 뚝배기
			cube(x + .55, .76, z, .3, .12, .16, STEEL, 3); bottle(x - .6, .76, z - .2, Color("4f9e57"))
			for e: float in [-1.0, 1.0]:
				for k in 2: cyl(Vector3(x - .4 + k * .8, 0, z + e * .78), .17, .2, .45, Color("c8452f"), 8); cyl(Vector3(x - .3 + k * .6, .76, z + e * .27), .09, .07, .05, PAPER, 7)
	prop(0, -2.7, 6.4, 1.0, .7, Color("7c5236")) # 주방 배식대
	cube(0, 1.0, -2.7, 6.5, .06, .85, Color("c7c9c0"), 3)
	for k in 8: cyl(Vector3(-2.7 + k * .5, 1.06, -2.75), .15, .11, .09, Color("4a3a33"), 8, 3)
	for k in 4: cyl(Vector3(1.7 + k * .34, 1.06, -2.7), .13, .13, .22, tone(Color("b8432f"), .1), 8)
	prop(0, -4.75, 8.4, .85, .9, Color("8f9691"), 3) # 가마솥이 걸린 화덕
	for k in 3:
		cyl(Vector3(-2.7 + k * 2.4, .85, -4.75), .55, .62, .38, Color("2b2b2a"), 12, 3); cyl(Vector3(-2.7 + k * 2.4, 1.2, -4.75), .52, .52, .02, Color("e4d3a6"), 12)
		cube(-2.7 + k * 2.4, .3, -4.29, .7, .22, .03, Color("ff7a2e"), 1)
		for j in 4: blob(Vector3(-2.7 + k * 2.4 + rnd(-.25, .25), 1.5 + j * .3, -4.75 + rnd(-.15, .15)), Vector3.ONE * (.16 + j * .06), Color(1, .95, .85, .09), 2)
	prop(5.35, -4.0, .7, 1.8, 1.0, Color("c3cbc9"), 3) # 김치 냉장고
	for k in 3: # 벽 차림표
		cube(-3.0 + k * 3.0, 2.0, -5.18, 2.3, .65, .04, PAPER)
		words(["국밥", "순대국", "수육"][k], Vector3(-3.9 + k * 3.0, 2.55, -5.14), Vector3(.45, 0, 0), Vector3(0, -.45, 0), .06, Color("7c2a1e"), 0)
	for s: float in [-1.0, 1.0]: lamp(s * 3.9, 1.1, 2.4, .5, .5, WARM, 1.7, 6.5)
	lamp(0, -3.7, 2.7, 3.0, .25, WARM.lightened(.35), 2.0, 7.0)
func _pc_room() -> void:
	_floor(1.1, Color("33374a"), Color("2b2f40"))
	for s: float in [-1.0, 1.0]:
		cube(s * 3.3, .7, .6, 1.4, .06, 5.8, Color("23262f")); cube(s * 3.3, .0, .6, .1, .7, 5.6, DARK); cube(s * 3.3, .76, .6, .05, .55, 5.8, Color("3a4058"))
		solid(Vector3(s * 3.3, .7, .6), Vector3(1.4, 1.4, 5.8))
		cube(s * 2.59, .66, .6, .03, .05, 5.8, Color("8a6cff"), 1); cube(s * 4.01, .66, .6, .03, .05, 5.8, Color("36d6ff"), 1)
		for k in 5:
			var z := -1.75 + k * 1.17
			for e: float in [-1.0, 1.0]: # 마주 보는 자리의 모니터, 자판, 의자
				var x := s * 3.3 + e * .22
				cube(x, .78, z, .05, .46, .8, DARK)
				cube(x + e * .03, .82, z, .02, .38, .74, tone(Color(["4fb0ff", "7cff9a", "ff7ac0", "9a86ff", "20262e"][(k + (2 if e > 0 else 0)) % 5]), .1), 1)
				cube(s * 3.3 + e * .5, .76, z, .16, .03, .42, Color("cfd4da") if k % 2 else DARK); cube(s * 3.3 + e * .5, .76, z + .32, .1, .04, .06, Color("ff4a5c"), 1)
				var seat := s * 3.3 + e * 1.12
				if absf(seat) < 4.6: chair(seat, z + rnd(-.1, .1), Vector3(-e, 0, 0), Color("7a2430") if k % 2 else Color("2b3b66")); solid(Vector3(seat, .5, z), Vector3(.5, 1.0, .5))
	prop(0, -4.2, 3.8, 1.05, .7, Color("2b2438")) # 카운터
	cube(0, .75, -3.84, 3.8, .06, .03, Color("ff5fd0"), 1); cube(0, 1.05, -4.2, 3.9, .05, .8, Color("5a4a86"), 3)
	cube(-1.2, 1.1, -4.2, .55, .36, .06, DARK); cube(-1.2, 1.13, -4.165, .48, .3, .02, Color("8fe8ff"), 1)
	for k in 8: cyl(Vector3(-.4 + k * .24, 1.1, -4.2 + (k % 2) * .12), .08, .1, .15, tone(Color("d8512f") if k % 2 else Color("e8b23c")), 8) # 컵라면
	rack(0, -5.02, 4.6, .4, 1.9, SNACKS, 4)
	prop(-4.6, -4.6, .9, 1.9, .8, Color("2f6ea8"), 3); cube(-4.6, .9, -4.18, .7, .8, .03, Color("9fe2ff"), 1) # 음료 자판기
	words("번개", Vector3(2.75, 2.7, -5.2), Vector3(.75, 0, 0), Vector3(0, -.75, 0), .08, Color("ffe14f"))
	strokes(LOGOS["pcroom"], Vector3(-2.3, 2.85, -5.2), Vector3(.8, 0, 0), Vector3(0, -.9, 0), .12, Color("ffe14f"))
	lamp(0, 1.4, 2.75, .25, 4.4, Color("a796ff"), 2.2, 8.0); lamp(0, -3.6, 2.75, 2.6, .25, Color("ff9ade"), 1.5, 6.0)
func _bathhouse() -> void:
	_floor(.6, Color("a9cfd2"), Color("93bcc2"))
	prop(-3.6, 3.7, 2.2, 1.05, .8, WOOD.lightened(.1)); cube(-3.6, 1.05, 3.7, 2.3, .05, .9, PAPER) # 표 받는 곳
	for k in 5: cube(-4.4 + k * .3, 1.1, 3.65, .24, .1, .4, tone(Color("e8e4d4") if k % 2 else Color("d99a5a")))
	words("남탕", Vector3(-4.6, 2.6, -5.18), Vector3(.62, 0, 0), Vector3(0, -.62, 0), .08, Color("2c5f8c"), 0)
	prop(5.45, 3.1, .5, 1.7, 3.8, Color("8c5b38")) # 신발장
	for c in 9:
		for r in 5: cube(5.19, .1 + r * .32, 1.42 + c * .42, .03, .27, .37, tone(Color("b9824f"), .1)); cube(5.16, .2 + r * .32, 1.55 + c * .42, .03, .07, .07, Color("d9c06a"), 3)
	var rim := Color("cfe3e2") # 온탕
	for s: float in [-1.0, 1.0]: prop(-3.2 + s * 2.2, -2.6, .35, .6, 4.4, rim); prop(-3.2, -2.6 + s * 2.03, 4.1, .6, .35, rim)
	solid(Vector3(-3.2, .3, -2.6), Vector3(4.1, .6, 3.8))
	flat(-5.23, -4.46, -1.17, -.74, .48, Color("4fb3bd"), 3); flat(-5.1, -4.3, -1.3, -.9, .5, Color(.6, .95, .95, .22), 2)
	for k in 14: blob(Vector3(rnd(-5.0, -1.4), rnd(.75, 1.8), rnd(-4.3, -.9)), Vector3.ONE * rnd(.25, .5), Color(.92, 1, 1, .07), 2) # 김
	cyl(Vector3(-5.35, .6, -2.6), .1, .1, .5, STEEL, 7, 3); beam(Vector3(-5.35, 1.1, -2.6), Vector3(-4.95, 1.05, -2.6), .09, STEEL, 3)
	for k in 4: # 씻는 자리: 거울, 수도, 의자, 노란 바가지
		var z := -4.6 + k * 1.15
		cube(5.7, .9, z, .05, .8, .75, Color("b9dbe6"), 3); cube(5.52, .55, z, .35, .06, .95, rim); cube(5.55, .72, z, .16, .08, .08, Color("c9d2d2"), 3)
		cyl(Vector3(4.95, 0, z), .17, .15, .26, Color("3f8fb8"), 8); cyl(Vector3(5.3, .61, z + .28), .1, .14, .09, Color("e8c23c"), 8)
	solid(Vector3(5.45, .6, -2.9), Vector3(.6, 1.2, 4.6))
	prop(2.9, 1.9, 1.7, .42, 1.3, WOOD.lightened(.2)); for k in 5: cube(2.2 + k * .35, .42, 1.9, .31, .04, 1.3, tone(WOOD.lightened(.3), .06)) # 평상
	cyl(Vector3(2.6, .46, 1.7), .16, .13, .1, Color("e8c23c"), 8); bottle(3.2, .46, 2.1, Color("e8d2a0"))
	prop(1.4, -4.95, 3.0, 1.9, .55, Color("7d94a0"), 3) # 옷장
	for c in 6:
		for r in 3: cube(.15 + c * .5, .08 + r * .61, -4.66, .45, .55, .04, tone(Color("93abb6"), .08), 3); cube(.29 + c * .5, .3 + r * .61, -4.63, .06, .1, .03, Color("e0b24a"), 1)
	lamp(1.4, -3.3, 2.7, 1.8, .3, COOL, 1.8, 7.0); lamp(-3.2, -2.4, 2.7, .6, .6, Color("a8f0f0"), 1.7, 6.5); lamp(.4, 3.2, 2.7, .7, .7, WARM.lightened(.25), 1.7, 6.5)
func _garage() -> void:
	_floor(1.5, Color("6d6f69"), Color("666862"))
	for k in 9: var p := Vector2(rnd(-4.0, -1.4), rnd(-3, 4.5)); cyl(Vector3(p.x, .05, p.y), rnd(.2, .5), rnd(.15, .4), .008, Color("262a2a"), 9) # 기름 자국
	for s: float in [-1.0, 1.0]: # 리프트에 올린 승용차
		prop(2.7 + s * 1.35, 0, .3, 2.7, .45, Color("d0a22f")); cube(2.7 + s * .75, .95, 0, 1.1, .1, .22, Color("d0a22f"))
		for z: float in [-1.35, 1.35]: cyl(Vector3(2.7 + s * .78 + .1, 1.25, z), .33, .33, .2, DARK, 9, 0, Basis(Vector3.BACK, PI * .5))
		cube(2.7 + s * .55, 1.55, 2.12, .4, .16, .05, Color("e4e0c8")); cube(2.7 + s * .6, 1.55, -2.12, .32, .16, .05, Color("8d2820"))
	cube(2.7, 1.15, 0, 1.75, .6, 4.2, Color("39617a"), 3); cube(2.7, 1.75, -.2, 1.55, .48, 2.2, Color("1c282d"), 3); cube(2.7, 2.2, -.2, 1.42, .07, 1.8, Color("39617a"), 3)
	solid(Vector3(2.7, 1.2, 0), Vector3(2.4, 2.4, 4.3))
	prop(-2.7, -5.25, 3.6, .92, .8, Color("5c4430")) # 작업대와 공구함
	cube(-2.7, .92, -5.25, 3.7, .06, .88, Color("8a8f8a"), 3); cube(-2.4, .98, -5.2, .75, .3, .38, Color("b8362a"), 3); cube(-2.4, 1.28, -5.2, .5, .05, .06, DARK)
	cube(-4.0, .98, -5.1, .25, .22, .3, Color("3c6a86")); cube(-1.4, .98, -5.25, .4, .18, .3, Color("c79a2d"))
	cube(-2.7, 1.45, -5.7, 3.6, 1.1, .05, Color("8f6f49")) # 공구 걸이
	for k in 12: cube(-4.2 + k * .27, 1.65 + (k % 3) * .1, -5.65, .05, rnd(.3, .6), .04, Color("b6bdb8") if k % 3 else Color("b8362a"), 3)
	for k in 5: # 벽면 타이어 선반
		for r in 2: cyl(Vector3(-5.15, .5 + r * .85, -2.7 + k * 1.05), .4, .4, .3, tone(DARK, .1), 11, 0, Basis(Vector3.BACK, -PI * .5))
	cube(-4.95, .06, -.6, .6, .06, 5.4, STEEL); cube(-4.95, .92, -.6, .6, .06, 5.4, STEEL); solid(Vector3(-4.95, .9, -.6), Vector3(.62, 1.8, 5.4))
	for k in 4: cyl(Vector3(3.0 + (k % 3) * .75, 0, -5.2 + (k / 3) * .8), .32, .32, .9, tone(Color(["2f6ea8", "b8362a", "4b6b3a"][k % 3])), 10, 3)
	solid(Vector3(3.75, .45, -5.1), Vector3(2.2, .9, .85))
	prop(.6, -5.25, .8, 1.15, .6, Color("b8362a"), 3); for k in 5: cube(.6, .15 + k * .2, -4.93, .7, .02, .03, Color("e0e0d8"), 3) # 서랍식 공구 수레
	words("안전 제일", Vector3(.9, 2.6, -5.7), Vector3(.62, 0, 0), Vector3(0, -.62, 0), .08, Color("6fd08c"))
	lamp(-2.7, 1.0, 2.8, .35, 3.0, Color("ffe2b0"), 2.2, 8.0); lamp(-1.6, -4.3, 2.7, 2.2, .25, COOL, 1.6, 6.0)
func _farmhouse() -> void:
	_floor(.75, Color("c79a4c"), Color("bd8f44"))
	screen(-1.8, .6, 1.9, .14, Color("cdbb90")); screen(1.8, .6, 1.9, .14, Color("cdbb90"))
	flat(-2.7, .75, 2.7, 4.7, .06, Color("7a6a50")) # 흙바닥 부엌
	prop(2.15, 2.7, 1.1, .75, 2.4, Color("8d7657")) # 아궁이와 가마솥
	for k in 2: cyl(Vector3(2.15, .72, 2.1 + k * 1.15), .42, .47, .2, Color("262625"), 12, 3); cyl(Vector3(2.15, .92, 2.1 + k * 1.15), .46, .08, .12, Color("33312e"), 12, 3)
	for k in 2: cube(1.58, .12, 2.1 + k * 1.15, .04, .32, .42, Color("ff6a24"), 1)
	light(Vector3(1.2, .5, 2.7), Color("ff7a35"), 1.3, 3.5)
	for k in 9: beam(Vector3(1.75, .1 + (k / 3) * .13, 4.25 + (k % 3) * .14), Vector3(2.6, .1 + (k / 3) * .13, 4.25 + (k % 3) * .14), .12, tone(WOOD, .15))
	solid(Vector3(2.18, .25, 4.4), Vector3(.95, .5, .5))
	for k in 4: blob(Vector3(-2.35 + (k % 2) * .62, .38, 2.0 + (k / 2) * .7), Vector3(.29, .42, .29), tone(Color("633b2b")), 3); cyl(Vector3(-2.35 + (k % 2) * .62, .74, 2.0 + (k / 2) * .7), .2, .16, .08, Color("4c2e22"), 8) # 옹기
	solid(Vector3(-2.05, .4, 2.35), Vector3(1.25, .8, 1.3))
	prop(-2.35, 4.0, .7, .8, 1.0, WOOD.lightened(.1)); cube(-2.35, .8, 4.0, .5, .3, .7, PAPER) # 뒤주와 쌀자루
	prop(0, -4.42, 3.4, 1.05, .6, Color("3a2a20"), 3) # 장롱, 그 위에 갠 이불
	for k in 4: cube(-1.25 + k * .83, .1, -4.1, .76, .85, .03, Color("4d382a"), 3); cyl(Vector3(-1.25 + k * .83, .52, -4.08), .06, .06, .03, Color("d9b45a"), 8, 3, Basis(Vector3.RIGHT, PI * .5))
	for k in 5: cube(-.5, 1.05 + k * .13, -4.42, 1.6, .12, .5, Color(["9c3b4a", "e0c36a", "3f7a6a", "d8cfc0", "4b5f94"][k]))
	prop(-1.85, -1.5, 1.0, .32, .8, WOOD.darkened(.1)) # 소반에 차린 밥상
	for k in 5: cyl(Vector3(-2.15 + (k % 3) * .3, .32, -1.7 + (k / 3) * .35), .1, .08, .07, PAPER if k % 2 else Color("b8bdb6"), 8)
	prop(2.3, -1.8, .7, .45, 1.0, WOOD); cube(2.3, .45, -1.8, .55, .5, .7, Color("4a3d33")); cube(2.01, .52, -1.8, .02, .36, .5, Color("7f98a0"), 1) # 오래된 텔레비전
	beam(Vector3(-2.7, 2.35, -2.9), Vector3(-1.2, 2.35, -2.9), .06, WOOD) # 매달린 메주
	for k in 4: beam(Vector3(-2.5 + k * .36, 2.35, -2.9), Vector3(-2.5 + k * .36, 2.05, -2.9), .02, PAPER); cube(-2.5 + k * .36, 1.78, -2.9, .24, .27, .18, tone(Color("8c6338"), .08))
	lamp(0, -1.8, 2.35, .5, .5, WARM, 1.9, 6.5); lamp(0, 2.8, 2.35, .3, .3, WARM.darkened(.05), 1.4, 5.5)
