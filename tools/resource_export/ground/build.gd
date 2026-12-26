extends SceneTree
## 원점은 바닥의 중심이다. 작은 물건은 쿼터뷰에서 식별할 수 있도록 긴 변을 최소 16cm로 만든다.
const Icons := preload("res://assets/items/icons.gd")
const Held := preload("res://src/character/held.gd")
const Kit := preload("res://src/neighborhood/inventory.gd")
const PanelUI := preload("res://src/ui/field_panel.gd")
const FILE := "assets/items/ground.res"
const WHITE := "f6efda"
const INK := "273244"
const RED := "d53430"
const GOLD := "f4b544"
const STEEL := "9daeb5"
const OLIVE := "65704b"
const BLUE := "368dc9"
const GREEN := "228c78"
const DARK := "19212a"
var surface := SurfaceTool.new()
var paint := StandardMaterial3D.new()
var length_m := 0.24
var vertex_count := 0
var block := BoxMesh.new()
var round_body := SphereMesh.new()

func _initialize() -> void:
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.roughness = 0.78
	round_body.radial_segments = 14
	round_body.rings = 6
	var lib := MeshLibrary.new()
	var index := 0
	for row in Icons.ROWS:
		for id: String in row:
			if id == "fist":
				continue
			length_m = 0.24
			vertex_count = 0
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			_draw_item(id)
			var arrays := surface.commit_to_arrays()
			if arrays[Mesh.ARRAY_VERTEX] == null:
				printerr("모델 누락 ", id)
				quit(1)
				return
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var box := AABB(points[0], Vector3.ZERO)
			for p in points:
				box = box.expand(p)
			var pivot := box.get_center()
			pivot.y = box.position.y
			var factor := length_m / box.get_longest_axis_size()
			for i in points.size():
				points[i] = (points[i] - pivot) * factor
			arrays[Mesh.ARRAY_VERTEX] = points
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, paint)
			mesh.resource_name = id
			mesh.set_meta("label", Kit.LABELS.get(id, PanelUI.SUPPLIES.get(id, "미확인 물품")))
			lib.create_item(index)
			lib.set_item_name(index, id)
			lib.set_item_mesh(index, mesh)
			index += 1
	var result := ResourceSaver.save(lib, "res://" + FILE, ResourceSaver.FLAG_COMPRESS)
	if result == OK:
		var source := ProjectSettings.globalize_path("res://" + FILE)
		result = DirAccess.copy_absolute(source, source.get_base_dir().path_join("../../../lab/" + FILE).simplify_path())
	print("바닥 물품 ", index, "종 · 동기화 ", error_string(result))
	quit(int(result != OK))


# 기본 도형의 법선과 정점 색을 하나의 메시로 합쳐 물건당 표면 하나만 그린다.
func _part(shape: PrimitiveMesh, t: Transform3D, color: Color) -> void:
	var data := shape.get_mesh_arrays()
	var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var normal := t.basis.inverse().transposed()
	var base := vertex_count
	vertex_count += v.size()
	surface.set_color(color)
	for i in v.size():
		surface.set_normal((normal * n[i]).normalized())
		surface.add_vertex(t * v[i])
	for i in data[Mesh.ARRAY_INDEX]:
		surface.add_index(base + i)


func slab(w: float, h: float, d: float, color: String, x := 0., y := 0., z := 0., yaw := 0.) -> void:
	_part(block, Transform3D(Basis(Vector3.UP, yaw).scaled_local(Vector3(w,h,d)), Vector3(x,y,z)), Color(color))


func oval(w: float, h: float, d: float, color: String, x := 0., y := 0., z := 0., yaw := 0.) -> void:
	var basis := Basis(Vector3.UP,yaw).scaled_local(Vector3(w,h,d))
	_part(round_body, Transform3D(basis,Vector3(x,y,z)), Color(color))


