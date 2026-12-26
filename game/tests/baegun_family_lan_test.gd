extends "res://tests/baegun_lan_test.gd"
## 방장이 본 가족은 참가자에겐 낯선 사람이다. 참가자는 자기 가족에게만 동행을 요청한다.
func host()->void:
	await preset()
	await connect_panel("host")
	signal_step("listening")
	await until(func():return s.link.guests.size()==1,"접속")
	var peer:int=s.link.guests.keys()[0]
	var m:Dictionary=s.link.guests[peer]
	var id:int=s.community.kin.current(m.owner)
	var rec:Dictionary=s.community.kin.records[id]
	rec.alive=true
	rec.health=100.
	rec.zone=s.community.kin.records[1].zone
	await until(func():return s.family._bodies.has(id),"손님 가족 위치")
	m.stock.gear.bag["barley_tea"]=1
	m.stock.life.thirst=.85
	m.actor.position=s.family._bodies[id].position+Vector3.RIGHT*.66
	room.send_world({"warp":m.actor.position+room.wire_origin},true,peer)
	signal_step("ready")
	await until(func():return s.family.following(m.owner),"손님의 동행 수락")
	check(not s.family.following(1),"방장의 가족 보호")
	await until(func():return m.stock.life.thirst<.44 and not m.stock.gear.bag.has("barley_tea"),"손님의 보리차")
	await wait_step("stop")
	await until(func():return not s.family.following(m.owner),"대기 명령")
	check(m.stock.life.thirst>.30,"빈 가방 중복 사용 거절")
	signal_step("done")
	await until(func():return s.link.guests.is_empty(),"퇴장")
	await connect_panel("leave")


func guest()->void:
	await wait_step("listening")
	await connect_panel("join")
	await wait_step("ready")
	await until(func():return s.link.relay._ready and s.storage.gear.bag.has("barley_tea") and s.family.near(s.link.owner,s.hero),"가족과 보리차 전달")
	room.action("city3_escort")
	await until(func():return s.family.following(s.link.owner),"가족 동행 복제")
	room.action("use_barley_tea")
	await until(func():return s.storage.life.thirst<.44 and not s.storage.gear.bag.has("barley_tea"),"보리차 사용 복제")
	room.action("use_barley_tea")
	await wait_ticks(24)
	room.action("city3_stay")
	signal_step("stop")
	await wait_step("done")
	await until(func():return not s.family.following(s.link.owner),"가족 대기 복제")
	await connect_panel("leave")
