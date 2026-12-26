extends Node3D
## 탄창과 피격은 방장에서 처리한다. 화면 연출은 같은 장면을 보는 각자의 카메라에 보낸다.
const Cue := preload("res://src/audio/cue.gd")
const Blast := preload("res://src/combat/blast.gd")
const Sight := preload("res://src/patrol/sight.gd")
const Character := preload("res://src/character/character.gd")
const FUSE := 1.45
const RADIUS := 7.0
var game: Node
var live: Array[Dictionary] = []
var timers := {}
var reloads := {}
signal thrown(origin: Vector3, velocity: Vector3, actor: Character)
signal detonated(at: Vector3)

# 본편의 방과 독립된 1인 세계도 같은 탄창·반동·수류탄을 쓴다.
var solo: Node

func setup_solo(scene: Node) -> void:
	solo=scene
	solo.bullets.targets=people
	solo.bullets.friendly_fire=solo.pvp
	solo.bullets.npc_hit.connect(_strike)

func _resident() -> Character:
	return solo.hero if solo else game.building.resident

func _view():
	return solo.camera if solo else game._camera

func _projectiles():
	return solo.bullets if solo else game.map.bullets

func _announce(message: String) -> void:
	if solo: solo.message.emit(message)
	else: game._combat_hud.announce(message)

func setup(main: Node) -> void:
	game = main
	game.map.bullets.targets = people
	game.map.bullets.friendly_fire = func(): return game.room.pvp
	game.map.bullets.npc_hit.connect(_strike)

func people() -> Array[Node3D]:
	if solo: return solo.targets()
	return game.fight._nearby(game.building,game.map)

func _strike(who: Character, victim: Node3D, damage: float, direction: Vector3) -> void:
	if solo: solo.strike(victim,damage,true,who,"shot",direction)
	else: game.fight.resolve(who, victim, game.building, people(), "shot", damage)

func ready_for(who: Character) -> bool:
	return not timers.has(who) and not reloads.has(who) and who.health.is_alive() and not who.sprinting

func reload(who: Character, kit) -> String:
	if not ready_for(who) or not kit.weapon in kit.GUNS:
		return ""
	var spec: Dictionary = kit.GUNS[kit.weapon]
	if kit.loaded[kit.weapon] >= spec.mag or not kit.bag.has(spec.ammo):
		return kit.reload()
	reloads[who] = {"weapon":kit.weapon, "kit":kit, "time":(1.52 if kit.weapon=="rifle" else 1.04)*(1+who.arm_wound*.78)}
	Cue.play(who,&"weapon/mag_out",who.global_position)
	return "장전 중"

func shoot(who: Character, kit, held: Node3D) -> bool:
	if not ready_for(who) or not kit.weapon in kit.GUNS:
		return false
	var long: bool = kit.weapon == "rifle"
	timers[who] = 0.118 if long else 0.255
	if not kit.shoot():
		Cue.play(who,&"combat/empty",who.global_position)
		if who == _resident():
			_announce("R   장전")
		return false
	var aim := -who.global_basis.z
	var spread := (0.008 if who.wants_aim else 0.073)+who.arm_wound*.045+who.panic*.020
	aim = aim.rotated(Vector3.UP, randf_range(-spread, spread))
	var breech := who.global_position + Vector3.UP * who.height * 0.72
	var muzzle := breech + aim * (0.77 if long else 0.55)
	if held != null:
		var tip: Vector3 = held.muzzle()
		if tip.distance_to(muzzle) < 0.4:
			muzzle = tip
		held.kick()
	_projectiles().fire(who, breech, muzzle, aim, 105.0 if long else 81.0, 77.0 if long else 52.0)
	who.disturbance.emit(who.global_position, 28.0)
	if who == _resident():
		_view().jolt(-aim, 0.23 if long else 0.16)
	return true

func toss(who: Character, kit) -> bool:
	if not ready_for(who) or not kit.consume("grenade"):
		return false
	timers[who] = 0.84
	var origin := who.global_position + Vector3.UP * who.height * 0.68
	var velocity := -who.global_basis.z*6.9+Vector3.UP*3.5
	projectile(origin,velocity,who)
	thrown.emit(origin,velocity,who)
	return true

