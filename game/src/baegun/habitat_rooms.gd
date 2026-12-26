extends RefCounted
## 방 하나의 가구, 소품과 벽지. 좌표는 방 중심 기준이고 X+는 복도에서 먼 쪽, Z+는 현관 쪽이다.
## 안쪽 통로(X -2.29~-0.60)와 보관함 앞 통로(Z -1.43~-0.45)에는 충돌체를 두지 않는다.
## 큰 가구의 위치는 anchors에 남긴다. pose는 실내 노드 기준이고 바닥 중앙이 원점이다.
const Habitat := preload("res://src/baegun/habitat.gd")
const Fixtures := preload("res://src/baegun/fixtures.gd")
const WALL := preload("res://src/baegun/habitat.gdshader")
const TALL := 1.18
const METAL := "7d8688"
const DARK := "25292a"
const WHITE := "efede4"
const TINS: Array[String] = ["c98239","748453","bea061","b34e35","668287","d8cfb8"]
static var _plank: BoxMesh
var anchors: Array[Dictionary] = []
var _out: Fixtures
var _ground: Callable
var _look: Dictionary = {}
var _origin := Vector2.ZERO
var _side := 1.0
var _slot := 0
var _rng := RandomNumberGenerator.new()
var _props:=preload("res://src/baegun/props.gd").new()
var _panels: Array[Array] = []


func _init(fittings: Fixtures, ground: Callable) -> void:
	_out=fittings
	_ground=ground


func _enter(p: Vector2, side: int, slot: int, look: Dictionary) -> void:
	_origin=p
	_side=side
	_slot=slot
	_look=look
	_rng.seed=Habitat.scramble("%d/%d"%[look.seed,slot])


# 가구마다 바닥 높이를 다시 잰다. 1층은 지형을 따라 기울어 있다.
func _at(x: float, z: float, turn := 0.0) -> void:
	var spot := _origin+Vector2(_side*x,z)
	var height: float=_ground.call(spot)
	_out.frame=Transform3D(Basis(Vector3.UP,_side*turn),Vector3(spot.x,height,spot.y))


func _box(x: float, y: float, z: float, w: float, h: float, d: float, tint: String, yaw := 0.0) -> void:
	if _out.collision_only:return
	_out.piece(Vector3(_side*x,y,z),Vector3(w,h,d),tint,false,_side*yaw)


# 좌우 방은 회전 방향을 뒤집되 글자와 메시 자체는 거울상으로 만들지 않는다.
func _model(id: String, at: Vector3, yaw:=0., size:=Vector3.ONE) -> void:
	if _out.collision_only:return
	at.x*=_side
	_props.put(id,_out.frame,at,_side*yaw,size)


func _solid(x: float, y: float, z: float, w: float, h: float, d: float) -> void:
	_out.block(_out.frame*Transform3D(Basis.IDENTITY,Vector3(_side*x,y,z)),Vector3(w,h,d))


# 45도 돌린 상자 두 개로 접시와 냄비의 둥근 윤곽을 만든다.
func _round(x: float, y: float, z: float, r: float, h: float, tint: String) -> void:
	for k in 2:_box(x,y,z,r*1.7,h,r*1.7,tint,k*PI*.25)


func _legs(x: float, z: float, h: float, thick: float, tint: String) -> void:
	for a: float in [-1.,1.]:
		for b: float in [-1.,1.]:_box(a*x,h*.5,b*z,thick,h,thick,tint)


func _mark(kind: String, extent: Vector3) -> void:
	anchors.append({"kind":kind,"slot":_slot,"story":_look.story,"pose":_out.frame,"size":extent})


func _sign(words: String, at: Vector3, yaw: float, pixel: float, tint: String) -> void:
	if _out.collision_only:return
	var text := Label3D.new()
	text.text=words
	text.font_size=48
	text.pixel_size=pixel
	text.outline_size=0
	text.shaded=true
	text.modulate=Color(tint)
	text.visibility_range_end=26.
	text.transform=_out.frame*Transform3D(Basis(Vector3.UP,_side*yaw),Vector3(_side*at.x,at.y,at.z))
	_out.add_child(text)


func _slab(w: float, d: float, h: float, top: String, frame_tint: String) -> void:
	_box(0,h-.018,0,w,.036,d,top)
	_box(0,h+.002,0,w-.05,.006,d-.05,_look.grain)
	_box(0,h-.06,0,w-.1,.05,d-.1,frame_tint)
	_legs(w*.5-.06,d*.5-.06,h-.04,.05,frame_tint)


func _chair(x: float, z: float, turn: float, tint: String, fallen := false) -> void:
	_at(x,z,turn)
	if fallen:_out.frame=_out.frame*Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3(0,.21,.2))
	_box(0,.43,0,.38,.03,.38,tint)
	_box(0,.452,.01,.33,.02,.32,_look.cloth)
	_legs(.155,.155,.42,.032,tint)
	for a: float in [-.155,.155]:_box(a,.64,-.172,.032,.42,.028,tint)
	_box(0,.79,-.172,.36,.09,.024,tint)
	_box(0,.64,-.172,.3,.045,.018,tint)


func _rug(x: float, z: float, w: float, d: float, tint: String, edge: String) -> void:
	_at(x,z)
	_box(0,.01,0,w,.016,d,edge)
	_box(0,.013,0,w-.08,.018,d-.08,tint)
	for k in 3:_box(0,.015,(k-1)*d*.27,w-.16,.018,.025,edge)


func _books(x: float, y: float, z: float, wide: float, count: int) -> void:
	var step := wide/count
	for i in count:
		var h := _rng.randf_range(.15,.23)
		_box(x-wide*.5+(i+.5)*step,y+h*.5,z,step*.82,h,.17,TINS[_rng.randi_range(0,5)])


func _boxes(x: float, y: float, z: float, count: int) -> void:
	for i in count:
		var at_y := y+.13+(i>>1)*.26
		var at_x := x+((i&1)-.5)*.42
		_box(at_x,at_y,z,.4,.25,.34,"b28a58" if i%3 else "a47c4d",_rng.randf_range(-.05,.05))
		_box(at_x,at_y+.127,z,.05,.005,.345,"d9c79a")


func _bottles(x: float, y: float, z: float, columns: int, rows: int) -> void:
	for i in columns:
		for j in rows:
			_box(x+i*.12,y+.13,z+j*.12,.09,.26,.09,"a9cbd6")
			_box(x+i*.12,y+.15,z+j*.12,.094,.07,.094,"4f86b4")
			_box(x+i*.12,y+.275,z+j*.12,.04,.03,.04,"e8eef0")


func furnish(role: String, p: Vector2, side: int, slot: int, look: Dictionary, pane: bool) -> void:
	_enter(p,side,slot,look)
	match role:
		"home":
			match Habitat.space(slot):
				"kitchen":_kitchen(pane)
				"bedroom":_bedroom(pane)
				"living":_living(pane)
				_:_bath(pane)
			_traces(pane)
		"barracks":_quarters(pane)
		"med":_ward(pane)
		"store","food":_shop(role=="food",pane)
		"office","police":_office(role=="police",pane)
		"station":_waiting()
		"arms":_depot()
		"rescue":_rescue()
		_:_workshop(role=="parts",pane)
	_out.frame=Transform3D.IDENTITY


