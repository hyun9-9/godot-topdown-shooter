extends RefCounted
## 보행·차량 두 도로 그래프에 함께 있는 교외 길목. 통행로 바깥에 보급함을 놓는다.
const Fixtures:=preload("res://src/baegun/fixtures.gd")
const STOPS:=[
	["솔고개",Vector2(1090.90,1175.90),.307,"parts"],
	["북안 농장",Vector2(6263.90,1768.90),-.331,"food"],
	["덕산 쉼터",Vector2(9797.70,1223.60),-2.782,"water"],
	["동재 구조소",Vector2(17773.,4347.60),2.245,"bandage"],
	["나루 정비소",Vector2(18655.70,9502.10),-2.778,"parts"],
	["동남 농장",Vector2(18087.80,18418.50),2.181,"food"],
	["버드내",Vector2(12407.,18364.90),1.480,"water"],
	["남산 구조소",Vector2(9314.60,15932.80),-2.633,"bandage"],
	["서해 정비소",Vector2(1084.10,17940.30),-.365,"parts"],
	["서안 농장",Vector2(1701.70,11809.30),2.820,"food"],
	["하진 쉼터",Vector2(5542.90,9554.90),2.561,"water"],
	["동부 구조소",Vector2(13908.40,6274.20),1.616,"bandage"]]
const NAMES:={"food":"식량","water":"식수","parts":"부품","bandage":"붕대"}
var s
var used:={}
var active:={}
var _next:=0.


func point(i:int) -> Vector2:
	return STOPS[i][1]+Vector2.DOWN.rotated(STOPS[i][2])*3.6


func local(i:int) -> Vector3:
	return s.citylife.front.local(point(i))


func nearest(actor,reach:=7.) -> int:
	for i in STOPS.size():
		if (s.city_at(actor)-s.scene.ORIGIN).distance_squared_to(point(i))>reach*reach:continue
		var here:=local(i)
		if absf(actor.position.y-here.y)<1.9 and s._visible(actor,here+Vector3.UP*.9):return i
	return -1


func advance(delta:float) -> void:
	_next-=delta
	if _next>0:return
	_next=.3
	for i in STOPS.size():
		var here:=local(i)
		if s.hero.position.distance_squared_to(here)>10000:
			if active.has(i):
				active[i].queue_free()
				active.erase(i)
			continue
		if not active.has(i):
			var f:=Fixtures.new()
			s.walk.add_child(f)
			f.rotation.y=-STOPS[i][2]+PI
			active[i]=f
			f.detail(0,.10,0,2.5,.28,1.55,"79756a")
			for side in [-1.,1.]:
				f.detail(side,1.23,-.48,.12,2.55,.12,"374845")
				f.detail(side,1.38,-.48,.14,.28,.14,"efaf44")
			f.detail(0,2.42,-.48,2.38,.52,.14,"225d57")
			f.detail(0,2.72,0,2.64,.11,1.64,"836657")
			f.detail(0,.55,.02,1.68,.67,.91,"786038")
			for x in [-.65,.65]:f.detail(x,.56,.02,.085,.69,.94,"3c4142")
			f.detail(0,.92,0,1.8,.095,1.01,"997748")
			var models:=preload("res://src/baegun/props.gd").new()
			var cargo:String={"parts":"crate","food":"basket","bandage":"medic","water":"water"}[STOPS[i][3]]
			models.put(cargo,Transform3D.IDENTITY,Vector3(-.38,.971,0),.1)
			models.put("water" if cargo!="water" else "crate",Transform3D.IDENTITY,Vector3(.38,.971,0),-.08)
			for side in [-1.,1.]:
				models.put("cone",Transform3D.IDENTITY,Vector3(1.39*side,0,.69),0.)
			models.finish(f,95.)
			f.finish()
			var label:=Label3D.new()
			label.text=STOPS[i][0]
			label.position=Vector3(0,2.42,-.39)
			label.pixel_size=.009
			label.font_size=36
			f.add_child(label)
		active[i].position=here


func refill(i:int) -> int:
	return maxi(0,ceili(used.get(i,-1.)-s.community.clock))


func take(actor,life:Dictionary) -> String:
	var i:=nearest(actor)
	if i<0:return "보급함에 가까이 다가가기"
	if refill(i)>0:return "다음 보급까지 %d초"%refill(i)
	var item:String=STOPS[i][3]
	if life[item]>=98:return "보관 공간 부족"
	used[i]=s.community.clock+540.
	life[item]+=2
	s.field.sound.play(&"field/kit",actor.position)
	return STOPS[i][0]+"   ·   "+NAMES[item]+" 2개 확보"


static func valid(d:Variant) -> bool:
	if not d is Dictionary:return false
	for i in d:
		if not i is int or i<0 or i>=STOPS.size() or not d[i] is float or not is_finite(d[i]) or d[i]<0:return false
	return true