func tube(r: float, h: float, color: String, x := 0., y := 0., z := 0., top := -1., tilt := 0., yaw := 0.) -> void:
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = 16
	cylinder.rings = 0
	cylinder.bottom_radius = r
	cylinder.top_radius = r if top < 0 else top
	cylinder.height = h
	_part(cylinder, Transform3D(Basis.from_euler(Vector3(tilt,yaw,0)),Vector3(x,y,z)),Color(color))


func loop(radius: float, width: float, color: String, x := 0., y := 0., z := 0.) -> void:
	var ring := TorusMesh.new()
	ring.rings = 20
	ring.ring_segments = 6
	ring.inner_radius = radius - width
	ring.outer_radius = radius + width
	_part(ring,Transform3D(Basis.IDENTITY,Vector3(x,y,z)),Color(color))


func cross_mark(x: float, y: float, z: float, span: float, color: String) -> void:
	slab(span,.024,span*.32,color,x,y,z)
	slab(span*.32,.028,span,color,x,y,z)


func _weapon(id: String) -> void:
	var held := Held.new()
	held._rod.radial_segments = 12
	held._rod.rings = 0
	held._build(id)
	var model: Node3D = held._weapons[id]
	# 무기가 손에 들려 있을 때의 모델을 옆으로 눕힌다. 장전 슬라이드도 포함한다.
	var flat := Transform3D(Basis(Vector3.UP, -PI/2) * Basis(Vector3.BACK, PI/2), Vector3.ZERO)
	for part: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		_part(part.mesh, flat * part.transform, part.material_override.albedo_color)
	held.free()
	length_m = {"rifle":.81,"pistol":.30,"pipe":.65,"knife":.32}[id]


func _draw_item(id: String) -> void:
	if id in Held.PARTS:
		_weapon(id)
		return
	match id:
		"grenade":
			oval(.65,.60,.84,OLIVE)
			for k in [-1,0,1]:
				slab(.58,.48,.035,"38462e",0,0,k*.18)
			for sign_x in [-1,1]:
				slab(.035,.54,.66,"38462e",sign_x*.12)
			tube(.14,.22,GOLD,0,0,-.42,-1,PI/2)
			slab(.36,.14,.19,INK,.06,.09,-.49)
			slab(.10,.1,.67,STEEL,.33,.11,-.24,-.32)
			loop(.13,.026,STEEL,-.21,.08,-.60)
		"9mm","556":
			length_m = .16 if id=="9mm" else .19
			for side in [-1,1]:
				var x: float = side*.145
				var z: float = side*.085
				var h := .42 if id=="9mm" else .75
				tube(.114,h,"c48b39",x,0,z,-1,PI/2)
				tube(.122,.044,GOLD,x,0,z+h/2,-1,PI/2)
				tube(.115,.025,"805127",x,0,z+h/2-.05,-1,PI/2)
				if id=="556":
					tube(.065,.14,GOLD,x,0,z-.435,.114,PI/2)
					tube(.012,.23,"ba582e",x,0,z-.62,.067,PI/2)
				else:
					oval(.222,.221,.36,"c96a39",x,0,z-.216)
		"parts":
			loop(.33,.105,STEEL)
			for k in 10:
				var a := TAU*k/10.
				slab(.14,.15,.2,STEEL,.44*sin(a),0,.44*cos(a),a)
			slab(.115,.07,.96,GOLD,0,.14,0,-.74)
			loop(.089,.04,GOLD,.3,.14,-.32)
		"basic_shirt","uniform_jacket","carrier_vest","pack":
			_top(id)
		"basic_pants","cargo_trousers":
			length_m = .44
			var c := "525977" if id=="basic_pants" else "a89374"
			slab(.91,.16,.43,c,0,0,-.37)
			slab(.93,.19,.099,INK,0,0,-.56)
			slab(.18,.055,.125,STEEL,0,.098,-.56)
			for side in [-1,1]:
				slab(.422,.18,.85,c,.234*side,.01,.19)
				slab(.40,.07,.112,INK,.234*side,.065,.58)
				slab(.28,.05,.038,"756b64",.285*side,.1,-.275,-side*.62)
				if id=="cargo_trousers":
					slab(.275,.14,.30,"887560",.38*side,.116,.067)
					slab(.31,.07,.103,"c8b996",.38*side,.19,-.026)
		"basic_boots","boots","thick_socks":
			_shoes(id)
		"basic_gloves","gloves":
			length_m = .29
			var c := "e6d1ad" if id=="basic_gloves" else "45515e"
			for side in [-1,1]:
				var x: float = side*.31
				oval(.46,.155,.54,c,x)
				slab(.395,.143,.17,c,x,0,.245)
				slab(.4,.146,.065,RED if id=="basic_gloves" else INK,x,0,.275)
				oval(.125,.11,.38,c,x-.213*side,0,-.064,.53*side)
				for i in 4:
					var at: float = x+side*(i-1.5)*.108
					oval(.113,.116,.46-.046*absf(i-1.),c,at,.01,-.31+.02*absf(i-1.))
					if id=="gloves":
						slab(.087,.072,.116,INK,at,.054,-.127)
		"belt","extension","field_wire":
			_coil(id)
		"pouches":
			length_m = .32
			slab(1.19,.19,.66,INK)
			for i in [-1,0,1]:
				slab(.35,.26,.65,"8c8265",.39*i,.094)
				slab(.371,.078,.27,"b4ad86",.39*i,.236,-.21)
				slab(.074,.064,.42,INK,.39*i,.259,-.055)
				slab(.128,.054,.086,STEEL,.39*i,.288,.107)
		"helmet":
			length_m = .32
			oval(.91,.78,1.,"aab2aa",0,.23)
			tube(.49,.11,INK,0,.15)
			slab(.85,.26,.24,DARK,0,.2,.34)
			slab(.72,.19,.09,"516e81",0,.2,.457)
			slab(.16,.207,.1,"95b4bf",-.146,.2,.46)
		"parcel":
			length_m = .36
			slab(1.,.60,.78,"926239")
			for i in [-1,1]:
				slab(.095,.628,.814,"d7a466",.31*i)
			slab(.31,.03,.21,WHITE,0,.312,.11)
		_:
			_goods(id)