# 식당은 가정집의 생활 사연을 부여하지 않는다. 수납 번호는 room.gd 순서와 맞춘다.
func restaurant(p:Vector2,side:int,slot:int,look:Dictionary,pane:bool,area:String) -> void:
	_enter(p,side,slot,look)
	match area:
		"bath":_bath(pane)
		"kitchen":_kitchen(pane)
		"store":_shop(true,pane)
		_:
			_at(.08,.47)
			_mark("dining_table",Vector3(1.42,.76,.81))
			_solid(0,.38,0,1.42,.76,.81)
			_slab(1.42,.81,.76,look.wood,look.wood)
			for sign_x in [-1.,1.]:
				_round(.37*sign_x,.778,.08,.145,.016,"e4e2d4")
				_box(.35*sign_x,.787,-.129,.257,.014,.018,"ada074")
			_bottles(-.06,.78,-.15,1,1)
			for x in [-.34,.39]:
				_chair(x,-.12,0,look.wood)
				_chair(x,1.09,PI,look.wood,x>0.)
	_at(0.,-1.37)
	_sign({"hall":"홀","bath":"화장실","kitchen":"주방","store":"저장실"}[area],Vector3(0,1.43,0),0,.0036,"fff4da")
	_out.frame=Transform3D.IDENTITY


func _kitchen(pane: bool) -> void:
	var story: String=_look.story
	_at(0,-1.1)
	_box(0,.012,0,1.05,.02,.36,_look.cloth)
	for k in 3:_box(-.32+k*.32,.016,0,.05,.02,.32,_look.cloth2)
	_fridge(1.8,.02)
	var low: bool=story in ["ordinary","prepper"] and _look.seed%3==0
	_at(.42,.42)
	_mark("floor_table" if low else "dining_table",Vector3(1.1,.34 if low else .75,.7))
	var h := .32 if low else .74
	_solid(0,h*.5,0,1.1,h,.7)
	_slab(1.1,.7,h,_look.wood,_look.wood)
	match story:
		"family":
			for x: float in [-.3,.3]:
				for z: float in [-.21,.21]:
					_round(x,h+.015,z,.1,.018,WHITE)
					_round(x,h+.028,z,.065,.014,"c9793f" if z>0 else "f3efe2")
			_round(0,h+.05,0,.12,.09,"b5443a")
			_round(0,h+.1,0,.1,.012,"e2913f")
			_box(.45,h+.05,.2,.07,.1,.07,"e8b84a")
		"single":
			_box(-.2,h+.015,.02,.36,.018,.25,"5b6163")
			_box(-.2,h+.13,-.1,.36,.23,.014,"2c3133")
			_box(-.2,h+.13,-.091,.32,.19,.006,"6f98ad")
			_round(.22,h+.05,.08,.08,.1,"d8c65a")
			_box(.22,h+.105,.08,.015,.01,.24,"a5714a",.4)
			for i in 3:_box(.36+i*.07,h+.06,-.2,.05,.12,.05,["4b8a5e","c7ccd0","4b8a5e"][i])
		"prepper":
			_box(-.24,h+.012,.02,.52,.01,.4,"d9d2ac")
			for i in 4:_box(-.4+i*.11,h+.02,-.06+(i%2)*.14,.09,.004,.015,"a8483a",i*.7)
			_box(.26,h+.09,-.12,.27,.17,.1,"3c4a3e")
			_box(.2,h+.09,-.065,.1,.1,.01,"8a9088")
			_box(.37,h+.24,-.13,.008,.24,.008,METAL)
			for i in 4:_round(.2+(i%2)*.1,h+.05,.12+(i>>1)*.1,.042,.1,TINS[i])
		"looted":
			for i in 5:_box(_rng.randf_range(-.4,.4),h+.012,_rng.randf_range(-.25,.25),.1,.012,.06,WHITE,_rng.randf()*TAU)
			_box(.2,h+.04,.05,.3,.07,.07,"5d8a72",.7)
		_:
			_round(-.3,h+.05,.1,.075,.1,"b8bfc0")
			_box(-.2,h+.07,.1,.06,.03,.02,"303536")
			for i in 3:_box(.08+i*.15,h+.03,-.1,.13,.05,.1,["d6e0da","c9d5cf","d6e0da"][i])
			_box(.22,h+.012,.18,.32,.012,.22,"dcd8c8",.15)
			_box(.2,h+.02,.18,.18,.004,.02,"6a6c68",.15)
	var seats: Array=[[-.27,-.13,0.],[.27,-.13,0.],[-.27,.97,PI],[.27,.97,PI]]
	var count: int={"single":1,"family":4,"prepper":2,"looted":3}.get(story,3)
	for i in count:
		var seat: Array=seats[i]
		if low:
			_at(.42+seat[0],.42+(-.5 if seat[2]==0. else .5))
			_box(0,.035,0,.38,.06,.36,_look.cloth if i%2 else _look.cloth2,.12*i)
		else:
			_chair(.42+seat[0],seat[1],seat[2]+_rng.randf_range(-.2,.2),_look.wood,story=="looted" and i==1)
	if pane:return
	# 앞벽의 낮은 수납과 김치냉장고, 밥솥, 전자레인지
	_at(1.36,1.86)
	_mark("kitchen_side",Vector3(1.3,.84,.52))
	_solid(0,.42,0,1.3,.84,.52)
	_box(-.33,.41,0,.6,.8,.5,"d6d2c6")
	_box(-.33,.83,0,.63,.035,.53,"8f8a7d")
	_box(-.33,.42,-.258,.012,.72,.012,"9c998e")
	for x: float in [-.46,-.2]:_box(x,.7,-.262,.12,.018,.02,METAL)
	_box(.34,.41,0,.62,.8,.5,"bcc4c2")
	for x: float in [.19,.49]:
		_box(x,.825,0,.285,.03,.49,"d7dcd8")
		_box(x,.835,-.235,.12,.022,.018,METAL)
	if story!="looted":
		_props.put("cooker",_out.frame,Vector3(-.406*_side,.849,.006),PI)
		if story=="prepper":
			_bottles(.12,.84,-.1,4,2)
		else:
			_props.put("kettle",_out.frame,Vector3(.34*_side,.842,0),PI+.36*_side)
	else:
		_box(-.39,.852,.01,.41,.006,.31,"ada799")



func _fridge(x: float, z: float) -> void:
	_at(x,z)
	var tones: Array[String]=["dfe0dc","c3c9ca","e9e2d3","a9b3a7"]
	var skin: String=tones[_look.seed%4]
	_mark("fridge",Vector3(.62,1.5,.66))
	_solid(0,.75,0,.62,1.5,.66)
	if _look.story!="looted" and _look.seed%3!=0:
		_model("fridge",Vector3.ZERO,-PI*.5,Vector3(1.,1.5/1.9,.95))
		if _look.story=="prepper":_model("water",Vector3(0,1.51,0))
		return
	_box(.02,.76,0,.56,1.44,.64,"b3b8b5")
	_box(.02,1.49,0,.6,.022,.66,"8f9695")
	_box(.02,.03,0,.54,.06,.6,DARK)
	_box(-.285,.37,0,.035,.66,.635,skin)
	_box(-.31,.57,-.25,.02,.2,.022,METAL)
	if _look.story=="looted":
		_box(-.268,1.11,0,.008,.72,.56,"2d3433")
		for i in 3:_box(-.276,.88+i*.22,0,.012,.012,.55,"a5b6b8")
		_box(-.56,1.11,.31,.55,.74,.035,skin,.22)
		return
	_box(-.285,1.11,0,.035,.74,.635,skin)
	_box(-.31,.95,-.25,.02,.34,.022,METAL)
	_box(-.306,1.2,.1,.008,.17,.12,"f2efdf")
	for i in 4:_box(-.307,1.0+(i%3)*.13,-.08+i*.07,.012,.035,.035,TINS[i])
	_box(.02,1.56,.05,.34,.12,.4,_look.cloth2)
	_box(.02,1.625,.05,.36,.014,.42,_look.wood)


