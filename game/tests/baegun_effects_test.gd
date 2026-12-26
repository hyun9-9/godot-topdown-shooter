extends "res://tests/baegun_test.gd"
## 파편과 연기는 하나의 월드를 사용하고 원점 이동, 수명과 최대 개수를 각자 관리한다.
const Debris:=preload("res://src/baegun/impact_fx.gd")


func run()->void:
	var camera:=Camera3D.new()
	root.add_child(camera)
	camera.current=true
	var fx:=Debris.new()
	root.add_child(fx)
	await wait_ticks(6)
	var pos:=Vector3(0,1.2,-5.)
	fx.strike(pos,Vector3.UP,&"flesh")
	fx.strike(pos*60,Vector3.UP,&"metal")
	check(fx.alive()==0,"인체와 원거리 생략")
	for kind in [&"metal",&"vehicle",&"glass",&"wood",&"concrete",&"asphalt",&"gravel",&"grass",&"soil",&"sand"]:
		fx.strike(pos,Vector3.UP,kind)
		check(fx.alive()>0,"재질 반응 "+kind)
		check((fx._sparks.next>0)==(kind in [&"metal",&"vehicle"]),"금속 불꽃 "+kind)
		fx.clear()
	fx.strike(pos,Vector3.UP,&"metal")
	var mark:Vector3=fx._sparks.poses[0].origin
	var delta:=Vector3(256,0,-256)
	fx.shift(delta)
	check(fx._sparks.poses[0].origin.is_equal_approx(mark-delta),"원점 이동")
	fx.clear()
	for i in 240:
		var at:=pos+Vector3(i%18,0,-i/18)
		fx.strike(at,Vector3.UP,&"vehicle")
		fx.muzzle(at,Vector3.FORWARD)
	var cap:=Debris.MAX_DEBRIS+Debris.MAX_SPARKS+Debris.MAX_DUST+Debris.MAX_HAZE
	print("instances ",fx.alive(),"/",cap)
	check(fx.alive()>0 and fx.alive()<=cap,"연사 중 상한")
	await wait_ticks(300)
	check(fx.alive()==0 and not fx.is_processing(),"효과 종료")
	if not failed:print("PASS baegun effects")
	quit(1 if failed else 0)