func projectile(origin: Vector3, velocity: Vector3, who: Character) -> void:
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.101
	sphere.height = 0.238
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("505537")
	paint.emission_enabled = true
	paint.emission = Color("d67e28")
	sphere.material = paint
	ball.mesh = sphere
	add_child(ball)
	ball.global_position = origin
	if is_instance_valid(who):
		who.get_node("Model").swing_melee()
	live.append({"ball":ball,"vel":velocity, "time":FUSE, "owner":who})
	Cue.play(self,&"weapon/swap",origin,-4.0)

func clear() -> void:
	for grenade in live:
		grenade.ball.queue_free()
	live.clear()
	timers.clear()
	reloads.clear()
	for child in get_children():
		child.queue_free()

func advance(delta: float, visuals_only:=false) -> void:
	for who in timers.keys():
		timers[who] -= delta
		if timers[who] <= 0.0:
			timers.erase(who)
	for who in reloads.keys():
		var act: Dictionary = reloads[who]
		if not is_instance_valid(who) or not who.health.is_alive() or act.weapon != act.kit.weapon:
			reloads.erase(who)
			continue
		act.time -= delta
		if act.time <= 0:
			reloads.erase(who)
			var result: String = act.kit.reload()
			Cue.play(who,&"weapon/mag_in",who.global_position)
			if who == _resident():
				_announce(result)
	for i in range(live.size()-1,-1,-1):
		var item := live[i]
		var ball: MeshInstance3D = item.ball
		var v: Vector3 = item.vel
		v.y -= 12.8 * delta
		var a := ball.global_position
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, a+v*delta, 1))
		if not hit.is_empty():
			ball.global_position = hit.position + hit.normal * 0.025
			if v.length() > 1.75:
				Cue.play(self,&"combat/casing",a,7.0)
			v = v.bounce(hit.normal)*0.32
		else:
			ball.global_position += v*delta
		item.vel = v
		item.time -= delta
		if item.time <= 0:
			live.remove_at(i)
			if not visuals_only and (solo or not game.field.shared.client()):
				detonate(ball.global_position, item.owner)
			ball.queue_free()

func show_blast(at: Vector3, shell:=false) -> void:
	var fx := Blast.new()
	add_child(fx)
	fx.global_position = at
	# 총성보다 멀리 퍼지도록 폭음의 감쇠만 보정한다.
	var distance: float = at.distance_to(_resident().global_position)
	var gain:=clampf(linear_to_db(maxf(distance,2.0)/2.0), 0.0, 12.5)
	# 공습은 별도 저역과 파편이 겹친다. 32m 안쪽의 거리 증폭을 상쇄하고 헤드룸을 둔다.
	if shell:gain=minf(0.,linear_to_db(maxf(distance,1.)/32.))-3.
	Cue.play(self,&"combat/blast", at, gain)
	var hero: Character = _resident()
	var offset := hero.global_position - at
	var force := clampf(1.15 - offset.length()/17.0, 0.0, 1.0)
	if not _clear(at,hero.global_position+Vector3.UP):
		force *= 0.22
	if force > 0.0:
		_view().jolt(offset.normalized(), force)
		_view().punch_zoom = 0.03 * force

func _clear(at: Vector3, target: Vector3) -> bool:
	return Sight.is_clear(get_world_3d().direct_space_state, at+Vector3.UP*0.12, target)

func detonate(at: Vector3, who) -> void:
	show_blast(at)
	detonated.emit(at)
	var actors := people()
	var owner_alive := is_instance_valid(who)
	if not owner_alive:
		who = _resident()
	who.disturbance.emit(at, 38.0)
	for actor: Node3D in actors + (solo.players() if solo else game.room.avatars.values()):
		var point := actor.global_position + Vector3.UP * (1.0 if actor is Character or not actor.trauma.down() else 0.25)
		var distance := at.distance_to(point)
		if distance >= RADIUS or not _clear(at, point):
			continue
		var power := 161.0 * (1.0-distance/RADIUS)
		if actor is Character:
			if not (solo.pvp() if solo else game.room.pvp) and (not owner_alive or actor != who): continue
			actor.take_hit(power, (point-at).normalized(), point)
		else:
			if solo: solo.strike(actor,power,true,who,"blast",at.direction_to(point))
			else: game.fight.resolve(who,actor,game.building,actors,"blast",power)