func _bedroom(pane: bool) -> void:
	var story: String=_look.story
	var mat: bool=story=="ordinary" and _look.seed%2==0
	_rug(-.02,.36,1.5,1.5,_look.cloth2,_look.wood)
	_at(1.12,.32,.09 if story=="looted" else 0.)
	_mark("floor_bedding" if mat else "bed",Vector3(2.04,.2 if mat else .62,1.2))
	var y := .06
	if not mat:
		y=.36
		_solid(0,.24,0,2.04,.48,1.2)
		_box(0,.16,0,2.0,.2,1.14,_look.wood)
		for z: float in [-.58,.58]:_box(0,.265,z,2.02,.045,.035,_look.grain)
		_box(-1.0,.24,0,.035,.24,1.18,_look.wood)
		_box(1.0,.5,0,.045,.8,1.2,_look.wood)
		_box(.972,.72,0,.018,.28,1.06,_look.grain)
		_box(1.0,.91,0,.07,.025,1.22,_look.grain)
	_box(-.02,y+.03,0,1.92,.17 if not mat else .08,1.1,"e9e4d6")
	_box(-.02,y+.06,0,1.935,.012,1.115,"bfb7a4")
	var top := y+.13 if not mat else y+.09
	for z: float in [-.27,.27]:
		_box(.75,top+.03,z,.36,.09,.45,"f3ecda",z*.25)
		_box(.75,top+.08,z,.26,.02,.35,WHITE,z*.25)
	if story=="looted":
		_box(-.45,top+.02,.2,.9,.08,.8,_look.cloth,.5)
		_box(-.1,top+.01,-.3,.5,.012,.07,"4c4336",.4)
	else:
		_box(-.33,top+.02,0,1.28,.07,1.15,_look.cloth)
		if not mat:
			for z: float in [-.582,.582]:_box(-.33,top-.08,z,1.28,.2,.028,_look.cloth)
		_box(.36,top+.055,0,.22,.035,1.13,_look.cloth2)
		for k in 4:_box(-.75+k*.27,top+.058,_rng.randf_range(-.25,.25),.025,.014,.62,_look.cloth2,_rng.randf_range(-.4,.4))
	match story:
		"family":
			for z: float in [-.58,.58]:
				_box(.15,top+.17,z,.9,.03,.03,WHITE)
				for k in 5:_box(-.25+k*.2,top+.06,z,.025,.2,.025,WHITE)
			_box(.42,top+.13,-.1,.14,.17,.12,"a9764b")
			_box(.42,top+.25,-.1,.12,.1,.11,"b98457")
			for z: float in [-.15,-.05]:_box(.42,top+.31,z,.03,.04,.035,"8d5f3c")
		"prepper":
			_box(-.55,top+.17,.25,.34,.26,.42,"55603f",.2)
			_box(-.55,top+.32,.25,.36,.05,.44,"464f34",.2)
			_box(-.2,top+.08,-.3,.16,.06,.05,"c9a23d",.9)
		"single":
			_box(-.1,top+.07,.3,.075,.012,.15,"1c2023",.5)
			_box(-.72,top+.08,-.25,.42,.06,.36,"8b9095",.6)
	# 옷장 옆 모서리
	_at(1.5,-1.85)
	_mark("bedroom_corner",Vector3(.92,.95,.56))
	match story:
		"family":
			_solid(0,.22,0,.9,.44,.54)
			_box(0,.21,0,.88,.4,.52,"e3cf8f")
			for z: float in [-.27,.27]:_box(0,.4,z,.92,.05,.03,WHITE)
			for i in 6:_box(-.32+(i%3)*.3,.47,-.12+(i>>1)*.12,.16,.13,.15,TINS[i],i*.5)
		"prepper":
			_solid(0,.4,0,.9,.8,.5)
			_boxes(0,0,0,6)
			_round(.1,.83,0,.1,.09,"d8d3c2")
		"looted":
			_solid(0,.16,0,.8,.32,.5)
			_box(0,.14,0,.78,.26,.48,"4d5357",.1)
			_box(-.1,.36,-.24,.78,.42,.05,"5d6468",.1)
			for i in 4:_box(_rng.randf_range(-.4,.4),.3,_rng.randf_range(-.1,.3),.36,.04,.26,_look.cloth if i%2 else "a9a08d",_rng.randf()*TAU)
		_:
			_solid(0,.45,0,.9,.9,.46)
			for x: float in [-.44,.44]:
				_box(x,.5,0,.03,1.,.03,METAL)
				_box(x,.02,0,.04,.03,.46,METAL)
			_box(0,.98,0,.9,.026,.026,METAL)
			for i in 7:_box(-.36+i*.12,.66,0,.07,.58,.36-.04*(i%3),[_look.cloth,"3f4850",_look.cloth2,"8c7a66","59636a","d9d3c5","6d4d47"][i])
	if pane:return
	_at(1.96,1.16)
	_box(0,.22,0,.36,.42,.34,_look.wood)
	_box(0,.44,0,.39,.02,.37,_look.grain)
	for h: float in [.13,.31]:
		_box(-.185,h,0,.012,.15,.3,_look.grain)
		_box(-.195,h,0,.014,.016,.09,METAL)
	_round(0,.47,0,.06,.03,METAL)
	_box(0,.56,0,.018,.16,.018,METAL)
	_round(0,.7,0,.1,.15,"f2dfae")
	_at(.72,1.93)
	_mark("dresser",Vector3(1.05,.74,.4))
	_solid(0,.36,0,1.05,.72,.4)
	_box(0,.36,0,1.0,.68,.38,_look.wood)
	_box(0,.715,0,1.06,.026,.42,_look.grain)
	for i in 2:
		for x: float in [-.25,.25]:
			_box(x,.22+i*.27,-.196,.47,.24,.014,_look.grain)
			_box(x,.22+i*.27,-.208,.12,.016,.016,METAL)
	if story!="looted":
		_box(0,1.0,.17,.5,.54,.024,_look.grain)
		_box(0,1.0,.155,.44,.48,.008,"a9c0c6")
		for i in 5:_box(-.4+i*.09,.78,-.02+(i%2)*.09,.05,.1+.03*(i%3),.05,TINS[i])