func _top(id: String) -> void:
	var colors := {"basic_shirt":"e99c31","uniform_jacket":"c3b498","carrier_vest":"4b5968","pack":"707e45"}
	var c: String = colors[id]
	var pack := id=="pack"
	length_m = .46 if pack else .42
	var h := .46 if pack else .15
	slab(.85,h,1.,c)
	slab(.734,h+.026,.071,INK,0,0,.47)
	if pack:
		loop(.136,.038,"634631",0,.065,-.491)
		slab(.89,.18,.31,"95a060",0,.23,-.343)
		slab(.68,.194,.432,"82904d",0,.244,.21)
		cross_mark(0,.348,.206,.254,WHITE)
		for side in [-1,1]:
			slab(.20,.33,.45,c,.48*side,0,.13)
			slab(.063,.56,1.03,"384235",.288*side,.056)
			slab(.11,.08,.149,STEEL,.288*side,.325,-.1)
		return
	if id=="carrier_vest":
		for side in [-1,1]:
			slab(.205,.135,.36,INK,.28*side,.01,-.55)
			slab(.207,.146,.075,STEEL,.28*side,.013,-.634)
		slab(.58,.062,.16,DARK,0,.083,-.26)
		slab(.4,.026,.052,WHITE,0,.122,-.26)
		for i in [-1,0,1]:
			slab(.239,.18,.4,"647488",.275*i,.081,.18)
			slab(.254,.095,.12,INK,.275*i,.16,.04)
		return
	for side in [-1,1]:
		slab(.29,.125,.68,c,side*.484,-.015,-.103,side*.41)
		slab(.30,.128,.074,INK,side*.606,-.01,.177,side*.41)
	oval(.406,.074,.28,INK,0,.084,-.424)
	oval(.30,.052,.21,"614b39",0,.111,-.435)
	if id=="uniform_jacket":
		slab(.026,.072,.958,"74654f",0,.08)
		for side in [-1,1]:
			slab(.254,.091,.25,"a69372",.213*side,.081,-.025)
			slab(.279,.051,.074,INK,.213*side,.125,-.108)
			slab(.18,.071,.235,WHITE,.143*side,.123,-.378,.61*side)


