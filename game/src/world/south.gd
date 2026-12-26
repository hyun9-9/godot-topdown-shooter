extends RefCounted
## 남부 3개 길과 15개 마을. 길 중심은 24m마다 표본을 잡아 바닥, 지도, 물리와 지번에 함께 사용한다.
const START:=4100
const WIDTH:=170
const VILLAGES:=["솔밭리","금곡리","들꽃리","새말리","백석리","갈대포","은천리","물안리","청림리","느티골","서봉재","달고개","다래재","잣나무골","해오름재"]
const JOBS:=[1,5,3,8,6,0,2,7,4,9,5,6,3,0,9]
const RADIUS:=[7,4,6,8,5,3,5,8,4,6,4,3,5,3,6]
const BASE:=[2010.0,2538.0,3162.0]

static func knot(row:int,x:float)->float:
	return BASE[row]+sin(x*.004+row*2.9)*(62+row*18)+sin(x*.0091+row*1.3)*(12+row*3)

static func lane(row:int,x:float)->float:
	var left:=floorf(x/24.0)*24.0
	return lerpf(knot(row,left),knot(row,left+24),(x-left)/24)

static func district(p:Vector2)->int:
	var r:=0 if p.y<2274 else (1 if p.y<2850 else 2)
	return r*5+clampi(roundi((p.x-696)/816.0),0,4)

static func lookup(code:int)->Dictionary:
	if code<START or (code-START)%4 not in [0,2]: return {}
	var pair:=(code-START)/4
	var row:=pair/WIDTH
	var i:=pair%WIDTH
	if row>=3:return {}
	var x:=300.0+24*i
	var village:=row*5+i/34
	var offset:=i%34-16
	# 남북 간선과 교차하는 두 필지는 차로와 표지를 위해 남긴다.
	if offset in [0,1]:return {}
	var distance:=absi(offset) if offset<0 else offset-1
	var roll:=absi(hash(Vector2i(code,739)))
	var hamlet:bool=distance<=RADIUS[village]
	if not hamlet and roll%9!=0: return {}
	if distance>1 and hamlet and roll%5==0:return {}
	var kind:=0
	if distance==1:
		kind=([JOBS[village],1,4,2] if row!=2 else [JOBS[village],3,9,0])[int(offset>0)*2+int(code%4==2)]
	elif hamlet:
		kind=[0,0,0,8,JOBS[village],7,5,6,9][roll%9]
	elif row==0: kind=1
	var z:=lane(row,x)+(1 if code%4==0 else -1)*(17.0+roll%6)
	return {"id":code,"at":Vector2(x,z),"kind":kind,"city":5+village%5,"village":village,"variant":roll%4}

static func around(p:Vector2,radius:float)->Array:
	var result:=[]
	var row:=district(p)/5
	if absf(p.y-BASE[row])>120+radius+22:return result
	for i in range(maxi(0,ceili((p.x-radius-300)/24)),mini(WIDTH,floori((p.x+radius-300)/24)+1)):
		for s:int in [0,2]:
			var h:=lookup(START+(row*WIDTH+i)*4+s)
			if not h.is_empty() and absf(h.at.y-p.y)<=radius: result.append(h)
	return result

static func paths()->Array:
	var tracks:=[]
	for row in 3:
		var line:=[]
		for i in range(11,184):
			var x:=clampf(i*24,281,4377)
			line.append([x,lane(row,x)])
		tracks.append(line)
	return tracks

static func draw_block(road:Node3D,root:Node3D,coord:Vector2,rng:RandomNumberGenerator,tint:Color)->Array:
	var mid:=coord+Vector2(24,24)
	var row:=district(mid)/5
	var houses:=around(mid,47)
	var here:=[]
	for h:Dictionary in houses:
		if Rect2(coord,Vector2(48,48)).has_point(h.at):
			here.append(h)
	var xroad:=696.0+(district(mid)%5)*816.0
	var field:=row==0 and absf(mid.y-lane(row,mid.x))>59 and absf(mid.x-xroad)>30
	if field:
		for i in 10:
			road._paint(road._mesh,Vector3(2.5+4.8*i,.09,24),Vector3(2.4,.18,43),Color("929148") if i%2 else Color("808749"))
	for i in (5 if field else 26):
		var p:=coord+Vector2(rng.randf_range(2,46),rng.randf_range(2,46))
		if p.x<282 or p.x>4376 or p.y>3486:continue
		if absf(p.x-xroad)<9 or absf(p.y-lane(row,p.x))<9:continue
		var near:=false
		for h in houses:
			if absf(p.x-h.at.x)<9.4 and absf(p.y-h.at.y)<10:near=true
		if near:continue
		var at:=p-coord
		if row==2 and i%7==0 and absf(mid.y-lane(row,mid.x))>58 and absf(p.x-xroad)>16:
			var high:=rng.randf_range(2.0,5.0)
			road._paint(road._leaf,Vector3(at.x,0,at.y),Vector3(9,high*2,8),Color("6b716b"))
			road._solid(root,Vector3(at.x,high*.33,at.y),Vector3(6,high*.65,5.6),&"gravel")
		elif not field:
			road._tree(root,at.x,at.y,rng.randf_range(1.1,2.5),tint)
	var finish:=preload("res://src/audio/surface.gd")
	var offset:float=4.75 if is_equal_approx(coord.x,xroad) else (-4.75 if is_equal_approx(coord.x+48,xroad) else 0.0)
	if absf(mid.y-lane(row,mid.x))>45:
		finish.finish(root,Vector3(24+offset*.5,.021,24),Vector2(48-absf(offset),48),&"grass" if row<2 else &"gravel")
	return here