func _living(pane: bool) -> void:
	var story: String=_look.story
	if story=="family":
		var mats: Array[String]=["d9b84f","7fa287","c9705a","7797ad"]
		_at(1.0,1.02)
		for i in 5:
			for j in 4:_box(-.72+i*.36,.014,-.5+j*.36,.35,.022,.35,mats[(i+j*2)%4])
	else:
		_rug(1.0,.98,1.75,1.3,_look.cloth2,_look.cloth)
	_at(1.12,.08)
	_mark("sofa",Vector3(1.94,.8,.82))
	_solid(0,.3,0,1.94,.6,.8)
	_box(0,.06,0,1.8,.06,.66,DARK)
	_box(0,.2,.02,1.9,.2,.76,_look.cloth)
	for x: float in [-.43,.43]:
		_box(x,.37,.08,.84,.15,.62,_look.cloth)
		_box(x,.45,.08,.78,.018,.56,_look.cloth2)
		_box(x,.62,-.2,.82,.32,.13,_look.cloth)
	_box(0,.5,-.33,1.9,.6,.13,_look.cloth)
	_box(0,.808,-.33,1.92,.022,.15,_look.cloth2)
	for x: float in [-.9,.9]:
		_box(x,.4,.02,.14,.4,.78,_look.cloth)
		_box(x,.61,.02,.16,.024,.8,_look.wood)
	_box(-.62,.6,-.06,.34,.3,.12,_look.accent,.25)
	_box(.6,.6,-.04,.32,.3,.12,"d9c7a0",-.3)
	if story=="looted":
		_box(.25,.47,.1,.5,.02,.09,"d8d0ba",.6)
		_box(.3,.48,.12,.3,.05,.2,"e7e1cf",.2)
	else:
		_box(.35,.475,.1,.44,.03,.6,_look.cloth2,.14)
	_at(.98,.86)
	_mark("coffee_table",Vector3(.95,.36,.42))
	_solid(0,.18,0,.95,.36,.42)
	_slab(.95,.42,.36,_look.wood,_look.wood)
	match story:
		"family":
			for i in 5:_box(-.3+(i%3)*.12,.4+(i/3)*.09,.02,.09,.08,.09,["d3553f","4f86b4","e0b33f","5f9a68","d3553f"][i],i*.3)
			_box(.25,.375,0,.26,.012,.2,WHITE,.3)
			for i in 3:_box(.2+i*.05,.385,.02,.012,.01,.1,["4f86b4","d3553f","5f9a68"][i],i*.8)
		"prepper":
			_box(-.2,.42,0,.3,.13,.2,"55603f")
			_box(.2,.41,0,.13,.1,.13,"b5392e")
			_box(.2,.48,0,.09,.04,.09,METAL)
			for i in 3:_box(.34,.4,-.1+i*.1,.06,.07,.05,"c9a23d")
		"looted":
			for i in 5:_box(_rng.randf_range(-.4,.4),.372,_rng.randf_range(-.15,.15),.07,.01,.04,"b9d0d4",_rng.randf()*TAU)
		_:
			_box(-.25,.375,0,.24,.015,.3,_look.accent,.12)
			_box(-.25,.386,.03,.17,.008,.07,WHITE,.12)
			_box(.1,.375,.06,.05,.02,.17,DARK,-.2)
			_round(.3,.41,0,.04,.09,WHITE)
	# 책상 옆 책장
	_at(1.52,-2.03)
	_mark("bookshelf",Vector3(1.1,1.24,.3))
	_solid(0,.62,0,1.1,1.24,.3)
	_box(0,.62,-.135,1.08,1.22,.02,_look.wood)
	for x: float in [-.54,0.,.54]:_box(x,.62,0,.025,1.24,.3,_look.wood)
	for i in 4:_box(0,.03+i*.4,0,1.1,.026,.31,_look.grain)
	for i in 3:
		for x: float in [-.27,.27]:
			if story=="looted" and (i+int(x>0.))%2==0:
				_box(x,.1+i*.4,.02,.2,.05,.16,TINS[i],.6)
			elif i==1 and x>0.:
				_box(x-.1,.55,.03,.15,.18,.02,_look.grain)
				_box(x-.1,.55,.042,.11,.14,.004,"b7c6cb")
				_round(x+.12,.5,.02,.055,.1,"b5614c")
				for k in 3:_box(x+.12,.6,.02,.02,.13,.09,"66804f",k*1.05)
			else:_books(x,.045+i*.4,.0,.46,7)
	if story=="single":
		_at(-.1,-.02)
		_round(0,.05,0,.24,.03,DARK)
		_box(0,.24,0,.05,.36,.05,METAL)
		_box(0,.44,0,.46,.08,.46,"343b41",.5)
		_box(-.12,.78,-.2,.44,.6,.08,"343b41",.5)
		_box(-.11,.84,-.16,.2,.42,.03,_look.accent,.5)
	if pane:return
	_at(1.08,1.96)
	_mark("tv_stand",Vector3(1.55,.4,.34))
	_solid(0,.2,0,1.55,.4,.34)
	_box(0,.21,0,1.5,.32,.32,_look.wood)
	_box(0,.385,0,1.56,.024,.36,_look.grain)
	for x: float in [-.5,0.,.5]:
		_box(x,.21,-.166,.47,.26,.012,_look.grain)
		_box(x,.31,-.176,.1,.014,.014,METAL)
	if story=="looted":
		_box(.1,.4,.02,.03,.01,.3,DARK,.8)
		_box(-.35,.4,0,.02,.01,.26,DARK,-.4)
		return
	_box(0,.43,.04,.3,.02,.2,DARK)
	_box(0,.78,.07,1.06,.62,.035,"15191b")
	_box(0,.78,.05,1.02,.575,.006,"2b3a44")
	_box(-.22,.86,.046,.4,.012,.003,"5e7785",.0)
	_box(.6,.44,-.02,.2,.07,.16,"3a4043")
	_box(-.66,.46,0,.12,.14,.12,_look.accent)
	for k in 4:_box(-.66,.62,0,.022,.24,.16,"5f7f4e",k*.8)