func _shoes(id: String) -> void:
	length_m = .30
	for side in [-1,1]:
		var x: float = side*.29
		if id=="thick_socks":
			oval(.33,.136,.955,"8c9aa1",x)
			oval(.34,.14,.39,INK,x,0,.337)
			slab(.33,.135,.216,WHITE,x,0,-.343)
			slab(.34,.14,.039,RED,x,0,-.314)
		else:
			var c := "dfd9c3" if id=="basic_boots" else "463932"
			slab(.49,.16,.915,DARK,x,0)
			oval(.5,.38,.72,c,x,.16,.142)
			slab(.44,.558,.441,c,x,.316,-.24)
			loop(.192,.059,c,x,.6,-.24)
			tube(.152,.018,DARK,x,.611,-.24)
			for i in 3:
				slab(.351,.039,.086,"d3c9ab" if id=="boots" else "777f88",x,.358+i*.09,-.008)


func _coil(id: String) -> void:
	length_m = .32
	if id=="field_wire":
		tube(.39,.82,"47583f",0,0,0,-1,PI/2)
		for i in [-1,1]:
			tube(.48,.087,INK,0,0,.44*i,-1,PI/2)
		for i in range(-3,4):
			tube(.406,.088,OLIVE,0,0,i*.11,-1,PI/2)
		slab(.077,.067,.82,"b66c3b",.147,.398,.19,-.42)
		return
	if id=="belt":
		loop(.425,.072,"815034")
		loop(.306,.065,"9a6947")
		slab(.30,.189,.228,STEEL,0,0,.401)
		slab(.206,.207,.121,"5d402c",0,0,.401)
	else:
		for i in 3:
			loop(.27+.09*i,.047,WHITE)
		for i in [-1,1]:
			slab(.198,.157,.328,INK,.44*i)
			for k in [-1,1]:
				tube(.021,.156,STEEL,.44*i+.053*k,0,-.24,-1,PI/2)


# 봉지의 양끝 압착선, 캔 뚜껑, 약품 표식은 위에서 보이도록 한다.
const SACHETS := {
	"field_dressing":[OLIVE,WHITE],"rehydration":[WHITE,BLUE],"cold_pack":[BLUE,WHITE],
	"alcohol_swab":["dae7e5","2181a4"],"seaweed":["175247","9eac5d"],"hardtack":["cd9953","f5dc92"],
	"ration":["575a38","bcaf75"],"field_stew":["9f4529","ffcc81"],"misugaru":["eed7a0","b0763a"],
	"porridge":["ee9626","ffdf8a"],"heat_pad":["c73d28",GOLD],"wet_wipes":[GREEN,WHITE],
}

func _sachet(id: String) -> void:
	var base: String = SACHETS[id][0]
	var accent: String = SACHETS[id][1]
	var w := .75 if id!="wet_wipes" else 1.48
	var top := .134
	slab(w,.142,1.,base)
	oval(w*1.12,.255,1.085,base)
	for i in [-1,1]:
		slab(w+.02,.072,.104,base,0,0,.53*i)
		slab(w,.014,.015,accent,0,.043,.52*i)
	slab(w*.69,.056,.50,accent,0,top-.027,-.036)
	match id:
		"field_dressing": cross_mark(0,top+.02,0,.32,RED)
		"wet_wipes":
			oval(.61,.09,.34,GREEN,0,.148)
			slab(.334,.138,.086,WHITE,0,.207,0,.32)
		"cold_pack":
			for a in 3:slab(.047,.035,.423,BLUE,0,top,0,PI*a/3)
		"heat_pad":
			oval(.246,.053,.28,RED,0,top)
			oval(.096,.049,.21,RED,.053,top,-.102,.41)
		"hardtack":
			for i in [-1,1]:
				slab(.195,.037,.2,"b57c45",.11*i,top,.07*i,.24*i)
				oval(.043,.027,.043,INK,.11*i,top+.019,.07*i)
		"porridge","field_stew":
			oval(.44,.066,.351,WHITE,0,top)
			oval(.32,.047,.216,RED if id=="field_stew" else GOLD,0,top+.023)
			oval(.17,.044,.08,GREEN,0,top+.036,-.04,.48)
		"seaweed":
			for i in 3: slab(.383,.06,.081,base,0,top,(i-1)*.113,-.15)
		"rehydration","alcohol_swab":
			cross_mark(.078,top+.021,.014,.256,WHITE)
			oval(.135,.049,.224,WHITE,-.133,top,-.092)
		_:
			for i in 3:slab(.33-i*.05,.026,.045,base,0,top,.089*i-.134)


