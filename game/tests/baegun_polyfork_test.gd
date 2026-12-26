extends "res://tests/baegun_community_test.gd"
## 28~33단계. 분리한 사용자 경로에서 실행한다. 차종, 소비, 수납과 보행 경로는 실제 게임 메서드를 쓴다.
const Supply:=preload("res://src/baegun/household.gd")
const Stock:=preload("res://src/baegun/stock.gd")
const Roadside:=preload("res://src/baegun/streets.gd")
const FILE:="user://street-test.dat"


func run()->void:
	await start()
	await preset()
	await station()
	streets()
	loot()
	await selection()
	if not failed:print("PASS baegun polyfork")
	quit(int(failed))


func loot()->void:
	var stock=Stock.new()
	var found:={}
	for kind:String in Supply.LOCAL:
		for i in 180:
			var key:="502_2/%d/%d"%[i,Supply.LOCAL.keys().find(kind)]
			var shelf:Dictionary=stock.inventory(key,kind,"store")
			for id in shelf.bag:
				if id in Supply.LOCAL[kind]:found[id]=true
	for group in [Supply.LOCAL,Supply.SUPPLY]:
		for options:Array in group.values():
			for id:String in options:
				check(found.has(id) and not Supply.describe(id).is_empty(),"출현과 설명 "+id)
	check(found.size()==16,"추가 품목 수")
	var key:="sample"
	stock.shelves[key]={"supplies":{},"bag":{"field_wire":1,"saline":1,"plum_juice":1}}
	stock.transfer(key,"tools","all")
	check(stock.shelves[key].bag.is_empty() and stock.gear.bag.size()==3,"수납장 비우기")
	stock.transfer(key,"tools","saline",true)
	check(stock.inventory(key,"tools").bag=={"saline":1},"보관 후 재조사")
	var before:int=stock.life.parts
	for i in 2:stock.use(s.hero,"field_wire",Vector3.ZERO)
	check(stock.life.parts==before+2,"반복 분해 차단")
	stock.life.thirst=.85
	stock.use(s.hero,"plum_juice",Vector3.ZERO)
	check(is_equal_approx(stock.life.thirst,.51),"음료 효과")
	stock.transfer(key,"tools","saline")
	stock.life.medical=Supply.Medicine._state(stock.life)
	stock.life.medical.infection=.70
	stock.life.bleeding=true
	stock.use(s.hero,"saline",Vector3.ZERO)
	check(stock.gear.bag.has("saline") and stock.life.medical.infection==.70,"출혈 중 식염수 보존")
	stock.life.bleeding=false
	stock.use(s.hero,"saline",Vector3.ZERO)
	check(not stock.gear.bag.has("saline") and is_equal_approx(stock.life.medical.infection,.34),"감염도 감소")
	for i in 100:
		var rng:=RandomNumberGenerator.new()
		rng.seed=i
		var bag:={}
		Supply.fill(bag,"pantry","looted",rng)
		for item in Supply.LOCAL.pantry:check(not bag.has(item),"약탈된 집의 추가 품목 차단")
	var field:={}
	for i in 120:
		var bag:Dictionary=stock.inventory("103_-1/%d/1"%i,"pantry","home").bag
		for id in bag:
			if id in Supply.SUPPLY.pantry:field[id]=true
	check(field.size()==Supply.SUPPLY.pantry.size(),"부대 식량 종류")
	print("new items ",found.size()," / total ",Supply.ITEMS.size())


func selection()->void:
	var drive=e.drive
	check(not drive.valid({"choice":3}) and not drive.valid({"choice":1,"hp":1.}),"잘못된 선택 거절")
	await press(KEY_F6)
	if s.citylife.page!=4:await select_button("교통")
	await select_button("차종 변경")
	check(drive.model==1 and not drive._owned and drive._car._wheels.size()==4,"교통 메뉴에서 해치백 선택")
	s.panel.close()
	check(s.save_game(FILE),"첫 출발 전 저장")
	drive.service("vehicle",s.storage.life)
	check(drive.model==2 and drive._body_mesh.multimesh.mesh==load("res://assets/polyfork/sedan.res"),"세단 선택")
	check(s.load_game(FILE) and drive.model==1 and not drive._owned,"선택 복원")
	await wait_ticks(10)
	await press(KEY_V)
	await wait_ticks(6)
	check(s.hero.driving and drive.model==1,"해치백 탑승")
	if s.hero.driving:
		Input.action_press("move_forward")
		await wait_ticks(20)
		Input.action_release("move_forward")
		check(absf(drive.speed)>0.1,"해치백 주행")
		await press(KEY_V)
		check(s.hero.driving,"주행 중 하차 거절")
		Input.action_press("run")
		await wait_ticks(18)
		Input.action_release("run")
		check(is_zero_approx(drive.speed),"제동")
		await press(KEY_V)
		await wait_ticks(6)
		check(not s.hero.driving,"정차 후 하차")
		drive.service("vehicle",s.storage.life)
		check(drive.model==1 and drive._car._solid.collision_layer!=0,"주차 뒤 교체 및 충돌 우회 차단")
		var data:Dictionary=drive.snapshot()
		drive.restore(data)
		check(drive.model==1 and drive._owned,"주차 후 차종 복원")
		data.erase("model")
		drive.restore(data)
		check(drive.model==0 and drive._owned,"기존 저장 호환")