# 칸막이 세 면은 room.gd가 만든다. 안쪽은 X 0.35~2.17, Z -0.35~1.15이고 문은 X 0.35의 Z -0.35~0.45다.
func _bath(pane: bool) -> void:
	var story: String=_look.story
	_at(1.82,.06)
	_mark("toilet",Vector3(.62,.74,.42))
	_solid(.02,.32,0,.6,.64,.42)
	_box(.23,.54,0,.17,.34,.42,"f1f0ea")
	_box(.23,.72,0,.19,.025,.44,WHITE)
	_box(.23,.738,0,.05,.012,.08,METAL)
	_box(-.02,.17,0,.36,.32,.24,"e6e5de")
	_round(-.09,.36,0,.2,.09,"f1f0ea")
	_round(-.09,.415,0,.205,.022,WHITE)
	_round(-.09,.428,0,.13,.008,"9fb4b8")
	_at(1.92,.8)
	_mark("basin",Vector3(.42,.82,.54))
	_solid(0,.41,0,.42,.82,.54)
	_box(.01,.36,0,.36,.68,.48,_look.wood)
	_box(-.175,.36,0,.012,.6,.44,_look.grain)
	_box(-.187,.52,-.1,.014,.12,.014,METAL)
	_box(0,.76,0,.43,.09,.55,"f1f0ea")
	_round(-.02,.808,0,.15,.012,"b8c7c9")
	_box(.15,.87,0,.03,.14,.03,METAL)
	_box(.08,.935,0,.15,.022,.026,METAL)
	_box(.12,.85,.2,.06,.09,.06,_look.cloth)
	for i in 2:_box(.12,.93,.19+i*.02,.01,.12,.01,TINS[i+3],.2)
	var tub: bool=story in ["family","ordinary"]
	_at(1.02,.84)
	_mark("bathtub" if tub else "shower",Vector3(1.16,.5,.52))
	if tub:
		_solid(0,.25,0,1.16,.5,.52)
		_box(0,.05,0,1.14,.06,.5,"dfe3de")
		for z: float in [-.235,.235]:_box(0,.26,z,1.16,.48,.05,"eef0eb")
		for x: float in [-.555,.555]:_box(x,.26,0,.05,.48,.5,"eef0eb")
		_box(0,.3,0,1.06,.012,.42,"9cc3cb")
		_box(.5,.58,0,.03,.16,.03,METAL)
		_box(.42,.65,0,.16,.024,.03,METAL)
		if story=="family":
			_box(-.2,.35,.05,.11,.08,.08,"e8c23c",.4)
			_box(-.24,.41,.06,.06,.05,.055,"e8c23c",.4)
	else:
		_box(0,.02,0,1.1,.03,.5,"c9d4d3")
		_round(0,.038,0,.06,.008,METAL)
		_box(-.56,.58,0,.014,1.1,.5,"a9c4c8")
		_box(.48,.62,.2,.024,1.1,.024,METAL)
		_box(.42,1.16,.14,.12,.03,.12,METAL)
		if story=="prepper":
			for i in 2:
				_round(-.2+i*.44,.24,0,.19,.44,"4f86b4")
				_round(-.2+i*.44,.47,0,.2,.03,"e4e6e0")
	_rug(-.02,.08,.42,.62,_look.cloth,_look.cloth2)
	# 약품장 옆 세탁기
	_at(1.62,-1.85)
	_mark("washer",Vector3(.62,.88,.58))
	_solid(0,.44,0,.62,.88,.58)
	_box(0,.44,0,.6,.86,.56,"e8e9e4")
	_box(0,.875,0,.62,.024,.58,"c7ccc9")
	_box(0,.78,.284,.58,.12,.012,"cdd2cf")
	_box(.17,.78,.294,.18,.05,.008,"25323a")
	for k in 2:_box(0,.4,.288+k*.004,.4 if k==0 else .28,.28 if k==0 else .4,.016,METAL)
	for k in 2:_box(0,.4,.302+k*.004,.3 if k==0 else .2,.2 if k==0 else .3,.014,"26343b")
	_box(-.12,.96,0,.13,.17,.1,"4f86b4")
	if _look.story=="family" or _look.seed%2==0:
		_model("laundry",Vector3(.12,.89,0),.08)
	else:_box(.1,.93,.05,.24,.1,.2,_look.cloth2,.3)
	if pane:return
	_at(1.22,1.72)
	_mark("drying_rack",Vector3(1.5,.92,.5))
	_solid(0,.45,0,1.5,.9,.44)
	for x: float in [-.72,.72]:
		for s: float in [-1.,1.]:_box(x,.45,s*.17,.022,.9,.022,METAL)
		_box(x,.9,0,.024,.024,.5,METAL)
	for k in 4:
		var z := -.21+k*.14
		_box(0,.91,z,1.46,.014,.014,METAL)
		var x := -.56
		while x<.6:
			var wide := _rng.randf_range(.16,.34)
			var drop := _rng.randf_range(.2,.55)
			if story!="looted" or _rng.randf()<.3:
				_box(x+wide*.5,.91-drop*.5,z,wide,drop,.014,[_look.cloth,_look.cloth2,WHITE,"6d7f8c","c79a9b"][_rng.randi_range(0,4)])
			x+=wide+.05


# 세대에 남은 흔적. 충돌체가 없으므로 통로에 놓여도 걸음을 막지 않는다.
func _traces(pane: bool) -> void:
	var story: String=_look.story
	if story=="looted":
		for i in 13:
			_at(_rng.randf_range(-2.0,1.3),_rng.randf_range(-1.35,1.05 if pane else 1.95),_rng.randf()*TAU)
			match i%5:
				0:_box(0,.02,0,.3,.03,.24,[_look.cloth,"a39a88","586068"][i%3])
				1:
					_box(0,.012,0,.2,.006,.28,"e4dfce")
					_box(.14,.014,.09,.2,.006,.27,"d3cdb9",.5)
				2:
					for k in 4:_box(_rng.randf_range(-.16,.16),.012,_rng.randf_range(-.16,.16),.07,.01,.035,"b4cbd0",k*1.3)
				3:
					_box(0,.05,0,.34,.09,.3,_look.wood)
					_box(0,.075,0,.29,.05,.25,"2d2620")
				4:_box(0,.03,0,.09,.05,.13,TINS[i%6])
		return
	if Habitat.space(_slot)=="kitchen" and not pane:
		# 현관 신발과 매트
		_at(-1.5,1.86)
		_box(0,.012,0,.86,.02,.46,"6d6f68")
		_box(0,.016,0,.78,.02,.38,"84877d")
		var pairs: int={"single":2,"family":4,"prepper":3}.get(story,3)
		for i in pairs:
			for k in 2:
				var small: bool=story=="family" and i>1
				_box(-.3+i*.2+k*.085,.055,-.03+(i%2)*.05,.065,.06,.15 if small else .24,["2d3135","e3dfd2","c4604b","5b7fa0"][i],_rng.randf_range(-.12,.12))
	# 현관 옆 첫 줄은 안쪽이 바로 공동 복도이므로 짐을 방 안으로 당긴다.
	var edge := -1.9 if absf(_origin.x)>2.6 else -1.12
	match story:
		"family":
			_at(-1.25,.95,_rng.randf_range(-.6,.6))
			_box(0,.09,0,.13,.05,.44,"d3553f")
			for z: float in [-.2,.2]:_box(0,.05,z,.05,.09,.09,DARK)
			_box(0,.36,.2,.028,.56,.028,METAL)
			_box(0,.63,.2,.3,.028,.03,"4f86b4")
			for i in 4:
				_at(_rng.randf_range(edge,-.8),_rng.randf_range(-.3,1.),_rng.randf()*TAU)
				_box(0,.05,0,.09,.09,.09,TINS[i])
		"prepper":
			_at(edge,.55)
			_boxes(0,0,0,4)
			_bottles(-.18,0,.36,4,3)
		"single":
			_at(edge,.8,.2)
			_box(0,.13,0,.36,.26,.28,"b28a58")
			_box(0,.262,0,.05,.006,.285,"d9c79a")
			_box(.06,.31,.02,.26,.09,.2,"a47c4d",.3)
			for i in 3:_box(.34+(i%2)*.08,.1,-.1+i*.09,.06,.2,.06,"4b8a5e")
		"ordinary":
			_at(edge,.7)
			_round(0,.13,0,.15,.26,"9a5b41")
			_round(0,.265,0,.12,.012,"4c3a2b")
			for i in 7:_box(0,.44+.05*(i%3),0,.05,.05,.52-.05*(i%3),"5f7f4e",i*.45)


func _quarters(pane: bool) -> void:
	for i in 1 if pane else 2:
		_at(1.12,.24+i*1.36)
		_mark("army_bed",Vector3(2.0,.5,.86))
		_solid(0,.24,0,2.0,.48,.86)
		for x: float in [-.98,.98]:
			for z: float in [-.4,.4]:_box(x,.36,z,.04,.72,.04,"4a5145")
			_box(x,.7,0,.035,.035,.8,"4a5145")
			_box(x,.5,0,.025,.025,.8,"4a5145")
		for z: float in [-.41,.41]:_box(0,.28,z,1.96,.05,.03,"4a5145")
		_box(0,.38,0,1.9,.15,.78,"6b7354")
		_box(0,.462,0,1.88,.014,.76,"7b8463")
		# 각을 맞춘 모포와 베개
		for k in 4:_box(.68,.5+k*.055,0,.4,.05,.6,["566044","69734f","566044","d9d6c6"][k])
		_box(.68,.74,0,.3,.07,.46,"e6e3d4")
		_box(.462,.6,0,.012,.18,.5,"464f36")
		_box(-1.0,.62,0,.014,.09,.24,"e3dfcb")
		for z: float in [-.1,.02]:
			_box(-1.16,.06,z,.27,.1,.09,"191c1b")
			_box(-1.07,.16,z,.1,.14,.09,"191c1b")
	_at(1.5,-1.86)
	_mark("footlocker",Vector3(.9,.44,.5))
	_solid(0,.22,0,.9,.44,.5)
	_box(0,.2,0,.88,.38,.48,"535e44")
	_box(0,.405,0,.92,.05,.52,"69734f")
	for x: float in [-.28,.28]:_box(x,.35,.262,.07,.09,.012,"b8b49c")
	_model("medic",Vector3(-.19,.432,0),0.,Vector3.ONE*.64)
	_round(.22,.47,0,.14,.1,"4c573d")
	for k in 3:
		_box(-.25+k*.17,.24,.243,.14,.08,.015,"c8bf92")
		_box(-.25+k*.17,.24,.253,.09,.022,.008,"454b37")
	_box(.22,.44,.02,.32,.025,.3,"404a34")
	_at(.05,1.0)
	_box(0,.012,0,.5,.014,1.7,"6e7567")
	for x: float in [-.24,.24]:_box(x,.014,0,.03,.016,1.7,"b7a648")