func _bottle(id: String) -> void:
	var colors: Array = {
		"water":["90d0e9",BLUE],"barley_tea":["be7223","75432a"],"plum_juice":["96b841",OLIVE],
		"disinfectant":["763819",WHITE],"water_tablet":[GREEN,"6ac6bb"],"butane":[RED,RED],
	}[id]
	var x := .0
	var radius := .182 if id in ["butane","water_tablet"] else .227
	var lid := radius if id=="water_tablet" else .118
	tube(radius,.83,colors[0],x,0,0,-1,PI/2)
	tube(lid,.142,colors[0],x,0,-.478,radius,PI/2)
	tube(lid+.012,.116,colors[1],x,0,-.587,-1,PI/2)
	tube(radius+.009,.411,WHITE,x,0,0,-1,PI/2)
	for k in [-1,1]:
		tube(radius+.011,.046,colors[1],x,0,k*.206,-1,PI/2)
	if id=="disinfectant":
		cross_mark(0,radius+.016,0,.267,GREEN)
	elif id=="plum_juice":
		oval(.184,.08,.198,OLIVE,-.087,radius)
		oval(.16,.065,.181,"8eb835",.072,radius)
	elif id=="water_tablet":
		length_m = .175
		for k in 2:tube(.102,.046,WHITE,.33,-.147,.09+k*.226)
	else:
		oval(.226,.042,.273,colors[1],x,radius+.008)
		if id=="butane":
			tube(radius+.018,.053,STEEL,0,0,-.402,-1,PI/2)
			slab(.061,.03,.16,GOLD,0,radius+.036,0,-.32)
		if id=="barley_tea":
			for i in 4:slab(.035,.032,.105,GOLD,.047*(i%2)-.02,radius+.032,.06*i-.09,.62)


func _can(id: String) -> void:
	var color: String = {"food":"985435","instant_rice":WHITE,"peach":"ed7856","tuna_can":"ebb428","cup_ramen":"c42625"}[id]
	var tall := .79 if id=="cup_ramen" else (.304 if id in ["tuna_can","instant_rice"] else .62)
	var lid := WHITE if id in ["instant_rice","cup_ramen"] else STEEL
	tube(.35 if lid==WHITE else .44,tall,color,0,tall/2,0,.44)
	tube(.46,.046,lid,0,tall)
	tube(.352 if lid==WHITE else .449,.032,lid)
	if lid==WHITE:
		tube(.397,.019,RED,0,tall+.03)
		if id=="instant_rice":
			oval(.46,.057,.321,WHITE,0,tall+.043)
			slab(.22,.04,.13,WHITE,.32,tall,.257,.74)
		else:
			for i in 3:slab(.43,.041,.05,GOLD,0,tall+.042,(i-1)*.1,.28)
			tube(.412,.08,GOLD,0,.38)
	else:
		loop(.367,.021,"d9e0dc",0,tall+.031)
		loop(.083,.026,WHITE,0,tall+.042,-.119)
		oval(.364,.23 if id!="tuna_can" else .16,.068,BLUE if id=="tuna_can" else WHITE,0,tall*.49,.429)
		if id=="peach": oval(.207,.156,.067,GOLD,0,tall*.49,.469)


