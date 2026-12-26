extends SceneTree
## 실내, 걷기, 감염·부상 없음. 하루 4식 5병 재보급 기준. 자연 파밍과 전투는 별도로 검사한다.
## 30일 생존 / 물을 안 마시면 사망 / 치사 1초 전에 마시면 생존. 회복 없이 체력 100부터 센다.
const Stock := preload("res://src/baegun/stock.gd")
const Partners := preload("res://src/baegun/partners.gd")
const DAY := 2160


func simulate(stock, water: bool, rescue := -1) -> Dictionary:
	var hp := 100.0
	var life:Dictionary=stock.life
	life.merge({"thirst":0.,"hunger":0.,"fatigue":0.,"warmth":1.,"water":0,"food":0},true)
	var total := {"food":0,"water":0,"sleep":0}
	var finish := DAY*30 if water else DAY
	for second in range(1,finish+1):
		if (second-1)%DAY==0:
			life.food+=4
			life.water+=5
		if life.hunger>=.68 and life.food>0:
			stock.district.use("food")
			total.food+=1
		if (water and life.thirst>=.73 and life.water>0) or second==rescue:
			stock.district.use("water")
			total.water+=1
		if life.fatigue>=.75:
			life.fatigue-=Partners.NIGHT*Partners.REST
			total.sleep+=1
		hp-=stock.district.needs(1.,false,false,1.)
		if hp<=0 or (rescue>0 and second==rescue+60):
			return {"hp":hp,"at":second,"total":total}
	return {"hp":hp,"at":finish,"total":total}


func _initialize() -> void:
	var normal:=simulate(Stock.new(),true)
	var failure:=simulate(Stock.new(),false)
	var saved:=simulate(Stock.new(),false,failure.at)
	print("보급 ",normal,"  단수 ",failure,"  직전 급수 ",saved)
	var ok:bool=normal.hp==100. and normal.at==30*DAY and failure.hp<=0. and saved.hp>0. and saved.hp<1. and saved.at==failure.at+60
	print("baegun_balance_test: ","PASS" if ok else "FAIL")
	quit(int(not ok))