func _ward(pane: bool) -> void:
	_at(1.12,.3)
	_mark("hospital_bed",Vector3(2.02,.75,.96))
	_solid(0,.3,0,2.02,.6,.96)
	_model("bed",Vector3.ZERO,0. if _side>0 else PI,Vector3(.96,.92,.95))
	_at(1.5,-1.86)
	_mark("medical_cart",Vector3(.86,.92,.5))
	_solid(0,.45,0,.86,.9,.5)
	for h: float in [.2,.52,.86]:
		_box(0,h,0,.84,.03,.48,"cfd6d3")
		_box(0,h+.03,.235,.84,.035,.012,METAL)
	_legs(.4,.22,.88,.026,METAL)
	_model("medic",Vector3(-.14,.88,0),0.,Vector3.ONE*.92)
	for i in 3:_box(.17+i*.09,.95,-.06+(i%2)*.12,.065,.15,.065,["e9eee9","5f9aa8","d8a84c"][i])
	_box(0,.64,.235,.56,.16,.024,"146766")
	_sign("처치대",Vector3(0,.64,.251),0.,.0024,WHITE)
	_box(0,.6,0,.5,.1,.3,"b8412f")
	_box(0,.653,0,.16,.006,.05,WHITE)
	_box(0,.653,0,.05,.007,.16,WHITE)
	# 오염물 봉투와 멸균 포장은 처치대 하단 칸에 둔다.
	_box(-.23,.33,0,.29,.21,.29,"caa745")
	_box(-.23,.44,0,.31,.033,.31,"e7cca2")
	for i in 3:_box(.16,.25+i*.064,0,.34,.058,.31,"cee5e1" if i%2 else WHITE)
	# 수액 걸이와 환자 감시 장치
	_at(1.95,-.36)
	_box(0,.75,0,.024,1.5,.024,METAL)
	for k in 2:_box(0,.03,0,.36,.025,.03,METAL,k*PI*.5)
	_box(0,1.5,0,.26,.02,.02,METAL)
	_box(.1,1.36,0,.09,.2,.03,"cfe3e6")
	_box(.1,1.2,0,.008,.14,.008,"cfe3e6")
	_box(-.02,1.02,.03,.24,.18,.07,"313a3d")
	_box(-.02,1.02,-.01,.2,.13,.008,"3f7f6a")
	if pane:return
	_at(1.15,1.8)
	_mark("ward_bench",Vector3(1.6,.8,.5))
	_solid(0,.22,.02,1.6,.44,.46)
	for i in 3:
		_box(-.53+i*.53,.42,0,.49,.05,.44,"5f8f92")
		_box(-.53+i*.53,.66,.2,.49,.34,.04,"5f8f92")
	_box(0,.36,0,1.6,.04,.06,METAL)
	for x: float in [-.7,.7]:_box(x,.18,0,.05,.36,.4,METAL)


func _shop(food: bool, pane: bool) -> void:
	_at(-.02,.72)
	_mark("gondola",Vector3(.72,1.2,1.5))
	_solid(0,.55,0,.72,1.1,1.5)
	_box(0,.08,0,.7,.14,1.48,DARK)
	_box(0,.62,0,.05,1.1,1.46,"cfccc0")
	_box(0,1.18,0,.1,.04,1.5,_look.accent)
	for z: float in [-.74,.74]:_box(0,.62,z,.68,1.1,.028,"bdbab0")
	for s: float in [-1.,1.]:
		for j in 3:
			var y := .17+j*.35
			_box(s*.19,y,0,.33,.022,1.44,"dcd9ce")
			_box(s*.355,y,0,.012,.05,1.44,"e2b13c" if j%2 else "f0ede2")
			for i in 7:
				if _rng.randf()<.3:continue
				var h := _rng.randf_range(.12,.25)
				var tint: String=TINS[(i+j*2)%6]
				_box(s*.21,y+.012+h*.5,-.6+i*.2,.22,h,.15,tint)
				_box(s*.322,y+.012+h*.5,-.6+i*.2,.006,h*.4,.11,WHITE)
	# 통로를 침범하지 않도록 기존 매대 위에만 상품을 얹는다.
	_box(0,1.22,0,.72,.04,1.5,"e3e0d5")
	_model("basket" if food else "water",Vector3(0,1.245,-.37),.12,Vector3.ONE*.85)
	_model("water" if food else "crate",Vector3(0,1.245,.36),-.04,Vector3.ONE*.74)
	_box(0,1.15,-.76,.7,.17,.025,_look.accent)
	_sign("신선식품" if food else "생활용품",Vector3(0,1.15,-.776),PI,.0023,WHITE)
	if _slot<2 and not pane:
		_at(.95,1.86)
		_mark("counter",Vector3(1.5,.92,.5))
		_solid(0,.46,0,1.5,.92,.5)
		_box(0,.44,0,1.46,.86,.46,_look.wood)
		_box(0,.89,0,1.52,.04,.52,"d6d2c5")
		_box(0,.45,-.236,1.4,.3,.012,_look.accent)
		_box(-.3,1.06,.05,.34,.26,.05,DARK)
		_box(-.3,1.06,.02,.29,.2,.008,"7fa3b1")
		_box(-.3,.94,-.1,.36,.06,.24,"454c4f")
		_box(.3,.95,-.05,.22,.1,.16,"e2b13c")
		# 계산대 아래 포장 상자, 영수증과 바코드 판독기
		_box(-.07,.916,-.066,.12,.008,.24,"eee7da",.1)
		_box(.26,1.096,-.05,.032,.19,.038,DARK)
		_box(.26,1.2,-.05,.13,.082,.11,"353e40")
		_box(.26,1.2,-.112,.083,.02,.013,"df7252")
		_box(-.48,.22,.07,.4,.4,.28,"95704b")
		for i in 5:_box(.55+(i%2)*.07,.95,-.16+i*.07,.05,.09,.05,TINS[i])
	elif not pane:
		_at(.95,1.84)
		_mark("freezer" if food else "display_bin",Vector3(1.4,.84,.56))
		_solid(0,.42,0,1.4,.84,.56)
		_box(0,.4,0,1.38,.78,.54,"e7ebe9" if food else "c7a271")
		_box(0,.4,-.276,1.34,.2,.01,"4f86b4" if food else _look.accent)
		_box(0,.8,0,1.42,.05,.58,"9ba5a6")
		_box(0,.79,0,1.26,.05,.44,"27404b" if food else "6b5236")
		for i in 12:_box(-.55+(i%6)*.22,.825,-.1+(i/6)*.2,.17,.05,.15,TINS[(i*5+1)%6],.1*(i%3))
		if food:_box(0,.858,0,.02,.012,.54,METAL)
	_at(-.02,-.24)
	for k in 3:_box(0,.012,-.1+k*.05,.6-.16*k,.01,.03,"d9b44a")


