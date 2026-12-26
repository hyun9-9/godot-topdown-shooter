extends Node3D
## 구역마다 짧은 순찰로를 둔다. 주차장과 같은 시야, 소음, 엄폐와 탄도를 쓴다.
const Patrol := preload("res://src/patrol/patrol.gd")
const Region := preload("res://src/world/region.gd")
const CITY_POSTS := ["Haesol","Geumgang","Namcheon","Dowon","Baegun","Seorim","Eunho","Daon","Cheongram","Hajin"]
const POSTS := {"Junction":43.0,"Reservoir":87.0,"Lookout":133.0,"Clinic":42.0,"Market":42.0,"Plant":42.0,"Depot":42.0}
const EAST := {"Clinic":74.0,"Market":122.0,"Plant":189.0,"Depot":251.0}
var squads: Array[Patrol] = []
var guards: Array[Node3D] = []

func build(land,main) -> void:
	var shapes: Array[CollisionShape3D] = []
	shapes.assign(land.body.get_children())
	for key: String in POSTS.keys()+CITY_POSTS:
		var city := CITY_POSTS.find(key)
		var z: float = POSTS.get(key,0.0)
		var team := Patrol.new()
		team.name = key
		team.orders = Patrol.Orders.ATTACK
		team._indoor_route = [
			{"at": Vector2(-1.6,z+3.5),"looks":[60.0,0.0],"hold":1.3},
			{"at": Vector2(1.9,z-5.0),"looks":[-90.0,160.0],"hold":1.5},
			{"at": Vector2(1.8,z+6.0),"looks":[180.0,70.0],"hold":1.8}
		]
		if city>=0:
			var center := Region.center(city)+Vector2(0,48 if city%2 else -48)
			team._indoor_route = [
				{"at":center+Vector2(-16,1),"looks":[90.0,0.0],"hold":1.2},
				{"at":center+Vector2(15,1),"looks":[-90.0,180.0],"hold":1.4}]
			var empty: Array[CollisionShape3D]=[]
			team.walkways.build(Rect2(center-Vector2(23,3),Vector2(46,6)),empty,Vector3(center.x,0,center.y))
		elif EAST.has(key):
			var x:float = EAST[key]
			team._indoor_route = [
				{"at":Vector2(x-6,z+0.9),"looks":[90.0,-15.0],"hold":1.6},
				{"at":Vector2(x+7,z-1.3),"looks":[-90.0,15.0],"hold":2.1}]
			var empty: Array[CollisionShape3D]=[]
			team.walkways.build(Rect2(x-14,z-2,28,4),empty,Vector3(x,0,z))
		else:
			team.walkways.build(Rect2(-13,z-16,26,32), shapes, Vector3(0,0,z))
		team.setup(main.map.bullets,[])
		add_child(team)
		team.guards.front().name = key
		team.reloading.connect(main.map._shot_fx.reload_at)
		team.warned.connect(main.map._shot_fx.raise_rifle)
		team.difficulty = main.difficulty
		squads.append(team)
		guards.append(team.guards.front())
		team.hide()
		team.process_mode = Node.PROCESS_MODE_DISABLED

func update(main) -> void:
	for team in squads:
		var guard := team.guards[0]
		var closest: Node3D = main._player.character
		for player in main.room.avatars.values():
			if player.health.is_alive() and (not closest.health.is_alive() or player.position.distance_squared_to(guard.position)<closest.position.distance_squared_to(guard.position)):
				closest = player
		var near := closest.position.distance_squared_to(guard.position) < 24*24
		if team.visible != near:
			team.visible = near
			team.process_mode = Node.PROCESS_MODE_INHERIT if near and not main.field.shared.client() else Node.PROCESS_MODE_DISABLED
		if not near:
			if is_instance_valid(team._watched):
				team.watch(null)
			continue
		if team.difficulty != main.difficulty:
			team.difficulty = main.difficulty
		var subject = closest
		var city := CITY_POSTS.find(String(team.name))
		if city>=0 and not main.field.shared.client():
			# 수비대는 자기 조직원에게 총을 겨누지 않는다. 방장이 참가자별 소속을 확인한다.
			guard.sweep.update(guard,city,main.building.district,main.field.cities)
			var campaign=main.building.district.campaign
			var owner:int=campaign.zones[7+city].owner
			if owner>=0:
				var distance:=24.0*24.0
				subject=null
				for candidate in main.room.avatars.values() if main.room.hosting() else [main.field.hero]:
					var id:int=1 if candidate==main.field.hero else main.field.shared.guests[main.room.avatars.find_key(candidate)].owner
					if not candidate.health.is_alive() or campaign.allied(campaign.players[id-1].org,owner): continue
					var gap:float=candidate.position.distance_squared_to(guard.position)
					if gap<distance:
						subject=candidate
						distance=gap
		guard.observer = main.field.hero
		guard.target = subject
		if not main.field.shared.client() and team._watched != subject:
			team.watch(subject)

func reset() -> void:
	for team in squads:
		team.watch(null)
		team.hide()
		team.process_mode = Node.PROCESS_MODE_DISABLED
		team.reset()
