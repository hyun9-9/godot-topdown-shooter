extends RefCounted
## 지도와 거리, 차량이 같은 구간 표를 읽는다. 교차로는 도심을 기준으로 -5..5다.
const STYLES := ["시장 골목","공업 순환로","십자 병원가","안뜰 식당가","행정 대로","마을길","약재 골목","섬유 도매로","정비 순환로","화물 진입로"]
const BRIDGES := ["솔내교","금강대교","남천교","도원교","백운대교"]
const RIVER_WIDTH := 42.0
const STEP := 48.0

## 외곽 교차로마다 중심에 가까워지는 간선이 한 개 이상 남는다.
## 가로는 왼쪽 끝, 세로는 위쪽 끝의 좌표를 넘긴다.
static func drive(city:int, x:int, z:int, vertical:bool) -> bool:
	if x < -5 or z < -5 or x > 5 or z > 5 or (z==5 if vertical else x==5):
		return false
	if (x==0 if vertical else z==0): return true
	if not vertical and x in [-1,0] and absi(z)==1: return true
	var u:=x+int(not vertical and x>=0)
	var v:=z+int(vertical and z>=0)
	var horizontal_first:=false
	var ring:=maxi(absi(u),absi(v))
	match city:
		0: horizontal_first=absi(v)%2==1
		1: horizontal_first=absi(u)>absi(v)
		2: horizontal_first=absi(u)<absi(v)
		3: horizontal_first=(u+v)%2==0
		4: horizontal_first=absi(u)%2==0
		5: horizontal_first=(u*v>0)==(ring<=3)
		6: horizontal_first=(u>0)==(absi(v)%2==0)
		7: horizontal_first=(absi(u)+absi(v))%3!=0
		8: horizontal_first=absi(u)>=absi(v)
		9: horizontal_first=v<0
	if vertical!=horizontal_first: return true
	# 외곽 순환로와 평행 진입로는 각 도시의 용도에 맞춘다.
	var cross:=absi(x if vertical else z)
	match city:
		0: return ring==5 or (vertical and cross==2)
		1: return cross in [2,4]
		2: return cross==3 or ring<3
		3: return cross in [1,4]
		4: return ring<=3 or cross==5
		5: return ring==4 and u*v<0
		6: return cross==2 or (ring==5 and v<0)
		7: return not vertical or cross==3
		8: return cross in [1,3,5]
		_: return cross==4 or (vertical and v>0 and u%2==0)

static func grid(city:int) -> Array:
	var roads:=[]
	for x in range(-5,6):
		for z in range(-5,6):
			for upright in [false,true]:
				if drive(city,x,z,upright): roads.append([x,z,int(upright)])
	return roads

## 지면 셰이더의 R은 가로, G는 세로 도로다.
static func street_texture() -> ImageTexture:
	var pixels:=Image.create(11,110,false,Image.FORMAT_RG8)
	for i in 10:
		for x in range(-5,6):
			for z in range(-5,6):
				pixels.set_pixel(x+5,i*11+z+5,Color(float(drive(i,x,z,false)),float(drive(i,x,z,true)),0))
	return ImageTexture.create_from_image(pixels)

static func bridge_x(i:int) -> float:
	return 696.0+816.0*i

static func crossing(x:float) -> int:
	return clampi(roundi((x-696)/816.0),0,4)

## 다리 양 옆은 직선 구간. 강폭과 중심선은 지면과 충돌, 지도에서 공유한다.
static func knot(x:float) -> float:
	var center:=bridge_x(crossing(x))
	if absf(x-center)<=STEP: x=center
	return roundf(882+sin(x*.0067+.7)*62+sin(x*.014-1.6)*23+cos(x*.027)*9)

static func river(x:float) -> float:
	var left:=floorf((x-24)/STEP)*STEP+24
	return lerpf(knot(left),knot(left+STEP),(x-left)/STEP)

static func banks() -> Array:
	var line:=[]
	for i in range(5,92):
		var x:=clampf(24+i*STEP,281,4377)
		line.append([x,river(x)])
	return line

static func on_water(p:Vector2, margin:=0.0) -> bool:
	return p.x>=281 and absf(p.y-river(p.x)) < RIVER_WIDTH*.5+margin and absf(p.x-bridge_x(crossing(p.x)))>4.83-margin

## 이전 지형의 강 한복판에 저장했던 인물과 차량은 해당 교량의 가까운 쪽 접속로로 옮긴다.
static func dry(p:Vector2, margin:float) -> Vector2:
	if not on_water(p,margin): return p
	var x:=bridge_x(crossing(p.x))
	return Vector2(x,river(x)+(36.0 if p.y>=river(p.x) else -36.0))

## 다섯 교량의 북쪽 입구 사이를 잇는 강변도로. 바깥쪽에 둔치를 남긴다.
static func riverside(x:float)->float:
	return 808.0+(river(x)-882.0)*.67

static func riverside_path()->Array:
	var points:=[]
	for p in banks():
		if p[0]>=bridge_x(0) and p[0]<=bridge_x(4):
			points.append([p[0],riverside(p[0])])
	return points
