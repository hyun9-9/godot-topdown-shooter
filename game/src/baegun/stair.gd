extends RefCounted
## 두 층 사이의 한 방향 계단. 다음 층 계단은 바로 위에서 같은 쪽으로 시작한다.
## count는 실내층 수다. 최상층에서도 같은 계단이 한 번 더 이어지고, 층 번호 count가 옥상이다.
const Fixtures := preload("res://src/baegun/fixtures.gd")
const RISE := 3.24
const MAX_SLOPE_GAP := 1.17
const LIP := .94
const RUN := 5.6
const HALF := .87
var below := preload("res://src/baegun/below_plan.gd").new()
var foot := Vector2.INF
var y0 := 0.0
var count := 1
var box := Rect2()
var direction := 1.0


static func floors(height: float) -> int:
	return 1 if height<5.8 else clampi(roundi(height/RISE),2,60)


# 외벽의 기준점은 지형 최고점이다. 계단이 가장 낮은 위치에 놓여도 외벽이 난간보다 낮게 맞춘다.
# 계단과 저장된 층의 높이는 바꾸지 않는다.
static func facade_height(height: float) -> float:
	var n := floors(height)
	if n==1:return height
	return n*RISE-MAX_SLOPE_GAP+LIP-.05


func choose(room, height: float) -> void:
	if floors(height)==1:return
	for size_x in [3.1,1.85,0.0]:
		for sign_value: float in [1.,-1.]:
			for z in [-4.5,-6.9,-3.1,-9.5]:
				var a := Vector2(sign_value*size_x,z)
				var b := a+Vector2(sign_value*RUN,0)
				var region := Rect2(a,Vector2.ZERO).expand(b).grow_individual(1.45,1.25,1.45,1.25)
				if not room.fits(region):continue
				var base: float=room.height_at(a)
				var highest := -INF
				for v in room.rings[0]:
					highest=maxf(highest,room.height_at(v))
				if highest>base+MAX_SLOPE_GAP:continue
				foot=a
				y0=base
				direction=sign_value
				# 옥상이 외벽 꼭대기와 맞도록 고층 건물도 실제 층수를 쓴다.
				count=floors(height)
				box=Rect2(a,Vector2.ZERO).expand(b).grow_individual(.0,HALF,.0,HALF)
				return


func clear_space(rect: Rect2) -> bool:
	if below.ladder.is_finite() and below.opening.grow(1.1).intersects(rect):return false
	return not foot.is_finite() or not box.grow(1.24).intersects(rect)


func crown() -> float:
	return y0+count*RISE


# 계단 위에서는 출발한 아래층을, 계단을 벗어나면 선 높이의 층을 돌려준다. 옥상은 count다.
func location(p: Vector2, y: float) -> int:
	if below.on_flight(self,p,y):return -1
	if count<=1:return 0
	var level := (y-y0)/RISE
	if box.grow(.11).has_point(p):
		var progress := (p.x-foot.x)*direction/RUN
		return clampi(roundi(level-progress),0,count-1)
	return clampi(roundi(level),0,count)


func make_steps(holder: Node3D, level: int) -> Node3D:
	var steps := Fixtures.new()
	holder.add_child(steps)
	var base := below.bottom if level<0 else y0+level*RISE
	steps.position=Vector3(foot.x,base,foot.y)
	if direction<0:steps.rotation.y=PI
	var slope := atan2(RISE,RUN)
	var frame := Basis(Vector3.BACK,slope)
	steps.block(Transform3D(frame,Vector3(RUN*.5,RISE*.5,0)-frame.y*.074),Vector3(Vector2(RUN,RISE).length(),.148,HALF*2))
	for j in 18:
		var t := (j+.5)/18
		steps.detail(RUN*t,RISE*t-.062,0,RUN/18+.01,.22,HALF*2,"aea897")
		steps.detail(RUN*t-RUN/36+.022,RISE*t+.052,0,.044,.017,HALF*2,"d5a04e" if j%6==0 else "65676a")
	for s in [-1,1]:
		var local := Vector3(RUN*.5,RISE*.5,s*HALF)
		steps.block(Transform3D(frame,local+Vector3.UP*.36),Vector3(Vector2(RUN,RISE).length(),1.3,.092))
		for j in 10:
			steps.detail(RUN*j/9,.40+RISE*j/9,s*HALF,.047,.85,.047,"434d4b")
		steps.frame=Transform3D(frame,local+Vector3.UP*.85)
		steps.detail(0,0,0,Vector2(RUN,RISE).length(),.078,.078,"485859")
		steps.frame=Transform3D.IDENTITY
	steps.finish()
	return steps


# 삼각형을 계단실 네 변에서 차례로 잘라 빈 구멍과 중정 양쪽을 보존한다.
func upper_mesh(points: PackedVector2Array, indices: PackedInt32Array) -> ArrayMesh:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	mesh.set_normal(Vector3.UP)
	for i in range(0,indices.size(),3):
		var poly := PackedVector2Array([points[indices[i]],points[indices[i+1]],points[indices[i+2]]])
		for axis: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2.UP]:
			var limit := maxf(box.position.dot(axis),box.end.dot(axis))
			var outside := PackedVector2Array()
			var inside := PackedVector2Array()
			for j in poly.size():
				var a := poly[j-1]
				var b := poly[j]
				var u := a.dot(axis)-limit
				var v := b.dot(axis)-limit
				if u*v<0.0:
					var meet := a.lerp(b,u/(u-v))
					inside.append(meet)
					outside.append(meet)
				if v<=0:inside.append(b)
				if v>=0:outside.append(b)
			for j in range(2,outside.size()):
				for pt in [outside[0],outside[j-1],outside[j]]:
					mesh.add_vertex(Vector3(pt.x,0,pt.y))
			poly=inside
			if poly.size()<3:break
	return mesh.commit()
