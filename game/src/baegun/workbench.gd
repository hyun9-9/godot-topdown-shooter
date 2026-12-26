extends RefCounted
## 생활 도구와 밭의 시각화. 수확량과 성장도는 provisions의 공용 기록만 사용한다.
const Fixtures:=preload("res://src/baegun/fixtures.gd")
const Inventory:=preload("res://src/neighborhood/inventory.gd")
const OPS:=["make_splint","make_pack","make_gloves","make_pipe","make_belt","make_medkit","make_basic_shirt","make_basic_pants","make_basic_boots",
	"make_knife","make_basic_gloves","make_uniform_jacket","make_cargo_trousers","make_boots","make_pouches","make_field_dressing"]
const PRICES:={"splint":1,"pack":4,"gloves":2,"pipe":2,"belt":2,"medkit":3,"basic_shirt":2,"basic_pants":2,"basic_boots":2,
	"knife":2,"basic_gloves":1,"uniform_jacket":3,"cargo_trousers":3,"boots":3,"pouches":2,"field_dressing":1}
## 입은 옷과 장착한 무기는 재료 목록에서 제외한다.
const SALVAGE:={
	"knife":{"sites":["industrial","parts","arms","tools","barracks"],"items":["pipe","work_rag"]},
	"basic_gloves":{"sites":["home","store","barracks"],"items":["work_rag"]},
	"uniform_jacket":{"sites":["barracks","store"],"items":["basic_shirt","work_rag"]},
	"cargo_trousers":{"sites":["barracks","store"],"items":["basic_pants","work_rag"]},
	"boots":{"sites":["barracks","tools","parts"],"items":["basic_boots","thick_socks"]},
	"pouches":{"sites":["arms","barracks","industrial"],"items":["belt","field_wire"]},
	"field_dressing":{"sites":["med","rescue","barracks"],"items":["gauze","surgical_tape"]},
}
var s
var _beds:={}
var _clock:=0.


func options(indoor,actor) -> Dictionary:
	var result:={}
	if not is_instance_valid(indoor) or indoor.is_roof():return result
	var pos:Vector3=indoor.to_local(actor.position)
	if not indoor.inside(Vector2(pos.x,pos.z)):return result
	for k in PRICES:
		if k in SALVAGE:
			if indoor.entry.role in SALVAGE[k].sites:
				var bill:=PackedStringArray(["부품 %d"%PRICES[k]])
				for item in SALVAGE[k].items:bill.append(Inventory.LABELS[item])
				result["make_"+k]="%s  ·  %s"%[Inventory.LABELS[k]," + ".join(bill)]
			continue
		if k=="medkit" and not indoor.entry.role in ["med","rescue"]:continue
		if k in ["pipe","gloves","belt"] and not indoor.entry.role in ["industrial","parts","arms","tools","barracks"]:continue
		if k in ["pack","basic_shirt","basic_pants","basic_boots"] and not indoor.entry.role in ["store","home","barracks"]:continue
		result["make_"+k]="%s 제작   ·   부품 %d%s"%[Inventory.LABELS[k],PRICES[k],"  붕대 2" if k=="medkit" else ""]
	return result


func make(cmd:String,indoor,actor,stock) -> String:
	if not options(indoor,actor).has(cmd):return "작업에 맞는 실내가 필요하다"
	var id:=cmd.trim_prefix("make_")
	if stock.life.parts<PRICES[id] or (id=="medkit" and stock.life.bandage<2):return "재료 부족"
	var error:=assemble(id,stock)
	if error!="":return error
	stock.life.parts-=PRICES[id]
	if id=="medkit":stock.life.bandage-=2
	s.field.sound.play(&"field/tools",actor.position)
	actor.disturbance.emit(actor.position,10.)
	return Inventory.LABELS[id]+" 제작 완료"


## 완성품까지 넣어 본 뒤에만 가방을 바꾼다. 재료를 빼서 생기는 공간도 활용한다.
static func assemble(id:String,stock) -> String:
	var available:Dictionary=stock.spare()
	var gear=stock.gear
	var next:Dictionary=gear.bag.duplicate()
	var grams:int=gear._grams()+Inventory.GRAMS[id]
	for item in SALVAGE.get(id,{}).get("items",[]):
		if not available.has(item):return Inventory.LABELS[item]+" 여분 필요"
		next[item]-=1
		if next[item]==0:next.erase(item)
		grams-=Inventory.GRAMS[item]
	if grams>gear._limit(gear.worn):return "가방 무게 초과"
	next[id]=next.get(id,0)+1
	gear.bag=next
	return ""


func update(delta:float,plots:Dictionary) -> void:
	_clock-=delta
	if _clock>0:return
	_clock=.35
	var wanted:={}
	var base:Vector2=s.walk.origin-s.scene.ORIGIN
	for id in plots:
		var bed:Dictionary=plots[id]
		var pos:Vector3=bed.at-Vector3(base.x,0,base.y)
		if s.hero.position.distance_squared_to(pos)>60.*60.:continue
		if bed.roof and (not is_instance_valid(s.current) or not s.current.is_roof() or absf(s.hero.position.y-pos.y)>2.):continue
		wanted[id]=true
		var state:=[bed.at,bed.crop,roundi(6.*bed.grown),bed.moist>.12,bed.vigor>.4]
		if not _beds.has(id) or state!=_beds[id].state:
			if _beds.has(id):_beds[id].f.queue_free()
			var f:=plant(state,bed.roof)
			s.walk.add_child(f)
			_beds[id]={"state":state,"f":f}
		_beds[id].f.position=pos
	for id in _beds.keys():
		if wanted.has(id):continue
		_beds[id].f.queue_free()
		_beds.erase(id)


func plant(state:Array,roof:bool) -> Node3D:
	var f:=Fixtures.new()
	var damp:bool=state[3]
	var soil:="50382b" if damp else "805438"
	f.detail(0,.03,0,1.45,.15,1.15,soil)
	if roof:
		for side in [-1.,1.]:
			f.detail(.73*side,.1,0,.072,.19,1.23,"99654a")
			f.detail(0,.1,.58*side,1.45,.19,.06,"aa7955")
	var scale:float=.07+state[2]*.029
	var color:String={"lettuce":"829f42","bean":"427047","potato":"56854c"}.get(state[1],"776448")
	if not state[4]:color="ad8e3e"
	for j in 3:
		var z:float=(j-1)*.36
		f.detail(0,.124,z,1.39,.056,.24,soil)
		if state[1]=="":continue
		for i in 4:
			var x:float=(i-1.5)*.33
			var h:=scale*(1.8 if state[1]=="bean" else .86)
			f.detail(x,.15+h*.5,z,.034,h,.034,"719343")
			for k in 4:
				var angle:=k*PI*.5+j*.19+i*.7
				var dir:=Vector3(sin(angle),0,cos(angle))
				f.frame=Transform3D(Basis(Vector3.UP,angle)*Basis(Vector3.RIGHT,-.47),Vector3(x,.15+h,z)+dir*scale*.33)
				f.detail(0,0,0,scale*.49,.045,scale*.74,color if k%2==0 else Color(color).lightened(.115).to_html(false))
			f.frame=Transform3D.IDENTITY
	f.finish()
	return f
