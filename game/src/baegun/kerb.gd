extends RefCounted
## 실외 소품은 구역마다 한 배치로 합친다. 잔해는 발을 막지 않고, 폐차만 보행·차량·길찾기를 막는다.
const Fixtures:=preload("res://src/baegun/fixtures.gd")
var bits:=Fixtures.new()
var wreck:=Vector2.INF
var _rng:=RandomNumberGenerator.new()


func scatter(patch,p:Vector2,yaw:float,seed_value:int) -> void:
	_rng.seed=seed_value
	var pose:=Transform3D(Basis(Vector3.UP,yaw),Vector3(p.x,patch.relief.altitude(patch.nw+p),p.y))
	for i in 7:
		var local:=pose*Vector3(_rng.randf_range(-1.83,1.83),0,_rng.randf_range(-.58,.59))
		var point:=Vector2(local.x,local.z)
		local.y=patch.relief.altitude(patch.nw+point)+.018
		var angle:=_rng.randf()*TAU
		bits.frame=Transform3D(Basis(Vector3.UP,angle),local)
		match (i+seed_value)%7:
			0:
				for j in 4:
					bits.frame.basis=Basis(Vector3.UP,angle+j*1.9)*Basis(Vector3.RIGHT,_rng.randf_range(-.85,.85))
					bits.detail(.015*j,.075,0,.024,.19+.016*j,.021,["888542","6d7c39","8a9654","4e602e"][j])
			1,2:bits.detail(0,.002,0,.13,.009,.19,"c0b9a0" if i%2 else "827c6f")
			3:
				bits.detail(0,.038,0,.061,.066,.18,"467762")
				bits.detail(0,.038,.098,.036,.036,.061,"75987b")
			_:
				bits.detail(0,.004,0,.079,.012,.052,"a9c5c7")
				bits.detail(.09,.002,.053,.045,.011,.085,"588081")
	if seed_value%4==0:
		bits.frame=pose
		bits.piece(Vector3(.68,.13,.14),Vector3(.39,.24,.31),"3f4743",false,.3)
		bits.detail(.67,.29,.14,.22,.1,.21,"464d47")
		bits.detail(.7,.36,.14,.069,.069,.074,"988968")


func wreck_at(patch,p:Vector2,yaw:float) -> Transform3D:
	wreck=p
	var ground:float=patch.relief.altitude(patch.nw+p)
	var axis:=Vector2(sin(yaw),cos(yaw))*2.
	var rise:float=patch.relief.altitude(patch.nw+p+axis)-patch.relief.altitude(patch.nw+p-axis)
	var pose:=Transform3D(Basis(Vector3.UP,yaw)*Basis(Vector3.RIGHT,-atan2(rise,4.)),Vector3(p.x,ground,p.y))
	bits.frame=pose
	bits.detail(0,.29,0,1.69,.34,3.94,"37352e")
	bits.detail(0,.61,.13,1.77,.44,3.7,"89543d")
	# 녹슨 지붕의 들뜬 철판과 찌그러진 가장자리
	bits.detail(0,1.23,.25,1.61,.12,2.14,"594d45")
	for i in 5:
		bits.detail(-.61+.305*i,1.292,.29,.026,.019,1.69,"483b34")
	for i in 12:
		var x:=_rng.randf_range(-.64,.64)
		var z:=_rng.randf_range(-.58,1.09)
		bits.piece(Vector3(x,1.306,z),Vector3(.12+.04*(i%3),.017,.14+.06*(i%4)),"854732" if i%3 else "412f26",false,i*.85)
	bits.detail(0,.54,2.087,1.72,.15,.11,"36393b")
	bits.detail(-.14,.71,2.018,.47,.145,.032,"9a9b8e")
	for side in [-1,1]:
		for end in [-1,1]:
			bits.detail(side*.76,.97,.24+end*.98,.088,.52,.089,"53443b")
			bits.detail(side*.85,.24,end*1.26,.19,.48,.64,"282b29")
			bits.detail(side*.964,.25,end*1.26,.055,.29,.31,"5f5a52")
		bits.detail(side*.34,.83,.35,.54,.49,.34,"3c3936")
		bits.detail(side*.85,.55,.29,.08,.38,1.12,"704738")
		bits.detail(side*.68,.56,1.99,.29,.14,.08,"8f3932")
	bits.frame=pose*Transform3D(Basis(Vector3.RIGHT,.63),Vector3(0,1.08,-1.37))
	bits.detail(0,0,0,1.55,.089,1.13,"945d41")
	bits.frame=pose
	bits.detail(0,.73,-1.44,1.31,.23,.64,"333533")
	for i in 5:bits.detail(-.33+i*.16,.881,-1.54,.087,.071,.35,"66615d")
	for side in [-1.,1.]:
		bits.detail(.71*side,.64,-1.74,.29,.18,.12,"aba484" if side<0 else "362f29")
		bits.detail(.68*side,.89,-1.36,.14,.1,.88,"713f32")
	for i in 25:
		var point:=p+Vector2(_rng.randf_range(1.,1.69)*(-1 if i%2 else 1),_rng.randf_range(-1.9,1.96)).rotated(-yaw)
		var level:float=patch.relief.altitude(patch.nw+point)
		bits.frame=Transform3D(Basis.IDENTITY,Vector3(point.x,level+.021,point.y))
		bits.piece(Vector3.ZERO,Vector3(.055+.031*(i%3),.022,.092),"a6c9c7" if i%3 else "557677",false,i*1.3)
	return pose


func threshold(patch,door:Dictionary) -> void:
	var yaw:=atan2(door.out.x,door.out.y)
	var side:=Vector2(cos(yaw),-sin(yaw))
	var center:Vector2=door.at+door.out*.93
	for sign_x:float in [-1.,1.]:
		var at:Vector2=center+side*sign_x*3.1
		scatter(patch,at,yaw,absi(hash([door.id,sign_x])))
		var floor_y:float=patch.relief.altitude(patch.nw+at)
		bits.frame=Transform3D(Basis(Vector3.UP,yaw),Vector3(at.x,floor_y,at.y))
		if sign_x<0:
			# 남겨진 소포 더미와 송장
			for i in 3:
				var x:=-.36+.61*(i%2)
				var h:=.19+.39*floorf(i/2.)
				bits.detail(x,h,-.21,.55,.38,.48,"986941" if i==1 else "ba8e5c")
				bits.detail(x,h+.2,-.21,.07,.021,.47,"d8b780")
				bits.detail(x-.12,h+.2,-.19,.131,.024,.19,"f7ecd8")
		else:
			bits.detail(.07,.23,-.17,1.36,.46,.49,"937f6e")
			bits.detail(.07,.48,-.17,1.28,.054,.41,"3f3327")
			for i in 19:
				var pos:=Vector3(-.51+.067*i,.61,-.2+.1*sin(i*1.97))
				bits.piece(pos,Vector3(.089,.27+.03*(i%5),.08),["45502f","797348","677040"][i%3],false,i*.8)


func finish(patch) -> void:
	if bits.parts.is_empty():
		bits.free()
		return
	bits.name="Kerb"
	patch.add_child(bits)
	bits.finish()
	# 가시 거리는 개별 소품이 아닌 256 m 구역 배치의 중심에서 측정한다.
	bits.get_child(-1).visibility_range_end=82.+sqrt(2.)*128.
	bits.get_child(-1).visibility_range_end_margin=10.
