extends RefCounted
## 열린 현관을 목격한 경비만 건물 순찰을 시작한다. 보이지 않는 주민 좌표는 읽지 않는다.
const Region:=preload("res://src/world/region.gd")
var path:=PackedVector3Array()
var door:=-1
var cooldown:=0

func update(guard,city:int,world,street)->void:
	if door>=0:
		if guard.state==guard.State.PATROL:
			path.clear()
			door=-1
			cooldown=Time.get_ticks_msec()+30000
		elif not world.city_doors.has(door):
			# 밖에서 닫힌 문은 통과하지 않는다. 안에서 나올 때는 문앞에서 다시 연다.
			var h:=Region.lookup(door)
			var here:=Region.local_point(h,Vector2(guard.position.x,guard.position.z))
			if here.y>6:
				guard._calm_down()
			elif here.y>4.8 and guard.state==guard.State.RETURN:
				world.city_doors[door]=true
				street.changed()
		return
	if guard.state!=guard.State.PATROL or guard.exposure>0 or guard.trauma.down() or cooldown>Time.get_ticks_msec():return
	var p:=Vector2(guard.position.x,guard.position.z)
	for x:int in [-1,0]:
		var h:=Region.lot(city,x,0 if city%2 else -1,(2 if city%2 else 0)+(1 if x<0 else 0))
		if not world.city_doors.has(h.id) or absf(p.x-h.at.x)>1.25 or p.distance_to(Region.door(h.id))>11.0:continue
		begin(h,guard.position)
		guard.check_room(path[-1])
		guard._repath=0
		return

func begin(h:Dictionary,origin:Vector3)->void:
	door=h.id
	path=PackedVector3Array([origin])
	var signum:=1.0 if door%4>=2 else -1.0
	var track:=[Vector3(0,0,7.7),Vector3(0,0,5.25),Vector3(0,0,4.45)]
	if Region.upstairs(h):
		track.append_array([Vector3(Region.STAIR_X,0,4.45),Vector3(Region.STAIR_X,0,Region.START_Z),
			Vector3(Region.STAIR_X,Region.HEIGHT,Region.END_Z),Vector3(Region.STAIR_X,Region.HEIGHT,-4.35),
			Vector3(-.75,Region.HEIGHT,-4.35),Vector3(-.75,Region.HEIGHT,-.55),Vector3(-4.55,Region.HEIGHT,-.55)])
	else:track.append(Vector3(0,0,0))
	for at:Vector3 in track:
		path.append(Vector3(h.at.x+at.x*signum,at.y,h.at.y+at.z*signum))

func nearest(p:Vector3)->float:
	var best:=INF
	var cursor:=0.0
	for i in range(1,path.size()):
		var segment:=path[i]-path[i-1]
		var t:=clampf((p-path[i-1]).dot(segment)/segment.length_squared(),0,1)
		var gap:=p.distance_squared_to(path[i-1]+t*segment)
		if gap<best:
			cursor=i-1+t
			best=gap
	return cursor

func next(p:Vector3,goal:Vector3,returning:bool)->Vector3:
	var cursor:=nearest(p)
	var dest:=0.0 if returning else nearest(goal)
	var i:=roundi(cursor)
	if p.distance_to(path[i])<.035:cursor=float(i)
	if absf(dest-cursor)<.001:return p
	var at:=minf(dest,floorf(cursor)+1) if dest>cursor else maxf(dest,ceilf(cursor)-1)
	return path[floori(at)].lerp(path[ceili(at)],at-floorf(at))