func station()->void:
	var pos:=Roadside.STOP
	var patch=w.blocks[Atlas.key_of(pos+Relief.START)]
	check(patch.has_node("shelter") and patch.streets.footprints.size()>=6,"정류장과 보도 장애물")
	var pad=patch.streets._stop
	var at:Vector3=patch.position+pad.origin+Vector3.UP*1.2
	var ray:=PhysicsRayQueryParameters3D.create(at+pad.basis.z*2.,at-pad.basis.z*2.,Relief.WALLS)
	var hit:Dictionary=w.get_world_3d().direct_space_state.intersect_ray(ray)
	check(hit.get("collider")==patch,"실제 정류장 뒷판 충돌")
	var axis:=Vector2(sin(PI*.5+.17),cos(PI*.5+.17))
	var a:=pos-axis*2.
	var b:=pos+axis*2.
	var result:Dictionary={}
	for step in 90:
		result=s.passage._air.path(s,a,b,s.community.clock)
		if result.ready:break
		await physics_frame
	check(result.reached and result.points.size()>=3,"정류장 우회")
	var last:=a
	var distance:=0.
	for pt:Vector2 in result.points:
		for ring in patch.streets.footprints:
			var offset:Vector2=patch.nw-Relief.START
			for j in ring.size():
				check(Geometry2D.segment_intersects_segment(last,pt,offset+ring[j-1],offset+ring[j])==null,"시설물 관통 방지")
		distance+=last.distance_to(pt)
		last=pt
	print("stop path m ",distance," segments ",result.points.size())
	var raid=s.citylife.raid
	raid._light_street(1.,1.)
	check(raid._street[0].visible and raid._street.size()==4,"근처 가로등 예산")
	raid._light_street(1.,0.)
	check(not raid._street[0].visible and patch.streets._roof.get_shader_parameter("board_power")==0.,"정전시 소등")

func streets()->void:
	var count:=0
	var groups:=0
	var checked:=false
	for patch in w.blocks.values():
		var road=patch.streets
		check(road._placed.size()<=Roadside.CAP,"셀당 가로시설 수")
		for item in patch.get_children():
			if item is MultiMeshInstance3D and item.multimesh.mesh is ArrayMesh and item.multimesh.mesh.has_meta("source_hash"):
				groups+=1
				count+=item.multimesh.instance_count
		if checked:continue
		for b in patch.entries:
			var d:Dictionary=b.entry
			if d.is_empty() or d.site>=0 or not Roadside.NAMES.has(d.role):continue
			road.signs(patch,d.at)
			if not road._shops.has(b.osm):continue
			var sign=patch._signs[b.osm]
			check(sign.get_child(-1).text in Roadside.NAMES[d.role],"업종별 한국어 간판")
			var deck:MeshInstance3D=road._shops[b.osm].deck
			sign.hide()
			check(deck.get_parent()==patch and deck.visible and deck.transform==Transform3D.IDENTITY,"벽체를 낮춰도 입구 바닥 유지")
			sign.show()
			check(road._shops.size()<=16,"간판 개수 상한")
			road.signs(patch,d.at+Vector2.RIGHT*65.)
			check(not patch._signs.has(b.osm) and deck.is_queued_for_deletion(),"먼 간판과 입구 바닥 해제")
			checked=true
			break
	check(checked and groups>0 and count>=groups,"근거리 간판과 가로시설")
	print("street props ",count," batches ",groups," blocks ",w.blocks.size())
