extends RefCounted
## 도면은 방장·동행자·렌더러가 공유한다. 지상 현관의 좌표계에서만 계산한다.
const SITES := {0:"garage", 1:"shelter", 5:"morgue", 7:"metro", 10:"morgue", 11:"shelter"}
const NAMES := {"garage":"지하주차장 · 기계실","pantry":"식자재 창고","morgue":"영안실",
	"bunker":"방호 벙커","metro":"지하철역 · 연결 통로","shelter":"민방위 대피소","vault":"지하 금고"}
const SHOP := "1068984857_39687"
const DEPTH := 3.24
var kind := ""
var area := Rect2()
var bottom := 0.0
var lip := 0.0
var ladder := Vector2.INF
var opening := Rect2()


static func is_branch(label:String) -> bool:
	if "은행" not in label:return false
	for other in ["연립","합숙소","아파트","365","ATM","나무"]:
		if other in label:return false
	return true


func select_kind(room) -> String:
	var d: Dictionary=room.entry
	if d.id==SHOP or "식당" in str(room.house.get("label","")):return "pantry"
	if is_branch(str(room.house.get("label",""))):return "vault"
	if d.role=="barracks":return "bunker"
	return SITES.get(int(d.get("site",-1)),"")


func plan(room, hall) -> void:
	var use := select_kind(room)
	if use.is_empty():return
	# 경사지의 큰 병원도 계단 입구의 지면 높이를 기준으로 내려간다.
	var fixed:bool=hall.count>1
	for z in [-4.5,-6.9,-9.5,-12.,-15.,-17.5]:
		for start in [3.1,0.,-2.8,6.,9.,-6.]:
			for sign_x in [1.,-1.]:
				var foot:Vector2=hall.foot if fixed else Vector2(start*sign_x,z)
				var side:float=hall.direction if fixed else sign_x
				var top:Vector2=foot+Vector2(side*hall.RUN,0)
				var rect:=Rect2(foot,Vector2.ZERO).expand(top).grow_individual(1.54,2.82,1.54,2.82)
				if not room.fits(rect):
					if fixed:return
					continue
				lip=room.height_at(top)
				bottom=lip-DEPTH
				var falls:=false
				for pt in [foot,rect.position,rect.end,Vector2(rect.end.x,rect.position.y),Vector2(rect.position.x,rect.end.y)]:
					if room.height_at(pt)<bottom+2.23:falls=true
				if falls:
					if fixed:return
					continue
				kind=use
				area=rect
				if not fixed:
					hall.foot=foot
					hall.direction=side
					hall.y0=lip
					hall.box=Rect2(foot,Vector2.ZERO).expand(top).grow_individual(0,hall.HALF,0,hall.HALF)
				# 바닥은 건물 외곽·중정 안에 두고 천장 여유가 없는 방향으로 확장하지 않는다.
				for j in (76 if use=="garage" else 38):
					var k:=j%4
					var next:=area.grow_individual(1. if k==0 else 0.,1. if k==1 else 0.,1. if k==2 else 0.,1. if k==3 else 0.)
					if next.size.x>(40. if use=="garage" else 31.) or next.size.y>18. or not room.fits(next):continue
					var clear:=true
					for pt in [next.position,next.end,Vector2(next.end.x,next.position.y),Vector2(next.position.x,next.end.y)]:
						if room.height_at(pt)<bottom+2.23:clear=false
					if clear:area=next
				if use=="bunker":
					ladder=Vector2(-3.6,-4.4)
					opening=Rect2(ladder-Vector2(.59,.59),Vector2(1.18,1.18))
				return


func on_flight(hall, p:Vector2, y:float) -> bool:
	if kind.is_empty():return false
	if hall.box.grow(.04).has_point(p):
		var t:=clampf((p.x-hall.foot.x)*hall.direction/hall.RUN,0.,1.)
		return y < bottom+t*DEPTH+1.45
	return area.grow(.2).has_point(p) and y < lip-1.4


func near_ladder(pt:Vector3) -> bool:
	return ladder.is_finite() and Vector2(pt.x,pt.z).distance_to(ladder+Vector2.DOWN*1.02)<.88 and absf(pt.y-clampf(pt.y,bottom,lip))<.35
