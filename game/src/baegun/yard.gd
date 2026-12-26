extends RefCounted
## 세 부대의 야외 작업 구역. 초소 차량, 의무대 들것, 보급 적재장을 구분한다.
const Car := preload("res://src/world/road_car.gd")
const Furniture := preload("res://src/baegun/furniture.gd")


static func build(camp, index: int) -> void:
	for k in 2:
		var x := 7.4+k*2.7
		if k==0 or index==0:
			var car := Car.new()
			camp.add_child(car)
			car.position=Vector3(x,.06,3.6)
			car.build([1,3,4][index])
			car.collision(false)
			if index==1:
				car.coachwork("ambulance",false)
				camp.block(car.transform.translated(Vector3.UP*1.35),Vector3(2.25,2.7,6.))
				continue
			camp.block(car.transform.translated(Vector3.UP*.78),Vector3(1.85,1.52,4.18))
			camp.detail(x,1.74,3.96,1.25,.09,.26,"29322a")
			for side in [-1,1]:
				camp.detail(x+side*.36,1.84,3.96,.49,.13,.24,"ac4429" if side>0 else "415f89")
		elif index==1:
			for side in [-1,1]:
				camp.piece(Vector3(x,.38,2.6+side*1.55),Vector3(1.18,.67,2.3),"46534b",true)
				camp.detail(x,.77,2.6+side*1.55,1.21,.13,2.31,"b0c6b9")
				camp.detail(x,.92,1.82+side*1.55,.95,.18,.44,"ece8dd")
		else:
			for side in [-1,1]:
				var z: float=2.4+side*1.2
				camp.piece(Vector3(x,.25,z),Vector3(2.3,.4,1.9),"7b5c41",true)
				for h in 3:
					var y := .77+h*.64
					camp.piece(Vector3(x,y,z),Vector3(2.1,.6,1.73),"5a6449" if h%2==0 else "9d6944",true)
					for dx in [-.69,.69]:camp.detail(x+dx,y,z,.073,.63,1.8,"394033")
	# 기지에 들어서면 실내 외에도 출입문과 순찰로를 가리지 않는 작업대 두 곳을 조사할 수 있다.
	var kinds: Array=[["locker","arms"],["medicine","pantry"],["tools","arms"]][index]
	for j in kinds.size():
		var point := Vector3(6.6+j*3.0,.06,8.3)
		var h := 1.46 if kinds[j]=="locker" else (1.18 if kinds[j]=="medicine" else .84)
		camp.frame=Transform3D(Basis.IDENTITY,point)
		Furniture.furnish(kinds[j],camp.detail)
		camp.block(camp.frame.translated(Vector3.UP*h*.5),Vector3(1.57,h,.76))
		camp.frame=Transform3D.IDENTITY
		camp.holders.append({"id":"yard%d-%d"%[index,j],"pos":point,"kind":kinds[j],"high":h+.2})
