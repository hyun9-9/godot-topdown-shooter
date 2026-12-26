extends RefCounted
## 조리한 음식은 해당 주방에 남는다. 재료와 식사는 서버에서 따로 판정한다.
const Region:=preload("res://src/world/region.gd")
const FRESH:=480.0
const COOK:=6.0

static func address(at:Vector3)->int:
	if absf(at.y)>.45 or not Region.indoor(at):return -1
	var h:=Region.closest(Vector2(at.x,at.z))
	return h.id if h.kind in [0,8] else -1

static func pot(d,id:int)->Dictionary:
	var entry:Dictionary=d.pots.get(id,{})
	if not entry.is_empty() and d.clock>=entry.ready+FRESH:
		return {}
	return entry

static func menu(d,at:Vector3)->Dictionary:
	var id:=address(at)
	if id<0:return {}
	var serving:=pot(d,id)
	if serving.is_empty():return {"cook":"수프 2인분 만들기    식량 1 · 물 1"}
	if d.clock<serving.ready:return {"wait":"수프가 끓는 중   %d초"%ceili(serving.ready-d.clock)}
	return {"serve":"수프 먹기   %d인분 · %d분 이내"%[serving.count,ceili((serving.ready+FRESH-d.clock)/60.0)]}

static func act(d,life:Dictionary,at:Vector3,action:String)->String:
	var id:=address(at)
	if id<0:return "주택이나 식당 1층에서 조리할 수 있다."
	var serving:=pot(d,id)
	if action=="cook":
		if not serving.is_empty():return "냄비가 가득 찼다."
		if life.food<1 or life.water<1:return "식량과 물이 하나씩 필요하다."
		life.food-=1
		life.water-=1
		d.pots[id]={"count":2,"ready":d.clock+COOK}
		return "수프를 끓인다."
	if action!="serve" or serving.is_empty():return "남은 수프가 없다."
	if serving.ready>d.clock:return "아직 끓는 중이다."
	if life.hunger<.05 and life.thirst<.05 and life.warmth>.95:return "지금은 배가 부르다."
	life.hunger=maxf(0,life.hunger-.52)
	life.thirst=maxf(0,life.thirst-.4)
	life.warmth=minf(1,life.warmth+.32)
	serving.count-=1
	if not serving.count:d.pots.erase(id)
	return "따뜻한 수프 한 그릇을 먹었다."

static func valid(data:Variant)->bool:
	if not data is Dictionary or data.size()>Region.COUNT:return false
	for id in data:
		if not id is int or id<0 or id>=Region.COUNT:return false
		var h:=Region.lookup(id)
		var p:Variant=data[id]
		if h.is_empty() or h.kind not in [0,8] or not p is Dictionary:return false
		if not p.get("ready") is float or not is_finite(p.ready) or p.ready<0:return false
		if not p.get("count") is int or p.count not in [1,2]:return false
	return true