func _goods(id: String) -> void:
	if id in SACHETS:
		_sachet(id)
		return
	match id:
		"water","barley_tea","plum_juice","disinfectant","water_tablet","butane":
			_bottle(id)
		"food","instant_rice","peach","tuna_can","cup_ramen":
			_can(id)
		"painkiller":
			slab(.582,.043,.82,STEEL)
			for i in 6:oval(.218,.142,.215,WHITE,(i%2-.5)*.269,.046,(i/2-1)*.255)
			_capsule(.39,.242,RED)
		"medicine":
			_capsule(-.155,.077,RED)
			_capsule(.155,-.134,BLUE)
		"splint":
			length_m = .40
			for k in [-1,1]:
				slab(.167,.087,1.,"bd8346",k*.198)
				slab(.69,.046,.126,WHITE,0,.076,.271*k)
				slab(.695,.05,.024,"c6ab77",0,.079,.271*k)
		"medkit":
			length_m = .32
			slab(1.,.276,.66,RED)
			slab(.95,.034,.59,"ee5247",0,.147)
			tube(.236,.019,WHITE,0,.17)
			cross_mark(0,.19,0,.339,RED)
			slab(.519,.065,.071,STEEL,0,.055,-.475)
			for x in [-.226,.226]:
				slab(.071,.063,.221,STEEL,x,.05,-.38)
				slab(.124,.128,.16,DARK,x,.124,-.277)
		"bandage","surgical_tape":
			var c := WHITE if id=="bandage" else "d99e72"
			var height := .469 if id=="bandage" else .216
			tube(.373,height,c)
			tube(.18,.017,"705039",0,height/2+.009)
			loop(.197,.025,"d0ac7e",0,height/2+.017)
			loop(.315,.018,"ead7b8",0,height/2+.007)
			slab(.81,.057,height,c,.361,-height/2+.022,.275,-.23)
			if id=="surgical_tape":slab(.211,.061,height+.01,WHITE,.562,-height/2+.022,.322,-.23)
		"gauze","pain_patch","choco_pie","soy_milk":
			var c: String = {"gauze":"d2ebe4","pain_patch":"368974","choco_pie":"983039","soy_milk":"c7d67d"}[id]
			if id=="soy_milk":
				slab(.536,.452,.878,c)
				slab(.532,.362,.11,WHITE,0,0,-.484)
				slab(.533,.061,.118,GREEN,0,0,-.558)
				oval(.258,.048,.191,OLIVE,0,.225,0,-.64)
			else:
				slab(1.,.298,.574,c)
				slab(.893,.033,.46,WHITE if id!="choco_pie" else RED,0,.159)
				if id=="gauze": cross_mark(0,.19,0,.326,GREEN)
				if id=="pain_patch":
					for k in [-1,1]:slab(.486,.024,.064,c,0,.188,k*.069,-.25)
				if id=="choco_pie":
					tube(.202,.022,"552622",0,.186)
					slab(.331,.016,.046,WHITE,0,.2)
		"saline":
			oval(.648,.214,.82,"9ad9e5")
			slab(.513,.046,.46,WHITE,0,.099)
			for k in [-1,1]:tube(.053,.211,BLUE,k*.122,0,.432,-1,PI/2)
			for i in 3:slab(.28-i*.046,.026,.034,BLUE,0,.129,.1*i-.132)
			loop(.093,.03,STEEL,0,0,-.461)
		"red_ginseng","coffee_mix":
			var c := "9e1621" if id=="red_ginseng" else GOLD
			slab(.314,.137,1.,c)
			for k in [-1,1]:slab(.327,.085,.091,"653728",0,0,.493*k)
			for i in 4:slab(.158,.016,.043,WHITE if id=="red_ginseng" else INK,0,.073,.128*i-.264,-.22)
			oval(.141,.028,.15,"703c2a" if id=="coffee_mix" else GOLD,0,.073,.267)
		"canteen":
			oval(.815,.426,.955,OLIVE)
			slab(.53,.36,.679,"58633e")
			tube(.159,.174,INK,0,0,-.505,-1,PI/2)
			oval(.22,.049,.294,"b1ad69",0,.213)
		"dried_squid":
			oval(.41,.104,.62,"c67444",0,0,-.184)
			for k in [-1,1]:
				slab(.364,.079,.18,"b5542d",k*.146,0,-.281,-k*.71)
			for i in range(-3,4):slab(.037,.056,.419,"e79059",.072*i,0,.276,-.118*i)
			for i in 4:slab(.341,.034,.03,"f3bd81",0,.047,-.265+.085*i)
		"foil_blanket","work_rag","towel","scarf":
			_cloth(id)
		"soap":
			oval(1.,.348,.703,"74cdb3")
			oval(.696,.116,.476,"b1f2d7",0,.132)
			oval(.253,.043,.116,GREEN,0,.19,0,.41)
		"wash_kit":
			length_m = .32
			slab(.963,.38,.48,"37466a")
			slab(.864,.03,.29,INK,0,.19)
			slab(.216,.298,.151,GREEN,-.23,.283)
			tube(.085,.127,WHITE,-.23,.48)
			slab(.192,.421,.117,WHITE,.056,.357)
			slab(.168,.097,.119,BLUE,.056,.408)
			slab(.058,.587,.069,BLUE,.287,.42)
			slab(.108,.149,.078,WHITE,.263,.647)
			slab(.068,.128,.035,GOLD,.132,.148,.24)
		"batteries":
			length_m = .164
			for s in [-1,1]:
				tube(.148,.756,INK,.177*s,0,.08*s,-1,PI/2)
				tube(.15,.184,GOLD,.177*s,0,.08*s-.274,-1,PI/2)
				tube(.066,.067,STEEL,.177*s,0,.08*s-.4,-1,PI/2)
				slab(.056,.024,.297,GOLD,.177*s,.148,.08*s+.059,-.376)
		"power_strip":
			length_m = .34
			slab(1.,.179,.314,"d3dbd9")
			for i in 3:
				tube(.121,.029,INK,i*.253-.133,.096)
				tube(.105,.026,STEEL,i*.253-.133,.113)
				for s in [-1,1]:tube(.019,.015,DARK,i*.253-.133+s*.045,.134)
			slab(.125,.041,.193,RED,-.381,.106)
			slab(.241,.081,.083,INK,-.587,0,-.085,-.34)


