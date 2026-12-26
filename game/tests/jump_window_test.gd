extends "res://tests/korea_test.gd"
## 실제 캡슐을 턱에서 떨어뜨린다. 착지 틱은 같은 높이의 대조군으로 잰다.
const Hero := preload("res://src/character/character.tscn")
var hero
var landings := 0


func run() -> void:
	Engine.physics_ticks_per_second = 60
	var platform := StaticBody3D.new()
	root.add_child(platform)
	for y in [0., -2.]:
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(6 if y==0 else 24, 0.2, 6)
		shape.position = Vector3(0, y-.1, 0)
		platform.add_child(shape)
	hero = Hero.instantiate()
	root.add_child(hero)
	hero.footstep.connect(func(_p, _radius):landings+=1)
	await _settle()
	hero.request_jump()
	await physics_frame
	check(hero.jumping and hero.velocity.y>3., "바닥에서 도약")
	check(is_equal_approx(hero.stamina,1.-hero.JUMP_COST),"실제 도약 한 번만 비용 차감")
	for i in 14:await physics_frame
	var vy:float = hero.velocity.y
	hero.request_jump()
	await physics_frame
	check(hero.velocity.y<vy, "공중 재도약 금지")
	for i in 42:await physics_frame
	check(hero.is_on_floor() and not hero.jumping and landings==1, "재도약과 공중 발소리 없음")
	await _settle()
	hero.stamina=hero.JUMP_COST*.5
	hero.request_jump()
	await physics_frame
	check(not hero.jumping,"힘이 모자라면 점프 예약 금지")
	await _edge(6,true)
	await _edge(7,false)
	var ticks := await _fall(0)
	check(ticks>10,"대조군 추락")
	await _fall(ticks-7)
	check(hero.jumping and hero.velocity.y>3., "착지 116.7ms 전 입력을 착지 틱에 소비")
	for i in 45:await physics_frame
	check(hero.is_on_floor() and not hero.jumping, "저장한 입력은 한 번만 소비")
	await _fall(ticks-8)
	check(not hero.jumping and hero.is_on_floor(),"착지 133.3ms 전 입력은 폐기")
	for flag in ["driving","fracture","wants_crouch","exhausted"]:
		await _settle()
		hero.set(flag,true)
		hero.request_jump()
		hero.set(flag,false)
		await physics_frame
		check(not hero.jumping,"입력 금지 "+flag)
	await _settle()
	hero.request_jump()
	hero.revive()
	await physics_frame
	check(not hero.jumping and not hero._model.airborne, "재시작 때 예약 입력 해제")
	await _incline(platform,20.0)
	await _incline(platform,40.0)
	# 60Hz로는 정확히 120ms가 되는 틱이 없다. 경계값과 바로 다음 틱을 따로 확인한다.
	for rate in [50,100]:
		Engine.physics_ticks_per_second = rate
		var coyote := roundi(.1 * rate)
		var buffer := roundi(.12 * rate)
		await _edge(coyote,true)
		await _edge(coyote+1,false)
		ticks = await _fall(0)
		check(ticks>buffer+1, "%dHz 대조군 추락"%rate)
		await _fall(ticks-buffer)
		check(hero.jumping and hero.velocity.y>3.,"%dHz 착지 정확히 120ms 전 입력 허용"%rate)
		await _fall(ticks-buffer-1)
		check(not hero.jumping and hero.is_on_floor(), "%dHz 착지 예약 만료 다음 틱 폐기"%rate)
	Engine.physics_ticks_per_second = 60
	print("jump_window_test: ", "FAIL" if failed else "PASS")
	quit(int(failed))


func _settle() -> void:
	hero.revive()
	hero.position=Vector3(0,.03,0)
	hero.move_direction=Vector3.ZERO
	for i in 14:await physics_frame
	check(hero.is_on_floor(),"발판 접지")
	landings=0


func _edge(extra:int,allowed:bool) -> void:
	await _settle()
	hero.move_direction=Vector3.RIGHT
	for i in Engine.physics_ticks_per_second * 3:
		await physics_frame
		if not hero.is_on_floor():break
	check(not hero.is_on_floor(),"턱을 지나 공중")
	for i in extra:await physics_frame
	hero.request_jump()
	await physics_frame
	check(hero.jumping==allowed and (hero.velocity.y>0.)==allowed, "발판을 벗어나 %d틱 후 입력"%extra)


func _fall(when:int) -> int:
	await _settle()
	hero.position=Vector3(4.,0.,0.)
	for i in 100:
		if i==when and when!=0:hero.request_jump()
		await physics_frame
		if hero.is_on_floor():return i+1
	return -1


func _incline(platform:StaticBody3D, degrees:float) -> void:
	var ramp:=CollisionShape3D.new()
	ramp.shape=BoxShape3D.new()
	ramp.shape.size=Vector3(40,1,6)
	ramp.basis=Basis(Vector3.BACK,deg_to_rad(degrees))
	ramp.position=Vector3(3,0,0)+ramp.basis*Vector3(20,-.5,0)
	platform.add_child(ramp)
	hero.floor_snap_length=.36
	hero.floor_max_angle=deg_to_rad(53.)
	hero.floor_constant_speed=true
	await _settle()
	hero.move_direction=Vector3.RIGHT
	hero.wants_sprint=true
	for i in 150:
		await physics_frame
		if hero.position.x>6.:break
	check(hero.is_on_floor() and hero.position.x>6.,"오르막 진입")
	hero.request_jump()
	await physics_frame
	check(hero.jumping and not hero.is_on_floor(),"전력질주 중 오르막 도약 %d도"%degrees)
	for i in 59:await physics_frame
	check(hero.is_on_floor() and is_zero_approx(hero.velocity.y),"오르막 착지 뒤 상승 속도 제거 %d도"%degrees)
	hero.move_direction=Vector3.ZERO
	hero.wants_sprint=false
	var stayed:=true
	for i in 45:
		await physics_frame
		stayed=stayed and hero.is_on_floor()
	check(stayed,"오르막 급정지 후 재도약 없음 %d도"%degrees)
	var x:float=hero.position.x
	hero.recoil(Vector3.RIGHT,32.)
	for i in 15:await physics_frame
	check(hero.position.x>x+.03 and hero.is_on_floor(),"오르막을 벽으로 오인하지 않음 %d도"%degrees)
	ramp.queue_free()
	await physics_frame
