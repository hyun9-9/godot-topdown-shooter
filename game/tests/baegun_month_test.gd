extends "res://tests/baegun_test.gd"
## 같은 4인 세계를 30일 연속 진행한 경우와 매일 사회 기록을 불러온 경우를 비교한다.
## 인물 이동, 전투와 개인 생존 수치는 여기에 포함하지 않는다.
const Community:=preload("res://src/baegun/community.gd")
const DAYS:=30
const DAY_SECONDS:=24.*90.


func run() -> void:
	var r:=Relief.new()
	for world_seed in [10320003,25623,34717]:
		var straight:=Community.new()
		var resumed:=Community.new()
		for c in [straight,resumed]:
			c.setup(r.plan.sites,world_seed)
			for id in range(1,5):
				c.arrive(id,(id-1)%3,id-1)
				c.act(id,Vector2(r.plan.access[id-1][0],r.plan.access[id-1][1]),"found",{"food":6,"water":4,"parts":2,"bandage":2})
		for day in range(1,DAYS+1):
			if day%4==0:
				var owner:=1+(day>>2)%4
				for c in [straight,resumed]:
					var old:int=c.kin.current(owner)
					c.death(owner)
					c.arrive(owner,day%3,day%16)
					check(c.kin.current(owner)>old and not c.kin.records[old].active,"이전 가족 보존")
			straight.tick(DAY_SECONDS)
			for t in 12:resumed.tick(Community.PERIOD)
			var saved:Dictionary=bytes_to_var(var_to_bytes(resumed.snapshot()))
			resumed=Community.new()
			resumed.setup(r.plan.sites,0)
			check(resumed.restore(saved),"사회 기록 복원 %d일"%day)
			check(resumed.snapshot()==straight.snapshot(),"저장 전후 세력과 가족 변화 일치 %d일"%day)
			if failed:break
		print("세계 ",world_seed," · 정세 ",resumed.campaign.waves,"회 · 가족 ",resumed.kin.records.size())
		check(resumed.campaign.waves==360 and resumed.kin.records.size()==11,"한 달 경과와 사망 7회")
	print("baegun_month_test: ","FAIL" if failed else "PASS")
	quit(int(failed))