func _capsule(x: float, z: float, color: String) -> void:
	length_m = .16
	tube(.123,.183,color,x,.071,z-.09,-1,PI/2)
	tube(.121,.183,WHITE,x,.071,z+.09,-1,PI/2)
	oval(.245,.245,.246,color,x,.071,z-.184)
	oval(.24,.24,.241,WHITE,x,.071,z+.184)


func _cloth(id: String) -> void:
	var colors: Array = {"foil_blanket":[STEEL,WHITE],"work_rag":["81644e","a38a71"],"scarf":["8a2030","bd3344"],"towel":["6ab1b8","add7cf"]}[id]
	length_m = .32
	for i in 3:
		slab(.85,.098,.577,colors[i%2],0,i*.099,0,(i-1)*.057)
	match id:
		"towel":slab(.109,.328,.63,WHITE,.227,.099)
		"work_rag":slab(.583,.033,.348,colors[1],-.089,.262,-.031,.527)
		"foil_blanket":
			slab(.315,.348,.654,GOLD,0,.102)
			for k in [-1,1]:slab(.183,.041,.046,WHITE,0,.276,k*.048)
		"scarf":
			for k in [-1,1]:
				slab(.284,.123,.56,colors[1],k*.178,.067,.339)
				for i in range(-2,3):slab(.035,.094,.121,colors[0],k*.178+.052*i,.062,.654)