func _office(police: bool, pane: bool) -> void:
	_at(.0,.74)
	_mark("desk_island",Vector3(.86,.75,1.5))
	_solid(0,.37,0,.86,.74,1.5)
	_box(0,.73,0,.88,.034,1.52,"cbbf9f" if not police else "9aa2a2")
	_box(0,.7,0,.84,.03,1.48,METAL)
	_legs(.39,.71,.7,.045,METAL)
	_box(0,.98,0,.03,.5,1.5,_look.accent)
	_box(0,1.24,0,.05,.025,1.52,METAL)
	for i in 2:
		var s := i*2.-1.
		_box(s*.13,.92,-s*.3,.03,.3,.5,DARK)
		_box(s*.147,.92,-s*.3,.006,.26,.46,"56707f")
		_box(s*.13,.76,-s*.3,.16,.02,.2,DARK)
		_box(s*.29,.758,-s*.3,.13,.02,.4,"3a4043")
		_box(s*.27,.77,s*.36,.23,.05,.31,WHITE,.1*s)
		_box(s*.27,.8,s*.36,.21,.012,.29,"cfd4cf",-.1)
		_box(s*.14,.8,s*.62,.07,.09,.07,_look.accent)
		for k in 3:_box(s*.035,1.0+k*.06,s*(.15+k*.2),.008,.08,.1,["e6cf6a","f0ede2","d99a8c"][k])
	_chair(-.64,.42,PI*.5,"3d454a")
	_chair(.64,1.08,-PI*.5,"3d454a",false)
	if pane:return
	_at(.95,1.88)
	_mark("file_cabinet",Vector3(1.3,1.06,.44))
	_solid(0,.52,0,1.3,1.04,.44)
	for i in 3:
		var x := (i-1)*.43
		_box(x,.52,0,.42,1.02,.42,"a9b0ac" if not police else "7f8b93")
		for k in 3:
			_box(x,.2+k*.32,-.214,.38,.28,.012,"bcc3be" if not police else "93a0a8")
			_box(x,.27+k*.32,-.224,.12,.018,.016,METAL)
			_box(x,.2+k*.32,-.222,.09,.035,.006,WHITE)
	if police:
		_box(-.35,1.13,0,.34,.16,.26,"2f4a72")
		_round(.3,1.09,0,.14,.1,"2b3238")
	else:
		_box(-.35,1.1,0,.3,.12,.26,"b28a58")
		_box(.3,1.14,0,.4,.2,.34,"e1e1da")
		_box(.3,1.245,0,.34,.014,.26,"39424a")


func _waiting() -> void:
	for i in 2:
		_at(.0,.12+i*1.1)
		_mark("bench",Vector3(1.05,.78,.46))
		_solid(0,.22,0,1.05,.44,.46)
		_box(0,.41,0,1.04,.045,.44,"6b8d96")
		_box(0,.64,-.2,1.04,.3,.035,"6b8d96")
		for x: float in [-.35,0.,.35]:_box(x,.43,0,.012,.02,.42,"4e6b73")
		for x: float in [-.44,.44]:
			_box(x,.2,0,.045,.4,.4,METAL)
			_box(x,.56,0,.04,.03,.4,METAL)
	_at(-.36,1.72)
	_box(0,.24,0,.24,.46,.36,_look.cloth)
	_box(0,.56,-.1,.18,.18,.02,METAL)
	for z: float in [-.12,.12]:_box(0,.24,z,.25,.42,.016,DARK)
	_box(.3,.14,.02,.34,.26,.24,"8a5a42",.3)


func _depot() -> void:
	_at(-.36,1.96)
	_props.put("extinguisher",_out.frame,Vector3.ZERO,PI)
	_at(.0,.72)
	_mark("ammo_pallet",Vector3(.94,1.0,1.4))
	_solid(0,.5,0,.94,1.,1.4)
	for x: float in [-.38,0.,.38]:_box(x,.05,0,.09,.1,1.4,"8a6b45")
	for k in 7:_box(0,.115,-.62+k*.207,.94,.024,.13,"a07d52")
	for j in 3:
		for i in 2:
			_model("ammo",Vector3(0,.128+j*.29,(i-.5)*.65),_rng.randf_range(-.02,.02),Vector3(1.,.96,1.12))
	_box(0,.69,-.608,.58,.14,.025,"514934")
	_sign("탄약 보관",Vector3(0,.69,-.624),PI,.002,"ffe3a1")
	_at(-.52,1.68)
	for i in 3:_box(-.05+(i%2)*.06,.07+i*.13,0,.34,.13,.5,"a3946c" if i%2 else "94865f",_rng.randf_range(-.08,.08))
	_at(.0,-.1)
	for k in 6:_box(-.5+k*.2,.012,0,.11,.01,.05,"d5a93d",.6)


func _rescue() -> void:
	_at(.0,.72)
	_mark("stretcher",Vector3(.62,.8,1.7))
	_solid(0,.38,0,.62,.76,1.66)
	for z: float in [-.6,.6]:
		for x: float in [-.24,.24]:_box(x,.06,z,.05,.11,.11,DARK)
		_box(0,.36,z,.03,.56,.03,METAL,.0)
		_box(0,.14,z,.5,.03,.03,METAL)
	for x: float in [-.29,.29]:_box(x,.66,0,.03,.035,1.66,METAL)
	_box(0,.7,0,.54,.08,1.6,"c8562f")
	_box(0,.76,-.58,.44,.07,.32,WHITE)
	for z: float in [-.15,.35]:
		_box(0,.75,z,.56,.014,.06,DARK)
		_box(.05,.762,z,.09,.018,.075,METAL)
	_at(-.5,1.76)
	_props.put("extinguisher",_out.frame,Vector3(.55*_side,0,0),PI)
	for i in 2:
		_round(i*.24,.36,0,.09,.7,"4f9a7c")
		_round(i*.24,.75,0,.04,.09,METAL)
	_at(-.5,-.16)
	_box(0,.012,0,.6,.012,.1,"d9b44a")


