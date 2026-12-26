extends RefCounted
## 사다리의 양쪽 디딤대와 세로 구간을 캐릭터 캡슐로 이동한다.
var room:Node3D
var upper:=false
var stage:=0
var stall:=0.


static func attach(actor, indoor) -> bool:
	if not is_instance_valid(indoor) or not actor.health.is_alive() or actor.driving or actor.incapacity() or actor.carried_by or actor.passenger:return false
	if not actor.is_on_floor() or actor.jumping or actor.crouched:return false
	var at:Vector3=indoor.to_local(actor.global_position)
	if not indoor.hall.below.near_ladder(at):return false
	actor.reset_impulses()
	actor.climb=new()
	actor.climb.room=indoor
	actor.climb.upper=indoor.active==0
	actor.velocity=Vector3.ZERO
	return true


func step(actor,delta:float) -> bool:
	if not is_instance_valid(room) or not room.is_inside_tree() or actor.incapacity():return false
	var plan=room.hall.below
	var pt:Vector3=room.to_local(actor.global_position)
	var start:Vector2=plan.ladder
	if Vector2(pt.x,pt.z).distance_to(start)>2.2:return false
	var top:float=plan.lip+.215
	var base:float=plan.bottom+.03
	var axis:float=clampf(-actor.move_direction.z,-1.,1.)
	var goal:=Vector3(start.x,top if upper else base,start.y+.06)
	var before_stage:=stage
	match stage:
		0:goal.z+=1.05
		1:pass
		2:
			goal.y=clampf(pt.y+axis*1.52*delta,base,top)
			if (goal.y>=top and axis>0.) or (goal.y<=base and axis<0.):
				upper=axis>0.
				stage=3
		3:goal.z+=1.05
		4:
			goal.z+=1.05
			goal.y=(plan.lip if upper else plan.bottom)+.008
	var requested:=pt.move_toward(goal,delta*1.95)-pt
	var before:Vector3=actor.global_position
	actor.move_and_collide(room.global_basis*requested)
	var local:=room.to_local(actor.global_position)
	stall=stall+delta if requested.length()>.01 and actor.global_position.distance_to(before)<.0005 else 0.
	actor.velocity=Vector3.ZERO
	actor.look_direction=-room.global_basis.z
	actor._model.climb_phase=(local.y-base)*TAU/.554
	if stall>.45:return false
	if before_stage!=2 and local.distance_to(goal)<.009:stage+=1
	return stage<5