func _workshop(vehicle: bool, pane: bool) -> void:
	_at(.0,.72)
	if vehicle:
		_mark("engine_stand",Vector3(.86,1.05,1.2))
		_solid(0,.5,0,.86,1.,1.2)
		for x: float in [-.36,.36]:_box(x,.06,0,.07,.08,1.2,"a63b2b")
		_box(0,.4,-.5,.09,.72,.09,"a63b2b")
		_box(0,.68,.02,.5,.42,.74,"6f7777")
		_box(0,.93,.02,.34,.1,.7,"8b2f26")
		for i in 4:
			_box(-.29,.72,-.24+i*.17,.1,.09,.09,"8a6a4c")
			_box(.1,1.0,-.24+i*.17,.05,.06,.05,DARK)
		_round(0,.62,.46,.14,.06,"494f50")
		_box(0,.05,0,.6,.03,.6,"2c2a26")
	else:
		_mark("lathe",Vector3(.8,1.1,1.5))
		_solid(0,.5,0,.76,1.,1.46)
		for z: float in [-.5,.5]:_box(0,.32,z,.56,.62,.4,"5a716a")
		_box(0,.68,0,.66,.08,1.46,"4b5f59")
		for x: float in [-.1,.1]:_box(x,.735,.1,.05,.03,1.1,"aab1b0")
		_box(0,.9,-.5,.48,.38,.42,"6f8a81")
		for k in 2:_box(0,.92,-.25+k*.004,.24 if k==0 else .15,.15 if k==0 else .24,.09,METAL)
		_box(0,.92,.02,.045,.045,.5,"c3c8c6")
		_box(0,.84,.16,.36,.12,.18,"5a716a")
		_box(0,.88,.52,.16,.2,.22,"6f8a81")
		_box(-.26,.95,-.5,.02,.14,.2,"d6d2c0")
		for i in 3:_box(-.275,.95,-.56+i*.06,.02,.035,.035,["b3392b","4b8a5e","d5a93d"][i])
		for i in 6:_box(_rng.randf_range(-.4,.4),.012,_rng.randf_range(-.6,.6),.06,.008,.02,"b9bdb8",_rng.randf()*TAU)
	if not pane:
		_at(.55,1.86)
		_mark("drums",Vector3(.95,.86,.5))
		_solid(0,.42,0,.9,.84,.46)
		for i in 2:
			var tint: String="37617f" if i==0 else "a8482f"
			var x := -.23+i*.46
			_round(x,.42,0,.21,.82,tint)
			for y: float in [.28,.56,.82]:_round(x,y,0,.218,.022,METAL)
			_round(x+.07,.838,.05,.03,.016,DARK)
	# 안전 통로 선
	_at(-.6,.5)
	_box(0,.01,0,.06,.01,3.0,"cfa93a")


# 서 있는 벽에만 걸어 철거한 가벽의 액자나 시계가 공중에 남지 않게 한다.
func adorn(role: String, outer: bool, front: bool, plate: bool) -> void:
	var story: String=_look.story
	var home: bool=role=="home"
	if outer:
		if home and story!="looted":
			_at(2.158,.62)
			_box(0,.93,0,.018,.3,.4,_look.wood)
			_box(-.011,.93,0,.006,.25,.35,"d8d4c4")
			_box(-.015,.93+(.02 if story=="family" else 0.),0,.004,.16,.24,"8fa4a8" if _slot%2 else "b98a68")
			_box(0,.98,.44,.014,.24,.18,WHITE)
			_box(-.009,1.07,.44,.004,.06,.18,"b5443a")
			for k in 3:_box(-.009,.95-k*.04,.44,.004,.012,.14,"8d8f88")
			if story=="family":
				for k in 3:_box(-.004,.72,-.2+k*.24,.008,.15,.19,["f3e6a8","d9ecf0","f3d5cc"][k],.0)
		elif home:
			_at(2.158,.7)
			_box(0,.8,0,.018,.3,.4,_look.wood)
			_box(-.01,.8,0,.004,.22,.32,"57514a")
		elif role in ["office","police","station","med","rescue"]:
			_at(2.158,1.78)
			_box(0,.86,0,.02,.44,.62,_look.wood)
			_box(-.011,.86,0,.006,.39,.57,"b7a27a" if role!="station" else "2c3e46")
			for k in 5:_box(-.016,.93-.14*(k%2),-.2+k*.1,.004,.11,.08,[WHITE,"e6cf6a","d99a8c",WHITE,"b9d3d8"][k])
		elif role in ["barracks","arms"]:
			_at(2.158,1.78)
			_box(0,.92,0,.016,.24,.5,"e6e2cf")
			_box(-.009,1.0,0,.004,.035,.42,"a8392e")
			for k in 3:_box(-.009,.94-k*.05,0,.004,.014,.4,"5d625a")
	if front:
		_at(-.66,2.23)
		_box(0,.6,0,.05,1.21,.18,_look.wood if home else METAL)
		_box(.36,.86,-.074,.075,.11,.012,WHITE)
		_box(.36,.86,-.082,.03,.045,.006,"c9ccc4")
	if not home or not plate:return
	# 호수판. 앞벽이 없는 방은 복도에서 보이는 옆벽 끝에 단다.
	if front:
		_at(-.3,2.23)
		_box(0,.92,.075,.4,.17,.014,"2f4a45")
		_box(0,.92,.083,.38,.15,.004,"e9e5d6")
		_sign("%d호"%_look.number,Vector3(0,.92,.089),0.,.0026,"26332f")
		_box(-.13,.7,.075,.07,.13,.016,"3a4043")
		_box(-.13,.72,.085,.03,.03,.006,"d9b44a")
	elif outer:
		_at(2.17,1.72)
		_box(-.006,1.0,0,.014,.17,.4,"e9e5d6")
		_sign("%d호"%_look.number,Vector3(-.018,1.0,0),-PI*.5,.0026,"26332f")


# 옆방으로 난 문. 통로 폭은 0.95 m이고 문짝은 옆방 벽에 붙여 연다.
func doorway(leaf: bool) -> void:
	var trim: String=_look.wood if leaf else METAL
	_at(2.24,-.925)
	for z: float in [-.497,.497]:_box(0,.6,z,.175,1.21,.045,trim)
	_box(0,.013,0,.17,.018,.95,trim)
	if not leaf:return
	_box(.105,.58,.935,.032,1.14,.84,_look.grain)
	_box(.124,.62,.935,.006,.8,.6,trim)
	_box(.135,.86,.62,.03,.024,.1,METAL)


# 위에서 내려다봐도 읽히도록 방 입구 바닥에 호수를 적은 매트를 깐다.
func doormat(at: Vector2) -> void:
	_at(at.x,at.y)
	_box(0,.014,0,.76,.022,.32,"3b4a45")
	_box(0,.018,0,.7,.022,.26,"55665f")
	var text := Transform3D(Basis(Vector3.RIGHT,-PI*.5),Vector3(0,.036,0))
	_out.frame=_out.frame*text
	_sign("%d호"%_look.number,Vector3.ZERO,0.,.0042,"efe6c8")


func rest() -> void:
	_out.frame=Transform3D.IDENTITY


# plus와 minus는 [색, 무늬]다. 두꺼운 쪽이 아니라 얇은 축의 + 면과 - 면에 붙는다.
func panel(p: Vector2, size: Vector2, plus: Array, minus: Array, wear: int) -> void:
	var height: float=_ground.call(p)
	var pose := Transform3D(Basis.from_scale(Vector3(size.x,TALL+.04,size.y)),Vector3(p.x,height+TALL*.5-.02,p.y))
	var near: Color=Color(plus[0] as String).srgb_to_linear()
	var far: Color=Color(minus[0] as String).srgb_to_linear()
	far.a=float(int(plus[1])+int(minus[1])*16+wear*256)
	_panels.append([pose,near,far])


func finish() -> void:
	_props.finish(_out)
	if _panels.is_empty():return
	if not _plank:
		_plank=BoxMesh.new()
		var skin := ShaderMaterial.new()
		skin.shader=WALL
		_plank.material=skin
	var batch := MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.use_custom_data=true
	batch.mesh=_plank
	batch.instance_count=_panels.size()
	for i in _panels.size():
		batch.set_instance_transform(i,_panels[i][0])
		batch.set_instance_color(i,_panels[i][1])
		batch.set_instance_custom_data(i,_panels[i][2])
	_panels.clear()
	var visual := MultiMeshInstance3D.new()
	visual.multimesh=batch
	_out.add_child(visual)
